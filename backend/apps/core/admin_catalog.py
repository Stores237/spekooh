"""
The admin's table of contents: every page a staff member can open, under one
category, with a plain name, an icon and a sentence saying what it is for.

One list feeds the sidebar, the home page directory, the header on each list
page and the admin's search, so they can never disagree. A test fails if a
registered model is missing here.

What a person sees still comes from their real permissions (see
can_open): a page they can't open is never listed, and an empty category
disappears.
"""

from dataclasses import dataclass, field

from django.apps import apps
from django.contrib import admin
from django.urls import reverse
from django.utils.html import format_html


@dataclass(frozen=True)
class Page:
    model: str  # "app_label.ModelName"
    label: str  # plural, sentence case
    singular: str
    icon: str  # Material Symbols name
    about: str
    waiting: str = ""  # key into waiting_counts(): how many need someone


@dataclass(frozen=True)
class Section:
    key: str
    title: str
    icon: str
    about: str
    pages: tuple = field(default_factory=tuple)
    insights: bool = False  # has an analysis dashboard (admin_insights.BOARDS)


SECTIONS = (
    Section(
        "review", "Review queue", "inbox", "Everything waiting for a decision from the team.",
        (
            Page("admin_queue.AdminFlagQueue", "Tickets", "Ticket", "confirmation_number",
                 "Problems reported by students and by the system, from new to resolved.", "tickets"),
            Page("papers.PaperFlag", "Reported papers", "Reported paper", "flag",
                 "Papers a student reported: wrong answers, bad scan, duplicate or copyright."),
        ),
    ),
    Section(
        "papers", "Exam papers", "description", "Papers students send in, and what is published.",
        (
            Page("papers.PaperSubmission", "Papers", "Paper", "description",
                 "Everything sent in, reports included. Publish or reject from here.", "papers"),
            Page("papers.AcademicReportSubmission", "Academic reports", "Academic report", "school",
                 "Internship reports, dissertations and theses.", "reports"),
            Page("papers.PublishedGuide", "Published marking guides", "Published marking guide", "task",
                 "Marking guides students can unlock."),
            Page("papers.MCQAnswerKey", "MCQ answer keys", "MCQ answer key", "checklist",
                 "Answers to multiple-choice sections, written by the team."),
            Page("papers.PaperViewLog", "Paper views", "Paper view", "visibility",
                 "Who opened which paper, and when."),
        ),
        insights=True,
    ),
    Section(
        "learning", "Notes & quizzes", "menu_book", "What students learn with besides papers.",
        (
            Page("notes.Note", "Summary notes", "Summary note", "menu_book",
                 "Notes shown in the app. See which still need text or a writer.", "notes"),
            Page("quizzes.Quiz", "Quizzes", "Quiz", "quiz", "Quizzes and their questions, including the daily challenge."),
            Page("quizzes.QuizAttempt", "Quiz results", "Quiz result", "leaderboard", "Every finished quiz and its score."),
            Page("ai.GeneratedArtifact", "AI summaries", "AI summary", "auto_awesome",
                 "Summaries written by AI. Retry the ones that failed.", "ai_failed"),
        ),
        insights=True,
    ),
    Section(
        "money", "Payments", "payments", "Money coming in from students.",
        (
            Page("payments.PaymentTransaction", "Payments received", "Payment", "payments",
                 "Match each one with the operator's SMS, then confirm or reject it.", "payments"),
            Page("payments.Subscription", "Pro subscriptions", "Pro subscription", "workspace_premium",
                 "Who has Spekooh Pro and when it renews."),
            Page("payments.PaperUnlock", "Marking guide unlocks", "Marking guide unlock", "lock_open",
                 "Marking guides students paid to open."),
            Page("payments.MobileMoneySettings", "Mobile money setup", "Mobile money setup", "phone_iphone",
                 "Switch mobile money on or off, receiving numbers and dialing codes."),
        ),
        insights=True,
    ),
    Section(
        "bookshop", "Bookshop", "storefront", "Booklets, orders and the partner shops.",
        (
            Page("pamphlets.PamphletOrder", "Orders", "Order", "shopping_bag",
                 "Booklets students bought, from payment to pickup.", "disputes"),
            Page("pamphlets.Pamphlet", "Booklets", "Booklet", "auto_stories", "The booklets on sale: price, cover and display order."),
            Page("pamphlets.PartnerBookshop", "Partner bookshops", "Partner bookshop", "storefront",
                 "Shops that hand over booklets, their contacts and commission."),
            Page("pamphlets.RedeemVerification", "Pickup codes", "Pickup code", "qr_code_2",
                 "Codes used to confirm a booklet was handed over."),
        ),
        insights=True,
    ),
    Section(
        "instructors", "Instructors", "co_present", "Teachers who write marking guides, and what they earn.",
        (
            Page("instructors.InstructorRequest", "Requests sent", "Request", "outgoing_mail",
                 "Papers offered to an instructor, with the reply deadline.", "instructor_overdue"),
            Page("instructors.InstructorMarkingGuide", "Marking guides received", "Marking guide received", "grading",
                 "Guides instructors sent back."),
            Page("instructors.WithdrawalRequest", "Withdrawals", "Withdrawal", "account_balance_wallet",
                 "Instructors asking to be paid. Approve, then mark as paid.", "withdrawals"),
            Page("instructors.InstructorCreditLedger", "Instructor earnings", "Instructor earning", "savings",
                 "What each instructor earned, paper by paper."),
            Page("instructors.InstructorProfileCache", "Instructor directory", "Instructor", "badge",
                 "Names, emails and levels, copied from the instructor platform."),
            Page("instructors.InstructorSubjectQueue", "Who gets asked first", "Instructor order", "format_list_numbered",
                 "The order instructors are asked in, for each subject."),
        ),
        insights=True,
    ),
    Section(
        "community", "Students & community", "groups", "The people using Spekooh and what they talk about.",
        (
            Page("accounts.User", "Students", "Student", "person", "Every account, registered or guest."),
            Page("forum.ForumPost", "Forum questions", "Forum question", "forum", "Questions asked in the forum."),
            Page("forum.ForumReply", "Forum answers", "Forum answer", "reply", "Answers to those questions."),
            Page("forum.ForumUpvote", "Forum votes", "Forum vote", "thumb_up", "Votes on forum questions."),
            Page("notifications.Notification", "Notifications sent", "Notification", "notifications",
                 "Messages students received in the app."),
            Page("promotions.Promotion", "Sponsor cards", "Sponsor card", "campaign", "Partner and sponsor cards on the app's home page."),
            Page("papers.AdWatchEvent", "Ads watched", "Ad watched", "smart_display", "Ads students watched to open a paper."),
        ),
        insights=True,
    ),
    Section(
        "rewards", "Points & discounts", "redeem", "How contributors are thanked.",
        (
            Page("credits.RedeemCode", "Discount codes", "Discount code", "sell", "Codes earned by contributors, and whether they were used."),
            Page("xp.XPLedgerEntry", "Points history", "Points entry", "stars", "Every time a student won or spent points."),
            Page("credits.RedeemCodeTierConfig", "Discount levels", "Discount level", "stairs",
                 "How many accepted papers earn which discount."),
            Page("credits.ContributorBonusConfig", "Points per accepted paper", "Points per accepted paper", "add_task",
                 "Points given when a paper is published."),
            Page("credits.ReferralBonusConfig", "Points per referral", "Points per referral", "group_add",
                 "Points given for bringing in a friend."),
            Page("credits.CreditLedgerEntry", "Old credits (retired)", "Old credit entry", "history",
                 "History from before credits became points. Read only."),
        ),
        insights=True,
    ),
    Section(
        "settings", "App settings", "tune", "Lists and prices the whole app relies on.",
        (
            Page("papers.ExamCategory", "Academic levels", "Academic level", "account_tree", "The levels students choose from first."),
            Page("papers.ExamType", "Exam types", "Exam type", "assignment", "The exams under each level: GCE, BEPC, Probatoire and more."),
            Page("papers.Subject", "Subjects", "Subject", "category", "Every subject, with its code and language."),
            Page("credits.QuestionTypeRate", "Pay per question type", "Question type rate", "price_change",
                 "Base pay for an instructor's answer, by question type."),
            Page("credits.LevelComplexityMultiplier", "Pay by level", "Level multiplier", "trending_up", "Higher levels pay more. Set by how much."),
            Page("credits.SubjectDemandFactor", "Pay by subject demand", "Subject demand", "local_fire_department",
                 "Raise pay for subjects short of instructors."),
            Page("credits.CreditCeilingConfig", "Maximum pay per paper", "Maximum pay per paper", "vertical_align_top",
                 "The most one paper can pay an instructor."),
        ),
    ),
    Section(
        "team", "Team & access", "admin_panel_settings", "Who can sign in here and what they can do.",
        (
            Page("accounts.StaffAccount", "Staff accounts", "Staff account", "manage_accounts",
                 "Create a staff login and choose its role."),
            Page("auth.Group", "Staff roles", "Staff role", "shield_person", "What each role can open and change."),
            Page("instructors.PartnerCredential", "Partner connections", "Partner connection", "key",
                 "Keys that let partner platforms talk to Spekooh."),
            Page("token_blacklist.OutstandingToken", "App sign-ins", "App sign-in", "devices", "Sign-ins to the app that were issued."),
            Page("token_blacklist.BlacklistedToken", "Ended sign-ins", "Ended sign-in", "phonelink_erase",
                 "App sign-ins that were ended and can't be used again."),
        ),
    ),
)

