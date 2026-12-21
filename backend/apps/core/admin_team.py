"""
The team chart (organigram): the Owner, each staff role, and who holds it.

Drawn from the staff accounts each time it is asked for, so assigning a role
anywhere (Staff accounts, the user page, the shell) changes the chart with
nothing to keep in step. An open chart asks again every few seconds
(admin-team.js). Everyone is drawn under the Owner because that is all the
data says: no reporting lines between roles are recorded.
"""

from django.contrib import admin
from django.contrib.auth.models import Group
from django.core.exceptions import PermissionDenied
from django.shortcuts import render
from django.urls import reverse
from django.views.generic import TemplateView
from unfold.views import UnfoldSiteViewMixin

from .admin_catalog import can_open, sections_for

# Name -> (icon, colour class, what it covers). A role added later under
# Staff roles still gets its branch, with the general look.
ROLES = {
    "Reviewer": ("fact_check", "papers", "Checks papers, notes and reported content"),
    "Support": ("support_agent", "money", "Helps students with accounts and payments"),
    "Integration Ops": ("storefront", "bookshop", "Runs booklets, bookshops and partners"),
    "IT Helpdesk": ("build", "community", "Creates staff logins and gives roles"),
}
OTHER_ROLE = ("badge", "settings", "Role added by the Owner")


def can_see_team(request):
    from apps.accounts.models import StaffAccount

    return can_open(request, StaffAccount)


def team_chart(request):
    from apps.accounts.models import StaffAccount

    staff_admin = admin.site._registry[StaffAccount]
    people = list(staff_admin.get_queryset(request).prefetch_related("groups").order_by("name", "pk"))
    active = [person for person in people if person.is_active]

    def card(person):
        # The Owner's own row is closed to IT Helpdesk: a name, but no link.
        editable = staff_admin.has_change_permission(request, person)
        name = person.name or "No name yet"
        return {
            "id": person.pk,
            "name": name,
            "initials": "".join(word[0] for word in name.split()[:2]).upper(),
            "invited": not person.has_usable_password(),
            "you": person.pk == request.user.pk,
            "url": reverse("admin:accounts_staffaccount_change", args=[person.pk]) if editable else None,
        }

    owners = [person for person in active if person.is_superuser]
    team = [person for person in active if not person.is_superuser]
    order = list(ROLES)
    groups = sorted(Group.objects.all(), key=lambda g: (order.index(g.name) if g.name in ROLES else len(order), g.name))
    branches = []
    for group in groups:
        icon, colour, about = ROLES.get(group.name, OTHER_ROLE)
        branches.append({
            "key": f"role-{group.pk}", "name": group.name, "icon": icon, "colour": colour, "about": about,
            "people": [card(person) for person in team if group in person.groups.all()],
            # The staff form only offers the four standard roles.
            "add_url": f"{reverse('admin:accounts_staffaccount_add')}?role={group.pk}" if group.name in ROLES else None,
        })
    without = [card(person) for person in team if not person.groups.all()]
    if without:
        branches.append({
            "key": "role-none", "name": "No role yet", "icon": "person_alert", "colour": "review",
            "about": "Has a staff login but no role. Click a name to give one.", "people": without, "add_url": None,
        })
    return {"owners": [card(person) for person in owners], "branches": branches, "hidden": len(people) - len(active)}


class TeamChartView(UnfoldSiteViewMixin, TemplateView):
    template_name = "core/admin/team.html"
    title = "Team chart"

    def has_permission(self):
        return can_see_team(self.request)

    def handle_no_permission(self):
        raise PermissionDenied

    def get(self, request, *args, **kwargs):
        if "part" in request.GET:  # an open chart asking for its latest state
            return render(request, "core/admin/team_chart.html", {"team": team_chart(request)})
        return super().get(request, *args, **kwargs)

    def get_context_data(self, **kwargs):
        context = super().get_context_data(**kwargs)
        context["team"] = team_chart(self.request)
        context["section"] = next(s for s in sections_for(self.request) if s["key"] == "team")
        return context
