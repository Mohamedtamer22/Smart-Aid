package com.smartaid.platform.analytics;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.smartaid.platform.common.SandboxAdapterStatus;
import com.smartaid.platform.config.SmartErProperties;
import com.smartaid.platform.config.SystemWeightsService;
import com.smartaid.platform.incident.EmergencyType;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.resource.AedDeviceRepository;
import com.smartaid.platform.resource.AmbulanceRepository;
import com.smartaid.platform.smarter.Hospital;
import com.smartaid.platform.smarter.HospitalCapabilityRepository;
import com.smartaid.platform.smarter.HospitalRepository;
import com.smartaid.platform.smarter.SmartErService;
import com.smartaid.platform.volunteer.EmergencyResponse;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import com.smartaid.platform.volunteer.MissionStatus;
import java.lang.reflect.Field;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class AnalyticsServiceTest {
    private IncidentRepository incidents;
    private HospitalRepository hospitals;
    private HospitalCapabilityRepository capabilities;
    private SmartErService smartEr;
    private AedDeviceRepository aeds;
    private AmbulanceRepository ambulances;
    private EmergencyResponseRepository emergencyResponses;
    private AnalyticsService service;

    @BeforeEach
    void setUp() {
        incidents = mock(IncidentRepository.class);
        hospitals = mock(HospitalRepository.class);
        capabilities = mock(HospitalCapabilityRepository.class);
        smartEr = mock(SmartErService.class);
        aeds = mock(AedDeviceRepository.class);
        ambulances = mock(AmbulanceRepository.class);
        emergencyResponses = mock(EmergencyResponseRepository.class);
        service = new AnalyticsService(incidents, hospitals, capabilities, smartEr, aeds, ambulances, emergencyResponses);
    }

    @Test
    void getDashboard_returns_correct_kpis_and_flags_demo_baseline_when_no_missions_exist() {
        EmergencyType cardiac = new EmergencyType("CARDIAC", "Cardiac");
        Incident i1 = new Incident(UUID.randomUUID(), cardiac, 30.0, 31.0, null, "CRITICAL");
        i1.setId(UUID.randomUUID());

        when(incidents.findAll()).thenReturn(List.of(i1));
        when(hospitals.count()).thenReturn(5L);
        when(aeds.count()).thenReturn(12L);
        when(ambulances.findByStatus("AVAILABLE")).thenReturn(List.of());
        when(emergencyResponses.findAll()).thenReturn(List.of());

        AnalyticsDtos.DashboardOverview dashboard = service.getDashboard();
        assertEquals(1, dashboard.totalIncidents());
        assertEquals(1, dashboard.activeIncidents());
        assertEquals(5, dashboard.totalHospitals());
        assertEquals(12, dashboard.totalAeds());
        assertEquals(8.4, dashboard.averageResponseTimeMinutes());
        assertEquals(91.5, dashboard.volunteerAcceptanceRatePercent());
        assertTrue(dashboard.demoBaseline());
        assertEquals("LOCAL_SANDBOX", dashboard.dataSource());
        assertNotNull(dashboard.disclaimer());
        assertEquals(6, dashboard.adapters().size());
    }

    @Test
    void getDashboard_computes_real_metrics_when_mission_timings_exist() throws Exception {
        when(incidents.findAll()).thenReturn(List.of());
        when(hospitals.count()).thenReturn(2L);
        when(aeds.count()).thenReturn(4L);
        when(ambulances.findByStatus("AVAILABLE")).thenReturn(List.of());

        EmergencyResponse r1 = new EmergencyResponse(UUID.randomUUID(), UUID.randomUUID(), 5);
        EmergencyResponse r2 = new EmergencyResponse(UUID.randomUUID(), UUID.randomUUID(), 7);
        r2.moveTo(MissionStatus.CANCELLED);

        Instant accepted = Instant.now().minusSeconds(240);
        Instant arrived = accepted.plusSeconds(240); // 4.0 minutes
        setField(r1, "acceptedAt", accepted);
        setField(r1, "arrivedAt", arrived);

        when(emergencyResponses.findAll()).thenReturn(List.of(r1, r2));

        AnalyticsDtos.DashboardOverview dashboard = service.getDashboard();
        assertFalse(dashboard.demoBaseline());
        assertEquals("DATABASE_COMPUTED", dashboard.dataSource());
        assertEquals(4.0, dashboard.averageResponseTimeMinutes());
        assertEquals(50.0, dashboard.volunteerAcceptanceRatePercent());
    }

    @Test
    void runHospitalStrategiesComparison_generates_three_way_benchmark_with_sandbox_metadata() {
        EmergencyType cardiac = new EmergencyType("CARDIAC", "Cardiac");
        Incident incident = new Incident(UUID.randomUUID(), cardiac, 30.0, 31.0, null, "CRITICAL");
        incident.setId(UUID.randomUUID());

        Hospital h1 = new Hospital("Central Hospital", 30.01, 31.01, true, 20);
        h1.setId(UUID.randomUUID());
        Hospital h2 = new Hospital("Regional Medical", 30.05, 31.05, true, 10);
        h2.setId(UUID.randomUUID());

        when(incidents.findAllByOrderByCreatedAtDesc()).thenReturn(List.of(incident));
        when(hospitals.findByVerifiedTrue()).thenReturn(List.of(h1, h2));
        when(capabilities.hasSpecialty(any(), any())).thenReturn(true);
        when(capabilities.hasAvailableResource(any(), any())).thenReturn(true);

        when(smartEr.rank(anyList())).thenReturn(List.of(
            new SmartErService.HospitalRecommendation(h1.getId(), h1.getName(), 92.5, 4, 85.0, 100.0, 100.0, 80.0, List.of("Verified specialty match"))
        ));

        AnalyticsDtos.ResearchReport report = service.runHospitalStrategiesComparison();
        assertNotNull(report);
        assertEquals(1, report.benchmarks().size());
        assertTrue(report.demoBaseline());
        assertEquals("LOCAL_SANDBOX", report.dataSource());
        assertNotNull(report.disclaimer());

        AnalyticsDtos.ResearchComparison trial = report.benchmarks().get(0);
        assertEquals("Nearest Hospital", trial.nearestHospital().strategyName());
        assertEquals("Random Suitable Hospital", trial.randomHospital().strategyName());
        assertEquals("Smart ER Recommendation", trial.smartErRecommendation().strategyName());
        assertTrue(trial.smartErRecommendation().compositeScore() > 0);
    }

    @Test
    void sandboxAdapters_lists_all_local_sandbox_adapters() {
        List<SandboxAdapterStatus> adapters = service.sandboxAdapters();
        assertEquals(6, adapters.size());
        assertTrue(adapters.stream().anyMatch(a -> "fcm_push_notifications".equals(a.adapterKey())));
        assertTrue(adapters.stream().allMatch(a -> "LOCAL_SANDBOX".equals(a.mode()) && a.simulated()));
    }

    @Test
    void runHospitalStrategiesComparison_delegates_scoring_to_smartEr_and_systemWeights() {
        SystemWeightsService weightsService = mock(SystemWeightsService.class);
        when(weightsService.smartErWeights()).thenReturn(new SmartErProperties(0.40, 0.20, 0.20, 0.20));
        SmartErService realSmartEr = new SmartErService(new SmartErProperties(0.30, 0.30, 0.25, 0.15), weightsService);
        AnalyticsService weightedAnalytics = new AnalyticsService(
            incidents, hospitals, capabilities, realSmartEr, aeds, ambulances, emergencyResponses, null, weightsService
        );

        EmergencyType cardiac = new EmergencyType("CARDIAC", "Cardiac");
        Incident incident = new Incident(UUID.randomUUID(), cardiac, 30.0, 31.0, null, "CRITICAL");
        incident.setId(UUID.randomUUID());

        Hospital h1 = new Hospital("Near Hospital", 30.01, 31.01, true, 50);
        h1.setId(UUID.randomUUID());
        Hospital h2 = new Hospital("Clear Hospital", 30.03, 31.03, true, 10);
        h2.setId(UUID.randomUUID());

        when(incidents.findAllByOrderByCreatedAtDesc()).thenReturn(List.of(incident));
        when(hospitals.findByVerifiedTrue()).thenReturn(List.of(h1, h2));
        when(capabilities.hasSpecialty(any(), any())).thenReturn(true);
        when(capabilities.hasAvailableResource(any(), any())).thenReturn(true);

        AnalyticsDtos.ResearchReport report = weightedAnalytics.runHospitalStrategiesComparison();
        assertEquals(1, report.benchmarks().size());
        AnalyticsDtos.ResearchComparison trial = report.benchmarks().get(0);
        assertEquals(trial.nearestHospital().hospitalName(), "Near Hospital");
        assertTrue(trial.smartErRecommendation().compositeScore() >= trial.nearestHospital().compositeScore());
    }

    private void setField(Object target, String name, Object value) throws Exception {
        Field field = target.getClass().getDeclaredField(name);
        field.setAccessible(true);
        field.set(target, value);
    }
}
