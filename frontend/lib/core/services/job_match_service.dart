import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import '../network/dio_client.dart';

class JobMatchResult {
  JobMatchResult.fromJson(Map<String, dynamic> json)
    : id = json['analysisId'] as String,
      resumeId = json['resumeId'] as String,
      resumeName = json['resumeName'] as String? ?? '',
      roleTitle = json['roleTitle'] as String? ?? 'Unknown role',
      score = (json['matchScore'] as num?)?.toInt() ?? 0,
      threshold = (json['threshold'] as num?)?.toInt() ?? 60,
      eligible = json['eligible'] == true,
      verdict = json['verdict'] as String? ?? '',
      matched = _strings(json['matchedSkills']),
      gaps = _strings(json['missingSkills']),
      questions = _strings(json['expectedQuestions']),
      suggestedAnswers = _suggestedAnswers(json),
      regenerationsRemaining =
          (json['regenerationsRemaining'] as num?)?.toInt() ?? 0;

  final String id, resumeId, resumeName, roleTitle, verdict;
  final int score, threshold, regenerationsRemaining;
  final bool eligible;
  final List<String> matched, gaps, questions;
  final List<List<String>> suggestedAnswers;

  static List<String> _strings(Object? value) =>
      value is List ? List.unmodifiable(value.whereType<String>()) : const [];

  static List<List<String>> _suggestedAnswers(Map<String, dynamic> json) {
    final questions = json['expectedQuestions'];
    final answers = json['suggestedAnswers'];
    if (questions is! List || answers is! List) return const [];
    return List.unmodifiable([
      for (var i = 0; i < questions.length; i++)
        if (questions[i] is String)
          i < answers.length ? _strings(answers[i]) : const <String>[],
    ]);
  }
}

class JobMatchState {
  JobMatchState.fromJson(Map<String, dynamic> json)
    : result = json['analysis'] is Map<String, dynamic>
          ? JobMatchResult.fromJson(json['analysis'])
          : null,
      pending = json['pending'] as String?,
      pendingAnalysisId = json['pendingAnalysisId'] as String?,
      problem = json['problem']?['message'] as String?,
      canPasteText = json['problem']?['canPasteText'] == true;

  final JobMatchResult? result;
  final String? pending, pendingAnalysisId, problem;
  final bool canPasteText;
}

class SavedJobMatch {
  SavedJobMatch.fromJson(Map<String, dynamic> json)
    : id = json['analysisId'] as String,
      title = json['roleTitle'] as String? ?? 'Unknown role',
      date = DateTime.tryParse(json['createdAt'] as String? ?? ''),
      score = (json['matchScore'] as num?)?.toInt() ?? 0;

  final String id, title;
  final DateTime? date;
  final int score;
}

class SavedJobMatchesPage {
  SavedJobMatchesPage.fromJson(Map<String, dynamic> json)
    : sessions = List.unmodifiable(
        (json['sessions'] as List).map(
          (item) => SavedJobMatch.fromJson(item as Map<String, dynamic>),
        ),
      ),
      nextCursor = json['nextCursor'] as String?,
      pendingAnalysisId = json['pendingAnalysisId'] as String?,
      problem = json['problem']?['message'] as String?;

  final List<SavedJobMatch> sessions;
  final String? nextCursor, pendingAnalysisId, problem;
}

class JobMatchService {
  JobMatchService({Dio? dio}) : _dio = dio ?? DioClient().dio;

  final Dio _dio;

  Future<JobMatchState> load() async =>
      _decode(await _dio.get(ApiConstants.jdSession));

  Future<JobMatchState> loadAnalysis(String analysisId) async => _decode(
    await _dio.get(
      ApiConstants.jdSession,
      queryParameters: {'analysisId': analysisId},
    ),
  );

  Future<SavedJobMatchesPage> list({String? cursor}) async {
    final response = await _dio.get(
      ApiConstants.jdSessions,
      queryParameters: {'cursor': ?cursor},
    );
    return SavedJobMatchesPage.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  Future<JobMatchState> submit(Map<String, dynamic> input) async =>
      _decode(await _dio.post(ApiConstants.jdSession, data: input));

  Future<String> uploadPdf(String name, Uint8List bytes) async {
    final response = await _dio.post(
      ApiConstants.jdUploadUrl,
      data: {'fileName': name, 'fileSize': bytes.length},
    );
    final data = response.data['data'] ?? response.data;
    final storage = Dio();
    try {
      await storage.putUri(
        Uri.parse(data['uploadUrl'] as String),
        data: Stream.fromIterable([bytes]),
        options: Options(
          headers: {
            'Content-Type': 'application/pdf',
            Headers.contentLengthHeader: bytes.length,
          },
        ),
      );
    } finally {
      storage.close(force: true);
    }
    return data['jobPdfKey'] as String;
  }

  JobMatchState _decode(Response<dynamic> response) =>
      JobMatchState.fromJson(response.data['data'] as Map<String, dynamic>);
}
