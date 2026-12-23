"""
Shared settings for every environment. dev.py / prod.py layer on top.
"""

import logging
from datetime import timedelta
from pathlib import Path

import environ
import sentry_sdk
from botocore.config import Config as BotoConfig
from sentry_sdk.integrations.django import DjangoIntegration
from sentry_sdk.integrations.logging import LoggingIntegration

BASE_DIR = Path(__file__).resolve().parent.parent.parent

env = environ.Env()
environ.Env.read_env(BASE_DIR / ".env")

SECRET_KEY = env("DJANGO_SECRET_KEY", default="dev-secret-key-change-me-please-at-least-32-bytes-long")
DEBUG = env.bool("DJANGO_DEBUG", default=False)
ALLOWED_HOSTS = env.list("DJANGO_ALLOWED_HOSTS", default=[])

# No-ops when SENTRY_DSN is unset (sentry-sdk's own documented behavior),
# so a fresh clone with no Sentry project still works out of the box —
# same fallback pattern as DATABASE_URL/REDIS_URL/AWS_* above and below.
# Real project created 2026-09-13 (release-roadmap P0) — DSN set via env,
# never hardcoded here even though a DSN isn't a secret in the same sense
# an API key is (it only permits *sending* events, not reading data).
sentry_sdk.init(
    dsn=env("SENTRY_DSN", default=None),
    # sentry-sdk 3 no longer turns logger.error calls into Sentry issues by
    # default (2.x did); event_level keeps them as issues, so they still
    # alert. level=INFO forwards INFO+ records as Sentry logs, which 2.x
    # did via enable_logs=True (that option no longer exists in 3.x).
    integrations=[
        DjangoIntegration(),
        LoggingIntegration(level=logging.INFO, event_level=logging.ERROR),
    ],
    environment="development" if DEBUG else "production",
    # Errors are always captured regardless of this — this is the *trace*
    # sample rate for performance monitoring, kept low since this isn't a
    # latency-critical service and a low-traffic beta doesn't need every
    # request traced to get useful signal. Sentry's own onboarding
    # snippet (2026-09-13) defaults this to 1.0 — deliberately NOT
    # adopted here, same "low-traffic beta doesn't need every request"
    # reasoning as the value already chosen.
    traces_sample_rate=0.1,
    # Sentry's own onboarding snippet defaults this to True — deliberately
    # kept False here too: this project has its own established PII-
    # redaction discipline elsewhere (see the admin's own PII-redaction
    # work), and sending every user's IP/request headers to a third party
    # by default would quietly undo that, not just leave a gap unfilled.
    # sentry-sdk 3 replaced send_default_pii with data_collection, and its
    # defaults now collect user identity and cookies, so turn those off
    # explicitly (plus request/response bodies, which can carry exam answers
    # and profile edits). Headers and query params keep the SDK's
    # denylist, which scrubs auth/token/password-like keys.
    data_collection={
        "user_info": False,
        "cookies": {"mode": "off"},
        "http_bodies": [],
    },
    # Continuous profiling (profile_session_sample_rate/profile_lifecycle
    # in Sentry's onboarding snippet) deliberately NOT enabled — real,
    # measurable overhead on top of tracing, and nothing about this app's
    # actual traffic today indicates a need for it; revisit if a real
    # performance question comes up, not preemptively.
    #
    # Real live incident (2026-10-19): sentry-sdk's default is `[".*"]`
    # (every outgoing HTTP call, from any auto-instrumented library, gets
    # `sentry-trace`/`baggage` headers injected for distributed tracing) —
    # including boto3's own S3 calls, since sentry-sdk auto-enables its
    # Boto3Integration whenever boto3 is importable. Those two headers
    # end up inside botocore's own SigV4 `SignedHeaders`, but Supabase
    # Storage's gateway recomputes the signature from what actually hits
    # the wire and gets `SignatureDoesNotMatch` — every direct storage
    # write (paper uploads, avatars) failed this way, confirmed live via
    # botocore's own wire-level debug logging (temporarily enabled to
    # catch this, see the "botocore_debug" LOGGING handler below). This
    # app has no other first-party service to maintain trace continuity
    # with, so there is no real request that benefits from propagating
    # these headers anywhere — restricting to "nothing" closes this whole
    # class of bug (any future auto-instrumented outgoing call, not just
    # S3) rather than special-casing the Supabase domain.
    trace_propagation_targets=[],
)

