import datetime

from django.contrib.contenttypes.models import ContentType
from django.db import models
from django.db import transaction as db_transaction
from django.utils import timezone

from apps.admin_queue.models import AdminFlagQueue, FlagCategory, FlagStatus
from apps.admin_queue.services import flag
from apps.core.exceptions import SafeMessageError
from apps.core.payment_provider import MockPaymentProvider, PaymentProvider
from apps.credits.services import RedeemCodeError, award_referral_bonus, redeem_code
from apps.papers.services import paper_download_price_fcfa, report_download_is_free

from .models import (
    MobileMoneyOperator,
    MobileMoneySettings,
    PaperDownloadUnlock,
    PaperUnlock,
    PaymentPurpose,
    PaymentTransaction,
    PaymentTransactionStatus,
    Subscription,
    SubscriptionStatus,
)

# The one place a concrete PaymentProvider is chosen. Swapping to real
# Flutterwave later means changing this line, not any call site.
_provider: PaymentProvider = MockPaymentProvider()


def mobile_money_mode() -> bool:
    """True once staff switch on paying by USSD in the admin (with at least
    one receiving number). Real money then moves, but outside any API: it
    lands on Spekooh's own MTN/Orange number and staff confirm it."""
    return MobileMoneySettings.load().is_active


def payments_are_live() -> bool:
    """False while the mock provider is wired in and mobile money is off: the
    mock reports success for every charge without moving any money. Derived
    from what's actually in use, so the app's "test mode" notice disappears
    by itself the moment real payments are switched on."""
    return mobile_money_mode() or not isinstance(_provider, MockPaymentProvider)


MOBILE_MONEY_ONLY_REASON = (
    "This purchase can't be paid in the app yet. Contact Spekooh support on WhatsApp to complete it."
)


def charge(*, user, purpose: str, amount_fcfa: int, phone_number: str, description: str) -> PaymentTransaction:
    if mobile_money_mode() and isinstance(_provider, MockPaymentProvider):
        # The mock would hand this purchase out for free while real money is
        # switched on for everything else. Papers and booklet orders have the
        # USSD flow; the Pro subscription doesn't yet, so refuse honestly
        # instead.
        return PaymentTransaction.objects.create(
            user=user,
            purpose=purpose,
            amount_fcfa=amount_fcfa,
            phone_number=phone_number,
            status=PaymentTransactionStatus.FAILED,
            failure_reason=MOBILE_MONEY_ONLY_REASON,
        )
    result = _provider.charge(amount_fcfa=amount_fcfa, phone_number=phone_number, description=description)
    return PaymentTransaction.objects.create(
        user=user,
        purpose=purpose,
        amount_fcfa=amount_fcfa,
        phone_number=phone_number,
        status=PaymentTransactionStatus.SUCCESS if result.success else PaymentTransactionStatus.FAILED,
        provider_reference=result.provider_reference,
        failure_reason=result.failure_reason,
    )


class SubscriptionError(SafeMessageError):
    pass


PRO_MONTHLY_FCFA = 500


def subscribe(*, user, phone_number: str) -> Subscription:
    transaction = charge(
        user=user,
        purpose=PaymentPurpose.SUBSCRIPTION,
        amount_fcfa=PRO_MONTHLY_FCFA,
        phone_number=phone_number,
        description="Spekooh Pro: monthly subscription",
    )
    if transaction.status != PaymentTransactionStatus.SUCCESS:
        raise SubscriptionError(transaction.failure_reason or "Payment failed.")

    return Subscription.objects.create(
        user=user,
        status=SubscriptionStatus.ACTIVE,
        renews_at=timezone.now() + datetime.timedelta(days=30),
        payment_transaction=transaction,
    )


class PaperUnlockError(SafeMessageError):
    pass


# Illustrative default per the spec's example range (§5.3: "say, 300-500 XAF");
# no confirmed fixed price yet. Kept as a single constant so it's easy to retune.
PAPER_UNLOCK_PRICE_FCFA = 500

# Speculative — not in the confirmed spec, but a small, real onboarding perk:
# a brand-new account's very first marking-guide unlock is free for a week.
TRIAL_DAYS = 7


def trial_days_remaining(user) -> int:
    elapsed = (timezone.now() - user.created_at).days
    return max(0, TRIAL_DAYS - elapsed)


