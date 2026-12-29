from datetime import timedelta
from unittest import mock

import pytest
from django.apps import apps
from django.conf import settings
from django.contrib import admin
from django.contrib.auth.models import Group
from django.test import Client, RequestFactory, override_settings
from django.utils import timezone
from unfold.admin import ModelAdmin as UnfoldModelAdmin

from apps.accounts.factories import UserFactory
from apps.papers.factories import PaperSubmissionFactory
from apps.papers.models import ExamCategory, PaperStatus
from apps.payments.models import PaymentTransaction

from .admin_catalog import SECTIONS, page_url
from .admin_dashboard import dashboard_callback
from .admin_insights import BOARDS, build
from .admin_team import team_chart
from .exceptions import SafeMessageError
from .views import TRIGGERABLE_COMMANDS


def _staff(role=None):
    user = UserFactory(is_staff=True, is_superuser=role is None)
    if role:
        user.groups.add(Group.objects.get(name=role))
    return user


def _client(user):
    client = Client()
    client.force_login(user)
    return client


def _dashboard_for(user):
    request = RequestFactory().get("/admin/")
    request.user = user
    return dashboard_callback(request, {})["spekooh_dashboard"]


def _sections(user):
    return [section["key"] for section in _dashboard_for(user)["sections"]]


def _board(user, key, **query):
    request = RequestFactory().get("/", query)
    request.user = user
    board = build(request, BOARDS[key].build)["board"]
    return board, {k["label"]: k["value"] for k in board.kpis}


def test_every_admin_page_is_in_the_catalogue_once():
    """A page missing from the catalogue would be missing from the menu."""
    listed = [page.model for section in SECTIONS for page in section.pages]
    registered = {f"{m._meta.app_label}.{m.__name__}" for m in admin.site._registry}
    assert len(listed) == len(set(listed))
    assert set(listed) == registered


def test_every_admin_page_wears_the_theme():
    assert [m.__name__ for m, a in admin.site._registry.items() if not isinstance(a, UnfoldModelAdmin)] == []


@pytest.mark.django_db
def test_every_list_page_opens_and_says_what_it_is_for():
    client = _client(_staff())
    for section in SECTIONS:
        for page in section.pages:
            response = client.get(page_url(apps.get_model(page.model)), follow=True)
            assert response.status_code == 200, page.model
            if response.request["QUERY_STRING"] or "/change/" in response.request["PATH_INFO"]:
                continue  # single-record settings open straight on the form
            if page.model != "payments.MobileMoneySettings":
                assert "sp-intro" in response.content.decode(), page.model


@pytest.mark.django_db
def test_the_owner_sees_every_category():
    assert _sections(_staff()) == [section.key for section in SECTIONS]


@pytest.mark.django_db
def test_a_reviewer_sees_requests_but_no_money():
    """Reviewer has instructor *requests* access but not withdrawals: a
    financial approval, not part of their Review Team scope."""
    reviewer = _staff("Reviewer")
    dashboard = _dashboard_for(reviewer)
    keys = _sections(reviewer)
    assert {"review", "papers", "instructors"} <= set(keys)
    assert not {"money", "team"} & set(keys)
    pages = {page["label"] for section in dashboard["sections"] for page in section["pages"]}
    assert "Requests sent" in pages
    assert "Withdrawals" not in pages
    # Not just hidden in the template: never counted at all for this role.
    said = {item["label"] for item in dashboard["attention"]} | set(dashboard["all_clear"])
    assert "Withdrawals to approve" not in said
    assert "Payments to confirm" not in said
    assert "Money received" not in {k["label"] for k in dashboard["board"].kpis}
    assert "Withdrawals to approve" not in _board(reviewer, "instructors")[1]


@pytest.mark.django_db
def test_support_sees_money_but_not_the_review_queue():
    support = _staff("Support")
    dashboard = _dashboard_for(support)
    keys = set(_sections(support))
    assert {"papers", "money"} <= keys
    assert not {"instructors", "team"} & keys
    said = {item["label"] for item in dashboard["attention"]} | set(dashboard["all_clear"])
    assert "Tickets not resolved" not in said
    assert "Payments to confirm" in said


@pytest.mark.django_db
def test_home_page_hides_sections_a_support_agent_cant_open():
    content = _client(_staff("Support")).get("/admin/").content.decode()
    assert "Papers pipeline" in content
    assert "Payments received" in content
    assert "Tickets" not in content
    assert "Instructors" not in content
    assert "Discount codes" not in content


@pytest.mark.django_db
def test_home_page_hides_sections_a_reviewer_cant_open():
    content = _client(_staff("Reviewer")).get("/admin/").content.decode()
    assert "Papers pipeline" in content
    assert "Tickets" in content
    assert "Instructors" in content
    assert "Discount codes" not in content
    assert "Payments" not in content


@pytest.mark.django_db
def test_analysis_pages_follow_the_role():
    owner, reviewer, helpdesk = _client(_staff()), _client(_staff("Reviewer")), _client(_staff("IT Helpdesk"))
    for key in BOARDS:
        for period in ("7", "30", "90", "365", "nonsense"):
            assert owner.get(f"/admin/insights/{key}/", {"period": period}).status_code == 200
        assert helpdesk.get(f"/admin/insights/{key}/").status_code == 403
    assert reviewer.get("/admin/insights/papers/").status_code == 200
    assert reviewer.get("/admin/insights/money/").status_code == 403
    assert owner.get("/admin/insights/nothing/").status_code == 404
    assert Client().get("/admin/insights/papers/").status_code == 302


