import hmac
import logging
import os
import re

from django.conf import settings
from django.core.cache import cache
from django.core.management import call_command
from django.http import HttpResponse, HttpResponseForbidden, JsonResponse
from django.shortcuts import redirect, render
from django.templatetags.static import static
from django.urls import reverse
from django.utils.csp import CSP
from django.views.decorators.cache import cache_control
from django.views.decorators.csp import csp_override
from django.views.decorators.csrf import csrf_exempt
from django.views.decorators.http import require_POST
from drf_spectacular.utils import extend_schema
from redis.exceptions import RedisError
from rest_framework import permissions
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from . import legal_content
from .feature_status import current_feature_status

logger = logging.getLogger("django.beta_apk")


class FeatureStatusView(APIView):
    """Public: which features are really switched on (see feature_status).
    The app reads it to show a "not fully functional yet" notice next to
    anything that looks live but is not, so the notice goes away by itself
    once the feature is real. No account needed: it is shown before sign-in
    too, and it exposes nothing but a boolean."""

    permission_classes = [permissions.AllowAny]
    throttle_classes = [ScopedRateThrottle]
    throttle_scope = "feature_status"

    @extend_schema(responses={200: {"type": "object", "properties": {"payments_live": {"type": "boolean"}}}})
    def get(self, request):
        return Response(current_feature_status())


def healthz(request):
    """Render's own healthCheckPath (see /render.yaml) — deploys are marked
    unhealthy and rolled back without this."""
    return JsonResponse({"status": "ok"})


# Content-Security-Policy for the public pages: everything comes from this
# server, inline scripts only with the per-request nonce, nothing may frame
# them. The admin and API send none (SECURE_CSP is empty in settings).
SITE_CSP = {
    "default-src": [CSP.SELF],
    "script-src": [CSP.SELF, CSP.NONCE],
    "style-src": [CSP.SELF],
    "img-src": [CSP.SELF, "data:"],
    "font-src": [CSP.SELF],
    "connect-src": [CSP.SELF],
    "object-src": [CSP.NONE],
    "base-uri": [CSP.SELF],
    "form-action": [CSP.SELF],
    "frame-ancestors": [CSP.NONE],
}

SITE_STATS_CACHE_KEY = "site:paper-stats"
SITE_STATS_TTL_SECONDS = 300


def site_paper_stats() -> dict[str, int]:
    """The website's live counters: every paper ever submitted, and the ones
    the review team approved and published. Cached for 5 minutes so a busy
    home page doesn't count the table on every visit; if the cache is down
    it just counts directly."""
    from apps.papers.models import PaperStatus, PaperSubmission

    def count():
        return {
            "submitted": PaperSubmission.objects.count(),
            "published": PaperSubmission.objects.filter(status=PaperStatus.PUBLISHED).count(),
        }

    try:
        return cache.get_or_set(SITE_STATS_CACHE_KEY, count, SITE_STATS_TTL_SECONDS)
    except (RedisError, OSError):
        return count()


@csp_override(SITE_CSP)
def marketing_home(request):
    """Public marketing site (2026-09-18, owner request) — replaces the
    old bare redirect to /api/docs/ at '/'. Announcements reuse the real
    Promotion model (apps.promotions) that already backs the in-app Home
    sponsor section, rather than a second content source to keep in sync."""
    from apps.promotions.models import Promotion

    announcements = Promotion.objects.filter(is_active=True).order_by("sort_order", "-created_at")
    return render(
        request,
        "core/site/home.html",
        {
            "announcements": announcements,
            "stats": site_paper_stats(),
            # Link previews (WhatsApp, Facebook) need absolute URLs.
            "canonical_url": request.build_absolute_uri("/"),
            "og_image_url": request.build_absolute_uri(static("core/site/og-image.jpg")),
        },
    )


BETA_APK_CACHE_KEY = "site:latest-beta-apk"
BETA_APK_CACHE_SECONDS = 600
# The last link GitHub actually gave us, kept so an outage never moves the
# button backwards to an older build.
BETA_APK_LAST_GOOD_KEY = "site:last-good-beta-apk"
BETA_APK_LAST_GOOD_SECONDS = 60 * 60 * 24 * 90


