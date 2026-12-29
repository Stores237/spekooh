import '../../../models/mobile_money.dart';
import '../../../models/exam_taxonomy.dart';
import '../../../models/marking_guide.dart';
import '../../../models/paper_entry.dart';
import '../../../models/subject.dart';
import '../../../widgets/icon_chip.dart';
import '../../../widgets/spekooh_badge.dart';
import '../../api_client.dart';
import '../../icon_lookup.dart';
import '../papers_repository.dart';

/// Exam type names whose subjects are drawn from the French-language set —
/// ported directly from the same heuristic MockTaxonomy used (there's no
/// backend round-trip for this, just a fixed known-name check).
const _francophoneExamNames = {
  'BEPC', 'Probatoire', 'Baccalauréat', 'CEP', 'Concours d’Entrée en 6ème',
  'BTS', 'Examen Semestre 1', 'Examen Semestre 2', 'Rattrapage',
};

class HttpPapersRepository implements PapersRepository {
  HttpPapersRepository(this._client);
  final ApiClient _client;

  Map<ExamCategoryKey, int>? _categoryIdByKey;

  Future<Map<ExamCategoryKey, int>> _categoryIds() async {
    if (_categoryIdByKey != null) return _categoryIdByKey!;
    final rows = await _client.get('/papers/categories/') as List;
    final map = <ExamCategoryKey, int>{};
    for (final row in rows) {
      final key = ExamCategoryKey.values.byName(row['key'] as String);
      map[key] = row['id'] as int;
    }
    _categoryIdByKey = map;
    return map;
  }

  @override
  Future<List<ExamCategory>> getCategories() async {
    final rows = await _client.get('/papers/categories/') as List;
    final ids = <ExamCategoryKey, int>{};
    final categories = rows.map((row) {
      final key = ExamCategoryKey.values.byName(row['key'] as String);
      ids[key] = row['id'] as int;
      return ExamCategory(
        id: row['id'] as int,
        key: key,
        title: row['title'] as String,
        icon: iconForName(row['icon_name'] as String?),
        tint: IconChipTint.values.asNameMap()[row['tint']] ?? IconChipTint.blue,
        subtitle: row['subtitle'] as String? ?? '',
        requiresSystem: row['requires_system'] as bool? ?? false,
      );
    }).toList();
    _categoryIdByKey = ids;
    return categories;
  }

  @override
  Future<List<ExamType>> getExamTypes(ExamCategoryKey category, ExamSystem? system) async {
    final ids = await _categoryIds();
    final categoryId = ids[category];
    if (categoryId == null) return const [];
    final query = <String, String>{'category': '$categoryId'};
    if (system != null) query['system'] = system.name;
    final rows = await _client.get('/papers/exam-types/', query: query) as List;
    return rows.map((row) {
      final tracks = (row['tracks'] as List?)?.map((t) => t as String).toList() ?? const [];
      return ExamType(
        id: row['id'] as int,
        name: row['name'] as String,
        subtitle: row['subtitle'] as String? ?? '',
        mockVariantLabel: (row['mock_variant_label'] as String?)?.isEmpty ?? true ? null : row['mock_variant_label'] as String,
        tracks: tracks.isEmpty ? null : tracks,
        badgeTone: SpekoohBadgeTone.values.asNameMap()[row['badge_tone']] ?? SpekoohBadgeTone.neutral,
        maxUploadMb: row['max_upload_mb'] as int? ?? 20,
      );
    }).toList();
  }