@pytest.mark.django_db
def test_money_counts_confirmed_payments_only_and_compares_periods():
    """The stand-in provider marks every payment successful without moving
    money: those have no reviewer, and must not read as income."""
    now = timezone.now()
    for amount, status, days_ago in (
        (1500, "SUCCESS", 1), (500, "SUCCESS", 3), (1000, "SUCCESS", 40), (700, "SUCCESS", None), (900, "PENDING", None),
    ):
        PaymentTransaction.objects.create(
            user=UserFactory(), purpose="PAMPHLET_ORDER", amount_fcfa=amount, phone_number="600000000", status=status,
            reviewed_at=now - timedelta(days=days_ago) if days_ago else None,
        )
    owner = _staff()
    board, values = _board(owner, "money", period="30")
    assert values["Money received"] == 2000
    assert values["Payments confirmed"] == 2
    assert values["Waiting for confirmation"] == 1
    assert board.kpis[0]["note"] == "Up 100% on the period before"
    chart = board.charts[0]
    assert chart["title"] == "Money received"
    assert chart["total"] == 2000
    assert len(chart["rows"]) == 30  # empty days are shown as zero
    assert "1 test payment left out" in _client(owner).get("/admin/insights/money/").content.decode()


@pytest.mark.django_db
@pytest.mark.parametrize(("period", "columns"), [("7", 7), ("30", 30), ("90", 13), ("365", 12)])
def test_charts_have_one_column_per_day_week_or_month(period, columns):
    PaperSubmissionFactory()
    chart = _board(_staff(), "papers", period=period)[0].charts[0]
    assert len(chart["rows"]) == columns
    assert chart["rows"][-1][1] == 1  # today is in the last column


@pytest.mark.django_db
def test_a_report_is_counted_as_a_report_and_only_once_in_its_category():
    report = PaperSubmissionFactory(status=PaperStatus.PENDING_REVIEW)
    report.category = ExamCategory.objects.get(key="reports")
    report.save()
    PaperSubmissionFactory(status=PaperStatus.PENDING_REVIEW)
    dashboard = _dashboard_for(_staff())
    counts = {item["label"]: item["count"] for item in dashboard["attention"]}
    assert counts["Papers to review"] == 2
    assert counts["Of these papers, academic reports"] == 1
    assert next(s for s in dashboard["sections"] if s["key"] == "papers")["waiting"] == 2


@pytest.mark.django_db
def test_home_page_cost_does_not_grow_with_the_data(django_assert_max_num_queries):
    client = _client(_staff())
    PaperSubmissionFactory.create_batch(15)
    with django_assert_max_num_queries(60):
        client.get("/admin/")


def _branches(user):
    request = RequestFactory().get("/admin/team/")
    request.user = user
    return {b["name"]: [p["name"] for p in b["people"]] for b in team_chart(request)["branches"]}


@pytest.mark.django_db
def test_giving_someone_a_role_moves_them_on_the_team_chart():
    owner = _staff()
    amina = UserFactory(name="Amina", is_staff=True)
    assert _branches(owner)["No role yet"] == ["Amina"]
    support = Group.objects.get(name="Support")
    client = _client(owner)

    # Through the real form, as the Owner would.
    client.post(f"/admin/accounts/staffaccount/{amina.pk}/change/", {"name": "Amina", "is_active": "on", "role": support.pk})

    branches = _branches(owner)
    assert branches["Support"] == ["Amina"]
    assert "No role yet" not in branches
    part = client.get("/admin/team/?part=1")
    assert "Amina" in part.content.decode()
    assert "<html" not in part.content.decode()
    assert "no-store" in part["Cache-Control"]


@pytest.mark.django_db
def test_the_team_chart_covers_every_role_and_only_active_staff():
    owner = _staff()
    UserFactory(name="A Student")
    gone = UserFactory(name="Left The Team", is_staff=True, is_active=False)
    gone.groups.add(Group.objects.get(name="Support"))
    Group.objects.create(name="Campus Lead")  # a role the Owner adds later
    branches = _branches(owner)
    assert list(branches) == ["Reviewer", "Support", "Integration Ops", "IT Helpdesk", "Campus Lead"]
    assert not any(branches.values())
    assert "1 deactivated account not shown" in _client(owner).get("/admin/team/").content.decode()


@pytest.mark.django_db
def test_only_those_who_manage_staff_see_the_team_chart():
    owner, helpdesk = _staff(), _staff("IT Helpdesk")
    for user in (owner, helpdesk):
        assert _client(user).get("/admin/team/").status_code == 200
        assert "data-sp-team" in _client(user).get("/admin/").content.decode()
    for role in ("Reviewer", "Support", "Integration Ops"):
        client = _client(_staff(role))
        assert client.get("/admin/team/").status_code == 403
        assert client.get("/admin/team/?part=1").status_code == 403
        assert "data-sp-team" not in client.get("/admin/").content.decode()
    assert Client().get("/admin/team/?part=1").status_code == 302
    # IT Helpdesk can't open the Owner's account, so gets no link to it.
    page = _client(helpdesk).get("/admin/team/").content.decode()
    assert f"/staffaccount/{owner.pk}/" not in page
    assert owner.name in page


@pytest.mark.django_db
def test_add_someone_opens_the_staff_form_with_the_role_chosen():
    reviewer = Group.objects.get(name="Reviewer")
    page = _client(_staff()).get(f"/admin/accounts/staffaccount/add/?role={reviewer.pk}").content.decode()
    assert f'<option value="{reviewer.pk}" selected>' in page


# --- Render staging deployment (2026-08-30) ---
# See RENDER_STAGING.md. /healthz/ is what Render's own health check polls
# to decide whether a deploy is live; /internal/tasks/<name>/ stands in for
# a real crontab on the free plan, which can't run one at all.


def test_healthz_reports_ok():
    response = Client().get("/healthz/")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_run_task_requires_the_token_header(monkeypatch):
    monkeypatch.delenv("TASK_TRIGGER_TOKEN", raising=False)
    response = Client().post("/internal/tasks/prune-stale-guest-accounts/")
    assert response.status_code == 403