def _newest_apk_from_api() -> str | None:
    """The newest GitHub release (pre-releases included, drafts skipped)
    that has an .apk attached. Newest by publish date, not by place in the
    list: GitHub sorts same-day releases by name, as text, which put build9
    above build11 and sent people to the older one."""
    import requests

    response = requests.get(
        settings.BETA_APK_RELEASES_API,
        headers={"Accept": "application/vnd.github+json"},
        timeout=5,
    )
    response.raise_for_status()
    # Dates are ISO 8601 in UTC, so they sort correctly as text.
    for release in sorted(response.json(), key=lambda r: r.get("published_at") or "", reverse=True):
        if release.get("draft"):
            continue
        for asset in release.get("assets", []):
            if asset.get("name", "").lower().endswith(".apk"):
                return asset["browser_download_url"]
    return None


def _newest_apk_from_pages() -> str | None:
    """Same answer read from GitHub's public release feed. The API allows
    only 60 anonymous calls an hour per IP address, and Render's outgoing
    addresses are shared with other customers, so it can refuse us even
    though we barely call it. The feed isn't under that limit."""
    import requests

    base = settings.BETA_APK_RELEASES_PAGE
    feed = requests.get(f"{base}.atom", timeout=5)
    feed.raise_for_status()
    for tag in re.findall(r'/releases/tag/([^"/<>]+)"', feed.text)[:3]:
        assets = requests.get(f"{base}/expanded_assets/{tag}", timeout=5)
        assets.raise_for_status()
        match = re.search(rf'href="[^"]*(/releases/download/{re.escape(tag)}/[^"/]+\.apk)"', assets.text, re.IGNORECASE)
        if match:
            return base.removesuffix("/releases") + match.group(1)
    return None


def _newest_release_apk() -> str | None:
    import requests

    for source in (_newest_apk_from_api, _newest_apk_from_pages):
        try:
            url = source()
        except (requests.RequestException, ValueError) as exc:
            # ERROR, not warning: the console handler (Render's log) only
            # shows errors, and this failing silently once left the website
            # on an old build for days.
            logger.error("Beta APK lookup failed in %s: %s", source.__name__, exc)
            continue
        if url:
            return url
    return None


def _cache_get(key: str) -> str | None:
    try:
        return cache.get(key)
    except (RedisError, OSError):
        return None


def _cache_set(key: str, value: str, seconds: int) -> None:
    try:
        cache.set(key, value, seconds)
    except (RedisError, OSError):
        pass


def latest_beta_apk_url() -> str:
    """Where "Download for Android" points right now. Publishing a new
    release with an APK attached is all it takes to move the website's
    link: checked at most every 10 minutes. A pinned settings.BETA_APK_URL
    wins; if GitHub can't be read, the last link it gave us is used, then
    the built-in fallback."""
    if settings.BETA_APK_URL:
        return settings.BETA_APK_URL
    cached = _cache_get(BETA_APK_CACHE_KEY)
    if cached:
        return cached
    url = _newest_release_apk()
    if url:
        _cache_set(BETA_APK_LAST_GOOD_KEY, url, BETA_APK_LAST_GOOD_SECONDS)
    else:
        url = _cache_get(BETA_APK_LAST_GOOD_KEY) or settings.BETA_APK_FALLBACK_URL
    _cache_set(BETA_APK_CACHE_KEY, url, BETA_APK_CACHE_SECONDS)
    return url


def download_beta(request):
    """One stable link for "Download for Android": always the newest beta
    APK published on GitHub (see latest_beta_apk_url)."""
    return redirect(latest_beta_apk_url())


@cache_control(max_age=86400, public=True)
def robots_txt(request):
    lines = [
        "User-agent: *",
        "Disallow: /admin/",
        "Disallow: /api/",
        f"Sitemap: {request.build_absolute_uri(reverse('sitemap'))}",
    ]
    return HttpResponse("\n".join(lines) + "\n", content_type="text/plain")


@cache_control(max_age=86400, public=True)
def sitemap_xml(request):
    urls = [request.build_absolute_uri(reverse(name)) for name in ("marketing-home", "privacy-policy", "terms-of-service")]
    body = "".join(f"<url><loc>{u}</loc></url>" for u in urls)
    xml = f'<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{body}</urlset>'
    return HttpResponse(xml, content_type="application/xml")


