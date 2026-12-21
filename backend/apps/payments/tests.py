import datetime

import pytest
from django.utils import timezone
from rest_framework.test import APIClient

from apps.accounts.factories import UserFactory
from apps.accounts.models import User
from apps.credits.factories import RedeemCodeFactory
from apps.papers.factories import (
    ExamCategoryFactory,
    ExamTypeFactory,
    PaperSubmissionFactory,
)

from .factories import SubscriptionFactory
from .models import (
    PaperDownloadUnlock,
    PaperUnlock,
    PaymentTransaction,
    PaymentTransactionStatus,
    Subscription,
    SubscriptionStatus,
)
from .services import (
    PAPER_UNLOCK_PRICE_FCFA,
    TRIAL_DAYS,
    PaperDownloadUnlockError,
    PaperUnlockError,
    first_unlock_free_eligible,
    trial_days_remaining,
    unlock_paper,
    unlock_paper_download,
)


def _expire_trial(user):
    """created_at is auto_now_add — bypass it with a bulk update to
    simulate an account old enough that its trial window has closed."""
    User.objects.filter(id=user.id).update(created_at=timezone.now() - datetime.timedelta(days=TRIAL_DAYS + 1))
    user.refresh_from_db()


@pytest.fixture
def api_client():
    return APIClient()


@pytest.mark.django_db
def test_subscribe_endpoint_creates_active_subscription_via_mock_provider(api_client):
    user = UserFactory()
    api_client.force_authenticate(user=user)
    response = api_client.post("/api/payments/subscribe/", {"phone_number": "670123456"}, format="json")
    assert response.status_code == 201
    assert response.data["status"] == SubscriptionStatus.ACTIVE
    sub = Subscription.objects.get(user=user)
    assert sub.payment_transaction.status == PaymentTransactionStatus.SUCCESS
    assert sub.payment_transaction.provider_reference.startswith("mock-")


@pytest.mark.django_db
def test_subscribe_endpoint_surfaces_a_real_error_and_unlocks_nothing_on_a_failed_charge(api_client, monkeypatch):
    """Real gap found live (2026-09-15, MVP sign-off checklist row 38):
    MockPaymentProvider.charge() always returns success=True — there was
    no way, live or in tests, to exercise what happens when a real charge
    fails. Monkeypatches the same _provider seam a real Flutterwave
    integration will one day replace, so this exercises the actual
    charge()/subscribe() failure branch, not a hand-rolled shortcut."""
    from dataclasses import dataclass

    from apps.core.payment_provider import PaymentResult

    @dataclass
    class _FailingProvider:
        def charge(self, *, amount_fcfa, phone_number, description):
            return PaymentResult(success=False, provider_reference="mock-failed", failure_reason="Insufficient balance")

    monkeypatch.setattr("apps.payments.services._provider", _FailingProvider())

    user = UserFactory()
    api_client.force_authenticate(user=user)
    response = api_client.post("/api/payments/subscribe/", {"phone_number": "670123456"}, format="json")

    assert response.status_code == 402
    assert response.data["detail"] == "Insufficient balance"
    assert not Subscription.objects.filter(user=user).exists()
    transaction = PaymentTransaction.objects.get(user=user)
    assert transaction.status == PaymentTransactionStatus.FAILED
    assert transaction.failure_reason == "Insufficient balance"


@pytest.mark.django_db
def test_has_active_subscription_manager_helper():
    user = UserFactory()
    assert Subscription.objects.has_active(user) is False
    SubscriptionFactory(user=user)
    assert Subscription.objects.has_active(user) is True


@pytest.mark.django_db
def test_unlock_paper_creates_unlock_and_charges_full_price():
    # Outside the trial window — a plain, non-first-unlock price check.
    user = UserFactory()
    _expire_trial(user)
    paper = PaperSubmissionFactory()
    unlock = unlock_paper(user=user, paper_submission=paper, phone_number="670000000")
    assert unlock.amount_paid == PAPER_UNLOCK_PRICE_FCFA
    assert PaperUnlock.objects.has_unlocked(user, paper) is True


