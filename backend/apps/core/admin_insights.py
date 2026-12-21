"""
The analysis dashboards: one per category at /admin/insights/<category>/,
plus the summary on the admin home page.

Every number is counted from the database when the page opens; nothing is
estimated or illustrative. A figure about a page this person can't open is
never queried (Board.can), because a total is already information about it.
"""

from dataclasses import dataclass
from datetime import datetime, timedelta

from django.db.models import Count, Sum
from django.db.models.functions import TruncDay, TruncMonth, TruncWeek
from django.http import Http404
from django.utils import timezone
from django.views.generic import TemplateView
from unfold.views import UnfoldSiteViewMixin

from .admin_catalog import (
    SECTIONS,
    can_open,
    has_board,
    insights_url,
    page_url,
    sections_for,
)

TOP = 8  # rows in a ranking; the rest is added up as "Other"


@dataclass(frozen=True)
class Period:
    key: str
    label: str
    words: str
    bucket: str


PERIODS = {
    p.key: p
    for p in (
        Period("7", "7 days", "last 7 days", "day"),
        Period("30", "30 days", "last 30 days", "day"),
        Period("90", "3 months", "last 13 weeks", "week"),
        Period("365", "12 months", "last 12 months", "month"),
    )
}


def period_from(request):
    return PERIODS.get(request.GET.get("period", ""), PERIODS["30"])