# Django's own, second, independent error-visibility channel (2026-09-13,
# release-roadmap P0: "a paying user's failed payment should page someone,
# not wait for them to complain") — SENTRY_DSN above is the primary one,
# but this needs no third-party account at all: when DEBUG=False, Django's
# own AdminEmailHandler emails everyone in ADMINS on every unhandled
# exception, using whatever EMAIL_BACKEND is already configured. A no-op
# until two things are both real: EMAIL_BACKEND (still Django's console
# backend — see the "Real email provider" item elsewhere) and this env
# var — same "safe when unset" posture as SENTRY_DSN/GEMINI_API_KEY/etc.,
# not a crash risk to leave unset on a fresh clone.
#
# DJANGO_ADMIN_EMAILS: comma-separated addresses, e.g.
# "owner@example.com,oncall@example.com" — no name field, since Django's
# AdminEmailHandler only ever uses the email half of each (name, email)
# pair in its own message body anyway.
ADMINS = [(email, email) for email in env.list("DJANGO_ADMIN_EMAILS", default=[])]

# Third error-visibility channel, real incident (2026-10-19): staging has
# neither DJANGO_ADMIN_EMAILS set (ADMINS is empty there) nor SENTRY_DSN
# wired into render.yaml for that service — so every unhandled 500 (a
# real paper-submission crash, this time) left zero trace anywhere.
# Django's own default LOGGING config gates its "console" handler behind
# require_debug_true, so with DEBUG=False (correct for a public server)
# nothing reaches stdout either — the other two channels above both
# silently no-op in exactly the environment that needs them most. This
# redefines just that one handler, dropping the debug-only filter, so
# django.request's ERROR-level logging (every unhandled view exception)
# always reaches Render's own log stream — independent of whether ADMINS
# or SENTRY_DSN are ever configured for a given environment.
LOGGING = {
    "version": 1,
    "disable_existing_loggers": False,
    # Re-declared, not inherited — a logger's handler references (below)
    # must resolve against handlers defined in *this* dictConfig call, not
    # ones from Django's own earlier DEFAULT_LOGGING pass, confirmed live
    # (dictConfig raised "Unable to configure logger 'django'" pointing at
    # "mail_admins" until this was added here too).
    "filters": {
        "require_debug_false": {"()": "django.utils.log.RequireDebugFalse"},
    },
    "handlers": {
        "console": {
            "level": "ERROR",
            "class": "logging.StreamHandler",
        },
        "mail_admins": {
            "level": "ERROR",
            "filters": ["require_debug_false"],
            "class": "django.utils.log.AdminEmailHandler",
        },
    },
    # Redefining the "console" handler above is not enough on its own —
    # dictConfig only relinks a logger to a same-named handler if that
    # logger is also listed here (confirmed live: without this, "django"
    # kept pointing at Django's original DEFAULT_LOGGING handler object,
    # filter and all). Mirrors Django's own default handler list for
    # "django" (["console", "mail_admins"]) so AdminEmailHandler still
    # fires wherever ADMINS is actually set — this only removes the
    # debug-only filter, it doesn't replace that channel.
    "loggers": {
        "django": {
            "handlers": ["console", "mail_admins"],
            "level": "INFO",
        },
    },
}

INSTALLED_APPS = [
    "unfold",  # must precede django.contrib.admin to override its templates
    "django.contrib.admin",
    "django.contrib.auth",
    "django.contrib.contenttypes",
    "django.contrib.sessions",
    "django.contrib.messages",
    "django.contrib.staticfiles",
    "django.contrib.humanize",
    "rest_framework",
    "rest_framework_simplejwt",
    "rest_framework_simplejwt.token_blacklist",
    "corsheaders",
    "django_filters",
    "django_extensions",
    "drf_spectacular",
    "apps.core",
    "apps.accounts",
    "apps.papers",
    "apps.instructors",
    "apps.credits",
    "apps.payments",
    "apps.pamphlets",
    "apps.admin_queue",
    "apps.notes",
    "apps.forum",
    "apps.quizzes",
    "apps.notifications",
    "apps.ai",
    "apps.promotions",
    "apps.xp",
]

MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "corsheaders.middleware.CorsMiddleware",
    "django.contrib.sessions.middleware.SessionMiddleware",
    "django.middleware.common.CommonMiddleware",
    "django.middleware.csrf.CsrfViewMiddleware",
    "django.contrib.auth.middleware.AuthenticationMiddleware",
    "django.contrib.messages.middleware.MessageMiddleware",
    "django.middleware.clickjacking.XFrameOptionsMiddleware",
    # Sends a Content-Security-Policy only where a view sets one (the public
    # website and legal pages, see apps.core.views.SITE_CSP); SECURE_CSP
    # below stays empty so the admin and the API are unaffected.
    "django.middleware.csp.ContentSecurityPolicyMiddleware",
]
SECURE_CSP = {}