@pytest.mark.django_db
def test_unlock_paper_applies_redeem_code_discount():
    user = UserFactory()
    _expire_trial(user)
    paper = PaperSubmissionFactory()
    code = RedeemCodeFactory(value_percent=20)
    unlock = unlock_paper(user=user, paper_submission=paper, phone_number="670000000", redeem_code_str=code.code)
    assert unlock.amount_paid == round(PAPER_UNLOCK_PRICE_FCFA * 0.8)
    assert unlock.redeem_code_applied_id == code.id


@pytest.mark.django_db
def test_unlock_paper_rejects_double_unlock():
    user = UserFactory()
    _expire_trial(user)
    paper = PaperSubmissionFactory()
    unlock_paper(user=user, paper_submission=paper, phone_number="670000000")
    with pytest.raises(PaperUnlockError):
        unlock_paper(user=user, paper_submission=paper, phone_number="670000000")


@pytest.mark.django_db
def test_unlock_paper_rejects_a_free_tier_report():
    """Internship/Bachelor's/HND reports are free to download outright —
    calling unlock directly must not charge for something already free."""
    user = UserFactory()
    _expire_trial(user)
    reports_category = ExamCategoryFactory(key="reports", requires_system=False)
    internship = ExamTypeFactory(category=reports_category, system=None, name="Internship Report")
    paper = PaperSubmissionFactory(category=reports_category, exam_type=internship, subject=None)

    with pytest.raises(PaperUnlockError):
        unlock_paper(user=user, paper_submission=paper, phone_number="670000000")
    assert PaperUnlock.objects.has_unlocked(user, paper) is False


@pytest.mark.django_db
def test_unlock_paper_still_charges_for_a_masters_tier_report():
    user = UserFactory()
    _expire_trial(user)
    reports_category = ExamCategoryFactory(key="reports", requires_system=False)
    masters = ExamTypeFactory(
        category=reports_category, system=None, name="Master’s Thesis (Mémoire)", requires_payment_to_view=True
    )
    paper = PaperSubmissionFactory(category=reports_category, exam_type=masters, subject=None)

    unlock = unlock_paper(user=user, paper_submission=paper, phone_number="670000000")

    assert unlock.amount_paid == PAPER_UNLOCK_PRICE_FCFA


@pytest.mark.django_db
def test_unlock_endpoint_end_to_end(api_client):
    user = UserFactory()
    _expire_trial(user)
    paper = PaperSubmissionFactory()
    api_client.force_authenticate(user=user)
    response = api_client.post(
        "/api/payments/unlock/",
        {"paper_submission": paper.id, "phone_number": "670000000"},
        format="json",
    )
    assert response.status_code == 201
    assert response.data["amount_paid"] == PAPER_UNLOCK_PRICE_FCFA


@pytest.mark.django_db
def test_trial_days_remaining_counts_down_from_a_fresh_account():
    user = UserFactory()
    assert trial_days_remaining(user) == TRIAL_DAYS


@pytest.mark.django_db
def test_trial_days_remaining_is_zero_once_expired():
    user = UserFactory()
    _expire_trial(user)
    assert trial_days_remaining(user) == 0


@pytest.mark.django_db
def test_first_unlock_free_eligible_for_a_fresh_account_with_no_prior_unlocks():
    user = UserFactory()
    assert first_unlock_free_eligible(user) is True


@pytest.mark.django_db
def test_first_unlock_free_eligible_false_once_trial_expired():
    user = UserFactory()
    _expire_trial(user)
    assert first_unlock_free_eligible(user) is False


@pytest.mark.django_db
def test_unlock_paper_waives_charge_for_first_unlock_within_trial():
    user = UserFactory()
    paper = PaperSubmissionFactory()
    unlock = unlock_paper(user=user, paper_submission=paper, phone_number="670000000")
    assert unlock.amount_paid == 0
    assert unlock.payment_transaction is None


