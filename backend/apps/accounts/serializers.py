from django.conf import settings
from django.contrib.auth.password_validation import validate_password
from django.core.mail import send_mail
from django.db.models import F
from django.utils import timezone
from rest_framework import serializers
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer
from rest_framework_simplejwt.tokens import RefreshToken

from apps.payments.models import Subscription
from apps.payments.services import first_unlock_free_eligible, trial_days_remaining
from apps.xp.services import xp_balance

from . import services
from .models import AccountType, EmailVerificationCode, PasswordResetCode, User


class UserSerializer(serializers.ModelSerializer):
    trial_days_remaining = serializers.SerializerMethodField()
    first_unlock_free_eligible = serializers.SerializerMethodField()
    # Distinguishes "trial ended, never subscribed" from "trial ended, but
    # already paying" — the client needs this to decide whether a post-trial
    # upsell banner is honest to show at all (see LoggedInHomeScreen).
    is_plus_subscriber = serializers.SerializerMethodField()
    # Real XP economy (owner request, 2026-09-11) — see apps.xp.services.
    xp_balance = serializers.SerializerMethodField()
    # Which Terms version is current, and whether this account still has to
    # accept it (see services.needs_terms_acceptance): the app prompts on this.
    terms_version = serializers.SerializerMethodField()
    needs_terms_acceptance = serializers.SerializerMethodField()
    has_active_slot_bonus = serializers.SerializerMethodField()
    email_verified = serializers.SerializerMethodField()
    phone_verified = serializers.SerializerMethodField()
    avatar_url = serializers.SerializerMethodField()
    # Write-only upload target — PATCH /me/ with multipart form data,
    # field name "avatar", to set/replace it. Not access-gated like paper
    # files (see the model field's own comment): avatar_url just returns
    # the URL directly.
    avatar = serializers.ImageField(write_only=True, required=False)

    def validate_accent_colors(self, value):
        from .models import ACCENT_COLOR_KEYS

        if not isinstance(value, list) or len(value) > 2:
            raise serializers.ValidationError("Pick one colour, or two for a gradient.")
        if any(key not in ACCENT_COLOR_KEYS for key in value):
            raise serializers.ValidationError("Unknown colour.")
        if len(value) == 2 and value[0] == value[1]:
            return value[:1]
        return value

    class Meta:
        model = User
        fields = [
            "id",
            "email",
            "phone_number",
            "name",
            "account_type",
            "education_level",
            "region",
            "language_pref",
            "accent_colors",
            "created_at",
            "trial_days_remaining",
            "first_unlock_free_eligible",
            "is_plus_subscriber",
            "xp_balance",
            "terms_version",
            "needs_terms_acceptance",
            "has_active_slot_bonus",
            "referral_code",
            "email_verified",
            "phone_verified",
            "avatar",
            "avatar_url",
        ]
        read_only_fields = [
            "id",
            "account_type",
            "created_at",
            "trial_days_remaining",
            "first_unlock_free_eligible",
            "is_plus_subscriber",
            "xp_balance",
            "terms_version",
            "needs_terms_acceptance",
            "has_active_slot_bonus",
            "referral_code",
            "email_verified",
            "phone_verified",
            "avatar_url",
        ]

    def get_trial_days_remaining(self, obj) -> int:
        return trial_days_remaining(obj)

    def get_first_unlock_free_eligible(self, obj) -> bool:
        return first_unlock_free_eligible(obj)

    def get_xp_balance(self, obj) -> int:
        return xp_balance(obj)

    def get_terms_version(self, obj) -> str:
        return services.current_terms_version()

    def get_needs_terms_acceptance(self, obj) -> bool:
        return services.needs_terms_acceptance(obj)

    def get_has_active_slot_bonus(self, obj) -> bool:
        return obj.bonus_offline_slot_until is not None and obj.bonus_offline_slot_until > timezone.now()

    def get_is_plus_subscriber(self, obj) -> bool:
        return Subscription.objects.has_active(obj)

    def get_email_verified(self, obj) -> bool:
        return obj.email_verified_at is not None

    def get_phone_verified(self, obj) -> bool:
        return obj.phone_verified_at is not None

    def get_avatar_url(self, obj) -> str | None:
        if not obj.avatar:
            return None
        request = self.context.get("request")
        url = obj.avatar.url
        return request.build_absolute_uri(url) if request else url

    def update(self, instance, validated_data):
        # Edit-profile (PATCH /accounts/me/) lets a user change their email
        # freely — but email_verified_at was only ever set for the *old*
        # address. Without this, changing your email to one you don't
        # control would silently keep showing "verified", which is exactly
        # what email verification exists to prevent (see PR #41). Reset and
        # re-send, same real flow as at signup — not a new mechanism.
        email_changed = "email" in validated_data and (validated_data["email"] or None) != instance.email
        # Same reasoning as email above: a changed number shouldn't keep
        # showing "verified" for whoever's number it used to be. Unlike
        # email, deliberately does NOT auto-send a new code here — that
        # would spend a real Twilio Verify send on every profile save, not
        # just ones where the user actually wants to verify right away;
        # the client calls verify-phone/ explicitly instead (a natural
        # "add number -> tap verify" step, not a silent side effect of PATCH).
        phone_changed = "phone_number" in validated_data and (validated_data["phone_number"] or None) != instance.phone_number
        user = super().update(instance, validated_data)
        if email_changed:
            user.email_verified_at = None
            user.save(update_fields=["email_verified_at"])
            if user.email:
                services.send_verification_email(user)
        if phone_changed:
            user.phone_verified_at = None
            user.save(update_fields=["phone_verified_at"])
        return user