def first_unlock_free_eligible(user) -> bool:
    return trial_days_remaining(user) > 0 and not PaperUnlock.objects.filter(user=user).exists()


def unlock_paper(
    *,
    user,
    paper_submission,
    phone_number: str,
    redeem_code_str: str | None = None,
    operator: str | None = None,
) -> PaperUnlock | PaymentTransaction:
    """Returns the PaperUnlock when it's settled right away (free trial
    unlock, 100% code, or an instant provider), or a PENDING
    PaymentTransaction when the student pays by USSD (mobile money mode)."""
    if report_download_is_free(paper_submission):
        raise PaperUnlockError("This report is already free to download.")
    if PaperUnlock.objects.has_unlocked(user, paper_submission):
        raise PaperUnlockError("Already unlocked.")
    if mobile_money_mode():
        pending = _pending_for(user, PaymentPurpose.PAPER_UNLOCK, paper_submission)
        if pending is not None:
            # Tapping pay again (or reopening the screen) shows the same
            # payment instead of opening a second one for the same paper.
            return pending

    applied_code = None
    if redeem_code_str:
        try:
            applied_code = redeem_code(redeem_code_str, redeemed_by=user)
        except RedeemCodeError as exc:
            raise PaperUnlockError(exc.detail) from exc

    # The trial perk only applies to a plain first unlock — a redeem code
    # already grants a real discount, stacking both would be a fabricated
    # freebie disguised as two independently-real ones.
    if applied_code is None and first_unlock_free_eligible(user):
        unlock = PaperUnlock.objects.create(
            user=user, paper_submission=paper_submission, amount_paid=0, payment_transaction=None
        )
        award_referral_bonus(user)
        return unlock

    amount = PAPER_UNLOCK_PRICE_FCFA
    if applied_code is not None:
        amount = round(amount * (1 - applied_code.value_percent / 100))

    if amount == 0:
        unlock = PaperUnlock.objects.create(
            user=user, paper_submission=paper_submission, amount_paid=0, redeem_code_applied=applied_code
        )
        award_referral_bonus(user)
        return unlock

    if mobile_money_mode():
        return start_mobile_money_payment(
            user=user,
            purpose=PaymentPurpose.PAPER_UNLOCK,
            paper_submission=paper_submission,
            amount_fcfa=amount,
            phone_number=phone_number,
            operator=operator,
            redeem_code=applied_code,
        )

    transaction = charge(
        user=user,
        purpose=PaymentPurpose.PAPER_UNLOCK,
        amount_fcfa=amount,
        phone_number=phone_number,
        description=f"Marking guide unlock: paper {paper_submission.id}",
    )
    if transaction.status != PaymentTransactionStatus.SUCCESS:
        raise PaperUnlockError(transaction.failure_reason or "Payment failed.")

    unlock = PaperUnlock.objects.create(
        user=user,
        paper_submission=paper_submission,
        amount_paid=amount,
        redeem_code_applied=applied_code,
        payment_transaction=transaction,
    )
    award_referral_bonus(user)
    return unlock


class PaperDownloadUnlockError(SafeMessageError):
    pass


def unlock_paper_download(
    *, user, paper_submission, phone_number: str, operator: str | None = None
) -> PaperDownloadUnlock | PaymentTransaction:
    """Exam papers only — reports already have their own free-view-then-
    pay-to-download gate (unlock_paper above handles that, keyed off
    report_download_is_free). No trial waiver, no redeem-code discount, no
    referral bonus here — those are specifically the marking-guide
    economy's perks (see unlock_paper); this is a separate, much smaller
    purchase and deliberately kept simple."""
    if paper_submission.category.key == "reports":
        raise PaperDownloadUnlockError("Reports use the existing report-download unlock, not this one.")
    if PaperDownloadUnlock.objects.has_unlocked(user, paper_submission):
        raise PaperDownloadUnlockError("Already unlocked.")

    amount = paper_download_price_fcfa(paper_submission)
    if mobile_money_mode():
        pending = _pending_for(user, PaymentPurpose.PAPER_DOWNLOAD, paper_submission)
        if pending is not None:
            return pending
        return start_mobile_money_payment(
            user=user,
            purpose=PaymentPurpose.PAPER_DOWNLOAD,
            paper_submission=paper_submission,
            amount_fcfa=amount,
            phone_number=phone_number,
            operator=operator,
        )
    transaction = charge(
        user=user,
        purpose=PaymentPurpose.PAPER_DOWNLOAD,
        amount_fcfa=amount,
        phone_number=phone_number,
        description=f"Paper download unlock: paper {paper_submission.id}",
    )
    if transaction.status != PaymentTransactionStatus.SUCCESS:
        raise PaperDownloadUnlockError(transaction.failure_reason or "Payment failed.")

    return PaperDownloadUnlock.objects.create(
        user=user, paper_submission=paper_submission, amount_paid=amount, payment_transaction=transaction
    )