@pytest.mark.django_db
def test_unlock_paper_charges_normally_for_a_second_unlock_even_within_trial():
    user = UserFactory()
    first_paper = PaperSubmissionFactory()
    second_paper = PaperSubmissionFactory()
    unlock_paper(user=user, paper_submission=first_paper, phone_number="670000000")
    second_unlock = unlock_paper(user=user, paper_submission=second_paper, phone_number="670000000")
    assert second_unlock.amount_paid == PAPER_UNLOCK_PRICE_FCFA


@pytest.mark.django_db
def test_unlock_paper_does_not_stack_trial_waiver_with_a_redeem_code():
    user = UserFactory()
    paper = PaperSubmissionFactory()
    code = RedeemCodeFactory(value_percent=20)
    unlock = unlock_paper(user=user, paper_submission=paper, phone_number="670000000", redeem_code_str=code.code)
    assert unlock.amount_paid == round(PAPER_UNLOCK_PRICE_FCFA * 0.8)


@pytest.mark.django_db
def test_unlock_paper_pays_the_referrer_points_on_first_unlock():
    """One balance (credits and XP merged, 2026-09-28): the referrer gets the
    configured referral amount once, into the same Points balance quizzes and
    papers pay into -- not a credit entry plus a separate XP entry."""
    from apps.credits.models import ReferralBonusConfig
    from apps.xp.services import xp_balance

    referrer = UserFactory()
    referred = UserFactory(referred_by=referrer)
    paper = PaperSubmissionFactory()
    unlock_paper(user=referred, paper_submission=paper, phone_number="670000000")
    assert xp_balance(referrer) == ReferralBonusConfig.objects.first().amount == 200
    referred.refresh_from_db()
    assert referred.referral_bonus_awarded_at is not None


@pytest.mark.django_db
def test_unlock_paper_does_not_credit_referrer_again_on_a_second_unlock():
    from apps.xp.services import xp_balance

    referrer = UserFactory()
    referred = UserFactory(referred_by=referrer)
    first_paper = PaperSubmissionFactory()
    second_paper = PaperSubmissionFactory()
    unlock_paper(user=referred, paper_submission=first_paper, phone_number="670000000")
    unlock_paper(user=referred, paper_submission=second_paper, phone_number="670000000")
    assert xp_balance(referrer) == 200


@pytest.mark.django_db
def test_unlock_paper_download_charges_the_category_price_and_creates_a_real_unlock():
    user = UserFactory()
    # ExamCategoryFactory's default key is "secondary" -> 75 FCFA.
    paper = PaperSubmissionFactory()

    unlock = unlock_paper_download(user=user, paper_submission=paper, phone_number="670000000")

    assert unlock.amount_paid == 75
    assert unlock.payment_transaction.status == PaymentTransactionStatus.SUCCESS
    assert PaperDownloadUnlock.objects.has_unlocked(user, paper) is True


@pytest.mark.django_db
def test_unlock_paper_download_prices_by_exam_level():
    user = UserFactory()
    primary = ExamCategoryFactory(key="primary", requires_system=False)
    primary_type = ExamTypeFactory(category=primary, system=None)
    primary_paper = PaperSubmissionFactory(category=primary, exam_type=primary_type)

    university = ExamCategoryFactory(key="university", requires_system=True)
    university_type = ExamTypeFactory(category=university)
    university_paper = PaperSubmissionFactory(category=university, exam_type=university_type)

    primary_unlock = unlock_paper_download(user=user, paper_submission=primary_paper, phone_number="670000000")
    university_unlock = unlock_paper_download(user=user, paper_submission=university_paper, phone_number="670000000")

    assert primary_unlock.amount_paid == 50
    assert university_unlock.amount_paid == 100