class TermsAcceptSerializer(serializers.Serializer):
    """The client sends back the version it showed, so an acceptance can never
    be recorded against text the user did not see (e.g. the Terms were bumped
    again while their dialog was open)."""

    version = serializers.CharField(max_length=20)

    def validate_version(self, value):
        if value != services.current_terms_version():
            raise serializers.ValidationError("These Terms were updated again. Reopen the app to see the latest version.")
        return value


class RegisterSerializer(serializers.ModelSerializer):
    password = serializers.CharField(write_only=True, validators=[validate_password])
    referral_code = serializers.CharField(write_only=True, required=False, allow_blank=True)
    # Regulatory: a registration without real, affirmative Terms/Privacy
    # consent is rejected outright — this isn't just a client-side nudge,
    # the server enforces it too. Recorded as `terms_accepted_at`, not
    # just accepted-or-not, so there's a real audit trail of when.
    terms_accepted = serializers.BooleanField(write_only=True)

    class Meta:
        model = User
        fields = [
            "email",
            "phone_number",
            "name",
            "password",
            "education_level",
            "region",
            "language_pref",
            "referral_code",
            "terms_accepted",
        ]

    def validate_email(self, value):
        if not services.email_domain_is_verifiable(value):
            raise serializers.ValidationError("That email domain doesn't appear to accept mail. Check for a typo.")
        return value

    def validate_referral_code(self, value):
        if not value:
            return value
        code = value.strip().upper()
        if not User.objects.filter(referral_code=code).exists():
            raise serializers.ValidationError("Referral code not found.")
        return code

    def validate_terms_accepted(self, value):
        if not value:
            raise serializers.ValidationError("You must accept the Terms of Service and Privacy Policy to register.")
        return value

    def create(self, validated_data):
        password = validated_data.pop("password")
        referral_code = validated_data.pop("referral_code", "")
        validated_data.pop("terms_accepted")
        referred_by = User.objects.filter(referral_code=referral_code).first() if referral_code else None
        user = User.objects.create_user(
            account_type=AccountType.REGISTERED,
            referred_by=referred_by,
            **validated_data,
        )
        user.set_password(password)
        user.save(update_fields=["password"])
        services.record_terms_acceptance(user)
        return user


class EmailTokenObtainPairSerializer(TokenObtainPairSerializer):
    """Adds the serialized user alongside the token pair on login."""

    def validate(self, attrs):
        data = super().validate(attrs)
        # settings.REQUIRE_EMAIL_VERIFICATION's own docstring covers why
        # this is a login-time gate, not a registration-time one: a brand
        # new account already got tokens at signup (so it can confirm in
        # that same session) — this only blocks a *later* login once that
        # session is gone and the code has expired.
        if (
            settings.REQUIRE_EMAIL_VERIFICATION
            and self.user.account_type == AccountType.REGISTERED
            and self.user.email_verified_at is None
        ):
            # A stable machine-readable key (not just a human sentence) so
            # the app can distinguish this from a plain wrong-password
            # rejection and offer a real "resend code" recovery instead of
            # a dead-end generic error.
            raise serializers.ValidationError({"code": ["email_not_verified"]})
        # Single-active-session enforcement (see services.revoke_other_
        # sessions's own docstring) -- deliberately only reached once the
        # email-verification gate above has already passed, so a rejected
        # login attempt never revokes the real owner's other sessions.
        services.revoke_other_sessions(self.user, keep_jti=RefreshToken(data["refresh"])["jti"])
        data["user"] = UserSerializer(self.user).data
        return data


