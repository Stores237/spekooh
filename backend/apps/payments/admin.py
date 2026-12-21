from django.contrib import admin, messages
from django.utils import timezone
from unfold.admin import ModelAdmin
from unfold.decorators import action, display

from .models import (
    MobileMoneySettings,
    PaperUnlock,
    PaymentTransaction,
    PaymentTransactionStatus,
    Subscription,
    SubscriptionStatus,
)

TRANSACTION_STATUS_LABELS = {
    PaymentTransactionStatus.SUCCESS: "success",
    PaymentTransactionStatus.FAILED: "danger",
    PaymentTransactionStatus.PENDING: "warning",
}

SUBSCRIPTION_STATUS_LABELS = {
    SubscriptionStatus.ACTIVE: "success",
    SubscriptionStatus.EXPIRED: "danger",
}


@admin.register(PaymentTransaction)
class PaymentTransactionAdmin(ModelAdmin):
    """Mobile money paid by USSD lands here as "Waiting for confirmation".
    Match it against the operator's SMS (sender number + amount), then use
    the Confirm or Reject action."""

    list_display = (
        "user",
        "purpose",
        "bought",
        "amount_fcfa",
        "operator",
        "phone_number",
        "status_badge",
        "failure_reason",
        "created_at",
    )
    list_filter = ("status", "operator", "purpose")
    search_fields = ("user__name", "phone_number", "provider_reference", "failure_reason")
    ordering = ("-created_at",)
    readonly_fields = ("reviewed_by", "reviewed_at")
    list_select_related = ("user", "pamphlet", "paper_submission")
    actions = ["confirm_payments", "reject_payments"]

    @display(description="Status", label=TRANSACTION_STATUS_LABELS, ordering="status")
    def status_badge(self, obj):
        return obj.status, obj.get_status_display()

    @display(description="Bought")
    def bought(self, obj):
        if obj.pamphlet:
            how = "delivery" if obj.order_is_delivery else "pickup"
            return f"{obj.pamphlet.title} x{obj.order_quantity} ({how})"
        return str(obj.paper_submission) if obj.paper_submission else "-"

    @action(description="Confirm payment received (delivers the purchase)")
    def confirm_payments(self, request, queryset):
        from .services import MobileMoneyError, confirm_mobile_money_payment

        done = 0
        for txn in queryset.filter(status=PaymentTransactionStatus.PENDING):
            try:
                confirm_mobile_money_payment(txn, reviewed_by=request.user)
                done += 1
            except MobileMoneyError as exc:
                self.message_user(request, f"#{txn.pk}: {exc.detail}", messages.ERROR)
        self.message_user(request, f"Confirmed {done} payment(s).", messages.SUCCESS)

    @action(description="Reject: money not received")
    def reject_payments(self, request, queryset):
        from .services import reject_mobile_money_payment

        done = 0
        for txn in queryset.filter(status=PaymentTransactionStatus.PENDING):
            reject_mobile_money_payment(txn, reviewed_by=request.user)
            done += 1
        self.message_user(request, f"Rejected {done} payment(s).", messages.WARNING)


@admin.register(MobileMoneySettings)
class MobileMoneySettingsAdmin(ModelAdmin):
    fieldsets = (
        (None, {"fields": ("enabled",)}),
        ("Receiving numbers", {"fields": ("mtn_number", "orange_number")}),
        (
            "USSD codes",
            {
                "fields": ("mtn_ussd_template", "orange_ussd_template"),
                "description": "Test each code by dialing it on a real phone of that operator before switching on.",
            },
        ),
    )

    def has_add_permission(self, request):
        return not MobileMoneySettings.objects.exists()

    def has_delete_permission(self, request, obj=None):
        return False


@admin.register(Subscription)
class SubscriptionAdmin(ModelAdmin):
    list_display = ("user", "status_badge", "renewal_countdown")
    list_filter = ("status",)
    ordering = ("renews_at",)

    @display(description="Status", label=SUBSCRIPTION_STATUS_LABELS, ordering="status")
    def status_badge(self, obj):
        return obj.status, obj.get_status_display()

    @display(description="Renews")
    def renewal_countdown(self, obj):
        if obj.status != SubscriptionStatus.ACTIVE:
            return "-"
        remaining = obj.renews_at - timezone.now()
        if remaining.total_seconds() < 0:
            return "Past due (not yet marked expired)"
        return f"{remaining.days}d left"


@admin.register(PaperUnlock)
class PaperUnlockAdmin(ModelAdmin):
    list_display = ("user", "paper_submission", "amount_paid", "created_at")
    search_fields = ("user__name",)