@pytest.mark.django_db
def test_unlock_paper_download_rejects_double_unlock():
    user = UserFactory()
    paper = PaperSubmissionFactory()
    unlock_paper_download(user=user, paper_submission=paper, phone_number="670000000")
    with pytest.raises(PaperDownloadUnlockError):
        unlock_paper_download(user=user, paper_submission=paper, phone_number="670000000")


@pytest.mark.django_db
def test_unlock_paper_download_rejects_a_report():
    """Reports use the existing unlock_paper-based download gate — this is
    exam-paper only."""
    user = UserFactory()
    reports_category = ExamCategoryFactory(key="reports", requires_system=False)
    report_type = ExamTypeFactory(category=reports_category, system=None, name="Internship Report")
    report = PaperSubmissionFactory(category=reports_category, exam_type=report_type, subject=None)

    with pytest.raises(PaperDownloadUnlockError):
        unlock_paper_download(user=user, paper_submission=report, phone_number="670000000")
    assert PaperDownloadUnlock.objects.has_unlocked(user, report) is False


@pytest.mark.django_db
def test_unlock_paper_download_view_creates_a_real_unlock(api_client):
    user = UserFactory()
    paper = PaperSubmissionFactory()
    api_client.force_authenticate(user=user)

    response = api_client.post(
        "/api/payments/unlock-download/",
        {"paper_submission": paper.id, "phone_number": "670000000"},
        format="json",
    )

    assert response.status_code == 201
    assert response.data["amount_paid"] == 75
    assert PaperDownloadUnlock.objects.has_unlocked(user, paper) is True


@pytest.mark.django_db
def test_unlock_paper_download_view_rejects_a_report(api_client):
    user = UserFactory()
    reports_category = ExamCategoryFactory(key="reports", requires_system=False)
    report_type = ExamTypeFactory(category=reports_category, system=None, name="Internship Report")
    report = PaperSubmissionFactory(category=reports_category, exam_type=report_type, subject=None)
    api_client.force_authenticate(user=user)

    response = api_client.post(
        "/api/payments/unlock-download/",
        {"paper_submission": report.id, "phone_number": "670000000"},
        format="json",
    )

    assert response.status_code == 402


@pytest.mark.django_db
def test_submitter_and_staff_can_download_their_own_exam_paper_without_unlocking():
    from apps.papers.services import user_can_download_paper_file

    submitter = UserFactory()
    paper = PaperSubmissionFactory(submitted_by=submitter)
    staff = UserFactory(is_staff=True)
    stranger = UserFactory()

    assert user_can_download_paper_file(submitter, paper) is True
    assert user_can_download_paper_file(staff, paper) is True
    assert user_can_download_paper_file(stranger, paper) is False


@pytest.mark.django_db
def test_paper_serializer_exposes_download_unlock_state_and_price(api_client):
    from apps.papers.serializers import PaperSubmissionDetailSerializer

    user = UserFactory()
    paper = PaperSubmissionFactory()

    unlocked_data = PaperSubmissionDetailSerializer(paper, context={"request": _fake_authed_request(user)}).data
    assert unlocked_data["paper_download_unlocked"] is False
    assert unlocked_data["paper_download_price_fcfa"] == 75

    unlock_paper_download(user=user, paper_submission=paper, phone_number="670000000")
    now_unlocked_data = PaperSubmissionDetailSerializer(paper, context={"request": _fake_authed_request(user)}).data
    assert now_unlocked_data["paper_download_unlocked"] is True


def _fake_authed_request(user):
    class _Req:
        pass

    req = _Req()
    req.user = user
    return req


# --- Mobile money paid by USSD (pending until staff confirm) --------------


@pytest.fixture
def mobile_money_on():
    from .models import MobileMoneySettings

    row = MobileMoneySettings.load()
    row.enabled = True
    row.mtn_number = "670000001"
    row.orange_number = ""
    row.save()
    return row


@pytest.mark.django_db
def test_mobile_money_is_off_by_default_and_the_mock_still_settles_instantly():
    from .services import mobile_money_mode, payments_are_live

    assert mobile_money_mode() is False
    assert payments_are_live() is False