ROOT_URLCONF = "config.urls"

TEMPLATES = [
    {
        "BACKEND": "django.template.backends.django.DjangoTemplates",
        # DIRS is checked before any app's own templates/ dir (including
        # unfold's), so this is where project-level admin template
        # overrides like templates/admin/index.html take effect.
        "DIRS": [BASE_DIR / "templates"],
        "APP_DIRS": True,
        "OPTIONS": {
            "context_processors": [
                "django.template.context_processors.request",
                "django.contrib.auth.context_processors.auth",
                "django.contrib.messages.context_processors.messages",
                # {{ csp_nonce }} for the website's own inline scripts.
                "django.template.context_processors.csp",
            ],
        },
    },
]

WSGI_APPLICATION = "config.wsgi.application"

DATABASES = {"default": env.db("DATABASE_URL", default="postgres://postgres@localhost:5432/spekooh")}

# Local Redis by default so a fresh clone with no managed Redis still
# works out of the box (mirrors DATABASE_URL's own fallback). Backs DRF's
# throttle classes (see the guest-mint rate limit below) and is the
# obvious place to move any future hot-path counter (e.g. the daily
# free-view count) if that ever needs to stop being a live COUNT query.
CACHES = {"default": env.cache("REDIS_URL", default="rediscache://localhost:6379/0")}

# The website's "Download for Android" button (GET /download/) follows the
# newest GitHub release that has an .apk attached, so publishing a new beta
# build updates the site by itself (see apps.core.views.latest_beta_apk_url).
# BETA_APK_URL, if set, pins one specific APK instead (e.g. to hold back a
# bad build). BETA_APK_FALLBACK_URL is used only if GitHub can't be reached
# and nothing has been cached yet.
BETA_APK_URL = env("BETA_APK_URL", default="")
BETA_APK_RELEASES_API = "https://api.github.com/repos/Stores237/spekooh/releases?per_page=20"
BETA_APK_RELEASES_PAGE = "https://github.com/Stores237/spekooh/releases"
BETA_APK_FALLBACK_URL = (
    "https://github.com/Stores237/spekooh/releases/download/beta-1.0.0-build7/spekooh-beta-1.0.0-build7.apk"
)

AUTH_USER_MODEL = "accounts.User"

# Without this, Django falls back to its hardcoded default
# "/accounts/profile/" after a login that has no `next` param (e.g. a
# direct visit to /admin/login/ rather than being redirected there from
# /admin/) — a route that doesn't exist anywhere in this URLconf, so it
# 404s and looks like the app is broken rather than just landing you back
# on the admin dashboard.
LOGIN_REDIRECT_URL = "/admin/"

AUTH_PASSWORD_VALIDATORS = [
    {"NAME": "django.contrib.auth.password_validation.UserAttributeSimilarityValidator"},
    {"NAME": "django.contrib.auth.password_validation.MinimumLengthValidator"},
    {"NAME": "django.contrib.auth.password_validation.CommonPasswordValidator"},
    {"NAME": "django.contrib.auth.password_validation.NumericPasswordValidator"},
]

LANGUAGE_CODE = "en-us"
TIME_ZONE = "UTC"
USE_I18N = True
USE_TZ = True

STATIC_URL = "static/"
DEFAULT_AUTO_FIELD = "django.db.models.BigAutoField"

# Local disk storage stays the default so a fresh clone with no Supabase
# credentials still works out of the box (mirrors DATABASE_URL's fallback
# to local Postgres). Set AWS_STORAGE_BUCKET_NAME (+ the other AWS_* vars
# below) to switch to real Supabase Storage — no model change either way,
# PaperSubmission.uploaded_file stays a plain FileField.
MEDIA_URL = "/media/"
MEDIA_ROOT = BASE_DIR / "media"
FILE_UPLOAD_MAX_MEMORY_SIZE = 20 * 1024 * 1024  # 20MB, matches the app's stated upload limit

