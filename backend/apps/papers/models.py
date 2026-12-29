from django.conf import settings
from django.core.exceptions import ValidationError
from django.db import models

from apps.core.models import TimeStampedModel


class ExamSystem(models.TextChoices):
    FRANCOPHONE = "francophone", "Francophone"
    ANGLOPHONE = "anglophone", "Anglophone"


class SubjectLanguage(models.TextChoices):
    EN = "en", "English"
    FR = "fr", "French"


class ExamCategory(TimeStampedModel):
    """Top-level browse category. Mirrors app/lib/models/exam_taxonomy.dart ExamCategoryKey."""

    key = models.SlugField(max_length=40, unique=True)
    title = models.CharField(max_length=100)
    subtitle = models.CharField(max_length=200, blank=True)
    icon_name = models.CharField(max_length=60, blank=True)
    tint = models.CharField(max_length=20, blank=True)
    requires_system = models.BooleanField(default=False)
    sort_order = models.PositiveIntegerField(default=0)

    class Meta:
        verbose_name_plural = "exam categories"
        ordering = ["sort_order", "title"]

    def __str__(self):
        return self.title


class ExamType(TimeStampedModel):
    """e.g. BEPC, O Level, HND. tracks holds an ordered list of track names, empty if none."""

    category = models.ForeignKey(ExamCategory, on_delete=models.CASCADE, related_name="exam_types")
    system = models.CharField(max_length=20, choices=ExamSystem.choices, null=True, blank=True)
    name = models.CharField(max_length=100)
    subtitle = models.CharField(max_length=200, blank=True)
    mock_variant_label = models.CharField(max_length=100, blank=True)
    tracks = models.JSONField(default=list, blank=True)
    subject_language = models.CharField(max_length=2, choices=SubjectLanguage.choices, default=SubjectLanguage.EN)
    badge_tone = models.CharField(max_length=20, blank=True, default="neutral")
    sort_order = models.PositiveIntegerField(default=0)

    # Owner decision: PhD/Master's-tier academic reports require payment even
    # to view (not just download) — everything else defaults to free viewing.
    # A per-ExamType flag rather than per-category since it's specific to
    # exactly two report types, not the whole "reports" category.
    requires_payment_to_view = models.BooleanField(default=False)

    # Owner decision: PhD/Master's-tier reports run far more pages than a
    # standard exam paper or shorter report, so they get a larger upload
    # allowance (50MB vs the 20MB default) rather than one size fitting all.
    max_upload_mb = models.PositiveIntegerField(default=20)

    class Meta:
        ordering = ["sort_order", "name"]
        constraints = [
            models.UniqueConstraint(fields=["category", "system", "name"], name="unique_exam_type_per_category_system"),
        ]

    def __str__(self):
        return self.name

    @property
    def requires_track(self):
        return bool(self.tracks)


class Subject(TimeStampedModel):
    key = models.SlugField(max_length=60, unique=True)
    title = models.CharField(max_length=100)
    code = models.CharField(max_length=20, blank=True)
    icon_name = models.CharField(max_length=60, blank=True)
    tint = models.CharField(max_length=20, blank=True)
    language = models.CharField(max_length=2, choices=SubjectLanguage.choices, default=SubjectLanguage.EN)

    class Meta:
        ordering = ["title"]

    def __str__(self):
        return self.title


class SubjectPlacement(TimeStampedModel):
    """Where a curated subject belongs: an exam type, optionally narrowed to
    one track ("M1", "Science"). Without it every subject showed under every
    level of the same language, so a master's subject appeared under A Level
    and primary (owner-reported, 2026-12-29).

    Only staff create these. A contributor's own subject needs none: it shows
    up at a level by itself once a paper for it is published there (see
    SubjectFilter in views.py)."""

    subject = models.ForeignKey(Subject, on_delete=models.CASCADE, related_name="placements")
    exam_type = models.ForeignKey(ExamType, on_delete=models.CASCADE, related_name="subject_placements")
    track = models.CharField(max_length=60, blank=True, help_text="Leave empty for every track of this exam type.")

    class Meta:
        ordering = ["exam_type", "track"]
        verbose_name = "level"
        verbose_name_plural = "levels where this subject is listed"
        constraints = [
            models.UniqueConstraint(fields=["subject", "exam_type", "track"], name="unique_subject_placement"),
        ]

    def __str__(self):
        return f"{self.exam_type.name} {self.track}".strip()

    def clean(self):
        if self.track and self.exam_type_id and self.track not in self.exam_type.tracks:
            allowed = ", ".join(self.exam_type.tracks) or "none"
            raise ValidationError({"track": f"Not a track of {self.exam_type.name}. Tracks: {allowed}."})


