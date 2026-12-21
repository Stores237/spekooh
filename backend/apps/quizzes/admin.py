from django.contrib import admin
from unfold.admin import ModelAdmin, TabularInline

from .models import Quiz, QuizAttempt, QuizQuestion


class QuizQuestionInline(TabularInline):
    model = QuizQuestion
    extra = 1


@admin.register(Quiz)
class QuizAdmin(ModelAdmin):
    list_display = ("title", "subject", "is_daily_challenge", "played_count")
    list_filter = ("is_daily_challenge", "subject")
    inlines = [QuizQuestionInline]


@admin.register(QuizAttempt)
class QuizAttemptAdmin(ModelAdmin):
    list_display = ("user", "quiz", "score", "completed_at")
    search_fields = ("user__name",)
