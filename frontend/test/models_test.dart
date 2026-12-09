import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/models/dashboard_model.dart';
import 'package:frontend/core/models/session_model.dart';
import 'package:frontend/core/models/resume_model.dart';
import 'package:frontend/core/models/feedback_report_model.dart';

void main() {
  group('Model Serialization Tests', () {
    test('DashboardSummary.fromJson should parse correctly', () {
      final json = {
        'summary': {
          'totalSessions': 10,
          'completedSessions': 8,
          'averageScore': 75,
          'bestScore': 90,
          'moduleBreakdown': {'RESUME': 5},
          'latestFeedback': {
            'strengths': ['Comm'],
            'improvements': ['Speed'],
            'tip': 'Keep practicing'
          }
        }
      };

      final summary = DashboardSummary.fromJson(json);

      expect(summary.totalSessions, 10);
      expect(summary.averageScore, 75);
      expect(summary.strengths, contains('Comm'));
      expect(summary.tip, 'Keep practicing');
    });

    test('RadarData.fromJson should parse correctly and map labels', () {
      final json = {
        'radarData': {
          'RESUME': {
            'clarity': 80,
            'fluency': 70
          }
        }
      };

      final radar = RadarData.fromJson(json);
      final mapped = radar.getDimensionsForModule('RESUME');

      // Labels are now passed through in full (prettified + capitalized)
      // rather than truncated to 4 chars, and scores are normalized to 0–1.
      expect(mapped['Clarity'], 0.8);
      expect(mapped['Fluency'], 0.7);
    });

    test('SessionModel.fromJson should parse correctly', () {
      final json = {
        'sessionId': 's1',
        'userId': 'u1',
        'moduleType': 'HR',
        'startedAt': 123456789,
        'accumulatedScores': {
          'Communication': 80,
          'Technical': 90,
          'Behavioral': 87
        }
      };

      final session = SessionModel.fromJson(json);

      expect(session.sessionId, 's1');
      expect(session.score, 86); // (80+90+87)/3 = 85.66 -> 86 rounded
      expect(session.topic, 'Behavioral Skills');
    });

    test(
      'SessionModel.score prefers assessmentOverallScore over unweighted dimensions',
      () {
        final session = SessionModel.fromJson({
          'sessionId': 's2',
          'userId': 'u1',
          'moduleType': 'INTRO',
          'startedAt': 123456789,
          'accumulatedScores': {
            'Relevance': 100.0,
            'Specific Evidence': 50.0,
            'Structure': 25.0,
            'Clarity': 100.0,
          },
          'assessmentOverallScore': 66.3,
        });
        expect(session.score, 66);

        final fractional = SessionModel.fromJson({
          'sessionId': 's3',
          'userId': 'u1',
          'moduleType': 'HR',
          'startedAt': 123456789,
          'accumulatedScores': {'A': 73.8, 'B': 74.0},
        });
        expect(fractional.score, 74);
      },
    );

    test('ResumeModel.fromJson should parse correctly', () {
      final json = {
        'resumeId': 'r1',
        'fileName': 'resume.pdf',
        'fileSize': 1024,
        'status': 'parsed',
        'parsedData': {
          'skills': ['Dart', 'Flutter']
        },
        'updatedAt': '2026-05-11T12:00:00Z'
      };

      final resume = ResumeModel.fromJson(json);

      expect(resume.resumeId, 'r1');
      expect(resume.parsedData?.skills, contains('Dart'));
    });

    test('FeedbackReportModel.fromJson should parse correctly', () {
      final json = {
        'sessionId': 'f1',
        'overallScore': 88.0,
        'strengths': ['S1'],
        'weaknesses': ['W1'],
        'dimensionScores': {'Comm': 85.0},
        'recommendations': ['R1'],
        'executiveSummary': 'Good performance.'
      };

      final report = FeedbackReportModel.fromJson(json);

      expect(report.sessionId, 'f1');
      expect(report.overallScore, 88.0);
      expect(report.strengths, contains('S1'));
      expect(report.executiveSummary, 'Good performance.');
    });

    test('RadarData.fromJson coerces double values and normalizes SELF_INTRO', () {
      final radar = RadarData.fromJson({
        'radarData': {
          'SELF_INTRO': {'Clarity': 78.6, 'Structure': '84'},
          'OVERALL': {'Clarity': 78.6},
        }
      });

      expect(radar.hasDataForModule('intro'), true);
      expect(radar.hasDataForModule('hr'), false);
      expect(radar.getDimensionsForModule('intro')['Clarity'], closeTo(0.79, 0.001));
      expect(radar.getDimensionsForModule('intro')['Structure'], closeTo(0.84, 0.001));
    });
  });
}
