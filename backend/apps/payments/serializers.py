from rest_framework import serializers

from .models import (
    MobileMoneyOperator,
    MobileMoneySettings,
    PaperDownloadUnlock,
    PaperUnlock,
    PaymentTransaction,
    Subscription,
)


class PaymentTransactionSerializer(serializers.ModelSerializer):
    # Filled only for a mobile money payment still waiting for confirmation:
    # what the app needs to open the dialer and show the manual fallback.
    pay_to_number = serializers.SerializerMethodField()
    ussd_code = serializers.SerializerMethodField()

    class Meta:
        model = PaymentTransaction
        fields = [
            "id",
            "purpose",
            "amount_fcfa",
            "status",
            "provider_reference",
            "failure_reason",
            "operator",
            "paper_submission",
            "pamphlet",
            "pay_to_number",
            "ussd_code",
            "created_at",
        ]
        read_only_fields = fields

    def _settings(self) -> MobileMoneySettings:
        cached = self.context.get("_mobile_money_settings")
        if cached is None:
            cached = MobileMoneySettings.load()
            self.context["_mobile_money_settings"] = cached
        return cached

    def get_pay_to_number(self, obj) -> str:
        if not obj.operator:
            return ""
        return self._settings().number_for(obj.operator)

    def get_ussd_code(self, obj) -> str:
        if not obj.operator:
            return ""
        return self._settings().ussd_for(obj.operator, obj.amount_fcfa)


class MobileMoneyOperatorSerializer(serializers.Serializer):
    operator = serializers.ChoiceField(choices=MobileMoneyOperator.choices)
    label = serializers.CharField()
    number = serializers.CharField()


class MobileMoneyConfigSerializer(serializers.Serializer):
    enabled = serializers.BooleanField()
    operators = MobileMoneyOperatorSerializer(many=True)


class SubscriptionSerializer(serializers.ModelSerializer):
    class Meta:
        model = Subscription
        fields = ["id", "status", "renews_at", "created_at"]
        read_only_fields = fields


class SubscribeRequestSerializer(serializers.Serializer):
    phone_number = serializers.CharField(max_length=20)


class PaperUnlockSerializer(serializers.ModelSerializer):
    class Meta:
        model = PaperUnlock
        fields = ["id", "paper_submission", "amount_paid", "redeem_code_applied", "created_at"]
        read_only_fields = fields


class UnlockRequestSerializer(serializers.Serializer):
    paper_submission = serializers.IntegerField()
    phone_number = serializers.CharField(max_length=20)
    redeem_code = serializers.CharField(max_length=20, required=False, allow_blank=True)
    operator = serializers.ChoiceField(choices=MobileMoneyOperator.choices, required=False)


class PaperDownloadUnlockSerializer(serializers.ModelSerializer):
    class Meta:
        model = PaperDownloadUnlock
        fields = ["id", "paper_submission", "amount_paid", "created_at"]
        read_only_fields = fields


class UnlockPaperDownloadRequestSerializer(serializers.Serializer):
    paper_submission = serializers.IntegerField()
    phone_number = serializers.CharField(max_length=20)
    operator = serializers.ChoiceField(choices=MobileMoneyOperator.choices, required=False)