class PaperStatus(models.TextChoices):
    PENDING_REVIEW = "PENDING_REVIEW", "Pending review"
    INSTRUCTOR_REQUEST_SENT = "INSTRUCTOR_REQUEST_SENT", "Instructor request sent"
    INSTRUCTOR_ACCEPTED = "INSTRUCTOR_ACCEPTED", "Instructor accepted"
    INSTRUCTOR_REJECTED = "INSTRUCTOR_REJECTED", "Instructor rejected"
    AWAITING_MARKING_GUIDE = "AWAITING_MARKING_GUIDE", "Awaiting marking guide"
    GUIDE_SUBMITTED = "GUIDE_SUBMITTED", "Guide submitted"
    MERGED = "MERGED", "Merged"
    PUBLISHED = "PUBLISHED", "Published"
    UNASSIGNED_ADMIN_QUEUE = "UNASSIGNED_ADMIN_QUEUE", "Unassigned: admin queue"
    # A real Review Team verdict (2026-09-01, owner decision) — distinct
    # from INSTRUCTOR_REJECTED above, which is a narrow, unrelated pipeline
    # step (an instructor declining to write a marking guide, nothing to do
    # with whether the submission itself was any good). This is terminal:
    # a rejected submission isn't retried through the pipeline, the
    # contributor just sees why and submits a fresh, corrected one.
    REJECTED = "REJECTED", "Rejected"


class OcrStatus(models.TextChoices):
    PENDING = "PENDING", "Pending"
    DONE = "DONE", "Done"
    FAILED = "FAILED", "Failed"


