package com.smartaid.platform.analytics;

import com.smartaid.platform.common.SandboxAdapterStatus;
import java.util.List;
import java.util.Map;

public class AnalyticsDtos {
    public record DashboardOverview(
        long totalIncidents,
        long activeIncidents,
        long resolvedIncidents,
        double averageResponseTimeMinutes,
        double volunteerAcceptanceRatePercent,
        Map<String, Long> incidentsByType,
        Map<String, Long> incidentsByPriority,
        long totalHospitals,
        long totalAeds,
        long availableAmbulances,
        boolean demoBaseline,
        String dataSource,
        String disclaimer,
        List<SandboxAdapterStatus> adapters
    ) {
        public DashboardOverview(
            long totalIncidents,
            long activeIncidents,
            long resolvedIncidents,
            double averageResponseTimeMinutes,
            double volunteerAcceptanceRatePercent,
            Map<String, Long> incidentsByType,
            Map<String, Long> incidentsByPriority,
            long totalHospitals,
            long totalAeds,
            long availableAmbulances
        ) {
            this(
                totalIncidents,
                activeIncidents,
                resolvedIncidents,
                averageResponseTimeMinutes,
                volunteerAcceptanceRatePercent,
                incidentsByType,
                incidentsByPriority,
                totalHospitals,
                totalAeds,
                availableAmbulances,
                true,
                "LOCAL_SANDBOX",
                "Includes LOCAL_SANDBOX baseline KPIs for prototype evaluation only.",
                List.of()
            );
        }
    }

    public record StrategyEvaluation(
        String strategyName,
        String hospitalName,
        int travelTimeEtaMinutes,
        boolean hasSpecialty,
        boolean hasResource,
        int congestionLevel,
        double compositeScore,
        String explanation
    ) {}

    public record ResearchComparison(
        String incidentId,
        String emergencyType,
        double patientLatitude,
        double patientLongitude,
        StrategyEvaluation nearestHospital,
        StrategyEvaluation randomHospital,
        StrategyEvaluation smartErRecommendation,
        String conclusion
    ) {}

    public record ResearchReport(
        List<ResearchComparison> benchmarks,
        double nearestAverageScore,
        double randomAverageScore,
        double smartErAverageScore,
        String summaryNotes,
        boolean demoBaseline,
        String dataSource,
        String disclaimer
    ) {
        public ResearchReport(
            List<ResearchComparison> benchmarks,
            double nearestAverageScore,
            double randomAverageScore,
            double smartErAverageScore,
            String summaryNotes
        ) {
            this(
                benchmarks,
                nearestAverageScore,
                randomAverageScore,
                smartErAverageScore,
                summaryNotes,
                true,
                "LOCAL_SANDBOX",
                "Simulated comparison using straight-line 39 km/h ETA heuristic and seeded/manual congestion values; not live traffic or clinical telemetry."
            );
        }
    }
}