_aws_bucket = env("AWS_STORAGE_BUCKET_NAME", default=None)
STORAGES = {
    "default": (
        {
            "BACKEND": "storages.backends.s3.S3Storage",
            "OPTIONS": {
                "access_key": env("AWS_ACCESS_KEY_ID", default=None),
                "secret_key": env("AWS_SECRET_ACCESS_KEY", default=None),
                "bucket_name": _aws_bucket,
                "endpoint_url": env("AWS_S3_ENDPOINT_URL", default=None),
                "region_name": env("AWS_S3_REGION_NAME", default=None),
                # Bucket is private (Supabase Storage default) — every
                # file_url is a freshly signed, expiring link, not a static
                # public path. 3600s matches django-storages' own default;
                # generated fresh per API response, not cached, so this
                # only needs to outlive the time between the response and
                # the user actually opening the file.
                "querystring_auth": True,
                "querystring_expire": 3600,
                "default_acl": None,
                # Real live failure (2026-10-19): every paper/report
                # submission 500'd on staging with
                # "botocore.exceptions.ClientError: An error occurred ()
                # when calling the PutObject operation:" — an empty error
                # code and message, which is what botocore produces when
                # it can't parse the response as a real S3 error body.
                # Root cause: recent botocore (pinned 1.43.98 here)
                # defaults to streaming S3 uploads with an "aws-chunked"
                # trailer-checksum envelope; Supabase Storage's S3-
                # compatible gateway doesn't handle that framing and
                # returns something that isn't valid S3 XML. "when_required"
                # matches pre-default-checksum botocore behavior — only
                # sends/validates a checksum when the operation actually
                # requires one, which PutObject doesn't. Real AWS S3 still
                # works identically either way, so this isn't a
                # Supabase-only special case to maintain.
                #
                # signature_version lives HERE, not as its own top-level
                # OPTIONS key (where it used to be) — real regression found
                # live immediately after shipping the checksum fix above:
                # django-storages' S3Storage only builds its own
                # Config(signature_version=...) when self.client_config is
                # None (see storages/backends/s3.py), so setting
                # client_config explicitly silently discarded the separate
                # "signature_version": "s3v4" key, and presigned URLs
                # started coming back in legacy SigV2 query-auth form
                # (AWSAccessKeyId=.../Signature=...) instead of SigV4 —
                # Supabase's gateway rejected every one with a 403 "Missing
                # signature". One Config object, one source of truth.
                "client_config": BotoConfig(
                    signature_version="s3v4",
                    request_checksum_calculation="when_required",
                    response_checksum_validation="when_required",
                ),
            },
        }
        if _aws_bucket
        else {"BACKEND": "django.core.files.storage.FileSystemStorage"}
    ),
    "staticfiles": {
        "BACKEND": "django.contrib.staticfiles.storage.StaticFilesStorage",
    },
}

REST_FRAMEWORK = {
    "DEFAULT_AUTHENTICATION_CLASSES": (
        "rest_framework_simplejwt.authentication.JWTAuthentication",
    ),
    "DEFAULT_PERMISSION_CLASSES": ("rest_framework.permissions.IsAuthenticated",),
    "DEFAULT_FILTER_BACKENDS": ("django_filters.rest_framework.DjangoFilterBackend",),
    "DEFAULT_SCHEMA_CLASS": "drf_spectacular.openapi.AutoSchema",
    # Backed by CACHES["default"] (Redis) above — DRF's throttles use
    # whatever the default cache is automatically, no extra wiring.
    "DEFAULT_THROTTLE_RATES": {
        # Per-IP. A real contributor mints one guest per submission
        # attempt; 10/hour is generous for retries but stops scripted
        # spam from creating unlimited real accounts.
        "guest_mint": "10/hour",
        # Security hardening (2026-09-02): login and registration had no
        # rate limit at all — LoginView/RegisterView declared no
        # throttle_classes, and DEFAULT_THROTTLE_RATES alone does nothing
        # without a view opting in. Left credential-stuffing/brute-force
        # against login, and spam account creation against registration,
        # completely unthrottled. Per-IP, same mechanism as guest_mint —
        # generous enough that a real user mistyping a password or retrying
        # a signup isn't affected, tight enough to slow a script down hard.
        "login": "20/hour",
        "register": "10/hour",
        # Per-IP. A real user retrying a typo'd email is rare; a script
        # probing which emails are registered is the thing this stops.
        "password_reset_request": "5/hour",
        # Deliberately looser than the request scope — a real user re-typing
        # a 6-digit code has several legitimate retries; PasswordResetCode's
        # own attempts-cap (5) is what actually stops brute-forcing one code.
        "password_reset_confirm": "20/hour",
        "email_verification_confirm": "20/hour",
        # Per-user (authenticated), not per-IP — a real user asking for a
        # fresh code a couple times while typing is normal; unlimited resends
        # would just be a way to spam their own inbox.
        "email_verification_resend": "5/hour",
        # Per-user (authenticated). A person accepts the Terms once; the rest
        # is retries after a failed save, so this is generous, and stops a
        # buggy or scripted client from hammering the endpoint.
        "terms_accept": "30/hour",
        # Per-IP, public and cheap (one boolean); the app reads it a few
        # times per session, so this is generous and only stops a script.
        "feature_status": "300/hour",
        # Per-IP, same reasoning as password_reset_request/confirm — the
        # unauthenticated recovery path, so the same enumeration concern
        # applies here that doesn't apply to the authenticated pair above.
        "email_verification_request_by_email": "5/hour",
        "email_verification_confirm_by_email": "20/hour",
        # Per-user (authenticated) — same reasoning as email_verification_resend:
        # a few legitimate retries are normal, unlimited requests would just
        # spam the account's own phone (and burn real Twilio Verify sends).
        "phone_verification_request": "5/hour",
        # Deliberately looser than the request scope, same reasoning as
        # password_reset_confirm/email_verification_confirm — Twilio Verify's
        # own attempt-limiting (5 wrong tries expires the code) is what
        # actually stops brute-forcing one code, not this.
        "phone_verification_confirm": "20/hour",
    },
}