@pytest.mark.django_db
def test_switched_on_without_a_number_stays_off():
    from .models import MobileMoneySettings
    from .services import mobile_money_mode

    row = MobileMoneySettings.load()
    row.enabled = True
    row.save()
    assert mobile_money_mode() is False


@pytest.mark.django_db
def test_mobile_money_mode_counts_as_live_payments(mobile_money_on):
    from .services import payments_are_live

    assert payments_are_live() is True


@pytest.mark.django_db
def test_unlock_paper_in_mobile_money_mode_creates_a_pending_payment_and_unlocks_nothing(mobile_money_on):
    user = UserFactory()
    _expire_trial(user)
    paper = PaperSubmissionFactory()

    result = unlock_paper(user=user, paper_submission=paper, phone_number="670123456", operator="MTN")

    assert isinstance(result, PaymentTransaction)
    assert result.status == PaymentTransactionStatus.PENDING
    assert result.amount_fcfa == PAPER_UNLOCK_PRICE_FCFA
    assert result.paper_submission == paper
    assert PaperUnlock.objects.has_unlocked(user, paper) is False


@pytest.mark.django_db
def test_paying_again_returns_the_same_pending_payment(mobile_money_on):
    user = UserFactory()
    _expire_trial(user)
    paper = PaperSubmissionFactory()

    first = unlock_paper(user=user, paper_submission=paper, phone_number="670123456", operator="MTN")
    second = unlock_paper(user=user, paper_submission=paper, phone_number="670123456", operator="MTN")

    assert first.pk == second.pk
    assert PaymentTransaction.objects.filter(user=user, status=PaymentTransactionStatus.PENDING).count() == 1


@pytest.mark.django_db
def test_an_old_app_without_an_operator_is_told_to_update(mobile_money_on):
    from .services import MobileMoneyError

    user = UserFactory()
    _expire_trial(user)
    with pytest.raises(MobileMoneyError, match="Update Spekooh"):
        unlock_paper(user=user, paper_submission=PaperSubmissionFactory(), phone_number="670123456")


@pytest.mark.django_db
def test_an_operator_without_a_receiving_number_is_refused(mobile_money_on):
    from .services import MobileMoneyError

    user = UserFactory()
    _expire_trial(user)
    with pytest.raises(MobileMoneyError, match="isn't available"):
        unlock_paper(user=user, paper_submission=PaperSubmissionFactory(), phone_number="690123456", operator="ORANGE")


@pytest.mark.django_db
def test_the_free_trial_unlock_still_needs_no_payment_in_mobile_money_mode(mobile_money_on):
    user = UserFactory()
    paper = PaperSubmissionFactory()
    result = unlock_paper(user=user, paper_submission=paper, phone_number="670123456", operator="MTN")
    assert isinstance(result, PaperUnlock)
    assert result.amount_paid == 0


@pytest.mark.django_db
def test_confirming_a_pending_unlock_delivers_it_once_and_notifies(mobile_money_on):
    from apps.notifications.models import Notification

    from .services import confirm_mobile_money_payment

    staff = UserFactory()
    user = UserFactory()
    _expire_trial(user)
    paper = PaperSubmissionFactory()
    pending = unlock_paper(user=user, paper_submission=paper, phone_number="670123456", operator="MTN")

    confirm_mobile_money_payment(pending, reviewed_by=staff)
    confirm_mobile_money_payment(pending, reviewed_by=staff)

    pending.refresh_from_db()
    assert pending.status == PaymentTransactionStatus.SUCCESS
    assert pending.reviewed_by == staff
    assert PaperUnlock.objects.filter(user=user, paper_submission=paper).count() == 1
    assert PaperUnlock.objects.get(user=user, paper_submission=paper).payment_transaction == pending
    assert Notification.objects.filter(user=user, title="Payment confirmed").count() == 1


