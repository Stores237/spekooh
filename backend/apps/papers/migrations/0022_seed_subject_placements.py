"""Starting levels for the curated school subjects. Contributor-added subjects
get none on purpose: they appear wherever they have a published paper (see
SubjectFilter in views.py). Staff adjust all of this in the admin."""

from django.db import migrations

GCE = ["O Level", "A Level"]
PRIMARY_EN = ["FSLC", "Common Entrance"]
PRIMARY_FR = ["CEP", "Concours d’Entrée en 6ème"]
LYCEE = ["BEPC", "Probatoire", "Baccalauréat"]

# Subject key -> exam types, all tracks of each. "history" was added by a
# contributor on staging, so it may not exist; missing keys are skipped.
PLACEMENTS = {
    "accounting": GCE,
    "biology": GCE,
    "chemistry": GCE,
    "computer_science": GCE,
    "economics": GCE,
    "physics": GCE,
    "geography": GCE,
    "history": GCE,
    "mathematics": PRIMARY_EN + GCE,
    "science": PRIMARY_EN,
    "maths": PRIMARY_FR + LYCEE,
    "francais": PRIMARY_FR + LYCEE,
    "anglais": PRIMARY_FR + LYCEE,
    "hist_geo": PRIMARY_FR + LYCEE,
    "svt": LYCEE,
    "physique_chimie": LYCEE,
    "philo": ["Probatoire", "Baccalauréat"],
}


def seed(apps, schema_editor):
    Subject = apps.get_model("papers", "Subject")
    ExamType = apps.get_model("papers", "ExamType")
    SubjectPlacement = apps.get_model("papers", "SubjectPlacement")
    for key, names in PLACEMENTS.items():
        subject = Subject.objects.filter(key=key).first()
        if subject is None:
            continue
        for exam_type in ExamType.objects.filter(name__in=names, category__key__in=["primary", "secondary"]):
            SubjectPlacement.objects.get_or_create(subject=subject, exam_type=exam_type, track="")


class Migration(migrations.Migration):
    dependencies = [
        ("papers", "0021_subjectplacement"),
        # Adds Mathematics, Science, Français and Geography.
        ("notes", "0008_note_subject_level_fk"),
    ]

    operations = [migrations.RunPython(seed, migrations.RunPython.noop)]