# Security hardening (2026-09-02): explicitly pinning simplejwt's own
# unconfigured defaults (5-minute access, 1-day refresh) so a future
# library upgrade can't silently change real session behavior — the
# lifetimes below are unchanged from what was already in effect. The real
# addition is rotation + blacklisting: without it, one refresh token stays
# valid, unrevocable, for its full lifetime even if it leaks — a client
# could keep minting fresh access tokens from a stolen refresh token
# indefinitely, and there was no way to invalidate it short of rotating
# DJANGO_SECRET_KEY (which would log out every user, not just the
# compromised one). With rotation on, every refresh both issues a new
# refresh token AND blacklists the one just used — a legitimate client
# that keeps refreshing stays logged in seamlessly (app/lib/data/
# auth_session.dart's refreshAccessToken() now persists the rotated
# token), but a stolen refresh token becomes a single-use item: the moment
# either the real client or the attacker uses it, the other's copy is
# blacklisted on the next attempt — turning "permanently valid until it
# expires" into "detectably invalidated on reuse."
SIMPLE_JWT = {
    "ACCESS_TOKEN_LIFETIME": timedelta(minutes=5),
    "REFRESH_TOKEN_LIFETIME": timedelta(days=1),
    "ROTATE_REFRESH_TOKENS": True,
    "BLACKLIST_AFTER_ROTATION": True,
}

SPECTACULAR_SETTINGS = {
    "TITLE": "Spekooh API",
    "DESCRIPTION": "Past-paper marketplace, instructor marking, credits, and pamphlet escrow.",
    "VERSION": "1.0.0",
}

CORS_ALLOW_ALL_ORIGINS = True

# QR pamphlet-pickup token signing (django.core.signing).
QR_SIGNING_SALT = env("QR_SIGNING_SALT", default="spekooh-pamphlet-qr")

# Password-reset codes (and anything else transactional) send from this
# address. dev.py points EMAIL_BACKEND at the console — no real provider is
# wired up yet, see TODOS.md's "Owner action items" for what prod needs
# (an EMAIL_HOST/API-key-based backend, e.g. SendGrid/SES/Postmark).
DEFAULT_FROM_EMAIL = env("DEFAULT_FROM_EMAIL", default="no-reply@spekooh.app")

# Left at Django's real default (SMTP) so actual production fails loudly if
# it's ever run with no real provider configured, rather than silently
# discarding emails. dev.py overrides this to the console backend directly
# (not via env — it's the file that's guaranteed to have no real provider).
# Found live (2026-08-31): staging had neither dev.py's override nor a real
# EMAIL_HOST, so registration's send_mail crashed every single signup with
# an unhandled ConnectionRefusedError (localhost:25 refused) — a real 500,
# reproduced locally against config.settings.prod before this existed.
# RENDER_STAGING.md sets EMAIL_BACKEND=...console.EmailBackend via env for
# the staging service specifically, so its registrations work (logged, not
# delivered) without pretending it has a real provider it doesn't have.
EMAIL_BACKEND = env("EMAIL_BACKEND", default="django.core.mail.backends.smtp.EmailBackend")

