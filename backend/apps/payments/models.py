from django.conf import settings
from django.db import models

from apps.core.models import TimeStampedModel


class PaymentPurpose(models.TextChoices):
    SUBSCRIPTION = "SUBSCRIPTION", "Pro subscription"
    PAPER_UNLOCK = "PAPER_UNLOCK", "Marking guide unlock"
    PAPER_DOWNLOAD = "PAPER_DOWNLOAD", "Exam paper download unlock"
    PAMPHLET_ORDER = "PAMPHLET_ORDER", "Pamphlet order"


class PaymentTransactionStatus(models.TextChoices):
    SUCCESS = "SUCCESS", "Success"
    FAILED = "FAILED", "Failed"
    # Mobile money paid by USSD from the student's own phone: the money goes
    # straight to Spekooh's MTN/Orange number, outside any API, so nothing
    # is unlocked until staff confirm it arrived (see
    # services.confirm_mobile_money_payment).
    PENDING = "PENDING", "Waiting for confirmation"


class MobileMoneyOperator(models.TextChoices):
    MTN = "MTN", "MTN Mobile Money"
    ORANGE = "ORANGE", "Orange Money"


class PaymentTransaction(TimeStampedModel):
    """
    Audit trail of every call made through the PaymentProvider seam
    (apps.core.payment_provider). Real today only because the provider
    behind it is a MockPaymentProvider — the data model doesn't change
    when a real Flutterwave provider is swapped in.
    """

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="payment_transactions")
    purpose = models.CharField(max_length=20, choices=PaymentPurpose.choices)
    amount_fcfa = models.PositiveIntegerField()
    phone_number = models.CharField(max_length=20)
    status = models.CharField(max_length=10, choices=PaymentTransactionStatus.choices)
    provider_reference = models.CharField(max_length=100, blank=True)
    failure_reason = models.CharField(max_length=200, blank=True)

    # Set only for mobile money paid by USSD (status starts PENDING). Holds
    # what's needed to deliver the purchase once staff confirm the money
    # arrived, so confirming is one click with nothing re-typed.
    operator = models.CharField(max_length=10, choices=MobileMoneyOperator.choices, blank=True)
    paper_submission = models.ForeignKey(
        "papers.PaperSubmission",
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="payment_transactions",
    )
    redeem_code_applied = models.ForeignKey(
        "credits.RedeemCode", on_delete=models.SET_NULL, null=True, blank=True, related_name="payment_transactions"
    )
    # The same, for a booklet order. The PamphletOrder itself is only
    # created on confirmation: that table is the escrow ledger, and a row in
    # it means the money is really held.
    pamphlet = models.ForeignKey(
        "pamphlets.Pamphlet", on_delete=models.SET_NULL, null=True, blank=True, related_name="payment_transactions"
    )
    order_quantity = models.PositiveIntegerField(default=1)
    order_is_delivery = models.BooleanField(default=False)
    order_delivery_address = models.CharField(max_length=255, blank=True)
    reviewed_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="reviewed_payment_transactions",
    )
    reviewed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]

    def __str__(self):
        return f"{self.purpose} {self.amount_fcfa}FCFA, {self.status}"


class MobileMoneySettings(models.Model):
    """Single row (pk=1), edited in the admin. Turns on paying by USSD:
    the app opens the phone's dialer already filled with the operator's
    transfer code, the student only types their PIN, and staff confirm the
    payment in the admin when the operator's SMS arrives.

    The USSD templates live here, not in the app, because operators
    reorder their menus: fixing a template is an admin edit, not an app
    release. {number} and {amount} are filled in per payment."""

    enabled = models.BooleanField(
        default=False,
        help_text="Students pay by mobile money from their own phone. Needs at least one number below.",
    )
    mtn_number = models.CharField(
        max_length=20, blank=True, help_text="MTN MoMo number that receives payments, e.g. 670000000."
    )
    orange_number = models.CharField(
        max_length=20, blank=True, help_text="Orange Money number that receives payments, e.g. 690000000."
    )
    mtn_ussd_template = models.CharField(
        max_length=100,
        default="*126*1*1*{number}*{amount}#",
        help_text="Test on a real MTN phone before switching on. {number} and {amount} are filled in.",
    )
    orange_ussd_template = models.CharField(
        max_length=100,
        default="#150*1*1*{number}*{amount}#",
        help_text="Test on a real Orange phone before switching on. {number} and {amount} are filled in.",
    )

    class Meta:
        verbose_name = "Mobile money settings"
        verbose_name_plural = "Mobile money settings"

    def __str__(self):
        return "Mobile money settings"

    def save(self, *args, **kwargs):
        self.pk = 1
        super().save(*args, **kwargs)

    @classmethod
    def load(cls) -> "MobileMoneySettings":
        obj, _ = cls.objects.get_or_create(pk=1)
        return obj

    def number_for(self, operator: str) -> str:
        return {MobileMoneyOperator.MTN: self.mtn_number, MobileMoneyOperator.ORANGE: self.orange_number}.get(
            operator, ""
        ).strip()

    def ussd_for(self, operator: str, amount_fcfa: int) -> str:
        template = {
            MobileMoneyOperator.MTN: self.mtn_ussd_template,
            MobileMoneyOperator.ORANGE: self.orange_ussd_template,
        }.get(operator, "")
        number = self.number_for(operator)
        if not template or not number:
            return ""
        return template.replace("{number}", number).replace("{amount}", str(amount_fcfa))

    def available_operators(self) -> list[str]:
        return [op for op in MobileMoneyOperator.values if self.number_for(op)]

    @property
    def is_active(self) -> bool:
        return self.enabled and bool(self.available_operators())