class PaperSubmission(TimeStampedModel):
    submitted_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="paper_submissions"
    )
    category = models.ForeignKey(ExamCategory, on_delete=models.PROTECT, related_name="submissions")
    exam_type = models.ForeignKey(ExamType, on_delete=models.PROTECT, related_name="submissions")
    system = models.CharField(max_length=20, choices=ExamSystem.choices, null=True, blank=True)
    track = models.CharField(max_length=60, blank=True)
    # Null for the "reports" category, which has no subject taxonomy.
    subject = models.ForeignKey(Subject, on_delete=models.PROTECT, related_name="submissions", null=True, blank=True)
    exam_board = models.CharField(max_length=120, blank=True)
    year = models.PositiveIntegerField()

    # Only meaningful for the "reports" category (internship/mémoire/thèse/
    # PFE) — blank for every other submission. Reports have no Subject
    # taxonomy of their own (see the comment above), so discipline is free
    # text rather than a Subject FK.
    #
    # title (2026-09-07, owner feedback): discipline is the report's
    # *department* (e.g. "Software Engineering"), not its actual title
    # (e.g. "Design and Implementation of a Web-Based Inventory Management
    # System") — the two were being conflated in the app's paper list,
    # which showed discipline as if it were the document's own name.
    # Deliberately a real, required-for-reports form field
    # (PaperSubmissionCreateSerializer.validate) rather than something
    # auto-extracted from the uploaded PDF/OCR text: a title page's layout
    # varies too much (logo, student name, supervisor, date can all come
    # before or after the actual title) for a heuristic to be trustworthy
    # — the contributor already knows their own report's real title, no
    # guessing needed.
    title = models.CharField(max_length=300, blank=True)
    institution = models.CharField(max_length=200, blank=True)
    discipline = models.CharField(max_length=150, blank=True)
    supervisor_name = models.CharField(max_length=150, blank=True)

    # Real uploaded file — local disk in dev, Supabase Storage (S3-compatible)
    # when AWS_STORAGE_BUCKET_NAME is set (see config/settings/base.py).
    # file_ref mirrors uploaded_file.path when the storage backend actually
    # has one (local disk only — S3-backed storage has no local filesystem
    # path at all), so OCR's fast path and tests that set file_ref directly
    # both keep working unchanged. When storage doesn't support .path()
    # (real Supabase Storage), file_ref stays blank and OCR downloads the
    # file to a temp copy itself instead — see
    # apps.papers.ocr.extract_text_from_fieldfile.
    uploaded_file = models.FileField(upload_to="paper_submissions/%Y/%m/", null=True, blank=True)
    file_ref = models.CharField(max_length=500, blank=True)
    ocr_text = models.TextField(blank=True)
    # OCR used to run only via a manual, admin-only API action
    # (process_ocr) that neither publish path (admin's publish_selected,
    # nor the instructor merge_and_publish pipeline) ever called — meaning
    # any submission published the normal way had permanently empty
    # ocr_text, and apps.ai's summary/chat silently never worked for it.
    # Owner decision (2026-09-06): OCR now runs automatically, cron-driven
    # (apps.papers.management.commands.process_pending_ocr), for every new
    # submission — exam paper or report alike, nothing here singles either
    # out. Not run synchronously at submission time on purpose: a past,
    # deliberate latency fix (the presigned direct-to-storage upload) kept
    # that request fast, and synchronous page-by-page Tesseract OCR on a
    # 50MB thesis PDF would undo it.
    ocr_status = models.CharField(max_length=10, choices=OcrStatus.choices, default=OcrStatus.PENDING)
    ocr_attempts = models.PositiveSmallIntegerField(default=0)
    ocr_error = models.TextField(blank=True)
    duplicate_hash = models.CharField(max_length=64, blank=True, db_index=True)

    # non_mcq_section is the only part ever sent to the external instructor.
    mcq_section = models.JSONField(null=True, blank=True)
    non_mcq_section = models.JSONField(null=True, blank=True)

    is_duplicate = models.BooleanField(default=False)
    duplicate_of = models.ForeignKey(
        "self", on_delete=models.SET_NULL, null=True, blank=True, related_name="duplicates"
    )

    status = models.CharField(max_length=32, choices=PaperStatus.choices, default=PaperStatus.PENDING_REVIEW)

    # Only meaningful once status == REJECTED — the Review Team's real
    # reason, shown to the contributor (see apps.papers.services
    # .reject_submission). Blank otherwise, never fabricated.
    rejection_reason = models.CharField(max_length=500, blank=True)
    # Lets the contributor clear a seen rejection out of their own "My
    # submissions" list without deleting the real underlying record (the
    # Review Team's history of it stays intact either way). Meaningless
    # outside REJECTED, but not hard-restricted to it at the model level —
    # the app only ever sets it via the dismiss action, which does enforce
    # that (apps.papers.views.PaperSubmissionViewSet.dismiss).
    dismissed_by_contributor = models.BooleanField(default=False)

    class Meta:
        ordering = ["-created_at"]

    def __str__(self):
        return f"{self.exam_type} {self.year}, {self.subject or 'no subject'}"

    def save(self, *args, **kwargs):
        if self.uploaded_file and not self.file_ref:
            # Populated after the initial save, once Django has actually
            # written the file to storage. Only meaningful for local-disk
            # storage — remote/S3-backed storage raises NotImplementedError
            # from .path() by design (there's no local filesystem path),
            # so file_ref just stays blank there; OCR handles that case.
            super().save(*args, **kwargs)
            try:
                self.file_ref = self.uploaded_file.path
            except NotImplementedError:
                pass
            else:
                super().save(update_fields=["file_ref", "updated_at"])
            return
        super().save(*args, **kwargs)


class AcademicReportSubmission(PaperSubmission):
    """Same table as PaperSubmission, scoped to the "reports" category —
    exists purely to give admin its own "Academic reports" section (see
    AcademicReportSubmissionAdmin.get_queryset) instead of reports being
    buried in the general exam-papers list, where their institution/
    discipline/supervisor fields aren't even shown."""

    class Meta:
        proxy = True
        verbose_name = "Academic report"
        verbose_name_plural = "Academic reports"