def tokens_for_user(user: User) -> dict:
    refresh = RefreshToken.for_user(user)
    services.revoke_other_sessions(user, keep_jti=refresh["jti"])
    return {"refresh": str(refresh), "access": str(refresh.access_token)}


class PasswordResetRequestSerializer(serializers.Serializer):
    """Always succeeds from the caller's point of view regardless of
    whether the email matches a real, registered account — the view (not
    this serializer) is what decides whether to actually issue+email a
    code, so a script probing emails can't tell which ones exist."""

    email = serializers.EmailField()

    def issue_code_if_real_account(self):
        email = self.validated_data["email"].strip().lower()
        user = User.objects.filter(email__iexact=email, account_type=AccountType.REGISTERED).first()
        if user is None:
            return
        reset = PasswordResetCode.issue(user)
        send_mail(
            subject="Your Spekooh password reset code",
            message=(
                f"Your Spekooh password reset code is {reset.code}. "
                "It expires in 15 minutes. If you didn't request this, ignore this email."
            ),
            from_email=settings.DEFAULT_FROM_EMAIL,
            recipient_list=[email],
        )


class PasswordResetConfirmSerializer(serializers.Serializer):
    email = serializers.EmailField()
    code = serializers.CharField(max_length=6, min_length=6)
    new_password = serializers.CharField(write_only=True, validators=[validate_password])

    def validate(self, attrs):
        email = attrs["email"].strip().lower()
        user = User.objects.filter(email__iexact=email, account_type=AccountType.REGISTERED).first()
        # Deliberately the same error for "no such account" and "wrong
        # code" — distinguishing them would leak which emails are registered.
        generic_error = "That code is invalid or has expired."
        if user is None:
            raise serializers.ValidationError(generic_error)
        reset = (
            PasswordResetCode.objects.filter(user=user, used_at__isnull=True)
            .order_by("-created_at")
            .first()
        )
        if reset is None or not reset.is_usable:
            raise serializers.ValidationError(generic_error)
        if reset.code != attrs["code"]:
            PasswordResetCode.objects.filter(pk=reset.pk).update(attempts=F("attempts") + 1)
            raise serializers.ValidationError(generic_error)
        attrs["_user"] = user
        attrs["_reset"] = reset
        return attrs

    def save(self, **kwargs):
        user = self.validated_data["_user"]
        reset = self.validated_data["_reset"]
        user.set_password(self.validated_data["new_password"])
        user.save(update_fields=["password"])
        reset.used_at = timezone.now()
        reset.save(update_fields=["used_at"])
        # A real password reset revokes every existing session, not just
        # future logins -- if someone else had a live session on this
        # account, resetting the password is exactly the moment that
        # should boot them out too, not just block their next login
        # attempt. No keep_jti: this endpoint issues no token of its own,
        # the user logs in fresh afterward.
        services.revoke_other_sessions(user)
        return user


class EmailVerificationConfirmSerializer(serializers.Serializer):
    """Operates on request.user (passed in via context), not an email —
    unlike password reset, this always runs from an authenticated session
    (RegisterView already grants tokens at signup), so there's no
    account-enumeration concern to design around here."""

    code = serializers.CharField(max_length=6, min_length=6)

    def validate(self, attrs):
        user = self.context["request"].user
        generic_error = "That code is invalid or has expired."
        verification = (
            EmailVerificationCode.objects.filter(user=user, used_at__isnull=True).order_by("-created_at").first()
        )
        if verification is None or not verification.is_usable:
            raise serializers.ValidationError(generic_error)
        if verification.code != attrs["code"]:
            EmailVerificationCode.objects.filter(pk=verification.pk).update(attempts=F("attempts") + 1)
            raise serializers.ValidationError(generic_error)
        attrs["_user"] = user
        attrs["_verification"] = verification
        return attrs

    def save(self, **kwargs):
        user = self.validated_data["_user"]
        verification = self.validated_data["_verification"]
        user.email_verified_at = timezone.now()
        user.save(update_fields=["email_verified_at"])
        verification.used_at = timezone.now()
        verification.save(update_fields=["used_at"])
        return user