  // tint/badgeTone below read via asNameMap()[...] rather than .byName(...):
  // a contributor-added subject (SubjectSerializer.create) deliberately
  // leaves tint/icon_name/code blank for the owner to curate later, and
  // .byName('') throws — which silently broke the *entire* subject list
  // (not just that one row) the moment any custom subject existed, making
  // the "Matière"/Subject field look permanently unresponsive. asNameMap()
  // just falls back to a default on a blank/unrecognized value instead.
  @override
  Future<List<Subject>> getSubjects(ExamType examType, {String? track}) async {
    // By level, not by language: asking for a language alone listed a
    // master's subject under A Level and primary (owner-reported, 2026-12-29).
    final rows = await _client.get('/papers/subjects/', query: {
      'exam_type': '${examType.id}',
      if (track != null && track.isNotEmpty) 'track': track,
    }) as List;
    return rows.map((row) {
      return Subject(
        id: row['id'] as int,
        key: row['key'] as String,
        title: row['title'] as String,
        tint: IconChipTint.values.asNameMap()[row['tint']] ?? IconChipTint.blue,
        icon: iconForName(row['icon_name'] as String?),
        code: row['code'] as String? ?? '',
      );
    }).toList();
  }

  @override
  Future<Subject> createSubject({required String title, required String examTypeName, String? guestAccessToken}) async {
    final language = _francophoneExamNames.contains(examTypeName) ? 'fr' : 'en';
    final row = await _client.post(
      '/papers/subjects/',
      body: {'title': title, 'language': language},
      bearerTokenOverride: guestAccessToken,
    ) as Map<String, dynamic>;
    return Subject(
      id: row['id'] as int,
      key: row['key'] as String,
      title: row['title'] as String,
      tint: IconChipTint.values.asNameMap()[row['tint']] ?? IconChipTint.blue,
      icon: iconForName(row['icon_name'] as String?),
      code: row['code'] as String? ?? '',
    );
  }

  PaperEntry _paperFromJson(Map<String, dynamic> row) => PaperEntry(
        id: row['id'] as int,
        year: row['year'] as int,
        system: row['system'] as String?,
        track: row['track'] as String? ?? '',
        status: row['status'] as String,
        fileUrl: row['file_url'] as String?,
        createdAt: DateTime.tryParse(row['created_at'] as String? ?? ''),
        examBoard: row['exam_board'] as String? ?? '',
        subjectTitle: row['subject_title'] as String?,
        examTypeName: row['exam_type_name'] as String?,
        title: row['title'] as String? ?? '',
        institution: row['institution'] as String? ?? '',
        discipline: row['discipline'] as String? ?? '',
        supervisorName: row['supervisor_name'] as String? ?? '',
        categoryKey: row['category_key'] as String?,
        requiresUnlock: row['requires_unlock'] as bool? ?? false,
        isUnlocked: row['is_unlocked'] as bool? ?? false,
        hasMarkingGuide: row['has_marking_guide'] as bool? ?? false,
        paperDownloadUnlocked: row['paper_download_unlocked'] as bool? ?? true,
        paperDownloadPriceFcfa: row['paper_download_price_fcfa'] as int? ?? 0,
      );

  @override
  Future<PaperEntry> getPaperDetail(int paperId) async {
    final row = await _client.get('/papers/submissions/$paperId/');
    return _paperFromJson(row as Map<String, dynamic>);
  }

  @override
  Future<PaperEntry?> getLatestPublished() async {
    final rows = await _client.get('/papers/submissions/', query: {
      'status': 'PUBLISHED',
      'ordering': '-created_at',
    }) as List;
    if (rows.isEmpty) return null;
    return _paperFromJson(rows.first as Map<String, dynamic>);
  }

  @override
  Future<List<PaperEntry>> getPapers({
    required int categoryId,
    required int examTypeId,
    int? subjectId,
    ExamSystem? system,
    String? track,
  }) async {
    final query = <String, String>{
      'category': '$categoryId',
      'exam_type': '$examTypeId',
      'status': 'PUBLISHED',
    };
    if (subjectId != null) query['subject'] = '$subjectId';
    if (system != null) query['system'] = system.name;
    if (track != null && track.isNotEmpty) query['track'] = track;
    final rows = await _client.get('/papers/submissions/', query: query) as List;
    return rows.map((row) => _paperFromJson(row as Map<String, dynamic>)).toList();
  }

