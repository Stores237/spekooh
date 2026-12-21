from django.db import transaction as db_transaction

from apps.core.exceptions import SafeMessageError
from apps.notifications.models import NotificationKind
from apps.notifications.services import notify
from apps.payments.models import (
    PaymentPurpose,
    PaymentTransaction,
    PaymentTransactionStatus,
)
from apps.payments.services import charge, mobile_money_mode, start_mobile_money_payment

from .escrow import issue_qr
from .models import PamphletOrder, PamphletOrderStatus


class PamphletOrderError(SafeMessageError):
    pass


def place_order(
    *,
    user,
    pamphlet,
    is_delivery: bool,
    phone_number: str,
    quantity: int = 1,
    delivery_address: str = "",
    operator: str | None = None,
) -> PamphletOrder | PaymentTransaction:
    """
    Per spec (§3.2, step 3): the buyer gets their QR pickup ticket
    immediately after payment — there's no separate ops-approval step in
    the confirmed flow, so the QR is issued right here rather than left for
    a manual issue_qr() call.

    When the student pays by USSD (mobile money mode) the payment isn't
    known to have arrived yet, so this returns a PENDING PaymentTransaction
    instead; the order and its ticket are created when staff confirm it.
    """
    amount = pamphlet.price_fcfa * quantity + (pamphlet.delivery_fee_fcfa if is_delivery else 0)
    if mobile_money_mode():
        # Tapping pay twice on the same order shows the same payment; a
        # changed order (copies, delivery) is a new one.
        pending = PaymentTransaction.objects.filter(
            operator=operator or "",
            user=user,
            purpose=PaymentPurpose.PAMPHLET_ORDER,
            status=PaymentTransactionStatus.PENDING,
            pamphlet=pamphlet,
            amount_fcfa=amount,
            order_quantity=quantity,
            order_is_delivery=is_delivery,
            order_delivery_address=delivery_address,
        ).first()
        if pending is not None:
            return pending
        return start_mobile_money_payment(
            user=user,
            purpose=PaymentPurpose.PAMPHLET_ORDER,
            amount_fcfa=amount,
            phone_number=phone_number,
            operator=operator,
            pamphlet=pamphlet,
            order_quantity=quantity,
            order_is_delivery=is_delivery,
            order_delivery_address=delivery_address,
        )

    transaction = charge(
        user=user,
        purpose=PaymentPurpose.PAMPHLET_ORDER,
        amount_fcfa=amount,
        phone_number=phone_number,
        description=f"Pamphlet order: {pamphlet.title} x{quantity}",
    )
    if transaction.status != PaymentTransactionStatus.SUCCESS:
        raise PamphletOrderError(transaction.failure_reason or "Payment failed.")
    return create_paid_order(
        transaction=transaction,
        pamphlet=pamphlet,
        is_delivery=is_delivery,
        quantity=quantity,
        delivery_address=delivery_address,
    )


@db_transaction.atomic
def create_paid_order(
    *, transaction: PaymentTransaction, pamphlet, is_delivery: bool, quantity: int, delivery_address: str
) -> PamphletOrder:
    """The money for this order is in: hold it in escrow, issue the ticket."""
    order = PamphletOrder.objects.create(
        user=transaction.user,
        pamphlet=pamphlet,
        is_delivery=is_delivery,
        quantity=quantity,
        delivery_address=delivery_address,
        amount_paid=transaction.amount_fcfa,
        status=PamphletOrderStatus.PAID_HELD,
        payment_transaction=transaction,
    )
    order = issue_qr(order)

    # QR Vault (owner request, 2026-09-16): the pickup ticket is real and
    # ready the moment this returns (see the docstring above) -- surface
    # that with a real notification rather than only relying on the buyer
    # to remember to open the Recent Shop Items card on Home.
    notify(
        user=transaction.user,
        kind=NotificationKind.PAMPHLET_READY,
        title="Your pickup ticket is ready",
        body=f"{pamphlet.title} is ready for pickup at {pamphlet.partner.name}.",
        link=f"qr-vault/{order.id}",
    )
    return order
