package com.smartaid.platform.map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyCollection;
import static org.mockito.ArgumentMatchers.anyIterable;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.smartaid.platform.auth.Role;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.config.DispatchProperties;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.healthcare.MedicalHandover;
import com.smartaid.platform.healthcare.MedicalHandoverRepository;
import com.smartaid.platform.incident.EmergencyType;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.incident.IncidentStatus;
import com.smartaid.platform.resource.AedDevice;
import com.smartaid.platform.resource.AedDeviceRepository;
import com.smartaid.platform.resource.Ambulance;
import com.smartaid.platform.resource.AmbulanceRepository;
import com.smartaid.platform.smarter.HospitalDtos;
import com.smartaid.platform.smarter.HospitalService;
import com.smartaid.platform.volunteer.EmergencyResponse;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import com.smartaid.platform.volunteer.VolunteerCertificationRepository;
import com.smartaid.platform.volunteer.VolunteerProfile;
import com.smartaid.platform.volunteer.VolunteerProfileRepository;
import com.smartaid.platform.volunteer.VolunteerSkillRepository;
import java.lang.reflect.Field;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

class MapServiceTest {
    private IncidentRepository incidents;
    private EmergencyResponseRepository responses;
    private VolunteerProfileRepository volunteerProfiles;
    private VolunteerCertificationRepository certifications;
    private VolunteerSkillRepository volunteerSkills;
    private UserAccountRepository users;
    private HospitalService hospitalService;
    private AedDeviceRepository aeds;
    private AmbulanceRepository ambulances;
    private MedicalHandoverRepository handovers;
    private MapService mapService;

    private UUID citizenId;
    private UUID otherCitizenId;
    private UUID volunteerId;
    private UUID peerVolunteerId;
    private UUID emsId;
    private UUID hospitalUserId;

    private Incident searchingIncident;
    private Incident hospitalIncident;

    @BeforeEach
    void setUp() throws Exception {
        incidents = mock(IncidentRepository.class);
        responses = mock(EmergencyResponseRepository.class);
        volunteerProfiles = mock(VolunteerProfileRepository.class);
        certifications = mock(VolunteerCertificationRepository.class);
        volunteerSkills = mock(VolunteerSkillRepository.class);
        users = mock(UserAccountRepository.class);
        hospitalService = mock(HospitalService.class);
        aeds = mock(AedDeviceRepository.class);
        ambulances = mock(AmbulanceRepository.class);
        handovers = mock(MedicalHandoverRepository.class);

        mapService = new MapService(
            incidents, responses, volunteerProfiles, certifications, volunteerSkills,
            users, hospitalService, aeds, ambulances, handovers, new DispatchProperties(15.0)
        );

        citizenId = UUID.randomUUID();
        otherCitizenId = UUID.randomUUID();
        volunteerId = UUID.randomUUID();
        peerVolunteerId = UUID.randomUUID();
        emsId = UUID.randomUUID();
        hospitalUserId = UUID.randomUUID();

        searchingIncident = new Incident(citizenId, new EmergencyType("CARDIAC", "Cardiac"), 30.045, 31.236, "Citizen SOS", "CRITICAL");
        searchingIncident.setId(UUID.randomUUID());
        searchingIncident.moveTo(IncidentStatus.SEARCHING);

        hospitalIncident = new Incident(otherCitizenId, new EmergencyType("TRAUMA", "Trauma"), 30.050, 31.240, "ER Arrival", "HIGH");
        hospitalIncident.setId(UUID.randomUUID());
        hospitalIncident.moveTo(IncidentStatus.HOSPITAL_SELECTED);

        when(incidents.findByStatusInOrderByCreatedAtDesc(anyCollection())).thenReturn(List.of(searchingIncident, hospitalIncident));
        when(incidents.findByReporterIdOrderByCreatedAtDesc(citizenId)).thenReturn(List.of(searchingIncident));
        when(incidents.findByReporterIdOrderByCreatedAtDesc(otherCitizenId)).thenReturn(List.of(hospitalIncident));
        when(hospitalService.listVerifiedHospitals()).thenReturn(List.of(
            new HospitalDtos.HospitalResponse(UUID.randomUUID().toString(), "DEMO • Cairo Heart", 30.05, 31.24, 20, true, List.of("CARDIOLOGY"), List.of("CATH_LAB"), true, Instant.now())
        ));
        when(aeds.findByVerifiedTrue()).thenReturn(List.of(new AedDevice("Tahrir AED", 30.044, 31.235, "AED", "AVAILABLE", true)));
        when(ambulances.findAll()).thenReturn(List.of(new Ambulance("MEDIC-01", "AVAILABLE", 30.048, 31.239)));
        when(handovers.findDistinctIncidentIds()).thenReturn(Set.of());
    }

