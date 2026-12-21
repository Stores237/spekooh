"""
The admin home page (settings.UNFOLD["DASHBOARD_CALLBACK"]): what needs
someone now, the main figures, then every page by category.

Every number is counted from the database, and only for pages this person
can open: a total about someone else's queue is already a leak.
"""

from django.urls import reverse
from django.utils import timezone

from .admin_catalog import TODO, can_open, page_url, sections_for
from .admin_insights import build, overview, test_payments_left_out
from .admin_team import can_see_team, team_chart


def _attention(request, sections):
    """Most urgent first: the order of TODO."""
    found = {}
    for section in sections:
        for page in section["pages"]:
            if page["waiting_key"]:
                label, query = TODO[page["waiting_key"]]
                found[page["waiting_key"]] = {
                    "label": label, "count": page["waiting"], "icon": page["icon"], "section": section["key"],
                    "url": page_url(page["model"], query),
                }
    return [found[key] for key in TODO if key in found]


def _shortcuts(user):
    wanted = (
        ("notes.add_note", "admin:notes_note_add", "Add a note", "edit_note"),
        ("pamphlets.add_pamphlet", "admin:pamphlets_pamphlet_add", "Add a booklet", "auto_stories"),
        ("quizzes.add_quiz", "admin:quizzes_quiz_add", "Add a quiz", "quiz"),
        ("promotions.add_promotion", "admin:promotions_promotion_add", "Add a sponsor card", "campaign"),
    )
    return [
        {"url": reverse(name), "label": label, "icon": icon} for perm, name, label, icon in wanted if user.has_perm(perm)
    ]


def dashboard_callback(request, context):
    from apps.notes.models import Note
    from apps.papers.models import PaperStatus, PaperSubmission

    sections = sections_for(request)
    attention = _attention(request, sections)
    if can_open(request, Note):
        mine = Note.objects.filter(assigned_to=request.user, body="").count()
        attention.append({
            "label": "Notes assigned to you, to write", "count": mine, "icon": "assignment_ind", "section": "learning",
            "url": page_url(Note, "assigned=me&text=missing"),
        })

    board = build(request, overview)
    if board["board"].can(PaperSubmission):
        board["board"].ranking("Papers pipeline", PaperSubmission.objects.all(), "status", names=PaperStatus.choices,
                               now=True, link="status", ordered=True)

    hour = timezone.localtime().hour
    context["spekooh_dashboard"] = {
        "greeting": "Good morning" if hour < 12 else "Good afternoon" if hour < 18 else "Good evening",
        "today": timezone.localdate(),
        "attention": [item for item in attention if item["count"]],
        "all_clear": [item["label"] for item in attention if not item["count"]],
        "shortcuts": _shortcuts(request.user),
        "sections": sections,
        "team": team_chart(request) if can_see_team(request) else None,
        "test_payments": test_payments_left_out(board["board"]),
        **board,
    }
    context["title"] = "Home"
    return context
