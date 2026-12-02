import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';

class DashboardOverview {
  const DashboardOverview({
    required this.totalIncidents,
    required this.activeIncidents,
    required this.resolvedIncidents,
    required this.averageResponseTimeMinutes,
    required this.volunteerAcceptanceRatePercent,
    required this.incidentsByType,
    required this.incidentsByPriority,
    required this.totalHospitals,
    required this.totalAeds,
    required this.availableAmbulances,
  });

  final int totalIncidents;
  final int activeIncidents;
  final int resolvedIncidents;
  final double averageResponseTimeMinutes;
  final double volunteerAcceptanceRatePercent;
  final Map<String, int> incidentsByType;
  final Map<String, int> incidentsByPriority;
  final int totalHospitals;
  final int totalAeds;
  final int availableAmbulances;

  factory DashboardOverview.fromJson(Map<String, dynamic> json) =>
      DashboardOverview(
        totalIncidents: json['totalIncidents'] as int? ?? 0,
        activeIncidents: json['activeIncidents'] as int? ?? 0,
        resolvedIncidents: json['resolvedIncidents'] as int? ?? 0,
        averageResponseTimeMinutes:
            (json['averageResponseTimeMinutes'] as num?)?.toDouble() ?? 0.0,
        volunteerAcceptanceRatePercent:
            (json['volunteerAcceptanceRatePercent'] as num?)?.toDouble() ?? 0.0,
        incidentsByType:
            (json['incidentsByType'] as Map<String, dynamic>?)?.map(
              (k, v) => MapEntry(k, v as int),
            ) ??
            {},
        incidentsByPriority:
            (json['incidentsByPriority'] as Map<String, dynamic>?)?.map(
              (k, v) => MapEntry(k, v as int),
            ) ??
            {},
        totalHospitals: json['totalHospitals'] as int? ?? 0,
        totalAeds: json['totalAeds'] as int? ?? 0,
        availableAmbulances: json['availableAmbulances'] as int? ?? 0,
      );
}

class StrategyEvaluation {
  const StrategyEvaluation({
    required this.strategyName,
    required this.hospitalName,
    required this.travelTimeEtaMinutes,
    required this.hasSpecialty,
    required this.hasResource,
    required this.congestionLevel,
    required this.compositeScore,
    required this.explanation,
  });

  final String strategyName;
  final String hospitalName;
  final int travelTimeEtaMinutes;
  final bool hasSpecialty;
  final bool hasResource;
  final int congestionLevel;
  final double compositeScore;
  final String explanation;

  factory StrategyEvaluation.fromJson(Map<String, dynamic> json) =>
      StrategyEvaluation(
        strategyName: json['strategyName'] as String,
        hospitalName: json['hospitalName'] as String,
        travelTimeEtaMinutes: json['travelTimeEtaMinutes'] as int? ?? 0,
        hasSpecialty: json['hasSpecialty'] as bool? ?? false,
        hasResource: json['hasResource'] as bool? ?? false,
        congestionLevel: json['congestionLevel'] as int? ?? 0,
        compositeScore: (json['compositeScore'] as num).toDouble(),
        explanation: json['explanation'] as String? ?? '',
      );
}

class ResearchComparison {
  const ResearchComparison({
    required this.incidentId,
    required this.emergencyType,
    required this.nearestHospital,
    required this.randomHospital,
    required this.smartErRecommendation,
    required this.conclusion,
  });

  final String incidentId;
  final String emergencyType;
  final StrategyEvaluation nearestHospital;
  final StrategyEvaluation randomHospital;
  final StrategyEvaluation smartErRecommendation;
  final String conclusion;

  factory ResearchComparison.fromJson(Map<String, dynamic> json) =>
      ResearchComparison(
        incidentId: json['incidentId'] as String,
        emergencyType: json['emergencyType'] as String,
        nearestHospital: StrategyEvaluation.fromJson(
          json['nearestHospital'] as Map<String, dynamic>,
        ),
        randomHospital: StrategyEvaluation.fromJson(
          json['randomHospital'] as Map<String, dynamic>,
        ),
        smartErRecommendation: StrategyEvaluation.fromJson(
          json['smartErRecommendation'] as Map<String, dynamic>,
        ),
        conclusion: json['conclusion'] as String? ?? '',
      );
}

class ResearchReport {
  const ResearchReport({
    required this.benchmarks,
    required this.nearestAverageScore,
    required this.randomAverageScore,
    required this.smartErAverageScore,
    required this.summaryNotes,
  });

  final List<ResearchComparison> benchmarks;
  final double nearestAverageScore;
  final double randomAverageScore;
  final double smartErAverageScore;
  final String summaryNotes;

  factory ResearchReport.fromJson(Map<String, dynamic> json) => ResearchReport(
    benchmarks: (json['benchmarks'] as List<dynamic>)
        .map((e) => ResearchComparison.fromJson(e as Map<String, dynamic>))
        .toList(),
    nearestAverageScore: (json['nearestAverageScore'] as num).toDouble(),
    randomAverageScore: (json['randomAverageScore'] as num).toDouble(),
    smartErAverageScore: (json['smartErAverageScore'] as num).toDouble(),
    summaryNotes: json['summaryNotes'] as String? ?? '',
  );
}

class AnalyticsRepository {
  AnalyticsRepository(this._api);
  final ApiClient _api;

  Future<DashboardOverview> getDashboard() async {
    try {
      final response = await _api.get<Map<String, dynamic>>(
        '/api/analytics/dashboard',
      );
      return DashboardOverview.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<ResearchReport> runComparison() async {
    try {
      final response = await _api.get<Map<String, dynamic>>(
        '/api/analytics/research/smart-er-comparison',
      );
      return ResearchReport.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }
}