class EmailVerificationRequestByEmailSerializer(serializers.Serializer):
    """The recovery path for REQUIRE_EMAIL_VERIFICATION: a registered user
    who never verified, then lost the session that let them use the
    authenticated confirm/resend above (closed the app, came back a day
    later, code long expired) is now refused at login with nothing else to
    do — this is how they get a fresh code without being logged in.
    Same non-revealing shape as PasswordResetRequestSerializer, and for the
    same reason: a script probing emails shouldn't learn which are real."""

    email = serializers.EmailField()

    def issue_code_if_unverified_real_account(self):
        email = self.validated_data["email"].strip().lower()
        user = User.objects.filter(
            email__iexact=email, account_type=AccountType.REGISTERED, email_verified_at__isnull=True
        ).first()
        if user is None:
            return
        services.send_verification_email(user)


class EmailVerificationConfirmByEmailSerializer(serializers.Serializer):
    """Same idea as EmailVerificationConfirmSerializer but keyed by email
    instead of request.user, for the same not-logged-in recovery case as
    EmailVerificationRequestByEmailSerializer above. Confirming here does
    NOT log the caller in — it only flips email_verified_at so their next
    real login (with their password) succeeds."""

    email = serializers.EmailField()
    code = serializers.CharField(max_length=6, min_length=6)

    def validate(self, attrs):
        email = attrs["email"].strip().lower()
        generic_error = "That code is invalid or has expired."
        user = User.objects.filter(email__iexact=email, account_type=AccountType.REGISTERED).first()
        if user is None:
            raise serializers.ValidationError(generic_error)
        verification = (
            EmailVerificationCode.objects.filter(user=user, used_at__isnull=True).order_by("-created_at").first()
        )
        if verification is None or not verification.is_usable:
            raise serializers.ValidationError(generic_error)
        if verification.code != attrs["code"]:
            EmailVerificationCode.objects.filter(pk=verification.pk).update(attempts=F("attempts") + 1)
            raise serializers.ValidationError(generic_error)
        attrs["_user"] = user
        attrs["_verification"] = verification
        return attrs

    def save(self, **kwargs):
        user = self.validated_data["_user"]
        verification = self.validated_data["_verification"]
        user.email_verified_at = timezone.now()
        user.save(update_fields=["email_verified_at"])
        verification.used_at = timezone.now()
        verification.save(update_fields=["used_at"])
        return user


class PhoneVerificationRequestSerializer(serializers.Serializer):
    """Always authenticated (unlike the email pair, there's no
    "lost the session" recovery path here — phone_number is only ever set
    via PATCH /me/ from a live session, never at registration-time-only
    like email). No local OTP model: Twilio Verify owns the code."""

    def validate(self, attrs):
        user = self.context["request"].user
        if not user.phone_number:
            raise serializers.ValidationError("Add a phone number to your profile first.")
        attrs["_user"] = user
        return attrs

    def send(self) -> None:
        from apps.core.sms import SMSError, SMSUnavailable, send_verification_code

        user = self.validated_data["_user"]
        try:
            send_verification_code(user.phone_number)
        except SMSUnavailable:
            raise serializers.ValidationError("Phone verification isn't available right now.")
        except SMSError:
            raise serializers.ValidationError("Couldn't send a verification code. Try again shortly.")


class PhoneVerificationConfirmSerializer(serializers.Serializer):
    code = serializers.CharField(max_length=6, min_length=4)

    def validate(self, attrs):
        from apps.core.sms import SMSError, SMSUnavailable, check_verification_code

        user = self.context["request"].user
        if not user.phone_number:
            raise serializers.ValidationError("No phone number on this account.")
        generic_error = "That code is invalid or has expired."
        try:
            approved = check_verification_code(user.phone_number, attrs["code"])
        except SMSUnavailable:
            raise serializers.ValidationError("Phone verification isn't available right now.")
        except SMSError:
            raise serializers.ValidationError(generic_error)
        if not approved:
            raise serializers.ValidationError(generic_error)
        attrs["_user"] = user
        return attrs

    def save(self, **kwargs):
        user = self.validated_data["_user"]
        user.phone_verified_at = timezone.now()
        user.save(update_fields=["phone_verified_at"])
        return user