@pytest.mark.django_db
def test_rejecting_a_pending_payment_unlocks_nothing(mobile_money_on):
    from .services import reject_mobile_money_payment

    user = UserFactory()
    _expire_trial(user)
    paper = PaperSubmissionFactory()
    pending = unlock_paper(user=user, paper_submission=paper, phone_number="670123456", operator="MTN")

    reject_mobile_money_payment(pending, reviewed_by=UserFactory())

    pending.refresh_from_db()
    assert pending.status == PaymentTransactionStatus.FAILED
    assert PaperUnlock.objects.has_unlocked(user, paper) is False


@pytest.mark.django_db
def test_confirming_a_pending_download_unlock_delivers_it(mobile_money_on):
    from .services import confirm_mobile_money_payment

    user = UserFactory()
    paper = PaperSubmissionFactory()
    pending = unlock_paper_download(user=user, paper_submission=paper, phone_number="670123456", operator="MTN")
    assert pending.status == PaymentTransactionStatus.PENDING
    assert PaperDownloadUnlock.objects.has_unlocked(user, paper) is False

    confirm_mobile_money_payment(pending, reviewed_by=UserFactory())
    assert PaperDownloadUnlock.objects.has_unlocked(user, paper) is True


@pytest.mark.django_db
def test_subscription_is_refused_not_given_away_in_mobile_money_mode(api_client, mobile_money_on):
    api_client.force_authenticate(user=UserFactory())
    response = api_client.post("/api/payments/subscribe/", {"phone_number": "670123456"}, format="json")
    assert response.status_code == 402
    assert "can't be paid in the app yet" in response.data["detail"]
    assert Subscription.objects.count() == 0


@pytest.mark.django_db
def test_unlock_endpoint_returns_202_with_a_filled_ussd_code(api_client, mobile_money_on):
    user = UserFactory()
    _expire_trial(user)
    api_client.force_authenticate(user=user)
    paper = PaperSubmissionFactory()

    response = api_client.post(
        "/api/payments/unlock/",
        {"paper_submission": paper.id, "phone_number": "670123456", "operator": "MTN"},
        format="json",
    )

    assert response.status_code == 202
    assert response.data["status"] == "PENDING"
    assert response.data["pay_to_number"] == "670000001"
    assert response.data["ussd_code"] == f"*126*1*1*670000001*{PAPER_UNLOCK_PRICE_FCFA}#"

    # The paper screen can pick it back up later, and poll it.
    listed = api_client.get(f"/api/payments/transactions/?status=PENDING&paper_submission={paper.id}")
    assert [row["id"] for row in listed.data] == [response.data["id"]]
    polled = api_client.get(f"/api/payments/transactions/{response.data['id']}/")
    assert polled.data["status"] == "PENDING"


@pytest.mark.django_db
def test_a_student_cannot_read_someone_elses_payment(api_client, mobile_money_on):
    owner = UserFactory()
    _expire_trial(owner)
    pending = unlock_paper(user=owner, paper_submission=PaperSubmissionFactory(), phone_number="6", operator="MTN")
    api_client.force_authenticate(user=UserFactory())
    assert api_client.get(f"/api/payments/transactions/{pending.id}/").status_code == 404


@pytest.mark.django_db
def test_mobile_money_config_endpoint_lists_only_operators_with_a_number(api_client, mobile_money_on):
    api_client.force_authenticate(user=UserFactory())
    response = api_client.get("/api/payments/mobile-money/")
    assert response.status_code == 200
    assert response.data == {
        "enabled": True,
        "operators": [{"operator": "MTN", "label": "MTN Mobile Money", "number": "670000001"}],
    }


@pytest.mark.django_db
def test_mobile_money_config_endpoint_reports_off(api_client):
    api_client.force_authenticate(user=UserFactory())
    assert api_client.get("/api/payments/mobile-money/").data == {"enabled": False, "operators": []}


# --- Transaction history: history and reporting a problem --------------------------