# Django's SMTP backend reads these directly off settings, not off its own
# env — left unset until now, so setting EMAIL_BACKEND to the real SMTP
# backend (its own default, above) with no real provider configured landed
# on Django's global defaults (localhost:25, no auth), which is exactly
# what produced the ConnectionRefusedError this file's own comment above
# describes. Wired to env now so a real transactional-email provider (e.g.
# SendGrid/SES/Postmark's SMTP relay) is actually reachable once one
# exists — still safe on a fresh clone: EMAIL_BACKEND stays the console
# backend there (dev.py) or gets set to it explicitly (RENDER_STAGING.md),
# so none of these are read in either case today.
#
# Confirmed (2026-09-13, Django 6.1.1 installed here): defining any of
# these five explicitly triggers a real RemovedInDjango70Warning ("Migrate
# to MAILERS") — Django's newer dict-based settings.MAILERS config is the
# eventual replacement. Not adopted here: existing tests (apps/core/tests.py)
# and dev.py already depend on the legacy EMAIL_BACKEND setting directly
# (pytest-django itself overrides it this way for every test), and these
# settings aren't actually removed until Django 7.0 — migrating the whole
# codebase's email config is a real, separate piece of work, not a
# byproduct of wiring production's connection details.
EMAIL_HOST = env("EMAIL_HOST", default="localhost")
EMAIL_PORT = env.int("EMAIL_PORT", default=25)
EMAIL_HOST_USER = env("EMAIL_HOST_USER", default="")
EMAIL_HOST_PASSWORD = env("EMAIL_HOST_PASSWORD", default="")
EMAIL_USE_TLS = env.bool("EMAIL_USE_TLS", default=True)

# Twilio (2026-09-14, owner request: SMS phone verification + SMS
# notifications) — raw REST calls via apps.core.sms, same convention as
# apps.ai.providers (Gemini/Groq) rather than the official SDK, so no new
# heavy dependency. All four unset by default, same no-op-safely posture
# as SENTRY_DSN/REDIS_URL/GEMINI_API_KEY above: apps.core.sms raises
# SMSUnavailable (caught, not a crash) rather than failing on import.
#
# TWILIO_API_KEY_SID/SECRET (not the Account Auth Token) are what's
# actually used for request auth — Twilio's REST API accepts an API Key
# SID as the Basic Auth username and its Secret as the password, scoped to
# TWILIO_ACCOUNT_SID in the request path/URL, same privilege as the Auth
# Token itself. Confirmed live: real calls (account info, balance, a real
# Verify Service creation) authenticated successfully this way.
TWILIO_ACCOUNT_SID = env("TWILIO_ACCOUNT_SID", default=None)
TWILIO_API_KEY_SID = env("TWILIO_API_KEY_SID", default=None)
TWILIO_API_KEY_SECRET = env("TWILIO_API_KEY_SECRET", default=None)
# A Twilio Verify Service handles OTP generation/expiry/attempt-limiting
# itself (no local code-storage model needed, unlike EmailVerificationCode)
# and — confirmed live, 2026-09-14 — doesn't require a purchased phone
# number even on a $0-balance Trial account. Real service created this
# session: "Spekooh" (see apps.core.sms for how it's used).
TWILIO_VERIFY_SERVICE_SID = env("TWILIO_VERIFY_SERVICE_SID", default=None)
# Separate requirement from Verify above: a plain SMS (notifications, not
# OTP) needs a real purchased Twilio phone number or Messaging Service —
# confirmed live, 2026-09-14: this Twilio account has neither yet (Trial,
# $0 balance, buying a number needs real funds/a card — an owner action
# item, same category as Render's billing/Supabase's S3 keys). Unset here
# until one exists; apps.notifications.services.notify(sms=True) no-ops
# safely (SMSUnavailable, caught) rather than crashing until it is.
TWILIO_MESSAGING_FROM_NUMBER = env("TWILIO_MESSAGING_FROM_NUMBER", default=None)

# Supabase Edge Function that verifies a registration email's domain has
# real MX records (see supabase/functions/verify-email-domain) — both unset
# by default, same no-op-safely pattern as SENTRY_DSN/REDIS_URL above: a
# fresh clone with no Supabase edge function deployed just skips the check
# (see apps.accounts.services.email_domain_is_verifiable) rather than
# failing to start or blocking every registration.
SUPABASE_EDGE_FUNCTION_BASE_URL = env("SUPABASE_EDGE_FUNCTION_BASE_URL", default=None)
EMAIL_VERIFY_SHARED_SECRET = env("EMAIL_VERIFY_SHARED_SECRET", default=None)