# --- Mobile money paid by USSD -------------------------------------------


class MobileMoneyError(SafeMessageError):
    pass


def _pending_for(user, purpose: str, paper_submission) -> PaymentTransaction | None:
    return (
        PaymentTransaction.objects.filter(
            user=user,
            purpose=purpose,
            paper_submission=paper_submission,
            status=PaymentTransactionStatus.PENDING,
        )
        .order_by("-created_at")
        .first()
    )


def start_mobile_money_payment(
    *,
    user,
    purpose: str,
    amount_fcfa: int,
    phone_number: str,
    operator: str | None,
    paper_submission=None,
    redeem_code=None,
    pamphlet=None,
    order_quantity: int = 1,
    order_is_delivery: bool = False,
    order_delivery_address: str = "",
) -> PaymentTransaction:
    """Records a payment the student is about to make by USSD. Nothing is
    delivered until staff confirm the money arrived."""
    settings_row = MobileMoneySettings.load()
    if not operator:
        # An app build from before USSD payments would read a pending reply
        # as a finished unlock. Ask for the update instead.
        raise MobileMoneyError("Update Spekooh to the latest version to pay with mobile money.")
    if operator not in MobileMoneyOperator.values or not settings_row.number_for(operator):
        raise MobileMoneyError("This mobile money operator isn't available right now. Choose the other one.")
    return PaymentTransaction.objects.create(
        user=user,
        purpose=purpose,
        amount_fcfa=amount_fcfa,
        phone_number=phone_number,
        status=PaymentTransactionStatus.PENDING,
        operator=operator,
        paper_submission=paper_submission,
        redeem_code_applied=redeem_code,
        pamphlet=pamphlet,
        order_quantity=order_quantity,
        order_is_delivery=order_is_delivery,
        order_delivery_address=order_delivery_address,
    )


def _deliver(transaction: PaymentTransaction) -> None:
    paper = transaction.paper_submission
    if transaction.purpose == PaymentPurpose.PAPER_UNLOCK:
        if not PaperUnlock.objects.has_unlocked(transaction.user, paper):
            PaperUnlock.objects.create(
                user=transaction.user,
                paper_submission=paper,
                amount_paid=transaction.amount_fcfa,
                redeem_code_applied=transaction.redeem_code_applied,
                payment_transaction=transaction,
            )
            award_referral_bonus(transaction.user)
    elif transaction.purpose == PaymentPurpose.PAPER_DOWNLOAD:
        if not PaperDownloadUnlock.objects.has_unlocked(transaction.user, paper):
            PaperDownloadUnlock.objects.create(
                user=transaction.user,
                paper_submission=paper,
                amount_paid=transaction.amount_fcfa,
                payment_transaction=transaction,
            )
    elif transaction.purpose == PaymentPurpose.PAMPHLET_ORDER:
        from apps.pamphlets.services import create_paid_order

        create_paid_order(
            transaction=transaction,
            pamphlet=transaction.pamphlet,
            is_delivery=transaction.order_is_delivery,
            quantity=transaction.order_quantity,
            delivery_address=transaction.order_delivery_address,
        )
    else:
        raise MobileMoneyError(f"Can't deliver a {transaction.get_purpose_display()} paid by mobile money.")