# Shown as the first part of the page trail, instead of the code's app names.
APP_TITLES = {
    "admin_queue": "Review queue", "papers": "Papers", "notes": "Notes", "quizzes": "Quizzes", "ai": "AI",
    "payments": "Payments", "pamphlets": "Bookshop", "instructors": "Instructors", "accounts": "People",
    "forum": "Forum", "notifications": "Notifications", "promotions": "Sponsors", "credits": "Rewards",
    "xp": "Points", "auth": "Team & access", "token_blacklist": "App sign-ins",
}


def apply_names():
    """Give every model the name used in the catalogue, so page titles,
    buttons and search say the same words as the menu. Set at startup, like
    accounts' "Staff roles", because it is wording only: no migrations."""
    for app_label, title in APP_TITLES.items():
        apps.get_app_config(app_label).verbose_name = title
    for section in SECTIONS:
        for page in section.pages:
            meta = apps.get_model(page.model)._meta
            meta.verbose_name = page.singular
            meta.verbose_name_plural = page.label


def can_open(request, model):
    """The page's own admin decides, so special rules (Staff accounts is for
    the Owner and IT Helpdesk only) hold here too."""
    model_admin = admin.site._registry.get(model)
    return bool(model_admin and model_admin.has_view_or_change_permission(request))


