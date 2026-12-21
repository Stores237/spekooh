from django import template

from apps.core import admin_catalog

register = template.Library()


@register.simple_tag(takes_context=True)
def page_intro(context, opts):
    # Takes the model's _meta: a template would call a model class itself.
    return admin_catalog.page_intro(context["request"], opts.model)
