import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/network/connection_failure.dart';
import '../core/services/job_match_service.dart';

class JobMatchProvider extends ChangeNotifier {
  JobMatchProvider({JobMatchService? service, this.analysisId})
    : _service = service ?? JobMatchService();

  final JobMatchService _service;
  final String? analysisId;
  JobMatchState? state;
  String? error;
  bool submitting = false;
  bool _disposed = false;
  Future<void>? _refresh;
  Timer? _poll;
  DateTime? _pollUntil;

  JobMatchProvider forAnalysis(String id) =>
      JobMatchProvider(service: _service, analysisId: id);

  Future<SavedJobMatchesPage> list({String? cursor}) =>
      _service.list(cursor: cursor);

  Future<void> refresh() {
    if (_disposed || submitting) return Future.value();
    return _refresh ??= _load();
  }

  Future<void> _load() async {
    try {
      final id = analysisId;
      final current = await (id == null
          ? _service.load()
          : _service.loadAnalysis(id));
      if (_disposed) return;
      state = current;
      error = null;
      _schedulePoll();
    } catch (failure) {
      if (!_disposed) error = messageFor(failure);
    } finally {
      _refresh = null;
      if (!_disposed) notifyListeners();
    }
  }

  Future<String?> analyze(
    Map<String, dynamic> input, {
    String? pdfName,
    Uint8List? pdfBytes,
  }) async {
    final admitted = await _submit(() async {
      if (pdfName != null && pdfBytes != null) {
        final key = await _service.uploadPdf(pdfName, pdfBytes);
        if (_disposed) return null;
        input = {...input, 'jobPdfKey': key};
      }
      return _service.submit(input);
    });
    return admitted?.pendingAnalysisId ?? admitted?.result?.id;
  }

  Future<void> regenerate(JobMatchResult result) => _submit(
    () => _service.submit({
      'analysisId': result.id,
      'regenerationsRemaining': result.regenerationsRemaining,
    }),
  );

  Future<JobMatchState?> _submit(
    Future<JobMatchState?> Function() request,
  ) async {
    if (_disposed || submitting || state?.pending != null) return null;
    submitting = true;
    error = null;
    _poll?.cancel();
    notifyListeners();
    try {
      await _refresh;
      if (_disposed) return null;
      if (state?.pending != null) {
        _schedulePoll();
        return null;
      }
      final admitted = await request();
      if (_disposed || admitted == null) return null;
      if (analysisId != null) {
        state = admitted;
        _pollUntil = null;
        _schedulePoll();
      }
      return admitted;
    } catch (failure) {
      if (!_disposed) {
        error = messageFor(failure);
        // Admission may have reached the server even if its response was lost.
        if (analysisId != null &&
            failure is DioException &&
            failure.response == null) {
          _poll = Timer(const Duration(seconds: 2), refresh);
        }
      }
      return null;
    } finally {
      submitting = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _schedulePoll() {
    _poll?.cancel();
    if (state?.pending == null) {
      _pollUntil = null;
      return;
    }
    final until = _pollUntil ??= DateTime.now().add(const Duration(minutes: 3));
    if (DateTime.now().isBefore(until)) {
      _poll = Timer(const Duration(seconds: 3), refresh);
    } else {
      _pollUntil = null;
      error =
          'Your analysis is still processing. Check its status in a moment.';
    }
  }

  static String messageFor(Object failure, {bool savedList = false}) {
    if (isConnectionFailure(failure)) return noConnectionMessage;
    if (failure is DioException) {
      final data = failure.response?.data;
      if (data is Map) {
        if (data['message'] == 'Missing Authentication Token') {
          return savedList
              ? 'Saved analyses are unavailable on this server.'
              : 'Job Match sessions are unavailable on this server.';
        }
        final message = data['error'];
        if (message is String && message.isNotEmpty) return message;
      }
    }
    return savedList
        ? 'Saved analyses could not be loaded.'
        : 'Job Match could not be loaded. Try again.';
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    super.dispose();
  }
}