    @Test
    void ems_and_admin_receive_full_operational_feed_with_precedence_over_role_user() throws Exception {
        VolunteerProfile vpSelf = profile(volunteerId, 30.045, 31.236);
        VolunteerProfile vpPeer = profile(peerVolunteerId, 30.046, 31.237);
        when(volunteerProfiles.findByAvailableTrueAndVerifiedTrue()).thenReturn(List.of(vpSelf, vpPeer));
        when(responses.findAllByResponseStatusIn(anyCollection())).thenReturn(List.of());
        when(users.findAllById(anyIterable())).thenReturn(List.of(
            userWithId(volunteerId, "Volunteer One"),
            userWithId(peerVolunteerId, "Peer Volunteer")
        ));
        when(volunteerSkills.findSkillCodesByVolunteerIds(anyCollection())).thenReturn(List.of());

        MapService.MapFilterRequest req = new MapService.MapFilterRequest(null, null, null, true, true, true, true, true, null, null, null);
        // Demo accounts also have ROLE_USER! Precedence must pick EMS_ADMIN.
        MapDtos.MapFeedResponse feed = mapService.getFeed(emsId, Set.of("ROLE_USER", "ROLE_EMS"), req);

        assertEquals("EMS_ADMIN", feed.roleScope());
        assertNotNull(feed.prototypeDisclaimer());
        assertEquals(2, feed.incidents().size());
        assertEquals(2, feed.responders().size());
        assertEquals(1, feed.hospitals().size());
        assertEquals(1, feed.aeds().size());
        assertEquals(1, feed.ambulances().size());
    }

    @Test
    void volunteer_only_sees_own_marker_never_standby_peer_locations() throws Exception {
        VolunteerProfile vpSelf = profile(volunteerId, 30.045, 31.236);
        when(volunteerProfiles.findById(volunteerId)).thenReturn(Optional.of(vpSelf));
        when(certifications.hasValidCertification(eq(volunteerId), any())).thenReturn(true);
        when(volunteerSkills.findSkillCodes(volunteerId)).thenReturn(List.of("CPR", "AED"));
        when(responses.findFirstByVolunteerIdAndResponseStatusInOrderByCreatedAtDesc(eq(volunteerId), anyCollection()))
            .thenReturn(Optional.empty());
        when(users.findAllById(anyIterable())).thenReturn(List.of(userWithId(volunteerId, "Volunteer One")));
        when(volunteerSkills.findSkillCodesByVolunteerIds(anyCollection())).thenReturn(List.of());

        MapService.MapFilterRequest req = new MapService.MapFilterRequest(null, null, null, true, true, true, false, true, null, null, null);
        MapDtos.MapFeedResponse feed = mapService.getFeed(volunteerId, Set.of("ROLE_USER", "ROLE_VOLUNTEER"), req);

        assertEquals("VOLUNTEER", feed.roleScope());
        assertEquals(1, feed.incidents().size());
        assertEquals(searchingIncident.getId().toString(), feed.incidents().get(0).id());
        assertEquals(1, feed.responders().size());
        assertEquals(volunteerId.toString(), feed.responders().get(0).volunteerId());
        assertEquals(1, feed.ambulances().size());
    }

