
class DashboardSummary {
  final int totalSessions;
  final int completedSessions;
  final int averageScore;
  final int bestScore;
  final Map<String, int> moduleBreakdown;
  final Map<String, int> bestScoreByModule;
  final List<String> strengths;
  final List<String> improvements;
  final String tip;

  DashboardSummary({
    required this.totalSessions,
    required this.completedSessions,
    required this.averageScore,
    required this.bestScore,
    required this.moduleBreakdown,
    required this.bestScoreByModule,
    this.strengths = const [],
    this.improvements = const [],
    this.tip = "",
  });

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    final summary = json['summary'] ?? {};
    final feedback = summary['latestFeedback'];
    return DashboardSummary(
      totalSessions: summary['totalSessions'] ?? 0,
      completedSessions: summary['completedSessions'] ?? 0,
      averageScore: summary['averageScore'] ?? 0,
      bestScore: summary['bestScore'] ?? 0,
      moduleBreakdown: Map<String, int>.from(summary['moduleBreakdown'] ?? {}),
      bestScoreByModule: Map<String, int>.from(summary['bestScoreByModule'] ?? {}),
      strengths: feedback != null ? List<String>.from(feedback['strengths'] ?? []) : [],
      improvements: feedback != null ? List<String>.from(feedback['improvements'] ?? []) : [],
      tip: feedback != null ? (feedback['tip'] ?? "") : "",
    );
  }

  factory DashboardSummary.initial() {
    return DashboardSummary(
      totalSessions: 0,
      completedSessions: 0,
      averageScore: 0,
      bestScore: 0,
      moduleBreakdown: {'RESUME': 0, 'HR': 0, 'WEBSITE': 0, 'INTRO': 0},
      bestScoreByModule: {'RESUME': 0, 'HR': 0, 'WEBSITE': 0, 'INTRO': 0},
    );
  }
}

class RadarData {
  final Map<String, Map<String, int>> data;

  RadarData({required this.data});

  factory RadarData.fromJson(Map<String, dynamic> json) {
    final radar = json['radarData'];
    final parsed = <String, Map<String, int>>{};
    if (radar is Map) {
      radar.forEach((mod, dims) {
        if (dims is! Map) return;
        final rawKey = mod.toString().trim().toUpperCase();
        final modKey = rawKey == 'SELF_INTRO' ? 'INTRO' : rawKey;
        final converted = <String, int>{};
        dims.forEach((k, v) {
          final parsedScore = v is num
              ? (v.isFinite ? v.round() : null)
              : int.tryParse(v?.toString() ?? '') ??
                  double.tryParse(v?.toString() ?? '')?.round();
          if (parsedScore != null) {
            converted[k.toString()] = parsedScore.clamp(0, 100);
          }
        });
        parsed[modKey] = converted;
      });
    }
    return RadarData(data: parsed);
  }

  factory RadarData.initial() {
    return RadarData(data: {});
  }

  static String _normalizeModule(String module) {
    final key = module.trim().toUpperCase();
    return key == 'SELF_INTRO' ? 'INTRO' : key;
  }

  bool hasDataForModule(String module) {
    final modKey = _normalizeModule(module);
    final dims = data[modKey];
    return dims != null && dims.isNotEmpty;
  }

  Map<String, double> getDimensionsForModule(String module) {
    final modKey = _normalizeModule(module);
    if (!data.containsKey(modKey) || data[modKey]!.isEmpty) {
      // Default placeholder radar data to keep UI beautiful even when empty
      return {
        "Comm": 0.0,
        "Tech": 0.0,
        "Logic": 0.0,
        "Fit": 0.0,
        "Conf": 0.0,
        "Lead": 0.0,
      };
    }

    Map<String, double> result = {};
    data[modKey]!.forEach((dim, score) {
      // FULL LABEL FIX: dimensions were truncated to 4 characters ("Tech",
      // "Clar", "Stru"...) which read as cryptic codes on the radar. Pass
      // the full name through, just prettified: camelCase gets spaces
      // ("technicalVocabulary" -> "Technical Vocabulary") and the first
      // letter is capitalized. The chart painter wraps long names onto two
      // centered lines.
      String key = dim.replaceAllMapped(
        RegExp(r'([a-z])([A-Z])'),
        (m) => '${m[1]} ${m[2]}',
      );
      if (key.isNotEmpty) {
        key = key[0].toUpperCase() + key.substring(1);
      }
      result[key] = score / 100.0;
    });
    return result;
  }
}