def page_url(model, query=""):
    url = reverse(f"admin:{model._meta.app_label}_{model._meta.model_name}_changelist")
    return f"{url}?{query}" if query else url


def insights_url(key):
    return reverse("admin:insights", args=[key])


# What the home page says about each count, and the list filter behind it.
TODO = {
    "payments": ("Payments to confirm", "status__exact=PENDING"),
    "tickets": ("Tickets not resolved", ""),
    "withdrawals": ("Withdrawals to approve", "status__exact=PENDING"),
    "disputes": ("Booklet disputes", "status__exact=DISPUTED"),
    "instructor_overdue": ("Instructors past the deadline", "status__exact=PENDING"),
    "papers": ("Papers to review", "status__exact=PENDING_REVIEW"),
    "reports": ("Of these papers, academic reports", "status__exact=PENDING_REVIEW"),
    "notes": ("Summary notes to write", "text=missing"),
    "ai_failed": ("AI summaries to retry", "status__exact=failed"),
}


def waiting_counts(request):
    """How many items need someone, only for pages this person can open."""
    from django.utils import timezone

    from apps.admin_queue.models import AdminFlagQueue, FlagStatus
    from apps.ai.models import ArtifactStatus, GeneratedArtifact
    from apps.instructors.models import (
        InstructorRequest,
        InstructorRequestStatus,
        WithdrawalRequest,
        WithdrawalStatus,
    )
    from apps.notes.models import Note
    from apps.pamphlets.models import PamphletOrder, PamphletOrderStatus
    from apps.papers.models import (
        AcademicReportSubmission,
        PaperStatus,
        PaperSubmission,
    )
    from apps.payments.models import PaymentTransaction, PaymentTransactionStatus

    querysets = {
        "tickets": AdminFlagQueue.objects.exclude(status=FlagStatus.RESOLVED),
        "papers": PaperSubmission.objects.filter(status=PaperStatus.PENDING_REVIEW),
        "reports": AcademicReportSubmission.objects.filter(status=PaperStatus.PENDING_REVIEW),
        "notes": Note.objects.filter(body=""),
        "ai_failed": GeneratedArtifact.objects.filter(status=ArtifactStatus.FAILED),
        "payments": PaymentTransaction.objects.filter(status=PaymentTransactionStatus.PENDING),
        "disputes": PamphletOrder.objects.filter(status=PamphletOrderStatus.DISPUTED),
        "instructor_overdue": InstructorRequest.objects.filter(
            status=InstructorRequestStatus.PENDING, responds_by__lt=timezone.now()
        ),
        "withdrawals": WithdrawalRequest.objects.filter(status=WithdrawalStatus.PENDING),
    }
    # Only what the page itself lists: Academic reports, for one, is a
    # filtered view of the papers table.
    return {
        key: (admin.site._registry[qs.model].get_queryset(request) & qs).order_by().count()
        for key, qs in querysets.items()
        if can_open(request, qs.model)
    }