  @override
  Future<PaperEntry> submitPaper({
    required int categoryId,
    required int examTypeId,
    int? subjectId,
    ExamSystem? system,
    String? track,
    required int year,
    String examBoard = '',
    String title = '',
    String institution = '',
    String discipline = '',
    String supervisorName = '',
    required SubmissionFile file,
    String? guestAccessToken,
  }) async {
    final jsonFields = <String, Object?>{
      'category': categoryId,
      'exam_type': examTypeId,
      'year': year,
      'exam_board': examBoard,
      'subject': ?subjectId,
      if (system != null) 'system': system.name,
      if (track != null && track.isNotEmpty) 'track': track,
      if (title.isNotEmpty) 'title': title,
      if (institution.isNotEmpty) 'institution': institution,
      if (discipline.isNotEmpty) 'discipline': discipline,
      if (supervisorName.isNotEmpty) 'supervisor_name': supervisorName,
    };

    // Real fix (2026-08-30) for "the waiting time between the submission and
    // the submitted message is too long": a live timed test isolated the
    // bottleneck to Django's own synchronous re-upload of the file to
    // Supabase Storage. Ask for a presigned URL and PUT the bytes straight
    // there first — Django then only ever handles the small metadata
    // request below. Any failure at any step of this (local-disk dev server
    // has no presigning concept and 404s/503s; a flaky connection mid-PUT;
    // anything else) falls back to the always-reliable multipart path
    // rather than losing the submission over a plumbing hiccup.
    try {
      final presigned = await _client.post(
        '/papers/submissions/upload_url/',
        body: {'filename': file.fileName, 'content_type': file.mimeType ?? 'application/octet-stream'},
        bearerTokenOverride: guestAccessToken,
      ) as Map<String, dynamic>;

      await _client.putBytes(
        presigned['upload_url'] as String,
        bytes: file.bytes,
        contentType: file.mimeType,
      );

      final row = await _client.post(
        '/papers/submissions/',
        body: {...jsonFields, 'storage_key': presigned['storage_key']},
        bearerTokenOverride: guestAccessToken,
      );
      return _paperFromJson(row as Map<String, dynamic>);
    } catch (_) {
      // Falls through to the multipart path below.
    }

    final fields = jsonFields.map((key, value) => MapEntry(key, '$value'));
    final row = await _client.postMultipart(
      '/papers/submissions/',
      fileFieldName: 'uploaded_file',
      fileBytes: file.bytes,
      fileName: file.fileName,
      mimeType: file.mimeType,
      fields: fields,
      bearerTokenOverride: guestAccessToken,
    );
    return _paperFromJson(row as Map<String, dynamic>);
  }

  @override
  Future<void> recordView(int paperId) async {
    try {
      await _client.post('/papers/submissions/$paperId/view/');
    } on ApiException catch (e) {
      if (e.statusCode == 402) throw const PaywallException();
      rethrow;
    }
  }

  @override
  Future<void> recordAdWatch() async {
    await _client.post('/papers/ad-watch/');
  }

  @override
  Future<UnlockResult> unlockPaper(int paperId, {required String phoneNumber, String? redeemCode, MobileMoneyOperator? operator}) async {
    final row = await _client.post('/payments/unlock/', body: {
      'paper_submission': paperId,
      'phone_number': phoneNumber,
      if (redeemCode != null && redeemCode.isNotEmpty) 'redeem_code': redeemCode,
      if (operator != null) 'operator': operator.apiValue,
    });
    return _unlockResult(row as Map<String, dynamic>);
  }

  @override
  Future<UnlockResult> unlockPaperDownload(int paperId, {required String phoneNumber, MobileMoneyOperator? operator}) async {
    final row = await _client.post('/payments/unlock-download/', body: {
      'paper_submission': paperId,
      'phone_number': phoneNumber,
      if (operator != null) 'operator': operator.apiValue,
    });
    return _unlockResult(row as Map<String, dynamic>);
  }

  /// 201 returns the unlock itself (amount_paid); 202 returns the pending
  /// mobile money payment (a transaction row with a status) instead.
  UnlockResult _unlockResult(Map<String, dynamic> row) {
    if (row.containsKey('amount_paid')) return UnlockResult.unlocked(row['amount_paid'] as int);
    return UnlockResult.pending(MobileMoneyPayment.fromJson(row));
  }