    @Test
    void citizen_user_sees_only_own_incidents_and_active_assigned_responders_never_ambulances() throws Exception {
        EmergencyResponse assigned = new EmergencyResponse(searchingIncident.getId(), volunteerId, 3);
        VolunteerProfile vp = profile(volunteerId, 30.045, 31.236);

        when(responses.findAllByIncidentIdIn(List.of(searchingIncident.getId()))).thenReturn(List.of(assigned));
        when(volunteerProfiles.findAllById(anyIterable())).thenReturn(List.of(vp));
        when(users.findAllById(anyIterable())).thenReturn(List.of(userWithId(volunteerId, "Assigned Volunteer")));
        when(volunteerSkills.findSkillCodesByVolunteerIds(anyCollection())).thenReturn(List.of());

        MapService.MapFilterRequest req = new MapService.MapFilterRequest(null, null, null, true, true, true, true, true, null, null, null);
        MapDtos.MapFeedResponse feed = mapService.getFeed(citizenId, Set.of("ROLE_USER"), req);

        assertEquals("USER", feed.roleScope());
        assertEquals(1, feed.incidents().size());
        assertEquals(searchingIncident.getId().toString(), feed.incidents().get(0).id());
        assertEquals(1, feed.responders().size());
        assertTrue(feed.ambulances().isEmpty());
    }

    @Test
    void hospital_and_healthcare_roles_enforce_strict_privacy_scoping() {
        when(handovers.findDistinctIncidentIds()).thenReturn(Set.of(hospitalIncident.getId()));

        MapService.MapFilterRequest req = new MapService.MapFilterRequest(null, null, null, true, true, true, false, true, null, null, null);
        MapDtos.MapFeedResponse hospitalFeed = mapService.getFeed(hospitalUserId, Set.of("ROLE_USER", "ROLE_HOSPITAL"), req);
        assertEquals("HOSPITAL", hospitalFeed.roleScope());
        assertEquals(1, hospitalFeed.incidents().size());
        assertEquals(hospitalIncident.getId().toString(), hospitalFeed.incidents().get(0).id());
        assertTrue(hospitalFeed.responders().isEmpty());
        assertEquals(1, hospitalFeed.ambulances().size());

        MapDtos.MapFeedResponse doctorFeed = mapService.getFeed(UUID.randomUUID(), Set.of("ROLE_USER", "ROLE_DOCTOR"), req);
        assertEquals("HEALTHCARE", doctorFeed.roleScope());
        assertTrue(doctorFeed.incidents().isEmpty());
        assertTrue(doctorFeed.responders().isEmpty());
        assertTrue(doctorFeed.ambulances().isEmpty());
    }

    @Test
    void validates_location_and_enum_filters_upfront() {
        MapService.MapFilterRequest missingLon = new MapService.MapFilterRequest(null, null, null, true, true, true, false, false, 30.0, null, null);
        ApiException ex1 = assertThrows(ApiException.class, () -> mapService.getFeed(emsId, Set.of("ROLE_EMS"), missingLon));
        assertEquals(HttpStatus.BAD_REQUEST, ex1.status());
        assertEquals("INVALID_LOCATION_FILTER", ex1.code());

        MapService.MapFilterRequest badRadius = new MapService.MapFilterRequest(null, null, null, true, true, true, false, false, 30.0, 31.0, 999.0);
        ApiException ex2 = assertThrows(ApiException.class, () -> mapService.getFeed(emsId, Set.of("ROLE_EMS"), badRadius));
        assertEquals("INVALID_LOCATION_FILTER", ex2.code());

        MapService.MapFilterRequest badPriority = new MapService.MapFilterRequest(List.of("BOGUS"), null, null, true, true, true, false, false, null, null, null);
        ApiException ex3 = assertThrows(ApiException.class, () -> mapService.getFeed(emsId, Set.of("ROLE_EMS"), badPriority));
        assertEquals("INVALID_MAP_FILTER", ex3.code());
    }

    private VolunteerProfile profile(UUID id, double lat, double lon) {
        VolunteerProfile vp = new VolunteerProfile(id);
        vp.setVerified(true);
        vp.setAvailable(true);
        vp.updateLocation(lat, lon);
        return vp;
    }

    private UserAccount userWithId(UUID id, String displayName) throws Exception {
        UserAccount ua = new UserAccount(id + "@smartaid.local", "hash", displayName, mock(Role.class));
        Field f = UserAccount.class.getDeclaredField("id");
        f.setAccessible(true);
        f.set(ua, id);
        return ua;
    }
}