# Owner switch: once flipped True, a registered (non-guest) account with an
# unconfirmed email is refused at login (EmailTokenObtainPairSerializer).
# Defaults False — WITH NO REAL EMAIL PROVIDER WIRED UP YET (see
# DEFAULT_FROM_EMAIL's comment above), flipping this on would strand every
# real signup with no way to ever receive their code. Flip it once that's
# actually fixed. Registration itself is never gated by this — a brand
# new account still gets tokens immediately so EmailVerificationSheet can
# confirm it in the same session; this only affects *later* logins.
REQUIRE_EMAIL_VERIFICATION = env.bool("REQUIRE_EMAIL_VERIFICATION", default=False)

# Instructor webhook HMAC replay-protection window.
INSTRUCTOR_WEBHOOK_MAX_SKEW_SECONDS = env.int("INSTRUCTOR_WEBHOOK_MAX_SKEW_SECONDS", default=300)

# Outbound half of the same contract (see apps.instructors.outbound) — the
# partner platform's own inbound webhook URL, and which PartnerCredential row
# to sign outbound pushes with. Empty URL means outbound delivery is a no-op
# (route_next_instructor still works locally; the partner just never gets
# pushed a notification), so this is safe to leave unset in dev/CI.
INSTRUCTOR_PARTNER_WEBHOOK_URL = env("INSTRUCTOR_PARTNER_WEBHOOK_URL", default="")
INSTRUCTOR_PARTNER_ID = env("INSTRUCTOR_PARTNER_ID", default="s-learn")

# django-unfold admin theme — brand palette ported 1:1 from tokens/colors.css
# (the same tokens the Flutter app's design system uses). The 50/900/950
# extremes and a few mid-ramp steps aren't literal token values (the token
# file only defines ~6 gold and ~4 ink/neutral anchors, not an 11-step
# Tailwind ramp) — they're interpolated between the real anchors below, not
# fabricated from nothing. SITE_ICON is the 2026-12-23 logo mark (rounded,
# transparent corners) shown beside the "Spekooh Admin" text header; the
# favicon is the same one the public site uses.
UNFOLD = {
    "SITE_TITLE": "Spekooh Admin",
    "SITE_HEADER": "Spekooh Admin",
    "SITE_SUBHEADER": "Review and operations",
    "DASHBOARD_CALLBACK": "apps.core.admin_dashboard.dashboard_callback",
    "SITE_SYMBOL": "school",  # fallback only; SITE_ICON wins when set
    "SITE_ICON": lambda request: f"/{STATIC_URL}core/admin-icon.png",
    "SITE_FAVICONS": [
        {
            "rel": "icon",
            "sizes": "128x128",
            "type": "image/png",
            "href": lambda request: f"/{STATIC_URL}core/site/spekooh-icon-128.png",
        },
    ],
    "SHOW_HISTORY": True,
    "SHOW_VIEW_ON_SITE": True,
    "BORDER_RADIUS": "0.75rem",
    "SHOW_BACK_BUTTON": True,
    # Menu, names, icons and categories: apps/core/admin_catalog.py.
    "SIDEBAR": {
        "show_search": True,
        "show_all_applications": False,
        "navigation": "apps.core.admin_catalog.sidebar",
    },
    "SITE_VIEWS": [
        ("insights/<slug:section>/", "insights", "apps.core.admin_insights.InsightsView"),
        ("team/", "team", "apps.core.admin_team.TeamChartView"),
    ],
    "STYLES": [
        lambda request: f"/{STATIC_URL}core/admin-theme.css",
    ],
    "COLORS": {
        "base": {
            "50": "#F7F4EE",  # surface-bg
            "100": "#F0EAD9",  # interpolated
            "200": "#EAE2D2",  # border-subtle
            "300": "#D9CDB5",  # interpolated
            "400": "#C2B294",  # interpolated
            "500": "#9C9184",  # text-tertiary
            "600": "#6B6155",  # text-secondary
            "700": "#4A3418",  # ink-700
            "800": "#362610",  # ink-800
            "900": "#241A08",  # ink-900
            "950": "#180F04",  # interpolated, darker than ink-900 for dark-mode bg
        },
        "primary": {
            "50": "#FBF3E1",  # gold-50
            "100": "#F6E7C7",  # interpolated
            "200": "#EFCD83",  # gold-200
            "300": "#E8BC56",  # interpolated
            "400": "#E2A52A",  # gold-400
            "500": "#C8881C",  # gold-500
            "600": "#A8721A",  # gold-600
            "700": "#835611",  # gold-700
            "800": "#6B460E",  # interpolated
            "900": "#53370B",  # interpolated
            "950": "#3A2607",  # interpolated
        },
    },
}