def confirm_mobile_money_payment(transaction: PaymentTransaction, *, reviewed_by) -> PaymentTransaction:
    """Staff saw the operator's SMS for this payment: mark it paid and
    deliver what was bought. Safe to call twice; the second call is a no-op."""
    from apps.notifications.services import notify

    with db_transaction.atomic():
        transaction = PaymentTransaction.objects.select_for_update().get(pk=transaction.pk)
        if transaction.status != PaymentTransactionStatus.PENDING:
            return transaction
        is_booklet = transaction.purpose == PaymentPurpose.PAMPHLET_ORDER
        if is_booklet and transaction.pamphlet is None:
            raise MobileMoneyError("The booklet for this payment no longer exists. Refund the student instead.")
        if not is_booklet and transaction.paper_submission is None:
            raise MobileMoneyError("The paper for this payment no longer exists. Refund the student instead.")
        transaction.status = PaymentTransactionStatus.SUCCESS
        transaction.reviewed_by = reviewed_by
        transaction.reviewed_at = timezone.now()
        transaction.save(update_fields=["status", "reviewed_by", "reviewed_at", "updated_at"])
        _deliver(transaction)

    # A booklet already sent its own "Your pickup ticket is ready".
    if not is_booklet:
        notify(
            user=transaction.user,
            title="Payment confirmed",
            body=f"We received your {transaction.amount_fcfa} FCFA. {transaction.paper_submission} is unlocked.",
            link="payments",
        )
    return transaction


def reject_mobile_money_payment(
    transaction: PaymentTransaction, *, reviewed_by, reason: str = ""
) -> PaymentTransaction:
    """No money arrived for this payment (or the wrong amount did)."""
    from apps.notifications.services import notify

    with db_transaction.atomic():
        transaction = PaymentTransaction.objects.select_for_update().get(pk=transaction.pk)
        if transaction.status != PaymentTransactionStatus.PENDING:
            return transaction
        transaction.status = PaymentTransactionStatus.FAILED
        transaction.failure_reason = (reason or "We didn't receive this payment.")[:200]
        transaction.reviewed_by = reviewed_by
        transaction.reviewed_at = timezone.now()
        transaction.save(update_fields=["status", "failure_reason", "reviewed_by", "reviewed_at", "updated_at"])

    notify(
        user=transaction.user,
        title="Payment not received",
        body=f"{transaction.failure_reason} If you did pay, report a problem from Transaction history.",
        link="payments",
    )
    return transaction


# --- Problems reported by students ----------------------------------------


class PaymentProblemError(SafeMessageError):
    pass


class PaymentProblemReason(models.TextChoices):
    NOT_CONFIRMED = "NOT_CONFIRMED", "I sent the money but it isn't confirmed"
    NOT_DELIVERED = "NOT_DELIVERED", "I paid but didn't get what I bought"
    WRONG_AMOUNT = "WRONG_AMOUNT", "The amount is wrong"
    OTHER = "OTHER", "Something else"


def problem_flags_for(transaction: PaymentTransaction):
    return AdminFlagQueue.objects.filter(
        content_type=ContentType.objects.get_for_model(PaymentTransaction),
        object_id=str(transaction.pk),
        category=FlagCategory.PAYMENT_PROBLEM,
    )


def report_payment_problem(transaction: PaymentTransaction, *, reason: str, message: str = "") -> None:
    """Puts the student's complaint in the same staff queue as every other
    report. One open report per payment; once staff resolve it the student
    can report again."""
    with db_transaction.atomic():
        # Locked so a double tap can't open two tickets.
        transaction = PaymentTransaction.objects.select_for_update().get(pk=transaction.pk)
        if problem_flags_for(transaction).exclude(status=FlagStatus.RESOLVED).exists():
            raise PaymentProblemError("You've already reported this payment. Our team is looking into it.")
        label = PaymentProblemReason(reason).label
        flag(
            subject=transaction,
            category=FlagCategory.PAYMENT_PROBLEM,
            reason=f"{label}{f': {message}' if message else ''}\n\n"
            f"User #{transaction.user_id}, {transaction.amount_fcfa} FCFA, paid from {transaction.phone_number}, "
            f"payment status when reported: {transaction.get_status_display()}",
        )


def notify_problem_resolved(transaction: PaymentTransaction) -> None:
    from apps.notifications.services import notify

    notify(
        user=transaction.user,
        title="We've looked into your payment problem",
        body=f"Your report about the {transaction.amount_fcfa} FCFA payment has been handled. "
        "If something is still wrong, report it again from Transaction history.",
        link="payments",
    )
