import 'package:flutter/material.dart';
import '../../data/api_client.dart';
import '../../data/repositories/papers_repository.dart';
import '../../data/repository_locator.dart';
import '../../l10n/app_localizations.dart';
import '../../models/exam_taxonomy.dart';
import '../../models/paper_entry.dart';
import '../../models/subject.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_theme.dart';
import '../../theme/responsive.dart';
import '../../widgets/heritage_art.dart';
import '../../widgets/icon_chip.dart';
import '../../widgets/search_input.dart';
import '../../widgets/spekooh_badge.dart';
import '../../widgets/spekooh_loader.dart';
import '../../widgets/subject_card.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme/accent.dart';

/// A fully-resolved paper selection (subject + exam type + the real,
/// already-submitted [PaperEntry]), handed to `onOpenPaper` when the user
/// taps a paper in the paper list.
class PaperSelection {
  const PaperSelection({
    required this.category,
    required this.system,
    required this.examType,
    required this.track,
    this.subject,
    required this.entry,
  });

  final ExamCategory category;
  final ExamSystem? system;
  final ExamType examType;
  final String? track;

  /// Null for reports — they have no Subject taxonomy of their own.
  final Subject? subject;
  final PaperEntry entry;
}

/// Ported from ui_kits/spekooh-app/PapersScreen.jsx — the most complex
/// screen: a multi-step drill-down (category -> system -> examType ->
/// track -> subject -> paper-by-year list). State is one immutable
/// `PaperBrowseSelection` (see models/exam_taxonomy.dart); the current step
/// is a pure function of what's selected, never tracked separately. One of
/// the 5 bottom tabs.
class PapersScreen extends StatefulWidget {
  PapersScreen({super.key, PapersRepository? repository, this.onOpenPaper})
      : repository = repository ?? RepositoryLocator.instance.papers;

  final PapersRepository repository;
  final ValueChanged<PaperSelection>? onOpenPaper;

  @override
  State<PapersScreen> createState() => PapersScreenState();
}

/// Public (unlike this codebase's usual private `_XyzState`) so RootShell can
/// hold a [GlobalKey] to it and call [maybeStepBack] when the hardware/system
/// back gesture fires while this tab is showing — the taxonomy drill-down
/// (category -> system -> exam type -> track -> subject -> paper list) is
/// private state RootShell has no other way to see.
class PapersScreenState extends State<PapersScreen> {
  PaperBrowseSelection _selection = const PaperBrowseSelection();
  final _searchController = TextEditingController();
  String _paperQuery = '';

  /// Narrows the paper list to one year — a separate control from the text
  /// search above (owner request, 2026-09-08) rather than folding into it:
  /// the search placeholder already told students to "Search by year..."
  /// before this existed, so a dedicated year filter is the more discoverable
  /// version of what they were already trying to do by typing a year in.
  int? _yearFilter;

  /// Cached so typing in the search box (a setState on this same screen)
  /// doesn't recreate the request and flash the whole list back to a
  /// loading spinner — only cleared when [_select] actually moves to a new
  /// step, not on every rebuild.
  Future<List<PaperEntry>>? _papersFuture;

  /// Same caching as [_papersFuture]: typing in the subject search must not
  /// ask the server again at every letter.
  Future<List<Subject>>? _subjectsFuture;

  /// The subject search is a small button until it is tapped (owner request,
  /// 2026-12-29), so a level with few subjects keeps a clean header.
  bool _subjectSearchOpen = false;
  String _subjectQuery = '';

  void _toggleSubjectSearch() => setState(() {
        _subjectSearchOpen = !_subjectSearchOpen;
        _subjectQuery = '';
      });

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Owner-reported: the hardware/system back button skipped this screen's
  /// own step-by-step drill-down entirely and went straight to the Home tab,
  /// even from deep inside the taxonomy (e.g. from the subject list back to
  /// the category grid). Called by RootShell before it falls back to its own
  /// "back goes to Home" handling (see RootShellState's PopScope) -- this
  /// steps back one level and reports true if it did, so RootShell knows not
  /// to also act. At the top step (no category chosen yet) there is nothing
  /// left to step back through here, so this reports false and RootShell's
  /// own handling takes over, same as it always has for every other tab.
  bool maybeStepBack() {
    if (_subjectSearchOpen) {
      _toggleSubjectSearch();
      return true;
    }
    if (_selection.currentStep == PaperBrowseStep.category) return false;
    _select(() => _selection.stepBack());
    return true;
  }