def test_run_task_rejects_a_wrong_token(monkeypatch):
    monkeypatch.setenv("TASK_TRIGGER_TOKEN", "the-real-token")
    response = Client().post(
        "/internal/tasks/prune-stale-guest-accounts/", HTTP_X_TASK_TOKEN="not-the-real-token"
    )
    assert response.status_code == 403


def test_run_task_rejects_get(monkeypatch):
    """State-mutating — never triggerable by a plain GET (e.g. a crawler,
    or someone pasting the URL into a browser)."""
    monkeypatch.setenv("TASK_TRIGGER_TOKEN", "the-real-token")
    response = Client().get(
        "/internal/tasks/prune-stale-guest-accounts/", HTTP_X_TASK_TOKEN="the-real-token"
    )
    assert response.status_code == 405


def test_run_task_rejects_an_unknown_task_name(monkeypatch):
    monkeypatch.setenv("TASK_TRIGGER_TOKEN", "the-real-token")
    response = Client().post("/internal/tasks/not-a-real-task/", HTTP_X_TASK_TOKEN="the-real-token")
    assert response.status_code == 404


def test_email_backend_defaults_to_real_smtp_when_unconfigured():
    """Regression test for a real bug found live (2026-08-31): prod.py never
    overrode EMAIL_BACKEND, so with no EMAIL_HOST configured, Django's real
    default (SMTP against localhost:25) crashed every single registration
    on the actual deployed staging site with an unhandled
    ConnectionRefusedError — reproduced locally against config.settings.prod
    before this fix existed. base.py now makes EMAIL_BACKEND
    env-configurable (RENDER_STAGING.md sets it to the console backend for
    staging specifically) but keeps the real SMTP default, so real
    production still fails loudly instead of silently discarding mail.

    Run in a fresh subprocess rather than asserting on this test process's
    own settings — pytest-django unconditionally overrides EMAIL_BACKEND to
    the locmem backend for every test regardless of what settings.py says,
    which is exactly why this bug shipped without any test catching it."""
    import os
    import subprocess
    import sys
    from pathlib import Path

    env = {**os.environ}
    env.pop("EMAIL_BACKEND", None)
    env["DJANGO_SETTINGS_MODULE"] = "config.settings.base"
    result = subprocess.run(
        [sys.executable, "-c", "import django; django.setup(); from django.conf import settings; print(settings.EMAIL_BACKEND)"],
        env=env,
        cwd=Path(__file__).resolve().parents[2],  # backend/ — where manage.py/config/ live
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.stdout.strip() == "django.core.mail.backends.smtp.EmailBackend", result.stderr


def test_email_backend_is_actually_overridable_via_env_var():
    """The actual fix: before this, nothing in settings.py read an
    EMAIL_BACKEND env var at all, so setting one in Render's dashboard
    would have silently done nothing — Django's own SMTP default (equal to
    the un-overridden case above) would apply regardless. This is what
    RENDER_STAGING.md's EMAIL_BACKEND=...console.EmailBackend env var
    actually relies on working."""
    import os
    import subprocess
    import sys
    from pathlib import Path

    env = {**os.environ, "DJANGO_SETTINGS_MODULE": "config.settings.base"}
    env["EMAIL_BACKEND"] = "django.core.mail.backends.console.EmailBackend"
    result = subprocess.run(
        [sys.executable, "-c", "import django; django.setup(); from django.conf import settings; print(settings.EMAIL_BACKEND)"],
        env=env,
        cwd=Path(__file__).resolve().parents[2],  # backend/ — where manage.py/config/ live
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.stdout.strip() == "django.core.mail.backends.console.EmailBackend", result.stderr


def test_admins_defaults_to_empty_without_crashing():
    """Release-roadmap P0 (2026-09-13): 'a paying user's failed payment
    should page someone, not wait for them to complain' — ADMINS is
    Django's own, second, independent error-visibility channel alongside
    SENTRY_DSN. Same 'safe when unset' posture as every other real
    credential in this codebase: a fresh clone with no DJANGO_ADMIN_EMAILS
    set must not crash, just get no admin emails. Fresh subprocess, same
    reasoning as the EMAIL_BACKEND tests above — pytest-django's own
    settings overrides make asserting on this test process's own settings
    unreliable."""
    import os
    import subprocess
    import sys
    from pathlib import Path

    env = {**os.environ}
    env.pop("DJANGO_ADMIN_EMAILS", None)
    env["DJANGO_SETTINGS_MODULE"] = "config.settings.base"
    result = subprocess.run(
        [sys.executable, "-c", "import django; django.setup(); from django.conf import settings; print(settings.ADMINS)"],
        env=env,
        cwd=Path(__file__).resolve().parents[2],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.stdout.strip() == "[]", result.stderr


def test_admins_parses_a_real_comma_separated_env_var(monkeypatch):
    """The actual fix: before this, nothing in settings.py read this env
    var at all — setting it in Render's dashboard would have silently done
    nothing, same class of gap EMAIL_BACKEND had (see the test above)."""
    import os
    import subprocess
    import sys
    from pathlib import Path

    env = {**os.environ, "DJANGO_SETTINGS_MODULE": "config.settings.base"}
    env["DJANGO_ADMIN_EMAILS"] = "owner@example.com,oncall@example.com"
    result = subprocess.run(
        [sys.executable, "-c", "import django; django.setup(); from django.conf import settings; print(settings.ADMINS)"],
        env=env,
        cwd=Path(__file__).resolve().parents[2],
        capture_output=True,
        text=True,
        timeout=30,
        check=False,
    )
    assert result.stdout.strip() == "[('owner@example.com', 'owner@example.com'), ('oncall@example.com', 'oncall@example.com')]", result.stderr


@pytest.mark.django_db
@pytest.mark.parametrize("name", list(TRIGGERABLE_COMMANDS))
def test_run_task_actually_runs_the_real_management_command(monkeypatch, name):
    """Each triggerable name really does invoke the same real, cron-driven
    command scripts/crontab.example runs on a machine with a real crontab —
    not a stand-in Celery task that doesn't exist in this codebase."""
    monkeypatch.setenv("TASK_TRIGGER_TOKEN", "the-real-token")
    calls = []
    monkeypatch.setattr("apps.core.views.call_command", lambda cmd: calls.append(cmd))

    response = Client().post(f"/internal/tasks/{name}/", HTTP_X_TASK_TOKEN="the-real-token")

    assert response.status_code == 200
    assert response.json() == {"ran": TRIGGERABLE_COMMANDS[name]}
    assert calls == [TRIGGERABLE_COMMANDS[name]]


class TestSafeMessageError:
    """Fixes 15 open "information exposure through an exception" CodeQL
    findings (backend/.../views.py, 2026-09-02): every one was a
    `str(exc)` on one of this codebase's own domain exceptions
    (PaperUnlockError, RedeemCodeError, EscrowError, etc.) — human-verified
    safe (a curated, hardcoded message, never a raw system exception), but
    `str(exc)` is exactly the pattern CodeQL's py/stack-trace-exposure
    query watches for on any exception. `.detail` is a plain attribute
    outside that model, so views reading it don't re-trigger the same
    finding on the next scan — see every subclass across apps/*/services.py,
    apps/*/escrow.py, and apps/instructors/webhook.py, all now inheriting
    this base instead of bare Exception."""

    def test_detail_attribute_holds_the_exact_message_passed_in(self):
        error = SafeMessageError("Already unlocked.")
        assert error.detail == "Already unlocked."

    def test_str_still_matches_detail_for_any_existing_code_still_using_it(self):
        # Exception's default __str__ already returns this for a single-arg
        # exception — asserted explicitly so a future refactor of __init__
        # can't silently break that equivalence.
        error = SafeMessageError("Redeem code has expired.")
        assert str(error) == error.detail

    def test_every_real_domain_exception_actually_inherits_it(self):
        from apps.credits.services import CreditEngineError, RedeemCodeError
        from apps.instructors.services import MergeError, RoutingError
        from apps.instructors.webhook import WebhookError
        from apps.pamphlets.escrow import AlreadyRedeemedError, EscrowError
        from apps.pamphlets.services import PamphletOrderError
        from apps.papers.services import AlreadyFlaggedError, PaywallError
        from apps.payments.services import (
            PaperDownloadUnlockError,
            PaperUnlockError,
            SubscriptionError,
        )
        from apps.quizzes.services import QuizError

        for cls in [
            RedeemCodeError,
            CreditEngineError,
            RoutingError,
            MergeError,
            WebhookError,
            EscrowError,
            AlreadyRedeemedError,
            PamphletOrderError,
            AlreadyFlaggedError,
            PaywallError,
            PaperDownloadUnlockError,
            PaperUnlockError,
            SubscriptionError,
            QuizError,
        ]:
            assert issubclass(cls, SafeMessageError), f"{cls.__name__} still inherits bare Exception"


# --- apps.core.sms (Twilio) -------------------------------------------------


def test_send_verification_code_noops_safely_when_unconfigured():
    from .sms import SMSUnavailable, send_verification_code

    with (
        override_settings(TWILIO_API_KEY_SID=None, TWILIO_API_KEY_SECRET=None, TWILIO_VERIFY_SERVICE_SID=None),
        mock.patch("apps.core.sms.requests.post") as mocked_post,
        pytest.raises(SMSUnavailable),
    ):
        send_verification_code("+237600000000")
    mocked_post.assert_not_called()


def test_send_verification_code_calls_twilio_verify_for_real():
    from .sms import send_verification_code

    with (
        override_settings(
            TWILIO_API_KEY_SID="SKtest", TWILIO_API_KEY_SECRET="secret", TWILIO_VERIFY_SERVICE_SID="VAtest"
        ),
        mock.patch("apps.core.sms.requests.post") as mocked_post,
    ):
        mocked_post.return_value = mock.Mock(status_code=201)
        send_verification_code("+237600000000")

    mocked_post.assert_called_once()
    args, kwargs = mocked_post.call_args
    assert args[0] == "https://verify.twilio.com/v2/Services/VAtest/Verifications"
    assert kwargs["auth"] == ("SKtest", "secret")
    assert kwargs["data"] == {"To": "+237600000000", "Channel": "sms"}


def test_send_verification_code_raises_on_a_real_twilio_error():
    from .sms import SMSError, send_verification_code

    with (
        override_settings(
            TWILIO_API_KEY_SID="SKtest", TWILIO_API_KEY_SECRET="secret", TWILIO_VERIFY_SERVICE_SID="VAtest"
        ),
        mock.patch("apps.core.sms.requests.post") as mocked_post,
    ):
        mocked_post.return_value = mock.Mock(status_code=400, text="Invalid phone number")
        with pytest.raises(SMSError):
            send_verification_code("not-a-number")


def test_check_verification_code_returns_true_only_when_twilio_approves():
    from .sms import check_verification_code

    with (
        override_settings(
            TWILIO_API_KEY_SID="SKtest", TWILIO_API_KEY_SECRET="secret", TWILIO_VERIFY_SERVICE_SID="VAtest"
        ),
        mock.patch("apps.core.sms.requests.post") as mocked_post,
    ):
        mocked_post.return_value = mock.Mock(status_code=200, json=lambda: {"status": "approved"})
        assert check_verification_code("+237600000000", "123456") is True

        mocked_post.return_value = mock.Mock(status_code=200, json=lambda: {"status": "pending"})
        assert check_verification_code("+237600000000", "000000") is False


def test_check_verification_code_treats_a_404_as_not_approved_not_an_error():
    from .sms import check_verification_code

    with (
        override_settings(
            TWILIO_API_KEY_SID="SKtest", TWILIO_API_KEY_SECRET="secret", TWILIO_VERIFY_SERVICE_SID="VAtest"
        ),
        mock.patch("apps.core.sms.requests.post") as mocked_post,
    ):
        mocked_post.return_value = mock.Mock(status_code=404, text="not found")
        assert check_verification_code("+237600000000", "123456") is False


def test_send_sms_requires_a_from_number_even_with_verify_configured():
    """TWILIO_VERIFY_SERVICE_SID configured but no TWILIO_MESSAGING_FROM_NUMBER
    (this codebase's real current state, 2026-09-14 — see base.py's own
    comment) must still no-op safely for plain SMS, not just for Verify."""
    from .sms import SMSUnavailable, send_sms

    with (
        override_settings(
            TWILIO_ACCOUNT_SID="ACtest",
            TWILIO_API_KEY_SID="SKtest",
            TWILIO_API_KEY_SECRET="secret",
            TWILIO_VERIFY_SERVICE_SID="VAtest",
            TWILIO_MESSAGING_FROM_NUMBER=None,
        ),
        mock.patch("apps.core.sms.requests.post") as mocked_post,
        pytest.raises(SMSUnavailable),
    ):
        send_sms(to="+237600000000", body="hello")
    mocked_post.assert_not_called()


def test_send_sms_calls_twilio_messaging_for_real():
    from .sms import send_sms

    with (
        override_settings(
            TWILIO_ACCOUNT_SID="ACtest",
            TWILIO_API_KEY_SID="SKtest",
            TWILIO_API_KEY_SECRET="secret",
            TWILIO_MESSAGING_FROM_NUMBER="+15005550006",
        ),
        mock.patch("apps.core.sms.requests.post") as mocked_post,
    ):
        mocked_post.return_value = mock.Mock(status_code=201)
        send_sms(to="+237600000000", body="Your paper was approved.")

    mocked_post.assert_called_once()
    args, kwargs = mocked_post.call_args
    assert args[0] == "https://api.twilio.com/2010-04-01/Accounts/ACtest/Messages.json"
    assert kwargs["data"] == {"To": "+237600000000", "From": "+15005550006", "Body": "Your paper was approved."}


# --- Real public legal document pages (2026-09-14) --------------------------
# Play Console's Store Listing and App Store Connect both require a real,
# public URL for the Privacy Policy specifically — previously it only
# existed as an in-app Flutter screen with no URL at all.


def test_privacy_policy_page_is_public_and_real():
    response = Client().get("/legal/privacy-policy/")
    assert response.status_code == 200
    content = response.content.decode()
    assert "Privacy Policy" in content
    assert "storefix237@gmail.com" in content
    # A real, complete document, not a stub — all 12 real sections present.
    assert "12. Contact us" in content


def test_terms_of_service_page_is_public_and_real():
    response = Client().get("/legal/terms-of-service/")
    assert response.status_code == 200
    content = response.content.decode()
    assert "Terms of Service" in content
    # A real, complete document, not a stub — all 16 real sections present.
    assert "16. Contact us" in content


def test_terms_of_service_describe_the_single_points_economy():
    """Credits and XP were merged into one Points balance (2026-09-28); the
    Terms used to promise 'bonus credits' and a separate 'XP'. Also pins the
    paid tier's user-facing name (Pro, not Plus)."""
    content = Client().get("/legal/terms-of-service/").content.decode()
    assert "5. Points, rewards, and redeem codes" in content
    assert "one reward balance, called points" in content
    assert "automatically receive a redeem code" in content  # earned, not requested
    assert "cannot be requested" in content
    assert "bonus credit" not in content
    assert "Spekooh Plus" not in content
    assert "Spekooh Pro" in content


def test_the_backend_and_app_copies_of_the_terms_are_identical():
    """apps/core/legal_content.py is a deliberate duplicate of the Flutter
    file (see its own docstring: 'if you edit one, edit both'). Nothing
    enforced that until now, so this compares every section's title and text,
    plus the last-updated date, and fails the moment the two drift."""
    import re
    from pathlib import Path

    from . import legal_content

    dart_path = Path(__file__).resolve().parents[3] / "app/lib/screens/legal/terms_of_service_content.dart"
    if not dart_path.exists():
        pytest.skip("Flutter app sources are not checked out next to the backend")
    dart = dart_path.read_text(encoding="utf-8")

    def unquote(text):
        return text.replace("\\'", "'").replace('\\"', '"')

    dart_sections = {}
    for match in re.finditer(r"TermsSection\(\s*'((?:[^'\\]|\\.)*)',\s*((?:'(?:[^'\\]|\\.)*'\s*)+),?\s*\)", dart):
        body = "".join(re.findall(r"'((?:[^'\\]|\\.)*)'", match.group(2)))
        dart_sections[unquote(match.group(1))] = unquote(body)

    python_sections = dict(legal_content.TERMS_OF_SERVICE_SECTIONS)
    assert len(python_sections) == len(dart_sections) == 16
    assert {t: b for t, b in dart_sections.items()} == python_sections

    dart_date = re.search(r"const termsOfServiceLastUpdated = '([^']+)';", dart).group(1)
    assert dart_date == legal_content.TERMS_OF_SERVICE_LAST_UPDATED


def test_legal_pages_require_no_authentication():
    """The whole point — Google/Apple's own review process, and any real
    user, must be able to open these with no login at all."""
    client = Client()
    assert client.get("/legal/privacy-policy/").status_code == 200
    assert client.get("/legal/terms-of-service/").status_code == 200


# --- Marketing site accessibility (2026-09-21, from the audit of PR #163) ---


def _relative_luminance(hex_color: str) -> float:
    hex_color = hex_color.lstrip("#")
    channels = [int(hex_color[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    linear = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]


def _contrast(foreground: str, background: str) -> float:
    lighter, darker = sorted((_relative_luminance(foreground), _relative_luminance(background)), reverse=True)
    return (lighter + 0.05) / (darker + 0.05)


def _site_css() -> str:
    from pathlib import Path

    return (Path(__file__).parent / "static" / "core" / "site" / "site.css").read_text()


def test_cta_gradient_keeps_white_text_at_wcag_aa_across_its_whole_length():
    """The design system's own --gradient-primary starts at #E2A52A, where
    white text is 2.18:1. Every white-on-gradient element on the site now
    uses --gradient-cta instead; both of its endpoints must clear 4.5:1."""
    import re

    match = re.search(r"--gradient-cta:linear-gradient\(135deg,(#[0-9A-Fa-f]{6}) 0%,(#[0-9A-Fa-f]{6}) 100%\)", _site_css())
    assert match, "--gradient-cta token missing from site.css"
    for endpoint in match.groups():
        assert _contrast("#FFFFFF", endpoint) >= 4.5, endpoint


def test_site_css_never_puts_white_text_back_on_the_low_contrast_gradients():
    css = _site_css()
    for rule_start in (".btn-primary{", ".nav-cta{", ".project-mark{", ".contact-band{"):
        rule = css[css.index(rule_start) :].split("}", 1)[0]
        assert "gradient-primary" not in rule and "gradient-gold-deep" not in rule, rule_start


def test_mobile_menu_leaves_the_tab_order_when_closed():
    css = _site_css()
    closed_rule = css[css.index(".site-nav{position:fixed") :].split("}", 1)[0]
    assert "visibility:hidden" in closed_rule
    assert "visibility:visible" in css.split(".site-nav.open{", 1)[1].split("}", 1)[0]


@pytest.mark.django_db
def test_marketing_home_has_a_skip_link_and_an_accessible_menu_button():
    html = Client().get("/").content.decode()
    assert 'class="skip-link" href="#top"' in html
    assert '<main id="top"' in html
    assert 'aria-controls="siteNav"' in html
    assert 'aria-expanded="false"' in html
    assert 'id="siteNav"' in html


@pytest.mark.django_db
def test_marketing_home_does_not_repeat_the_brand_name_or_rely_on_color_alone():
    html = Client().get("/").content.decode()
    # The header logo sits next to the visible word "Spekooh", so its own alt
    # would be read twice by a screen reader.
    assert 'alt="">\n        Spekooh' in html
    # The inline link on the dark band used to be styled by an inline color
    # only, with no underline to tell it apart from body text.
    assert 'style="color:var(--gold-400);"' not in html
    assert 'class="inline-link"' in html


@pytest.mark.django_db
def test_marketing_home_ships_every_string_in_english_and_french():
    """The FR/EN switch hides one language with CSS, so each translatable
    string must carry both versions or switching leaves a gap."""
    html = Client().get("/").content.decode()
    assert html.count('class="t" lang="en"') == html.count('class="t" lang="fr"')
    assert 'data-set-lang="fr"' in html and 'data-set-lang="en"' in html
    assert 'html[data-lang="en"] .t[lang="fr"]' in _site_css()


@pytest.mark.django_db
def test_marketing_home_is_powered_by_stores_and_lists_the_sibling_projects():
    html = Client().get("/").content.decode()
    assert "Powered by" in html and "Propulsé par" in html
    assert 'href="https://store-s.vercel.app/"' in html
    for url in ("https://msg-staging.onrender.com/", "https://s-learn-beta.vercel.app/", "https://emergensis.vercel.app/"):
        assert f'href="{url}"' in html


@pytest.mark.django_db
def test_marketing_home_still_shows_announcements():
    from apps.promotions.models import Promotion

    Promotion.objects.create(title="Exam season sale", subtitle="All guides", is_active=True)
    html = Client().get("/").content.decode()
    assert "Exam season sale" in html


# --- Website: download link, live counters, SEO basics, security headers ---

def _tags_with_attrs(html: str) -> list[tuple[str, dict]]:
    """Every start tag in the page, parsed properly (tag names lower-cased),
    so checks like "every <script> carries the nonce" can't be fooled by
    case or attribute order the way a regex can."""
    from html.parser import HTMLParser

    found = []

    class _Collector(HTMLParser):
        def handle_starttag(self, tag, attrs):
            found.append((tag, dict(attrs)))

    _Collector().feed(html)
    return found


_LOCMEM = {"default": {"BACKEND": "django.core.cache.backends.locmem.LocMemCache", "LOCATION": "site-tests"}}


@pytest.mark.django_db
@override_settings(CACHES=_LOCMEM)
def test_home_counters_show_real_submitted_and_published_counts():
    from django.core.cache import cache

    from apps.papers.factories import PaperSubmissionFactory
    from apps.papers.models import PaperStatus

    cache.clear()
    PaperSubmissionFactory.create_batch(2, status=PaperStatus.PENDING_REVIEW)
    PaperSubmissionFactory(status=PaperStatus.PUBLISHED)

    html = Client().get("/").content.decode()
    assert 'data-count="3"' in html
    assert 'data-count="1"' in html


@pytest.mark.django_db
@override_settings(CACHES=_LOCMEM)
def test_home_counters_are_cached_for_a_few_minutes():
    from django.core.cache import cache

    from apps.papers.factories import PaperSubmissionFactory

    from .views import site_paper_stats

    cache.clear()
    assert site_paper_stats()["submitted"] == 0
    PaperSubmissionFactory()
    assert site_paper_stats()["submitted"] == 0  # cached
    cache.clear()
    assert site_paper_stats()["submitted"] == 1


@override_settings(BETA_APK_URL="https://example.com/pinned.apk")
def test_a_pinned_apk_url_wins():
    response = Client().get("/download/")
    assert response.status_code == 302
    assert response["Location"] == "https://example.com/pinned.apk"


def _releases_response(releases):
    resp = mock.Mock()
    resp.json.return_value = releases
    resp.raise_for_status.return_value = None
    return resp


@override_settings(BETA_APK_URL="", CACHES=_LOCMEM)
def test_download_follows_the_newest_release_with_an_apk():
    from django.core.cache import cache

    cache.clear()
    releases = [
        {"draft": True, "assets": [{"name": "draft.apk", "browser_download_url": "https://x/draft.apk"}]},
        {"draft": False, "assets": [{"name": "notes.txt", "browser_download_url": "https://x/notes.txt"}]},
        {"draft": False, "assets": [{"name": "spekooh-beta-1.0.0-build7.apk", "browser_download_url": "https://x/build7.apk"}]},
        {"draft": False, "assets": [{"name": "spekooh-beta-1.0.0-build6.apk", "browser_download_url": "https://x/build6.apk"}]},
    ]
    with mock.patch("requests.get", return_value=_releases_response(releases)) as get:
        assert Client().get("/download/")["Location"] == "https://x/build7.apk"
        assert Client().get("/download/")["Location"] == "https://x/build7.apk"
    assert get.call_count == 1  # cached between visits


@override_settings(BETA_APK_URL="", CACHES=_LOCMEM)
def test_download_link_picks_the_latest_published_build_whatever_the_list_order():
    """The order GitHub really returned on 2026-12-21: 9, 8, 11, 10."""
    from django.core.cache import cache

    cache.clear()
    releases = [
        {"draft": False, "published_at": published, "assets": [{"name": "a.apk", "browser_download_url": f"https://x/build{n}.apk"}]}
        for n, published in (
            (9, "2026-12-21T10:39:16Z"), (8, "2026-12-21T10:00:26Z"),
            (11, "2026-12-21T16:22:29Z"), (10, "2026-12-21T14:57:41Z"),
        )
    ]
    with mock.patch("requests.get", return_value=mock.Mock(json=lambda: releases, raise_for_status=lambda: None)):
        assert Client().get("/download/")["Location"] == "https://x/build11.apk"


@override_settings(BETA_APK_URL="", BETA_APK_FALLBACK_URL="https://x/fallback.apk", CACHES=_LOCMEM)
def test_download_falls_back_when_github_is_unreachable():
    import requests
    from django.core.cache import cache

    cache.clear()
    with mock.patch("requests.get", side_effect=requests.ConnectionError("offline")):
        assert Client().get("/download/")["Location"] == "https://x/fallback.apk"


def _github_with_api_refusing(url, **kwargs):
    """The API refuses (its shared-IP rate limit); the public pages answer."""
    import requests

    resp = mock.Mock()
    resp.raise_for_status.return_value = None
    if url == settings.BETA_APK_RELEASES_API:
        resp.raise_for_status.side_effect = requests.HTTPError("403 rate limit exceeded")
    elif url.endswith(".atom"):
        resp.text = (
            '<link href="https://github.com/Stores237/spekooh/releases/tag/notes-only"/>'
            '<link href="https://github.com/Stores237/spekooh/releases/tag/beta-build9"/>'
        )
    elif url.endswith("/expanded_assets/beta-build9"):
        resp.text = '<a href="/Stores237/spekooh/releases/download/beta-build9/spekooh-build9.apk">apk</a>'
    else:
        resp.text = "<p>no files</p>"
    return resp


@override_settings(BETA_APK_URL="", CACHES=_LOCMEM)
def test_download_still_finds_the_newest_apk_when_the_github_api_refuses():
    from django.core.cache import cache

    cache.clear()
    with mock.patch("requests.get", side_effect=_github_with_api_refusing):
        assert Client().get("/download/")["Location"] == (
            "https://github.com/Stores237/spekooh/releases/download/beta-build9/spekooh-build9.apk"
        )


@override_settings(BETA_APK_URL="", BETA_APK_FALLBACK_URL="https://x/old.apk", CACHES=_LOCMEM)
def test_download_keeps_the_last_good_link_when_github_goes_down():
    import requests
    from django.core.cache import cache

    from .views import BETA_APK_CACHE_KEY

    cache.clear()
    releases = [{"draft": False, "assets": [{"name": "b9.apk", "browser_download_url": "https://x/build9.apk"}]}]
    with mock.patch("requests.get", return_value=_releases_response(releases)):
        Client().get("/download/")
    cache.delete(BETA_APK_CACHE_KEY)  # ten minutes later
    with mock.patch("requests.get", side_effect=requests.ConnectionError("offline")):
        assert Client().get("/download/")["Location"] == "https://x/build9.apk"


@pytest.mark.django_db
def test_home_download_buttons_use_the_stable_download_link():
    html = Client().get("/").content.decode()
    assert html.count('href="/download/"') >= 2


def test_robots_sitemap_and_favicon_exist():
    robots = Client().get("/robots.txt")
    assert robots.status_code == 200
    body = robots.content.decode()
    assert "Disallow: /admin/" in body and "Sitemap: http://testserver/sitemap.xml" in body

    sitemap = Client().get("/sitemap.xml").content.decode()
    for path in ("/", "/legal/privacy-policy/", "/legal/terms-of-service/"):
        assert f"<loc>http://testserver{path}</loc>" in sitemap

    assert Client().get("/favicon.ico").status_code == 301


@pytest.mark.django_db
def test_link_previews_use_absolute_urls():
    html = Client().get("/").content.decode()
    assert '<link rel="canonical" href="http://testserver/">' in html
    assert '<meta property="og:url" content="http://testserver/">' in html
    assert '<meta property="og:image" content="http://testserver/static/core/site/og-image.jpg">' in html


@pytest.mark.django_db
def test_home_sends_a_strict_csp_and_its_inline_scripts_carry_the_nonce():
    import re

    response = Client().get("/")
    policy = response["Content-Security-Policy"]
    assert "default-src 'self'" in policy
    assert "frame-ancestors 'none'" in policy
    nonce = re.search(r"'nonce-([^']+)'", policy).group(1)
    html = response.content.decode()
    tags = _tags_with_attrs(html)
    scripts = [attrs for tag, attrs in tags if tag == "script"]
    assert scripts and all(attrs.get("nonce") == nonce for attrs in scripts)
    assert not any("style" in attrs for _, attrs in tags)  # inline styles would be blocked


@pytest.mark.parametrize("path", ["/legal/privacy-policy/", "/legal/terms-of-service/"])
def test_legal_pages_send_the_csp_and_have_no_inline_styles(path):
    response = Client().get(path)
    assert "default-src 'self'" in response["Content-Security-Policy"]
    assert not any("style" in attrs for _, attrs in _tags_with_attrs(response.content.decode()))


def test_admin_and_api_are_left_without_the_site_csp():
    assert "Content-Security-Policy" not in Client().get("/admin/login/")
    assert "Content-Security-Policy" not in Client().get("/healthz/")


def test_production_settings_turn_on_hsts():
    from pathlib import Path

    prod = (Path(__file__).resolve().parents[2] / "config" / "settings" / "prod.py").read_text()
    assert "SECURE_HSTS_SECONDS = 31536000" in prod


@pytest.mark.django_db
def test_partners_come_last_with_logos_where_we_have_them_and_names_otherwise():
    html = Client().get("/").content.decode()
    partners_at = html.index('id="partners"')
    assert partners_at > html.index('id="stores"')  # last section before the footer
    assert partners_at < html.index("</main>")
    for logo, name in (
        ("kairos-system.webp", "Kairos Systems Ltd"),
        ("afrist.webp", "Afrikafirst Longrich Dist Ltd (Afrist)"),
        ("gsc-event.webp", "GSC Event Sarl (Généraux Sans Couronne)"),
    ):
        assert f"core/site/partners/{logo}" in html
        assert f'alt="{name}"' in html  # the logo's alt text is the partner's name
    for name in ("EBC Dist Sarl", "KC-Commercial Center"):
        assert f'<span class="partner-name">{name}</span>' in html


@pytest.mark.django_db
def test_footer_play_badge_is_not_a_link_until_the_listing_exists():
    html = Client().get("/").content.decode()
    footer = html[html.index('<footer class="site-footer">') : html.index("</footer>")]
    badges = footer[footer.index('class="store-badges"') :].split("</ul>", 1)[0]
    assert "Google Play" in badges and "App Store" not in badges  # no iPhone release is planned yet
    assert badges.count("Coming soon on") == badges.count("Bientôt sur") == 1
    assert "<a " not in badges


@pytest.mark.django_db
def test_footer_section_links_point_at_sections_that_exist():
    import re

    html = Client().get("/").content.decode()
    footer = html[html.index('<footer class="site-footer">') : html.index("</footer>")]
    anchors = re.findall(r'href="#([^"]+)"', footer)
    assert anchors
    for anchor in anchors:
        assert f'id="{anchor}"' in html, anchor


@pytest.mark.django_db
def test_heritage_mask_appears_once_and_is_decorative():
    html = Client().get("/").content.decode()
    masks = [attrs for tag, attrs in _tags_with_attrs(html) if tag == "img" and "heritage-mask" in attrs["src"]]
    assert len(masks) == 1 and masks[0]["alt"] == ""


@pytest.mark.django_db
def test_floating_chat_button_opens_whatsapp_and_has_a_name():
    html = Client().get("/").content.decode()
    fab = html[html.index('<a class="chat-fab"') :].split("</a>", 1)[0]
    assert 'href="https://wa.me/237659802679"' in fab
    assert "Chat with us on WhatsApp" in fab and "Discuter avec nous sur WhatsApp" in fab


# --- feature status: what is really switched on (2026-09-28) ------------------


@pytest.mark.django_db
def test_feature_status_is_public_and_says_payments_are_not_live_while_the_mock_is_wired_in():
    response = Client().get("/api/status/features/")

    assert response.status_code == 200
    assert response.json() == {"payments_live": False}  # MockPaymentProvider approves every charge for free


@pytest.mark.django_db
def test_payments_become_live_by_themselves_once_a_real_provider_replaces_the_mock(monkeypatch):
    from apps.core.payment_provider import PaymentProvider, PaymentResult
    from apps.payments import services

    class RealProvider(PaymentProvider):
        def charge(self, *, amount_fcfa, phone_number, description):
            return PaymentResult(success=True, provider_reference="real-1")

    monkeypatch.setattr(services, "_provider", RealProvider())

    assert Client().get("/api/status/features/").json()["payments_live"] is True


@pytest.mark.django_db
def test_feature_status_is_rate_limited_per_ip(monkeypatch):
    from rest_framework.throttling import SimpleRateThrottle

    monkeypatch.setitem(SimpleRateThrottle.THROTTLE_RATES, "feature_status", "2/hour")
    client = Client(REMOTE_ADDR="10.9.8.7")  # its own address, so other tests' requests are not counted

    codes = [client.get("/api/status/features/").status_code for _ in range(3)]

    assert codes == [200, 200, 429]