def _payment(user, **kwargs):
    defaults = {"purpose": "PAPER_UNLOCK", "amount_fcfa": 500, "phone_number": "670123456", "status": "PENDING"}
    return PaymentTransaction.objects.create(user=user, **{**defaults, **kwargs})


@pytest.mark.django_db
def test_history_names_what_was_bought_and_shows_only_my_payments(api_client):
    from apps.pamphlets.factories import PamphletFactory

    me = UserFactory()
    paper = PaperSubmissionFactory()
    _payment(me, paper_submission=paper, status="SUCCESS")
    _payment(me, purpose="PAMPHLET_ORDER", pamphlet=PamphletFactory(title="Bio Pack"), order_quantity=2)
    _payment(me, purpose="SUBSCRIPTION", status="FAILED", failure_reason="Wrong amount")
    _payment(UserFactory())
    api_client.force_authenticate(user=me)

    rows = api_client.get("/api/payments/transactions/").data
    assert [r["item_title"] for r in rows] == ["", "Bio Pack x2", str(paper)]  # newest first
    assert [r["status"] for r in rows] == ["FAILED", "PENDING", "SUCCESS"]
    assert rows[0]["failure_reason"] == "Wrong amount"
    assert {r["problem_status"] for r in rows} == {""}


@pytest.mark.django_db
def test_history_does_not_run_more_queries_for_more_payments(api_client):
    from django.db import connection
    from django.test.utils import CaptureQueriesContext

    me = UserFactory()
    api_client.force_authenticate(user=me)

    def queries_with(count):
        while PaymentTransaction.objects.filter(user=me).count() < count:
            _payment(me, paper_submission=PaperSubmissionFactory(), operator="MTN")
        with CaptureQueriesContext(connection) as captured:
            assert len(api_client.get("/api/payments/transactions/").data) == count
        return len(captured)

    queries_with(1)  # creates the settings row and caches the content type
    assert queries_with(1) == queries_with(8)


@pytest.mark.django_db
def test_reporting_a_problem_opens_one_staff_ticket_until_it_is_resolved(api_client):
    from apps.admin_queue.models import AdminFlagQueue
    from apps.admin_queue.services import resolve
    from apps.notifications.models import Notification

    me = UserFactory()
    payment = _payment(me)
    url = f"/api/payments/transactions/{payment.id}/report/"
    api_client.force_authenticate(user=me)

    first = api_client.post(url, {"reason": "NOT_CONFIRMED", "message": "SMS ID 12345"}, format="json")
    assert first.status_code == 201
    assert first.data["problem_status"] == "OPEN"
    ticket = AdminFlagQueue.objects.get()
    assert ticket.category == "PAYMENT_PROBLEM" and ticket.subject == payment
    assert "SMS ID 12345" in ticket.reason and "670123456" in ticket.reason

    again = api_client.post(url, {"reason": "NOT_CONFIRMED"}, format="json")
    assert again.status_code == 409 and "already reported" in again.data["detail"]

    resolve(ticket, resolved_by=UserFactory())
    assert api_client.get("/api/payments/transactions/").data[0]["problem_status"] == "RESOLVED"
    assert Notification.objects.get(user=me).link == "payments"
    assert api_client.post(url, {"reason": "NOT_DELIVERED"}, format="json").status_code == 201


@pytest.mark.django_db
def test_cannot_report_someone_elses_payment_or_send_an_empty_other(api_client):
    from apps.admin_queue.models import AdminFlagQueue

    me = UserFactory()
    api_client.force_authenticate(user=me)
    theirs = _payment(UserFactory())
    body = {"reason": "WRONG_AMOUNT"}
    assert api_client.post(f"/api/payments/transactions/{theirs.id}/report/", body, format="json").status_code == 404
    mine = _payment(me)
    empty = api_client.post(f"/api/payments/transactions/{mine.id}/report/", {"reason": "OTHER"}, format="json")
    assert empty.status_code == 400
    assert AdminFlagQueue.objects.count() == 0
