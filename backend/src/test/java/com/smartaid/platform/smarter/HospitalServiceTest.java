package com.smartaid.platform.smarter;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyCollection;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.smartaid.platform.exception.ApiException;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

class HospitalServiceTest {
    private HospitalRepository hospitals;
    private HospitalCapabilityRepository capabilities;
    private HospitalService service;

    @BeforeEach
    void setUp() {
        hospitals = mock(HospitalRepository.class);
        capabilities = mock(HospitalCapabilityRepository.class);
        service = new HospitalService(hospitals, capabilities);
    }

    @Test
    void listVerifiedHospitals_enriches_via_batch_queries_without_n_plus_1() {
        UUID id1 = UUID.randomUUID();
        UUID id2 = UUID.randomUUID();
        Hospital h1 = new Hospital("DEMO • Nile Cardiac Center", 30.05, 31.24, true, 24);
        h1.setId(id1);
        Hospital h2 = new Hospital("Cairo General Center", 30.04, 31.23, true, 50);
        h2.setId(id2);

        when(hospitals.findByVerifiedTrue()).thenReturn(List.of(h1, h2));
        when(capabilities.findVerifiedSpecialtiesByHospitalIds(anyCollection()))
            .thenReturn(List.<Object[]>of(new Object[] { id1, "CARDIOLOGY" }, new Object[] { id2, "TRAUMA" }));
        when(capabilities.findAvailableResourcesByHospitalIds(anyCollection()))
            .thenReturn(List.<Object[]>of(new Object[] { id1, "CATH_LAB" }));

        List<HospitalDtos.HospitalResponse> result = service.listVerifiedHospitals();

        assertEquals(2, result.size());
        // Sorted case-insensitively by name: "Cairo General Center" before "DEMO • Nile Cardiac Center"
        HospitalDtos.HospitalResponse first = result.get(0);
        assertEquals("Cairo General Center", first.name());
        assertEquals(50, first.estimatedCongestion());
        assertTrue(first.verified());
        assertFalse(first.sandboxData());
        assertEquals(List.of("TRAUMA"), first.specialties());
        assertEquals(List.of(), first.resources());

        HospitalDtos.HospitalResponse second = result.get(1);
        assertEquals("DEMO • Nile Cardiac Center", second.name());
        assertTrue(second.sandboxData());
        assertEquals(List.of("CARDIOLOGY"), second.specialties());
        assertEquals(List.of("CATH_LAB"), second.resources());

        verify(capabilities).findVerifiedSpecialtiesByHospitalIds(anyCollection());
        verify(capabilities).findAvailableResourcesByHospitalIds(anyCollection());
    }

    @Test
    void listVerifiedHospitals_skips_capability_queries_when_empty() {
        when(hospitals.findByVerifiedTrue()).thenReturn(List.of());
        assertEquals(List.of(), service.listVerifiedHospitals());
        verify(capabilities, never()).findVerifiedSpecialtiesByHospitalIds(anyCollection());
        verify(capabilities, never()).findAvailableResourcesByHospitalIds(anyCollection());
    }

    @Test
    void getHospital_returns_enriched_hospital_or_404() {
        UUID id = UUID.randomUUID();
        Hospital h = new Hospital("SANDBOX General", 30.0, 31.2, true, 30);
        h.setId(id);
        when(hospitals.findById(id)).thenReturn(Optional.of(h));
        when(capabilities.findVerifiedSpecialtiesByHospitalIds(List.of(id)))
            .thenReturn(List.<Object[]>of(new Object[] { id, "EMERGENCY" }));
        when(capabilities.findAvailableResourcesByHospitalIds(List.of(id)))
            .thenReturn(List.<Object[]>of(new Object[] { id, "ICU_BED" }));

        HospitalDtos.HospitalResponse resp = service.getHospital(id);
        assertEquals("SANDBOX General", resp.name());
        assertTrue(resp.sandboxData());
        assertEquals(List.of("EMERGENCY"), resp.specialties());
        assertEquals(List.of("ICU_BED"), resp.resources());

        UUID missing = UUID.randomUUID();
        when(hospitals.findById(missing)).thenReturn(Optional.empty());
        ApiException ex = assertThrows(ApiException.class, () -> service.getHospital(missing));
        assertEquals(HttpStatus.NOT_FOUND, ex.status());
        assertEquals("HOSPITAL_NOT_FOUND", ex.code());
    }
}