  void _select(PaperBrowseSelection Function() next) => setState(() {
        _selection = next();
        // A search (or year filter) left over from a previous subject/
        // category shouldn't silently filter out everything in the next one.
        _paperQuery = '';
        _searchController.clear();
        _yearFilter = null;
        _papersFuture = null;
        _subjectsFuture = null;
        _subjectSearchOpen = false;
        _subjectQuery = '';
      });

  /// Real exam years are always positive 4-digit numbers, so this can never
  /// collide with one — used to tell "explicitly chose All years" (clear the
  /// filter) apart from "dismissed the sheet without picking anything"
  /// (backdrop tap / back button), which pop the same showModalBottomSheet
  /// future with a null result either way and must leave _yearFilter alone.
  static const _allYearsSentinel = -1;

  Future<void> _pickYearFilter(AppLocalizations l10n, List<int> years) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.65),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(l10n.filterByYearTitle, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.textPrimary)),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ListTile(
                      title: Text(l10n.filterAllYears, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 14, color: AppColors.textPrimary)),
                      trailing: _yearFilter == null ? Icon(LucideIcons.check, size: 18, color: Accent.primary) : null,
                      onTap: () => Navigator.of(context).pop(_allYearsSentinel),
                    ),
                    for (final year in years)
                      ListTile(
                        title: Text('$year', style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 14, color: AppColors.textPrimary)),
                        trailing: _yearFilter == year ? Icon(LucideIcons.check, size: 18, color: Accent.primary) : null,
                        onTap: () => Navigator.of(context).pop(year),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.space2),
            ],
          ),
        ),
      ),
    );
    if (!mounted || picked == null) return; // dismissed without picking — leave the current filter alone
    setState(() => _yearFilter = picked == _allYearsSentinel ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.surfaceBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenPad),
          child: switch (_selection.currentStep) {
            PaperBrowseStep.category => _categoryStep(l10n),
            PaperBrowseStep.system => _systemStep(l10n),
            PaperBrowseStep.examType => _examTypeStep(l10n),
            PaperBrowseStep.track => _trackStep(l10n),
            PaperBrowseStep.subject => _subjectStep(l10n),
            PaperBrowseStep.paperList => _paperListStep(l10n),
          },
        ),
      ),
    );
  }

  Widget _backHeader(String title, {String? subtitle, Widget? trailing}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => _select(() => _selection.stepBack()),
          child: const Padding(padding: EdgeInsets.only(top: 2), child: Icon(LucideIcons.chevronLeft)),
        ),
        const SizedBox(width: AppSpacing.space2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w800, fontSize: 18, color: AppColors.textPrimary)),
              if (subtitle != null) Text(subtitle, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 11, color: AppColors.textSecondary)),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }

  // Step 1: category grid.
  Widget _categoryStep(AppLocalizations l10n) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.space2),
          Text(l10n.papersTitle, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w800, fontSize: 20, color: AppColors.textPrimary)),
          const SizedBox(height: 4),
          Text(l10n.papersSubtitle, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: AppSpacing.space5),
          Text(l10n.categoryLabel, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textTertiary, letterSpacing: 0.6)),
          const SizedBox(height: AppSpacing.space3),
          FutureBuilder<List<ExamCategory>>(
            future: widget.repository.getCategories(),
            builder: (context, snapshot) {
              final categories = snapshot.data ?? const [];
              return GridView.count(
                crossAxisCount: responsiveCrossAxisCount(context, 2),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: AppSpacing.space3,
                mainAxisSpacing: AppSpacing.space3,
                childAspectRatio: 1.15,
                children: categories
                    .map((c) => SubjectCard(
                          icon: IconChip(icon: c.icon, tint: c.tint),
                          title: c.title,
                          subtitle: c.subtitle,
                          onTap: () => _select(() => _selection.selectCategory(c)),
                        ))
                    .toList(),
              );
            },
          ),
          // AppSpacing.fabClearance, not space6 — see that constant's own
          // comment (/design-review, 2026-09-14): the shared AI assistant
          // FAB overlaps whatever sits at the true end of this scroll view.
          const SizedBox(height: AppSpacing.fabClearance),
        ],
      ),
    );
  }

  // Step 2: system (only for categories that require one).
  Widget _systemStep(AppLocalizations l10n) {
    final category = _selection.category!;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.space2),
          _backHeader(l10n.chooseSystemHeader(category.title)),
          const SizedBox(height: AppSpacing.space4),
          _optionRow(
            'Francophone',
            category.key == ExamCategoryKey.university ? 'Examen Semestre · Rattrapage' : 'BEPC · Probatoire · Baccalauréat',
            () => _select(() => _selection.selectSystem(ExamSystem.francophone)),
          ),
          const SizedBox(height: AppSpacing.space3),
          _optionRow(
            'Anglophone',
            category.key == ExamCategoryKey.university ? 'Semester Exam · Resit' : 'O Level · A Level',
            () => _select(() => _selection.selectSystem(ExamSystem.anglophone)),
          ),
          // See AppSpacing.fabClearance's own comment (/design-review, 2026-09-14).
          const SizedBox(height: AppSpacing.fabClearance),
        ],
      ),
    );
  }

  // Step 3: exam type grid.
  Widget _examTypeStep(AppLocalizations l10n) {
    final category = _selection.category!;
    final header = category.requiresSystem
        ? l10n.examTypeStepHeaderWithSystem(category.title, _selection.system == ExamSystem.francophone ? 'Francophone' : 'Anglophone')
        : category.title;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.space2),
          _backHeader(header),
          const SizedBox(height: AppSpacing.space4),
          FutureBuilder<List<ExamType>>(
            future: widget.repository.getExamTypes(category.key, _selection.system),
            builder: (context, snapshot) {
              final examTypes = snapshot.data ?? const [];
              return GridView.count(
                crossAxisCount: responsiveCrossAxisCount(context, 2),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: AppSpacing.space3,
                mainAxisSpacing: AppSpacing.space3,
                childAspectRatio: 1.3,
                children: examTypes
                    .map((t) => InkWell(
                          onTap: () => _select(() => _selection.selectExamType(t)),
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: AppColors.surfaceCard, borderRadius: BorderRadius.circular(18), boxShadow: AppShadows.card),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SpekoohBadge(text: t.mockVariantLabel != null ? l10n.examTypeOfficialPlus(t.mockVariantLabel!) : l10n.examTypeOfficialOnly, tone: t.badgeTone),
                                const SizedBox(height: 6),
                                Text(t.name, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textPrimary)),
                                Text(t.subtitle, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 11, color: AppColors.textSecondary)),
                              ],
                            ),
                          ),
                        ))
                    .toList(),
              );
            },
          ),
          // See AppSpacing.fabClearance's own comment (/design-review, 2026-09-14).
          const SizedBox(height: AppSpacing.fabClearance),
        ],
      ),
    );
  }

  // Step 4: track (only for exam types that require one).
  Widget _trackStep(AppLocalizations l10n) {
    final examType = _selection.examType!;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: AppSpacing.space2),
          _backHeader(l10n.chooseTrackHeader(examType.name)),
          const SizedBox(height: AppSpacing.space4),
          for (final track in examType.tracks!) ...[
            _optionRow(track, null, () => _select(() => _selection.selectTrack(track))),
            const SizedBox(height: AppSpacing.space3),
          ],
          // See AppSpacing.fabClearance's own comment (/design-review, 2026-09-14).
          const SizedBox(height: AppSpacing.fabClearance),
        ],
      ),
    );
  }

  // Step 5: subject grid.
  Widget _subjectStep(AppLocalizations l10n) {
    final examType = _selection.examType!;
    return FutureBuilder<List<Subject>>(
      // Keyed by level, so one level's subjects never show under another.
      key: ValueKey('subjects-${examType.id}-${examType.name}-${_selection.track}'),
      future: _subjectsFuture ??= widget.repository.getSubjects(examType, track: _selection.track),
      builder: (context, snapshot) {
        final hasSubjects = snapshot.data?.isNotEmpty ?? false;
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppSpacing.space2),
              _backHeader(
                examType.name,
                subtitle: _selection.track,
                trailing: hasSubjects ? _subjectSearchButton(l10n) : null,
              ),
              if (hasSubjects && _subjectSearchOpen) ...[
                const SizedBox(height: AppSpacing.space3),
                SearchInput(
                  placeholder: l10n.searchSubjectsByNameOrCode,
                  autofocus: true,
                  onChanged: (v) => setState(() => _subjectQuery = v),
                ),
              ],
              const SizedBox(height: AppSpacing.space4),
              _subjectGrid(l10n, examType, snapshot),
              // Real bug found live 2026-09-14 (/design-review, real 390px
              // mobile viewport): this step had NO trailing spacer at all, so
              // an odd-count subject grid's last card (e.g. 7 subjects, 2
              // columns) sat directly under the shared AI assistant FAB,
              // partially obscured and its bottom row of text/badge
              // unreachable. See AppSpacing.fabClearance's own comment.
              const SizedBox(height: AppSpacing.fabClearance),
            ],
          ),
        );
      },
    );
  }

  Widget _subjectSearchButton(AppLocalizations l10n) {
    final label = _subjectSearchOpen ? l10n.closeSearch : l10n.searchSubjectsByNameOrCode;
    return IconButton(
      key: const Key('subjectSearchButton'),
      tooltip: label,
      onPressed: _toggleSubjectSearch,
      style: IconButton.styleFrom(
        backgroundColor: AppColors.surfaceCard,
        side: const BorderSide(color: AppColors.borderSubtle),
        fixedSize: const Size(40, 40),
      ),
      icon: Icon(_subjectSearchOpen ? LucideIcons.x : LucideIcons.search, size: 17, color: AppColors.textPrimary),
    );
  }

  Widget _subjectGrid(AppLocalizations l10n, ExamType examType, AsyncSnapshot<List<Subject>> snapshot) {
    if (snapshot.hasError) {
      return _noPapersYet(l10n, l10n.couldNotLoadOptionsError(apiErrorDetail(snapshot.error!) ?? l10n.authErrorUnknown), title: l10n.subjectLabel);
    }
    final all = snapshot.data;
    if (all == null) return const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: SpekoohLoader());
    if (all.isEmpty) return _noPapersYet(l10n, l10n.noSubjectsYetBody(_selection.track ?? examType.name), title: l10n.noSubjectsYetTitle);
    final subjects = all.where((s) => s.matches(_subjectQuery)).toList();
    if (subjects.isEmpty) return _noPapersYet(l10n, l10n.subjectSearchNoResultsBody, title: l10n.paperSearchNoResultsTitle);
    return GridView.count(
      crossAxisCount: responsiveCrossAxisCount(context, 2),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: AppSpacing.space3,
      mainAxisSpacing: AppSpacing.space3,
      // Shorter than the category grid's 1.15 — these cards carry
      // an extra badge row category cards don't, and real subject
      // names run long enough to wrap to 2 lines fairly often (see
      // SubjectCard's own maxLines cap) — 1.15 was too short for
      // icon + 2-line title + subtitle + badge together and
      // overflowed past the card (found from a live screenshot,
      // 2026-08-28). 0.92 leaves real headroom on narrower phones
      // too, not just the width this was first noticed on.
      childAspectRatio: 0.92,
      children: subjects
          .map((s) => SubjectCard(
                icon: IconChip(icon: s.icon, tint: s.tint),
                title: s.title,
                subtitle: l10n.subjectCardSubtitle,
                badgeText: l10n.navPapers,
                code: s.code,
                onTap: () => _select(() => _selection.selectSubject(s.key)),
              ))
          .toList(),
    );
  }

  // Step 6: real submitted papers for the resolved subject — reports have no
  // Subject taxonomy of their own, so they skip straight to the list.
  Widget _paperListStep(AppLocalizations l10n) {
    final examType = _selection.examType!;
    final isReports = _selection.category!.key == ExamCategoryKey.reports;
    if (isReports) {
      return _paperListBody(l10n, examType: examType, subject: null);
    }

    return FutureBuilder<List<Subject>>(
      future: _subjectsFuture ??= widget.repository.getSubjects(examType, track: _selection.track),
      builder: (context, subjectSnapshot) {
        final subject =
            (subjectSnapshot.data ?? const <Subject>[]).where((s) => s.key == _selection.subjectKey).firstOrNull;
        if (subject == null) return const SizedBox.shrink();
        return _paperListBody(l10n, examType: examType, subject: subject);
      },
    );
  }

  Widget _paperListBody(AppLocalizations l10n, {required ExamType examType, required Subject? subject}) {
    _papersFuture ??= widget.repository.getPapers(
      categoryId: _selection.category!.id,
      examTypeId: examType.id,
      subjectId: subject?.id,
      system: _selection.system,
      track: _selection.track,
    );
    return FutureBuilder<List<PaperEntry>>(
      future: _papersFuture,
      builder: (context, papersSnapshot) {
        final loading = papersSnapshot.connectionState == ConnectionState.waiting;
        final allPapers = papersSnapshot.data ?? const <PaperEntry>[];
        final isReports = subject == null;
        // Word-matching against exactly what's shown per row. Reports have
        // no subject taxonomy of their own (see PaperSubmission's own
        // comment on that), so year used to be the *only* thing that told
        // two rows apart — real institution/discipline/supervisor text
        // (already on PaperEntry, already shown per row below for reports)
        // is a far more practical thing to search by than a number every
        // other intern that year shares too.
        final query = _paperQuery.trim().toLowerCase();
        final textFiltered = query.isEmpty
            ? allPapers
            : allPapers
                .where((p) => '${examType.name} ${subject?.title ?? ''} ${p.title} ${p.institution} ${p.discipline} ${p.supervisorName} ${p.year}'.toLowerCase().contains(query))
                .toList();
        final yearFilter = _yearFilter;
        final papers = yearFilter == null ? textFiltered : textFiltered.where((p) => p.year == yearFilter).toList();
        // Offered years always come from the full unfiltered list — narrowing
        // by year shouldn't also shrink the very picker used to change it.
        final availableYears = allPapers.map((p) => p.year).toSet().toList()..sort((a, b) => b.compareTo(a));

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: AppSpacing.space2),
              _backHeader(
                subject?.title ?? examType.name,
                subtitle: subject != null
                    ? '${examType.name}${_selection.track != null ? ' · ${_selection.track}' : ''} · ${subject.code}'
                    : null,
              ),
              if (!loading && allPapers.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.space3),
                Row(
                  children: [
                    Expanded(
                      child: SearchInput(
                        placeholder: isReports ? l10n.searchReportsInCategory : l10n.searchPapersInCategory,
                        controller: _searchController,
                        onChanged: (v) => setState(() => _paperQuery = v),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      key: const Key('paperYearFilterButton'),
                      onTap: () => _pickYearFilter(l10n, availableYears),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: yearFilter != null ? Accent.primary : AppColors.surfaceCard,
                          border: yearFilter != null ? null : Border.all(color: AppColors.borderSubtle),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(LucideIcons.slidersHorizontal, size: 18, color: yearFilter != null ? AppColors.white : AppColors.textTertiary),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.space4),
              if (loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: SpekoohLoader(),
                )
              else if (allPapers.isEmpty)
                _noPapersYet(l10n, subject != null ? l10n.noPapersYetBody(subject.title) : l10n.noReportsYetBody(examType.name))
              else if (papers.isEmpty)
                _noPapersYet(l10n, l10n.paperSearchNoResultsBody, title: l10n.paperSearchNoResultsTitle)
              else
                for (final paper in papers) ...[
                  InkWell(
                    onTap: () => widget.onOpenPaper?.call(PaperSelection(
                      category: _selection.category!,
                      system: _selection.system,
                      examType: examType,
                      track: _selection.track,
                      subject: subject,
                      entry: paper,
                    )),
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: AppColors.surfaceCard, borderRadius: BorderRadius.circular(18), boxShadow: AppShadows.card),
                      child: Row(
                        children: [
                          IconChip(icon: subject?.icon ?? _selection.category!.icon, tint: subject?.tint ?? _selection.category!.tint),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Reports have no subject taxonomy (the
                                // header above is just the exam type, e.g.
                                // "Internship Report") and no guaranteed
                                // unique year either — two different
                                // students' 2023 internship reports used to
                                // render as identical rows. discipline (or
                                // institution, if that's blank) is the
                                // report's own real title; falls back to
                                // the old "{examType} {year}" label only if
                                // a legacy submission has neither set.
                                Text(
                                  _rowTitle(examType: examType, paper: paper, isReports: isReports),
                                  style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textPrimary),
                                ),
                                // Reports never have a marking guide (see the
                                // Academic Reports subtitle) — that copy would
                                // be actively wrong here, not just generic.
                                // A published exam paper can genuinely have
                                // no guide yet (see PaperEntry.hasMarkingGuide)
                                // — publishing no longer waits on one. Year
                                // moved here (from the title above) for
                                // reports, now that the title itself carries
                                // the real distinguishing information.
                                Text(
                                  [
                                    if (isReports) '${paper.year}',
                                    !paper.isPublished
                                        ? l10n.paperUnderReview
                                        : (isReports
                                            ? l10n.publishedStatus
                                            : (paper.hasMarkingGuide ? l10n.paperMarkingGuideAvailable : l10n.paperMarkingGuideNotYetAvailable)),
                                  ].join(' · '),
                                  style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 11, color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          const Icon(LucideIcons.chevronRight, color: AppColors.textTertiary),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space3),
                ],
              // Real bug found live 2026-09-14 (/design-review, real 390px
              // mobile viewport): this list had no real trailing clearance
              // (space3 = 12px between rows, including after the last one)
              // — the shared AI assistant FAB sits on top of whatever paper
              // row happens to be last. See AppSpacing.fabClearance's own
              // comment.
              const SizedBox(height: AppSpacing.fabClearance),
            ],
          ),
        );
      },
    );
  }

  /// The report's real title in place of the old "{examType} {year}"
  /// label, which told two different students' reports apart by nothing
  /// but a number every submission that year shares. title is the
  /// report's own real name (required at submission — see PaperEntry
  /// .title's own doc comment); discipline is just its department, a
  /// fallback for a legacy row submitted before title existed, not a
  /// stand-in for it. Exam papers are unaffected — subject (already this
  /// screen's own header when browsing them) plus year is a real, unique
  /// enough label on its own; there's no separate "title" field for them.
  String _rowTitle({required ExamType examType, required PaperEntry paper, required bool isReports}) {
    if (isReports) {
      final descriptor = paper.title.isNotEmpty
          ? paper.title
          : (paper.discipline.isNotEmpty ? paper.discipline : paper.institution);
      if (descriptor.isNotEmpty) return descriptor;
    }
    return '${examType.name} ${paper.year}';
  }

  Widget _noPapersYet(AppLocalizations l10n, String bodyText, {String? title}) {
    return HeritageEmptyState(title: title ?? l10n.noPapersYetTitle, message: bodyText);
  }

  Widget _optionRow(String title, String? subtitle, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppColors.surfaceCard, borderRadius: BorderRadius.circular(18), boxShadow: AppShadows.card),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontFamily: plusJakartaSansFamily, fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.textPrimary)),
                if (subtitle != null) Text(subtitle, style: TextStyle(fontFamily: plusJakartaSansFamily, fontSize: 11, color: AppColors.textSecondary)),
              ],
            ),
            const Icon(LucideIcons.chevronRight, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
  }
}
