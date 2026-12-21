from django.contrib import admin
from unfold.admin import ModelAdmin

from .models import ForumPost, ForumReply, ForumUpvote


@admin.register(ForumPost)
class ForumPostAdmin(ModelAdmin):
    list_display = ("title", "author", "tag", "created_at")
    list_filter = ("tag",)
    search_fields = ("title", "body", "author__name")


@admin.register(ForumReply)
class ForumReplyAdmin(ModelAdmin):
    list_display = ("post", "author", "created_at")
    search_fields = ("body", "post__title", "author__name")


@admin.register(ForumUpvote)
class ForumUpvoteAdmin(ModelAdmin):
    list_display = ("post", "user", "created_at")
    search_fields = ("post__title", "user__name")