def favicon(request):
    """Browsers and crawlers ask for /favicon.ico whatever the page says."""
    return redirect(static("core/site/favicon.ico"), permanent=True)


@csp_override(SITE_CSP)
def privacy_policy_page(request):
    """A real, public URL for the Privacy Policy — 2026-09-14, owner
    request: Play Console's Store Listing requires one (a validated field,
    not optional), and this document previously only existed as an in-app
    Flutter screen with no URL at all. See apps.core.legal_content's own
    docstring for why this is a content duplicate, not a shared source of
    truth, with the Flutter version."""
    return render(
        request,
        "core/legal_document.html",
        {
            "title": "Privacy Policy",
            "last_updated": legal_content.PRIVACY_POLICY_LAST_UPDATED,
            "intro": legal_content.PRIVACY_POLICY_INTRO,
            "sections": legal_content.PRIVACY_POLICY_SECTIONS,
        },
    )


@csp_override(SITE_CSP)
def terms_of_service_page(request):
    """Same reasoning as privacy_policy_page above — App Store Connect
    also asks for this as a URL, not just an in-app screen."""
    return render(
        request,
        "core/legal_document.html",
        {
            "title": "Terms of Service",
            "last_updated": legal_content.TERMS_OF_SERVICE_LAST_UPDATED,
            "intro": legal_content.TERMS_OF_SERVICE_INTRO,
            "sections": legal_content.TERMS_OF_SERVICE_SECTIONS,
        },
    )


# Render's free web-service plan has no background-worker or cron concept
# at all (see RENDER_STAGING.md §6) — this repo's real scheduled work is
# already three plain, race-safe Django management commands
# (scripts/crontab.example runs them via a real crontab on any machine that
# has one). This just makes the same three commands reachable over HTTP,
# gated by a long random shared-secret header, so a free external cron
# service (e.g. cron-job.org) can trigger them on staging instead of a real
# crontab, which the free plan can't run.
#
# Staging only. Production gets the real crontab — an HTTP endpoint that
# mutates instructor/pamphlet/account state on any correctly-tokened
# request is an availability and security liability under real load.
TRIGGERABLE_COMMANDS = {
    "process-instructor-timeouts": "process_instructor_timeouts",
    "process-pamphlet-expiry": "process_pamphlet_expiry",
    "prune-stale-guest-accounts": "prune_stale_guest_accounts",
    # Not a cron job — an on-demand cleanup for the real @example.com rows
    # that live-testing a real deployment leaves behind (there's no Shell
    # tab on the free plan to delete them by hand — see "Create an admin
    # user" in RENDER_STAGING.md).
    "delete-test-accounts": "delete_test_accounts",
    # Not a cron job either — a one-off to populate the demo Notes content
    # (apps.notes.demo_notes) on a fresh staging database. Idempotent: safe
    # to trigger more than once, and it never overwrites a note staff wrote.
    "seed-demo-notes": "seed_demo_notes",
    # AI generation (2026-09-05) — this project's real replacement for a
    # Celery task queue, which it deliberately doesn't run (see
    # apps.ai.management.commands.generate_pending_artifacts's own
    # docstring). Point a cron-job.org schedule at this every few minutes.
    "generate-ai-artifacts": "generate_pending_artifacts",
    # OCR (2026-09-06) — every new paper/report submission now needs this
    # to run before its AI summary/chat can ever work; see
    # apps.papers.management.commands.process_pending_ocr's own docstring
    # for why this replaced the old manual, admin-only process_ocr action.
    "process-pending-ocr": "process_pending_ocr",
}


@csrf_exempt
@require_POST
def run_task(request, name):
    expected = os.environ.get("TASK_TRIGGER_TOKEN")
    received = request.headers.get("X-Task-Token")
    if not expected or not received or not hmac.compare_digest(received, expected):
        return HttpResponseForbidden()
    command = TRIGGERABLE_COMMANDS.get(name)
    if command is None:
        return JsonResponse({"error": "unknown task"}, status=404)
    call_command(command)
    return JsonResponse({"ran": command})