# AI features (2026-09-05) — Lane A only so far (batch generation against
# Spekooh's own content; see apps/ai/models.py). No student-typed text is
# ever sent to Gemini — see apps/ai/prompts/summarise.py's own note on
# why that split is deliberate, not incidental.
#
# Same no-op-safely-when-unconfigured posture as SENTRY_DSN/REDIS_URL/
# AWS_* above: a fresh clone with no GEMINI_API_KEY set doesn't crash —
# generate_pending_artifacts just fails each row with a clear
# "not configured" error (apps.ai.providers.gemini.GeminiProvider) instead
# of a confusing HTTP exception, and AI_ENABLED=False turns the whole
# feature off outright without touching any of the above.
AI_ENABLED = env.bool("AI_ENABLED", default=True)
GEMINI_API_KEY = env("GEMINI_API_KEY", default=None)
AI_MODELS = {
    # Verify the current free-tier model roster before launch — these
    # rosters change often; see https://ai.google.dev/pricing. Real live
    # failure (2026-09-12): "gemini-2.5-flash" started 404ing on staging
    # with "no longer available to new users... use models/
    # gemini-3.6-flash" — caught via generate_pending_artifacts's own
    # per-artifact failure logging, not assumed.
    "gemini_primary": env("GEMINI_MODEL", default="gemini-3.6-flash"),
    # Groq's own model roster also changes often — see
    # https://console.groq.com/docs/models. Real live failure (2026-09-12,
    # same day as the Gemini one above): "llama-3.3-70b-versatile" started
    # 404ing on staging with "does not exist or you do not have access to
    # it" — caught via the new per-request logging added the same day
    # (apps.ai.views' logger.warning calls), not assumed. Confirmed via
    # Groq's own current docs: both llama-3.3-70b-versatile and
    # llama-3.1-8b-instant moved to Enterprise-only access; the generally
    # available production models are the openai/gpt-oss-* family.
    # gpt-oss-20b over -120b: cheaper and faster, and this is a free,
    # daily-quota-capped student chat feature where cost-per-message
    # directly limits how far GROQ_DAILY_BUDGET stretches.
    "groq_chat": env("GROQ_CHAT_MODEL", default="openai/gpt-oss-20b"),
}
# Bump this to invalidate every cached artifact at once (e.g. after a real
# prompt-quality improvement) — old rows stay valid until a new
# (source, kind, language, prompt_version) row generates lazily; no
# migration, no mass delete.
AI_PROMPT_VERSION = env.int("AI_PROMPT_VERSION", default=1)
# Below the real ~1,500/day Gemini Flash ceiling, deliberately, so a
# traffic spike doesn't have the account itself throttled by Google —
# generate_pending_artifacts just waits for tomorrow's reset instead.
GEMINI_DAILY_BUDGET = env.int("GEMINI_DAILY_BUDGET", default=1200)

# Lane B (2026-09-05): the Groq real-time student chatbot. A separate
# switch from AI_ENABLED — chat is a materially different cost/abuse
# profile from Lane A's cron-batch summaries (interactive, per-message,
# no queue to just stop draining), so it needs to be killable on its own
# without also taking summaries down.
AI_CHAT_ENABLED = env.bool("AI_CHAT_ENABLED", default=True)
GROQ_API_KEY = env("GROQ_API_KEY", default=None)
# Owner decision (resolved via AskUserQuestion): free for everyone with a
# daily per-user message quota, then an upgrade prompt pointing at the
# existing Subscription/Pro flow (apps.payments) — a Pro subscriber skips
# this cap entirely (see apps.ai.chat.views), same "give Pro real value"
# reasoning already covering ad-free + unlimited paper views.
AI_CHAT_DAILY_LIMIT = env.int("AI_CHAT_DAILY_LIMIT", default=15)
# A hard, provider-wide daily ceiling that even a Pro subscriber's
# unlimited-seeming chat is still subject to — the same defense-in-depth
# GEMINI_DAILY_BUDGET already provides for Lane A, against a runaway bug
# or abuse producing a surprise bill regardless of any one user's own cap.
GROQ_DAILY_BUDGET = env.int("GROQ_DAILY_BUDGET", default=500)