class PaperFlagReason(models.TextChoices):
    WRONG_ANSWERS = "WRONG_ANSWERS", "Wrong or missing answers"
    POOR_QUALITY = "POOR_QUALITY", "Poor scan quality / unreadable"
    WRONG_SUBJECT = "WRONG_SUBJECT", "Wrong subject or exam type"
    DUPLICATE = "DUPLICATE", "Duplicate of another paper"
    COPYRIGHT = "COPYRIGHT", "Copyright concern"
    OTHER = "OTHER", "Other"


class PaperFlag(TimeStampedModel):
    """A user-reported issue on a published paper. Spec §3.2 'flag/report an
    existing paper' — one flag per user per paper feeds the same Review Team
    queue as every other event (see PAPER_REPORTED in apps.admin_queue)."""

    paper_submission = models.ForeignKey(PaperSubmission, on_delete=models.CASCADE, related_name="flags")
    flagged_by = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="paper_flags")
    reason = models.CharField(max_length=20, choices=PaperFlagReason.choices)
    details = models.TextField(blank=True)

    class Meta:
        ordering = ["-created_at"]
        constraints = [
            models.UniqueConstraint(fields=["paper_submission", "flagged_by"], name="unique_flag_per_user_per_paper"),
        ]

    def __str__(self):
        return f"{self.get_reason_display()}, paper {self.paper_submission_id} (by {self.flagged_by_id})"


class MCQAnswerKey(TimeStampedModel):
    """Marked and finalized in-house by the Review Team — never sent to an external instructor."""

    paper_submission = models.OneToOneField(PaperSubmission, on_delete=models.CASCADE, related_name="mcq_answer_key")
    authored_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True, blank=True, related_name="authored_mcq_keys"
    )
    content = models.JSONField()

    def __str__(self):
        return f"MCQ key for {self.paper_submission_id}"


class PublishedGuide(TimeStampedModel):
    """The merge of the in-house MCQ answer key + the instructor-authored non-MCQ guide."""

    paper_submission = models.OneToOneField(PaperSubmission, on_delete=models.CASCADE, related_name="published_guide")
    # Shape set by the one real writer, apps.instructors.services
    # .merge_and_publish: {"mcq": <MCQAnswerKey.content, a {question_number:
    # answer} dict, or null if the paper has no MCQ section>, "non_mcq":
    # <InstructorMarkingGuide.content, a list of {question_type, text,
    # answer} — validated by apps.instructors.serializers
    # .MarkingGuideQuestionSerializer, or null when the instructor uploaded
    # a file instead>, "guide_file_url": <signed URL to the uploaded guide
    # file, or null when the instructor used the structured form instead —
    # non_mcq and guide_file_url are mutually exclusive>}. See
    # apps.papers.serializers.PublishedGuideSerializer and the Flutter
    # MarkingGuideScreen, which both render this same real shape.
    content = models.JSONField()
    published_at = models.DateTimeField()

    def __str__(self):
        return f"Published guide for {self.paper_submission_id}"


class PaperViewLog(TimeStampedModel):
    """One row per question-paper view. Drives the 3-free-views/day paywall."""

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="paper_view_logs")
    paper_submission = models.ForeignKey(PaperSubmission, on_delete=models.CASCADE, related_name="view_logs")

    class Meta:
        ordering = ["-created_at"]

    def __str__(self):
        return f"{self.user} viewed {self.paper_submission_id} at {self.created_at:%Y-%m-%d %H:%M}"


class AdWatchEvent(TimeStampedModel):
    """A completed rewarded-ad watch, granting exactly one additional paper view."""

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="ad_watch_events")
    # Consumed by the paper view it unlocked, null until spent.
    consumed_by_view_log = models.OneToOneField(
        PaperViewLog, on_delete=models.SET_NULL, null=True, blank=True, related_name="ad_watch_event"
    )

    class Meta:
        ordering = ["-created_at"]

    def __str__(self):
        return f"{self.user} watched ad at {self.created_at:%Y-%m-%d %H:%M}"
