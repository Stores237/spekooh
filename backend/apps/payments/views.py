from django.contrib.contenttypes.models import ContentType
from django.db.models import CharField, OuterRef, Subquery
from django.db.models.functions import Cast
from drf_spectacular.utils import extend_schema
from rest_framework import mixins, status, viewsets
from rest_framework.decorators import action
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.permissions import IsAuthenticatedNotGuest
from apps.admin_queue.models import AdminFlagQueue, FlagCategory
from apps.papers.models import PaperSubmission

from .models import (
    MobileMoneyOperator,
    MobileMoneySettings,
    PaperDownloadUnlock,
    PaperUnlock,
    PaymentTransaction,
    Subscription,
)
from .serializers import (
    MobileMoneyConfigSerializer,
    PaperDownloadUnlockSerializer,
    PaperUnlockSerializer,
    PaymentTransactionSerializer,
    ReportProblemRequestSerializer,
    SubscribeRequestSerializer,
    SubscriptionSerializer,
    UnlockPaperDownloadRequestSerializer,
    UnlockRequestSerializer,
)
from .services import (
    MobileMoneyError,
    PaperDownloadUnlockError,
    PaperUnlockError,
    PaymentProblemError,
    SubscriptionError,
    report_payment_problem,
    subscribe,
    unlock_paper,
    unlock_paper_download,
)


class PaymentTransactionViewSet(mixins.ListModelMixin, mixins.RetrieveModelMixin, viewsets.GenericViewSet):
    """The student's own payments. ?status=PENDING&paper_submission=<id>
    (or &pamphlet=<id>) lets the app pick a waiting mobile money payment back up after
    the app was closed; retrieve is what it polls until staff confirm."""

    permission_classes = [IsAuthenticatedNotGuest]
    serializer_class = PaymentTransactionSerializer

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return PaymentTransaction.objects.none()
        latest_problem = AdminFlagQueue.objects.filter(
            content_type=ContentType.objects.get_for_model(PaymentTransaction),
            object_id=Cast(OuterRef("pk"), CharField()),
            category=FlagCategory.PAYMENT_PROBLEM,
        ).order_by("-created_at")
        qs = (
            PaymentTransaction.objects.filter(user=self.request.user)
            .select_related("pamphlet", "paper_submission__exam_type", "paper_submission__subject")
            .annotate(latest_problem=Subquery(latest_problem.values("status")[:1]))
        )
        params = self.request.query_params
        if params.get("status"):
            qs = qs.filter(status=params["status"])
        if params.get("paper_submission", "").isdigit():
            qs = qs.filter(paper_submission_id=int(params["paper_submission"]))
        if params.get("pamphlet", "").isdigit():
            qs = qs.filter(pamphlet_id=int(params["pamphlet"]))
        if params.get("purpose"):
            qs = qs.filter(purpose=params["purpose"])
        return qs

    @extend_schema(request=ReportProblemRequestSerializer, responses=PaymentTransactionSerializer)
    @action(detail=True, methods=["post"])
    def report(self, request, pk=None):
        """The student says something went wrong with this payment."""
        payment = self.get_object()
        serializer = ReportProblemRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            report_payment_problem(payment, **serializer.validated_data)
        except PaymentProblemError as exc:
            return Response({"detail": exc.detail}, status=status.HTTP_409_CONFLICT)
        return Response(self.get_serializer(self.get_object()).data, status=status.HTTP_201_CREATED)


class MobileMoneyConfigView(APIView):
    """Which operators a student can pay with by USSD right now. The USSD
    template itself stays server-side and comes back already filled in on
    each pending payment (PaymentTransactionSerializer.ussd_code)."""

    permission_classes = [IsAuthenticatedNotGuest]

    @extend_schema(responses=MobileMoneyConfigSerializer)
    def get(self, request):
        row = MobileMoneySettings.load()
        operators = (
            [
                {"operator": op, "label": MobileMoneyOperator(op).label, "number": row.number_for(op)}
                for op in row.available_operators()
            ]
            if row.is_active
            else []
        )
        return Response(MobileMoneyConfigSerializer({"enabled": row.is_active, "operators": operators}).data)