class SubscriptionStatus(models.TextChoices):
    ACTIVE = "ACTIVE", "Active"
    EXPIRED = "EXPIRED", "Expired"


class SubscriptionManager(models.Manager):
    def has_active(self, user) -> bool:
        from django.utils import timezone

        return self.filter(user=user, status=SubscriptionStatus.ACTIVE, renews_at__gt=timezone.now()).exists()


class Subscription(TimeStampedModel):
    """Spekooh Pro (formerly "Plus"): ad-free + unlimited paper views. Does NOT grant marking-guide access."""

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="subscriptions")
    status = models.CharField(max_length=10, choices=SubscriptionStatus.choices, default=SubscriptionStatus.ACTIVE)
    renews_at = models.DateTimeField()
    payment_transaction = models.ForeignKey(
        PaymentTransaction, on_delete=models.SET_NULL, null=True, blank=True, related_name="subscriptions"
    )

    objects = SubscriptionManager()

    class Meta:
        ordering = ["-created_at"]

    def __str__(self):
        return f"{self.user}, {self.status} (renews {self.renews_at:%Y-%m-%d})"


class PaperUnlockManager(models.Manager):
    def has_unlocked(self, user, paper_submission) -> bool:
        return self.filter(user=user, paper_submission=paper_submission).exists()


class PaperUnlock(TimeStampedModel):
    """Pay-per-unlock — marking guides only. Always required, even for Pro subscribers."""

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="paper_unlocks")
    paper_submission = models.ForeignKey(
        "papers.PaperSubmission", on_delete=models.CASCADE, related_name="unlocks"
    )
    amount_paid = models.PositiveIntegerField()
    redeem_code_applied = models.ForeignKey(
        "credits.RedeemCode", on_delete=models.SET_NULL, null=True, blank=True, related_name="paper_unlocks"
    )
    payment_transaction = models.ForeignKey(
        PaymentTransaction, on_delete=models.SET_NULL, null=True, blank=True, related_name="paper_unlocks"
    )

    objects = PaperUnlockManager()

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["user", "paper_submission"], name="unique_unlock_per_user_per_paper"),
        ]

    def __str__(self):
        return f"{self.user} unlocked {self.paper_submission_id}"


class PaperDownloadUnlockManager(models.Manager):
    def has_unlocked(self, user, paper_submission) -> bool:
        return self.filter(user=user, paper_submission=paper_submission).exists()


class PaperDownloadUnlock(TimeStampedModel):
    """Pay-per-unlock for downloading an exam paper's actual scanned file —
    deliberately separate from PaperUnlock above, which gates the marking
    guide, not the file. Owner decision (2026-08-28): an exam paper is free
    to view in-app (ReportViewerScreen — the same in-app-only renderer
    reports already use, so viewing here never exposes a save-able file the
    OS's own viewer would), but downloading/saving it is a small,
    exam-level-priced purchase (see
    apps.papers.services.paper_download_price_fcfa). Reports keep their own
    existing download gate (PaperUnlock + report_download_is_free)
    untouched — this model is exam-paper only, never used for a report."""

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="paper_download_unlocks")
    paper_submission = models.ForeignKey(
        "papers.PaperSubmission", on_delete=models.CASCADE, related_name="download_unlocks"
    )
    amount_paid = models.PositiveIntegerField()
    payment_transaction = models.ForeignKey(
        PaymentTransaction, on_delete=models.SET_NULL, null=True, blank=True, related_name="paper_download_unlocks"
    )

    objects = PaperDownloadUnlockManager()

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["user", "paper_submission"], name="unique_download_unlock_per_user_per_paper"
            ),
        ]

    def __str__(self):
        return f"{self.user} unlocked download of {self.paper_submission_id}"