def _next(start, bucket):
    if bucket == "month":
        return start.replace(year=start.year + start.month // 12, month=start.month % 12 + 1)
    return start + timedelta(days=7 if bucket == "week" else 1)


def _midnight(day):
    return datetime(day.year, day.month, day.day, tzinfo=timezone.get_current_timezone())


class Board:
    def __init__(self, request, period):
        self.request = request
        self.period = period
        self.now = timezone.now()
        today = timezone.localdate(self.now)
        if period.bucket == "month":
            months = today.year * 12 + today.month - 12  # 11 months back, plus this one
            first = today.replace(year=months // 12, month=months % 12 + 1, day=1)
        elif period.bucket == "week":
            first = today - timedelta(days=today.weekday() + 7 * 12)
        else:
            first = today - timedelta(days=int(period.key) - 1)
        self.first = first
        self.start = _midnight(first)
        self.previous_start = self.start - (self.now - self.start)
        self.kpis, self.charts, self.rankings = [], [], []

    def can(self, model):
        return can_open(self.request, model)

    def _total(self, queryset, total):
        return queryset.aggregate(n=Sum(total))["n"] or 0 if total else queryset.count()

    def kpi(self, label, queryset, icon, *, date="created_at", total=None, unit="", up_is_good=True, query=""):
        """A figure for the chosen period, against the same length before it."""
        if not self.can(queryset.model):
            return
        value = self._total(queryset.filter(**{f"{date}__gte": self.start}), total)
        before = self._total(
            queryset.filter(**{f"{date}__gte": self.previous_start, f"{date}__lt": self.start}), total
        )
        tone, change = "flat", f"{before:,} in the period before"
        if before and value != before:
            percent = round((value - before) * 100 / before)
            tone = "good" if (value > before) == up_is_good else "bad"
            change = f"{'Up' if value > before else 'Down'} {abs(percent):,}% on the period before"
        self.kpis.append({
            "label": label, "value": value, "unit": unit, "icon": icon, "note": change, "tone": tone,
            "arrow": "" if tone == "flat" else ("trending_up" if value > before else "trending_down"),
            "url": page_url(queryset.model, query),
        })

    def now_kpi(self, label, queryset, icon, note, *, total=None, unit="", query="", attention=False):
        """A figure as it stands right now, whatever the period."""
        if not self.can(queryset.model):
            return
        value = self._total(queryset, total)
        self.kpis.append({
            "label": label, "value": value, "unit": unit, "icon": icon, "note": note,
            "tone": "bad" if attention and value else "flat", "arrow": "", "url": page_url(queryset.model, query),
        })

    def chart(self, title, queryset, *, date="created_at", total=None, unit="", section=None):
        """Columns over time: one measure, one colour."""
        if not self.can(queryset.model):
            return
        trunc = {"day": TruncDay, "week": TruncWeek, "month": TruncMonth}[self.period.bucket]
        rows = (
            queryset.filter(**{f"{date}__gte": self.start})
            .annotate(bucket=trunc(date)).order_by().values("bucket")
            .annotate(n=Sum(total) if total else Count("pk"))
        )
        found = {timezone.localdate(row["bucket"]): row["n"] or 0 for row in rows}
        labels, values, day, today = [], [], self.first, timezone.localdate(self.now)
        while day <= today:
            labels.append(day.strftime("%b %Y") if self.period.bucket == "month" else f"{day.day} {day:%b}")
            values.append(found.get(day, 0))
            day = _next(day, self.period.bucket)
        self.charts.append({
            "id": f"chart-{len(self.charts)}", "title": title, "unit": unit, "section": section,
            "about": f"Per {self.period.bucket}, {self.period.words}", "total": sum(values),
            "data": {"labels": labels, "values": values, "unit": unit},
            "rows": list(zip(labels, values, strict=True)),
        })

    def ranking(self, title, queryset, by, *, names=None, total=None, unit="", now=False, date="created_at",
                empty="Not given", link=None, ordered=False):
        """Horizontal bars. `now` counts everything as it stands; otherwise
        only the chosen period. `names` turns stored codes into words, and
        with `ordered` keeps their order (a pipeline reads start to end)."""
        if not self.can(queryset.model):
            return
        if not now:
            queryset = queryset.filter(**{f"{date}__gte": self.start})
        names = dict(names or {})
        rows = [
            {"label": names.get(row[by], row[by]) or empty, "value": row["n"] or 0, "code": row[by]}
            for row in queryset.order_by().values(by).annotate(n=Sum(total) if total else Count("pk")).order_by("-n", by)
        ]
        if ordered:
            by_code = {row["code"]: row for row in rows}
            rows = [by_code[code] for code in names if code in by_code]
        elif len(rows) > TOP + 1:
            rest = rows[TOP:]
            rows = [*rows[:TOP], {"label": f"Other ({len(rest)})", "value": sum(r["value"] for r in rest), "code": None}]
        whole, biggest = sum(r["value"] for r in rows), max((r["value"] for r in rows), default=0)
        for row in rows:
            row["width"] = round(row["value"] * 100 / biggest, 1) if biggest else 0
            row["share"] = round(row["value"] * 100 / whole) if whole else 0
            row["url"] = page_url(queryset.model, f"{link}__exact={row['code']}") if link and row["code"] else None
        self.rankings.append({
            "title": title, "unit": unit, "rows": rows, "about": "Right now" if now else self.period.words.capitalize(),
        })


def papers(board):
    from apps.papers.models import (
        PaperFlag,
        PaperFlagReason,
        PaperStatus,
        PaperSubmission,
        PaperViewLog,
    )

    sent = PaperSubmission.objects.all()
    board.now_kpi("Waiting for review", sent.filter(status=PaperStatus.PENDING_REVIEW), "hourglass_top", "Right now",
                  query="status__exact=PENDING_REVIEW", attention=True)
    board.now_kpi("Published", sent.filter(status=PaperStatus.PUBLISHED), "task_alt", "Available to students now",
                  query="status__exact=PUBLISHED")
    board.kpi("Papers sent in", sent, "upload_file")
    board.kpi("Paper views", PaperViewLog.objects.all(), "visibility")
    board.kpi("Problems reported", PaperFlag.objects.all(), "flag", up_is_good=False)
    board.chart("Papers sent in", sent)
    board.chart("Paper views", PaperViewLog.objects.all())
    board.ranking("Where papers stand", sent, "status", names=PaperStatus.choices, now=True, link="status", ordered=True)
    board.ranking("Papers sent in by subject", sent, "subject__title", empty="No subject")
    board.ranking("Papers sent in by exam", sent, "exam_type__name")
    board.ranking("Most viewed subjects", PaperViewLog.objects.all(), "paper_submission__subject__title", empty="No subject")
    board.ranking("Why papers are reported", PaperFlag.objects.all(), "reason", names=PaperFlagReason.choices)


def learning(board):
    from apps.ai.models import ArtifactStatus, GeneratedArtifact
    from apps.notes.models import Note
    from apps.quizzes.models import QuizAttempt

    notes, attempts = Note.objects.all(), QuizAttempt.objects.all()
    board.now_kpi("Summary notes", notes, "menu_book", "In total")
    board.now_kpi("Notes without text", notes.filter(body=""), "edit_note", "Still to write", query="text=missing", attention=True)
    board.now_kpi("Notes without a writer", notes.filter(assigned_to__isnull=True), "person_off", "Nobody assigned", query="assigned=none")
    board.kpi("Quizzes finished", attempts, "quiz", date="completed_at")
    board.now_kpi("AI summaries that failed", GeneratedArtifact.objects.filter(status=ArtifactStatus.FAILED), "error",
                  "Can be retried", query=f"status__exact={ArtifactStatus.FAILED}", attention=True)
    board.chart("Quizzes finished", attempts, date="completed_at")
    board.ranking("Most played quizzes", attempts, "quiz__title", date="completed_at")
    board.ranking("Notes by subject", notes, "subject__title", now=True)
    board.ranking("Notes by academic level", notes, "level__title", now=True)
    board.ranking("AI summaries", GeneratedArtifact.objects.all(), "status", names=ArtifactStatus.choices, now=True,
                  link="status", ordered=True)


def money(board):
    from apps.payments.models import (
        MobileMoneyOperator,
        PaymentPurpose,
        PaymentTransaction,
        PaymentTransactionStatus,
        Subscription,
        SubscriptionStatus,
    )

    everything = PaymentTransaction.objects.all()
    received = real_money(everything)
    board.kpi("Money received", received, "payments", date="reviewed_at", total="amount_fcfa", unit="FCFA", query="status__exact=SUCCESS")
    board.kpi("Payments confirmed", received, "check_circle", date="reviewed_at", query="status__exact=SUCCESS")
    board.now_kpi("Waiting for confirmation", everything.filter(status=PaymentTransactionStatus.PENDING), "hourglass_top",
                  "Right now", query="status__exact=PENDING", attention=True)
    board.kpi("Failed or rejected", everything.filter(status=PaymentTransactionStatus.FAILED), "cancel", up_is_good=False,
              query="status__exact=FAILED")
    board.now_kpi("Pro members", Subscription.objects.filter(status=SubscriptionStatus.ACTIVE), "workspace_premium",
                  "Active now", query="status__exact=ACTIVE")
    board.now_kpi("Renewing within 7 days", Subscription.objects.filter(status=SubscriptionStatus.ACTIVE, renews_at__lte=board.now + timedelta(days=7)),
                  "event_repeat", "Pro subscriptions", query="status__exact=ACTIVE")
    board.chart("Money received", received, date="reviewed_at", total="amount_fcfa", unit="FCFA")
    board.chart("Payments started", everything)
    board.ranking("Money received by product", received, "purpose", names=PaymentPurpose.choices, date="reviewed_at",
                  total="amount_fcfa", unit="FCFA")
    board.ranking("Money received by operator", received, "operator", names=MobileMoneyOperator.choices, date="reviewed_at",
                  total="amount_fcfa", unit="FCFA", empty="No operator recorded")
    board.ranking("Payments by result", everything, "status", names=PaymentTransactionStatus.choices)


def bookshop(board):
    from apps.pamphlets.models import Pamphlet, PamphletOrder, PamphletOrderStatus

    orders = PamphletOrder.objects.all()
    board.kpi("Orders", orders, "shopping_bag")
    paid = orders.filter(payment_transaction__reviewed_at__isnull=False)
    board.kpi("Money from orders", paid, "payments", total="amount_paid", unit="FCFA")
    board.now_kpi("Waiting for pickup", orders.filter(status=PamphletOrderStatus.QR_ISSUED), "qr_code_2", "Right now",
                  query="status__exact=QR_ISSUED")
    board.now_kpi("Disputes", orders.filter(status=PamphletOrderStatus.DISPUTED), "gavel", "Right now",
                  query="status__exact=DISPUTED", attention=True)
    board.now_kpi("Booklets on sale", Pamphlet.objects.filter(is_active=True), "auto_stories", "Right now", query="is_active__exact=1")
    board.chart("Orders", orders)
    board.chart("Money from orders", paid, total="amount_paid", unit="FCFA")
    board.ranking("Best-selling booklets", orders, "pamphlet__title", total="quantity", unit="sold")
    board.ranking("Orders by partner bookshop", orders, "pamphlet__partner__name")
    board.ranking("Where orders stand", orders, "status", names=PamphletOrderStatus.choices, now=True, link="status", ordered=True)


def instructors(board):
    from apps.instructors.models import (
        InstructorMarkingGuide,
        InstructorRequest,
        InstructorRequestStatus,
        WithdrawalRequest,
        WithdrawalStatus,
    )

    requests, guides, withdrawals = (
        InstructorRequest.objects.all(), InstructorMarkingGuide.objects.all(), WithdrawalRequest.objects.all()
    )
    pending = requests.filter(status=InstructorRequestStatus.PENDING)
    board.kpi("Requests sent", requests, "outgoing_mail", date="sent_at")
    board.now_kpi("Waiting for a reply", pending, "hourglass_top", "Right now", query="status__exact=PENDING")
    board.now_kpi("Past the deadline", pending.filter(responds_by__lt=board.now), "timer_off", "No reply in time",
                  query="status__exact=PENDING", attention=True)
    board.kpi("Marking guides received", guides, "grading", date="submitted_at")
    board.now_kpi("Withdrawals to approve", withdrawals.filter(status=WithdrawalStatus.PENDING), "account_balance_wallet",
                  "Total asked for", total="amount", unit="FCFA", query="status__exact=PENDING", attention=True)
    board.chart("Requests sent", requests, date="sent_at")
    board.chart("Marking guides received", guides, date="submitted_at")
    board.ranking("How instructors replied", requests, "status", names=InstructorRequestStatus.choices, date="sent_at")
    board.ranking("Requests by subject", requests, "paper__subject__title", date="sent_at", empty="No subject")
    board.ranking("Withdrawals", withdrawals, "status", names=WithdrawalStatus.choices, total="amount", unit="FCFA", now=True,
                  link="status", ordered=True)


def community(board):
    from apps.accounts.models import AccountType, LanguagePreference, User
    from apps.forum.models import ForumPost, ForumReply
    from apps.notifications.models import Notification
    from apps.papers.models import AdWatchEvent

    students = User.objects.filter(is_staff=False)
    registered, posts = students.filter(account_type=AccountType.REGISTERED), ForumPost.objects.all()
    board.now_kpi("Registered students", registered, "groups", "In total", query="account_type__exact=registered")
    board.kpi("New students", registered, "person_add", query="account_type__exact=registered")
    board.kpi("New guests", students.filter(account_type=AccountType.GUEST), "person_outline", query="account_type__exact=guest")
    board.kpi("Forum questions", posts, "forum")
    board.kpi("Forum answers", ForumReply.objects.all(), "reply")
    board.now_kpi("Questions without an answer", posts.filter(replies__isnull=True), "contact_support", "Right now")
    board.kpi("Notifications sent", Notification.objects.all(), "notifications")
    board.kpi("Ads watched", AdWatchEvent.objects.all(), "smart_display")
    board.chart("New students", registered)
    board.chart("Forum questions", posts)
    board.ranking("Students by region", registered, "region", now=True)
    board.ranking("Students by level of study", registered, "education_level", now=True)
    board.ranking("Students by language", registered, "language_pref", names=LanguagePreference.choices, now=True)
    board.ranking("Forum questions by topic", posts, "tag", empty="No topic")


def rewards(board):
    from apps.credits.models import RedeemCode, RedeemCodeStatus
    from apps.xp.models import XPLedgerEntry

    codes, points = RedeemCode.objects.all(), XPLedgerEntry.objects.all()
    board.kpi("Points won", points.filter(amount__gt=0), "stars", total="amount")
    board.kpi("Codes created", codes, "sell")
    board.kpi("Codes used", codes.filter(status=RedeemCodeStatus.REDEEMED), "redeem", date="redeemed_at", query="status__exact=REDEEMED")
    board.now_kpi("Codes ready to use", codes.filter(status=RedeemCodeStatus.ACTIVE, expires_at__gte=board.now), "confirmation_number",
                  "Right now", query="status__exact=ACTIVE")
    board.now_kpi("Codes past their end date", codes.filter(status=RedeemCodeStatus.ACTIVE, expires_at__lt=board.now), "event_busy",
                  "Not yet marked as expired", query="status__exact=ACTIVE", attention=True)
    board.chart("Points won", points.filter(amount__gt=0), total="amount")
    board.chart("Discount codes created", codes)
    board.ranking("Discount codes", codes, "status", names=RedeemCodeStatus.choices, now=True, link="status", ordered=True)
    board.ranking("Codes by size of discount", codes, "value_percent",
                  names={n: f"{n}% off" for n in codes.order_by().values_list("value_percent", flat=True).distinct()}
                  if board.can(RedeemCode) else None, now=True)


def overview(board):
    """The few figures on the home page: one or two from each category."""
    from apps.accounts.models import AccountType, User
    from apps.pamphlets.models import PamphletOrder
    from apps.papers.models import PaperSubmission, PaperViewLog
    from apps.payments.models import PaymentTransaction
    from apps.quizzes.models import QuizAttempt

    students = User.objects.filter(is_staff=False, account_type=AccountType.REGISTERED)
    received = real_money(PaymentTransaction.objects.all())
    board.kpi("New students", students, "person_add", query="account_type__exact=registered")
    board.kpi("Papers sent in", PaperSubmission.objects.all(), "upload_file")
    board.kpi("Money received", received, "payments", date="reviewed_at", total="amount_fcfa", unit="FCFA", query="status__exact=SUCCESS")
    board.kpi("Booklet orders", PamphletOrder.objects.all(), "shopping_bag")
    board.kpi("Quizzes finished", QuizAttempt.objects.all(), "quiz", date="completed_at")
    board.chart("New students", students, section="community")
    board.chart("Money received", received, date="reviewed_at", total="amount_fcfa", unit="FCFA", section="money")
    board.chart("Papers sent in", PaperSubmission.objects.all(), section="papers")
    board.chart("Paper views", PaperViewLog.objects.all(), section="papers")


@dataclass(frozen=True)
class BoardSpec:
    build: object
    main_model: str  # opening the dashboard needs access to this page


BOARDS = {
    "papers": BoardSpec(papers, "papers.PaperSubmission"),
    "learning": BoardSpec(learning, "notes.Note"),
    "money": BoardSpec(money, "payments.PaymentTransaction"),
    "bookshop": BoardSpec(bookshop, "pamphlets.PamphletOrder"),
    "instructors": BoardSpec(instructors, "instructors.InstructorRequest"),
    "community": BoardSpec(community, "accounts.User"),
    "rewards": BoardSpec(rewards, "credits.RedeemCode"),
}


def build(request, builder):
    period = period_from(request)
    board = Board(request, period)
    builder(board)
    return {"board": board, "period": period, "periods": PERIODS.values()}


def real_money(transactions):
    """Payments a staff member confirmed. In test mode the stand-in provider
    marks every payment successful without any money moving; those have no
    reviewer and must never be shown as money received."""
    return transactions.filter(status="SUCCESS", reviewed_at__isnull=False)


def test_payments_left_out(board):
    """How many successful payments the money figures leave out, to say so."""
    from apps.payments.models import PaymentTransaction

    if not board.can(PaymentTransaction) or not any(k["unit"] == "FCFA" for k in board.kpis):
        return 0
    return PaymentTransaction.objects.filter(status="SUCCESS", reviewed_at__isnull=True).count()


class InsightsView(UnfoldSiteViewMixin, TemplateView):
    template_name = "core/admin/insights.html"
    title = "Analysis"

    def has_permission(self):
        key = self.kwargs["section"]
        if key not in BOARDS:
            raise Http404
        return has_board(self.request, key)

    def handle_no_permission(self):
        from django.core.exceptions import PermissionDenied

        raise PermissionDenied

    def get_context_data(self, **kwargs):
        key = self.kwargs["section"]
        section = next(s for s in SECTIONS if s.key == key)
        self.title = f"{section.title}: analysis"
        context = super().get_context_data(**kwargs)
        context.update(build(self.request, BOARDS[key].build))
        context["section"] = next(s for s in sections_for(self.request) if s["key"] == key)
        context["boards"] = [
            {"key": s.key, "title": s.title, "icon": s.icon, "url": insights_url(s.key), "current": s.key == key}
            for s in SECTIONS if has_board(self.request, s.key)
        ]
        context["test_payments"] = test_payments_left_out(context["board"])
        return context