def _unlock_response(result, success_serializer):
    """201 with the unlock when it's settled; 202 with the pending payment
    when the student still has to pay by USSD and staff confirm it."""
    if isinstance(result, PaymentTransaction):
        return Response(PaymentTransactionSerializer(result).data, status=status.HTTP_202_ACCEPTED)
    return Response(success_serializer(result).data, status=status.HTTP_201_CREATED)


class SubscriptionViewSet(mixins.ListModelMixin, viewsets.GenericViewSet):
    permission_classes = [IsAuthenticatedNotGuest]
    serializer_class = SubscriptionSerializer

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return Subscription.objects.none()
        return Subscription.objects.filter(user=self.request.user)


class SubscribeView(APIView):
    permission_classes = [IsAuthenticatedNotGuest]

    @extend_schema(request=SubscribeRequestSerializer, responses=SubscriptionSerializer)
    def post(self, request):
        serializer = SubscribeRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            subscription = subscribe(user=request.user, phone_number=serializer.validated_data["phone_number"])
        except SubscriptionError as exc:
            return Response({"detail": exc.detail}, status=status.HTTP_402_PAYMENT_REQUIRED)
        return Response(SubscriptionSerializer(subscription).data, status=status.HTTP_201_CREATED)


class PaperUnlockViewSet(mixins.ListModelMixin, viewsets.GenericViewSet):
    permission_classes = [IsAuthenticatedNotGuest]
    serializer_class = PaperUnlockSerializer

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return PaperUnlock.objects.none()
        return PaperUnlock.objects.filter(user=self.request.user)


class UnlockPaperView(APIView):
    permission_classes = [IsAuthenticatedNotGuest]

    @extend_schema(request=UnlockRequestSerializer, responses=PaperUnlockSerializer)
    def post(self, request):
        serializer = UnlockRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        try:
            paper = PaperSubmission.objects.get(id=data["paper_submission"])
        except PaperSubmission.DoesNotExist:
            return Response({"detail": "Paper not found."}, status=status.HTTP_404_NOT_FOUND)

        try:
            result = unlock_paper(
                user=request.user,
                paper_submission=paper,
                phone_number=data["phone_number"],
                redeem_code_str=data.get("redeem_code") or None,
                operator=data.get("operator") or None,
            )
        except (PaperUnlockError, MobileMoneyError) as exc:
            return Response({"detail": exc.detail}, status=status.HTTP_402_PAYMENT_REQUIRED)
        return _unlock_response(result, PaperUnlockSerializer)


class PaperDownloadUnlockViewSet(mixins.ListModelMixin, viewsets.GenericViewSet):
    permission_classes = [IsAuthenticatedNotGuest]
    serializer_class = PaperDownloadUnlockSerializer

    def get_queryset(self):
        if getattr(self, "swagger_fake_view", False):
            return PaperDownloadUnlock.objects.none()
        return PaperDownloadUnlock.objects.filter(user=self.request.user)


class UnlockPaperDownloadView(APIView):
    """Exam papers only — see unlock_paper_download's docstring for why
    this is a separate, smaller purchase from the marking-guide unlock
    above, and why reports aren't handled here (they already have their
    own unlock_paper-based download gate)."""

    permission_classes = [IsAuthenticatedNotGuest]

    @extend_schema(request=UnlockPaperDownloadRequestSerializer, responses=PaperDownloadUnlockSerializer)
    def post(self, request):
        serializer = UnlockPaperDownloadRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        try:
            paper = PaperSubmission.objects.get(id=data["paper_submission"])
        except PaperSubmission.DoesNotExist:
            return Response({"detail": "Paper not found."}, status=status.HTTP_404_NOT_FOUND)

        try:
            result = unlock_paper_download(
                user=request.user,
                paper_submission=paper,
                phone_number=data["phone_number"],
                operator=data.get("operator") or None,
            )
        except (PaperDownloadUnlockError, MobileMoneyError) as exc:
            return Response({"detail": exc.detail}, status=status.HTTP_402_PAYMENT_REQUIRED)
        return _unlock_response(result, PaperDownloadUnlockSerializer)