  @override
  Future<MarkingGuide> getMarkingGuide(int paperId) async {
    try {
      final row = await _client.get('/papers/submissions/$paperId/guide/') as Map<String, dynamic>;
      final content = row['content'] as Map<String, dynamic>;
      final mcq = content['mcq'] as Map<String, dynamic>?;
      final nonMcq = content['non_mcq'] as List?;
      return MarkingGuide(
        mcqAnswers: mcq?.map((k, v) => MapEntry(k, '$v')) ?? const {},
        nonMcqQuestions: (nonMcq ?? const [])
            .map((q) => MarkingGuideQuestion(
                  questionType: q['question_type'] as String? ?? '',
                  text: q['text'] as String? ?? '',
                  answer: q['answer'] as String? ?? '',
                ))
            .toList(),
        publishedAt: DateTime.parse(row['published_at'] as String),
      );
    } on ApiException catch (e) {
      if (e.statusCode == 404) throw const GuideNotPublishedException();
      if (e.statusCode == 402) throw const GuideLockedException();
      rethrow;
    }
  }

  @override
  Future<void> reportPaper(int paperId, {required String reason, String details = ''}) async {
    try {
      await _client.post('/papers/submissions/$paperId/report/', body: {
        'reason': reason,
        if (details.isNotEmpty) 'details': details,
      });
    } on ApiException catch (e) {
      if (e.statusCode == 409) throw const AlreadyReportedException();
      rethrow;
    }
  }

  @override
  Future<PaperSummaryResult?> getPaperSummary(int paperId) async {
    try {
      final row = await _client.get('/ai/papers/$paperId/summary/') as Map<String, dynamic>;
      final status = PaperSummaryStatus.values.asNameMap()[row['status'] as String?];
      if (status == null) return null;
      return PaperSummaryResult(status: status, body: row['body'] as String?);
    } on ApiException catch (e) {
      // 402 (paywalled — shouldn't normally even be asked for, see this
      // method's own doc comment), 404 (not visible to this caller), and
      // 503 (AI_ENABLED off) are all real, valid "no summary" states, not
      // errors worth surfacing for a feature this optional.
      if (e.statusCode == 402 || e.statusCode == 404 || e.statusCode == 503) return null;
      rethrow;
    }
  }

  @override
  Future<ChatReply> sendChatMessage(int paperId, List<ChatMessage> messages) async {
    try {
      final row = await _client.post('/ai/papers/$paperId/chat/', body: {
        'messages': messages.map((m) => {'role': m.role, 'content': m.content}).toList(),
      }) as Map<String, dynamic>;
      return ChatReply(content: row['content'] as String, quotaRemaining: row['quota_remaining'] as int?);
    } on ApiException catch (e) {
      if (e.statusCode == 429) throw const ChatQuotaExceededException();
      rethrow;
    }
  }

  @override
  Stream<ChatStreamEvent> streamChatMessage(int paperId, List<ChatMessage> messages) async* {
    final frames = _client.postStream('/ai/papers/$paperId/chat/', body: {
      'messages': messages.map((m) => {'role': m.role, 'content': m.content}).toList(),
    });
    try {
      await for (final frame in frames) {
        if (frame['error'] == true) {
          yield ChatStreamEvent.error(frame['detail'] as String? ?? 'AI chat is currently unavailable.');
          return;
        }
        if (frame['done'] == true) {
          yield ChatStreamEvent.done(frame['quota_remaining'] as int?);
          return;
        }
        final delta = frame['delta'] as String?;
        if (delta != null) yield ChatStreamEvent.delta(delta);
      }
    } on ApiException catch (e) {
      // Same 429 the non-streaming path can hit — this always happens
      // before any delta arrives (the daily-quota check runs before Groq
      // is ever called), so it's still a clean thrown exception here, not
      // an in-band error frame.
      if (e.statusCode == 429) throw const ChatQuotaExceededException();
      rethrow;
    }
  }
}