def sections_for(request):
    """The catalogue as this person sees it. Kept on the request, because the
    sidebar and the page both need it."""
    cached = getattr(request, "_spekooh_sections", None)
    if cached is not None:
        return cached
    waiting = waiting_counts(request)
    result = []
    for section in SECTIONS:
        pages = []
        for page in section.pages:
            model = apps.get_model(page.model)
            if can_open(request, model):
                pages.append({
                    "label": page.label, "icon": page.icon, "about": page.about, "url": page_url(model),
                    "waiting": waiting.get(page.waiting, 0), "waiting_key": page.waiting, "model": model,
                })
        if section.key == "team" and can_open(request, apps.get_model("accounts.StaffAccount")):
            # Not a model's list, but a page of this category all the same.
            pages.insert(0, {
                "label": "Team chart", "icon": "lan", "about": "Who has which role, drawn as a chart that updates by itself.",
                "url": reverse("admin:team"), "waiting": 0, "waiting_key": "", "model": None,
            })
        if pages:
            result.append({
                "key": section.key, "title": section.title, "icon": section.icon, "about": section.about,
                "pages": pages, "waiting": _section_total(pages),
                "insights_url": insights_url(section.key) if section.insights and has_board(request, section.key) else None,
            })
    request._spekooh_sections = result
    return result


def _section_total(pages):
    """Reports are also in the papers list, so don't count them twice."""
    counts = {page["waiting_key"]: page["waiting"] for page in pages}
    if "papers" in counts:
        counts.pop("reports", None)
    counts.pop("", None)
    return sum(counts.values())


def has_board(request, key):
    from .admin_insights import BOARDS

    return key in BOARDS and can_open(request, apps.get_model(BOARDS[key].main_model))


def sidebar(request):
    """settings.UNFOLD["SIDEBAR"]["navigation"]."""
    groups = [{"items": [{"title": "Home", "icon": "home", "link": reverse("admin:index")}]}]
    for section in sections_for(request):
        items = []
        if section["insights_url"]:
            items.append({"title": "Analysis", "icon": "monitoring", "link": section["insights_url"]})
        for page in section["pages"]:
            item = {"title": page["label"], "icon": page["icon"], "link": page["url"]}
            if page["waiting"]:
                item["badge"] = page["waiting"]
            items.append(item)
        group = {
            "title": format_html(
                '<span class="sp-nav-icon sp-c-{}"><span class="material-symbols-outlined">{}</span></span>{}',
                section["key"], section["icon"], section["title"],
            ),
            "collapsible": True,
            "items": items,
        }
        if section["waiting"]:
            group["badge"] = section["waiting"]
        groups.append(group)
    return groups


def page_intro(request, model):
    """The category and one-line description shown above a list."""
    for section in sections_for(request):
        for page in section["pages"]:
            if page["model"] is model:
                return {"section": section, "page": page}
    return None
