package com.smartaid.platform.healthcare;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.config.MultipartUploadConfig;
import com.smartaid.platform.exception.ApiException;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardCopyOption;
import java.time.Instant;
import java.util.Collection;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import java.util.stream.Stream;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.core.io.Resource;
import org.springframework.core.io.UrlResource;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

@Service
public class LaboratoryService {
    public static final String NON_DIAGNOSTIC_DISCLAIMER =
            "Non-diagnostic laboratory report display for prototype coordination only. Always consult a qualified physician for clinical interpretation.";

    private static final Set<String> ALLOWED_MIME_TYPES = Set.of(
            MediaType.APPLICATION_PDF_VALUE,
            MediaType.IMAGE_PNG_VALUE,
            MediaType.IMAGE_JPEG_VALUE
    );

    private static final Map<String, Set<String>> APPOINTMENT_TRANSITIONS = Map.of(
            "BOOKED", Set.of("CONFIRMED", "SAMPLE_COLLECTED", "IN_PROGRESS", "COMPLETED", "CANCELLED"),
            "CONFIRMED", Set.of("SAMPLE_COLLECTED", "IN_PROGRESS", "COMPLETED", "CANCELLED"),
            "SAMPLE_COLLECTED", Set.of("IN_PROGRESS", "COMPLETED", "CANCELLED"),
            "IN_PROGRESS", Set.of("COMPLETED", "CANCELLED"),
            "COMPLETED", Set.of(),
            "CANCELLED", Set.of()
    );

    private final LaboratoryRepository laboratories;
    private final LabServiceRepository labServices;
    private final LabAppointmentRepository labAppointments;
    private final UserAccountRepository users;
    private final OrganizationAccessGuard orgGuard;
    private final AuditService audit;
    private final HealthcareNotificationService notifications;
    private final Path labResultsRoot;

    @Autowired
    public LaboratoryService(
            LaboratoryRepository laboratories,
            LabServiceRepository labServices,
            LabAppointmentRepository labAppointments,
            UserAccountRepository users,
            OrganizationAccessGuard orgGuard,
            AuditService audit,
            HealthcareNotificationService notifications,
            @Value("${smartaid.storage.lab-results-dir:./data/lab-results}") String labResultsDir
    ) {
        this.laboratories = laboratories;
        this.labServices = labServices;
        this.labAppointments = labAppointments;
        this.users = users;
        this.orgGuard = orgGuard;
        this.audit = audit;
        this.notifications = notifications;
        this.labResultsRoot = Paths.get(labResultsDir).toAbsolutePath().normalize();
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.LaboratoryResponse> listLaboratories() {
        return laboratories.findByVerifiedTrueOrderByNameAsc().stream()
                .map(this::toLabResponse)
                .toList();
    }

    @Transactional
    public HealthcareDtos.LaboratoryResponse createLaboratory(Authentication auth, HealthcareDtos.CreateLaboratoryRequest req) {
        UUID actorId = orgGuard.userId(auth);
        Laboratory lab = new Laboratory(
                req.name().trim(),
                req.address().trim(),
                req.latitude(),
                req.longitude(),
                req.phone(),
                true
        );
        if (orgGuard.hasRole(auth, "LAB_STAFF")) {
            lab.setOwnerUserId(actorId);
        }
        lab.setVerificationStatus("VERIFIED");
        lab.setVerifiedBy(actorId);
        lab.setVerifiedAt(Instant.now());
        Laboratory saved = laboratories.save(lab);
        audit.record(actorId, "LABORATORY_CREATED", "LABORATORY", saved.getId());
        return toLabResponse(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.LabServiceResponse> listLabServices(UUID labId) {
        Laboratory lab = findLab(labId);
        return labServices.findByLaboratoryIdOrderByServiceNameAsc(labId).stream()
                .map(s -> toServiceResponse(s, lab.getName()))
                .toList();
    }

    @Transactional
    public HealthcareDtos.LabServiceResponse createLabService(
            Authentication auth,
            UUID labId,
            HealthcareDtos.CreateLabServiceRequest req
    ) {
        orgGuard.assertLabOwner(auth, labId);
        Laboratory lab = findLab(labId);
        LabServiceEntity svc = new LabServiceEntity(
                labId, req.serviceName().trim(), req.category(), req.turnaroundHours(), req.price()
        );
        if (req.preparationInstructions() != null && !req.preparationInstructions().isBlank()) {
            svc.setPreparationInstructions(req.preparationInstructions().trim());
        }
        if (req.available() != null) {
            svc.setAvailable(req.available());
        }
        if (req.homeCollectionSupported() != null) {
            svc.setHomeCollectionSupported(req.homeCollectionSupported());
        }
        if (req.sampleType() != null && !req.sampleType().isBlank()) {
            svc.setSampleType(req.sampleType().trim());
        }
        LabServiceEntity saved = labServices.save(svc);
        audit.record(orgGuard.userId(auth), "LAB_SERVICE_CREATED", "LAB_SERVICE", saved.getId());
        return toServiceResponse(saved, lab.getName());
    }

    @Transactional
    public HealthcareDtos.LabServiceResponse updateLabService(
            Authentication auth,
            UUID labId,
            UUID serviceId,
            HealthcareDtos.UpdateLabServiceRequest req
    ) {
        orgGuard.assertLabOwner(auth, labId);
        Laboratory lab = findLab(labId);
        LabServiceEntity svc = labServices.findById(serviceId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "LAB_SERVICE_NOT_FOUND", "Laboratory service was not found"));
        if (!svc.getLaboratoryId().equals(labId)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "SERVICE_LAB_MISMATCH", "Service does not belong to this laboratory");
        }
        if (req.serviceName() != null && !req.serviceName().isBlank()) svc.setServiceName(req.serviceName().trim());
        if (req.category() != null) svc.setCategory(req.category().isBlank() ? null : req.category().trim());
        if (req.turnaroundHours() != null) svc.setTurnaroundHours(req.turnaroundHours());
        if (req.price() != null) svc.setPrice(req.price());
        if (req.preparationInstructions() != null) {
            svc.setPreparationInstructions(req.preparationInstructions().isBlank() ? null : req.preparationInstructions().trim());
        }
        if (req.available() != null) svc.setAvailable(req.available());
        if (req.homeCollectionSupported() != null) svc.setHomeCollectionSupported(req.homeCollectionSupported());
        if (req.sampleType() != null) svc.setSampleType(req.sampleType().isBlank() ? null : req.sampleType().trim());

        LabServiceEntity saved = labServices.save(svc);
        audit.record(orgGuard.userId(auth), "LAB_SERVICE_UPDATED", "LAB_SERVICE", saved.getId());
        return toServiceResponse(saved, lab.getName());
    }

    @Transactional
    public HealthcareDtos.LabAppointmentResponse bookLabAppointment(
            UUID userId,
            HealthcareDtos.CreateLabAppointmentRequest req
    ) {
        findLab(req.laboratoryId());
        LabServiceEntity svc = labServices.findById(req.labServiceId())
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "LAB_SERVICE_NOT_FOUND", "Laboratory service was not found"));
        if (!svc.getLaboratoryId().equals(req.laboratoryId())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "SERVICE_LAB_MISMATCH", "Service does not belong to this laboratory");
        }
        if (!svc.isAvailable()) {
            throw new ApiException(HttpStatus.CONFLICT, "LAB_SERVICE_UNAVAILABLE", "Selected laboratory service is currently unavailable");
        }

        boolean homeCollection = Boolean.TRUE.equals(req.homeCollection());
        String collectionAddress = req.collectionAddress() != null && !req.collectionAddress().isBlank()
                ? req.collectionAddress().trim()
                : null;
        if (homeCollection) {
            if (!svc.isHomeCollectionSupported()) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "HOME_COLLECTION_UNSUPPORTED",
                        "Home sample collection is not supported for this laboratory test");
            }
            if (collectionAddress == null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "COLLECTION_ADDRESS_REQUIRED",
                        "Collection address is required when requesting home sample collection");
            }
        }

        LabAppointment app = new LabAppointment(userId, req.laboratoryId(), req.labServiceId(), req.scheduledAt());
        app.setHomeCollection(homeCollection);
        app.setCollectionAddress(collectionAddress);

        LabAppointment saved = labAppointments.save(app);
        audit.record(userId, "LAB_APPOINTMENT_BOOKED", "LAB_APPOINTMENT", saved.getId());
        if (notifications != null) {
            notifications.notifyLabAppointmentCreated(saved, userId);
        }
        return enrichAppointment(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.LabAppointmentResponse> myLabAppointments(UUID userId) {
        return enrichAppointments(labAppointments.findByUserIdOrderByCreatedAtDesc(userId));
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.LabAppointmentResponse> allLabAppointments(Authentication auth) {
        if (orgGuard.isAdmin(auth) || orgGuard.hasRole(auth, "DOCTOR")) {
            return enrichAppointments(labAppointments.findAllByOrderByScheduledAtDesc());
        }
        Set<UUID> owned = orgGuard.ownedLabIds(orgGuard.userId(auth));
        if (owned.isEmpty()) {
            return List.of();
        }
        return enrichAppointments(labAppointments.findByLaboratoryIdInOrderByScheduledAtDesc(owned));
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.LabAppointmentResponse getLabAppointment(Authentication auth, UUID appId) {
        LabAppointment app = findAppointmentAuthorizedForRead(auth, appId);
        return enrichAppointment(app);
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.LabReportResponse getLabReport(Authentication auth, UUID appId) {
        LabAppointment app = findAppointmentAuthorizedForRead(auth, appId);
        Laboratory lab = laboratories.findById(app.getLaboratoryId()).orElse(null);
        LabServiceEntity svc = labServices.findById(app.getLabServiceId()).orElse(null);
        return new HealthcareDtos.LabReportResponse(
                app.getId(),
                app.getStatus(),
                app.getResultSummary() != null ? app.getResultSummary() : "Pending laboratory verification",
                app.getResultMetrics(),
                app.getResultFileUrl(),
                app.getClinicianDisclaimer() != null ? app.getClinicianDisclaimer() : NON_DIAGNOSTIC_DISCLAIMER,
                app.getCompletedAt(),
                app.getUpdatedAt(),
                lab != null ? lab.getName() : null,
                svc != null ? svc.getServiceName() : null
        );
    }

    @Transactional
    public HealthcareDtos.LabAppointmentResponse updateLabAppointmentStatus(
            Authentication auth,
            UUID appId,
            String status
    ) {
        UUID actorId = orgGuard.userId(auth);
        LabAppointment app = findAppointment(appId);
        orgGuard.assertLabOwner(auth, app.getLaboratoryId());

        String currentStatus = app.getStatus() != null ? app.getStatus().toUpperCase(Locale.ROOT) : "BOOKED";
        String nextStatus = status.trim().toUpperCase(Locale.ROOT);
        Set<String> allowed = APPOINTMENT_TRANSITIONS.getOrDefault(currentStatus, Set.of());
        if (!allowed.contains(nextStatus)) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Cannot transition lab appointment from " + currentStatus + " to " + nextStatus);
        }

        app.setStatus(nextStatus);
        if ("COMPLETED".equals(nextStatus)) {
            app.setVerifiedBy(actorId);
            if (app.getCompletedAt() == null) {
                app.setCompletedAt(Instant.now());
            }
            if (app.getClinicianDisclaimer() == null) {
                app.setClinicianDisclaimer(NON_DIAGNOSTIC_DISCLAIMER);
            }
        }
        LabAppointment saved = labAppointments.save(app);
        audit.record(actorId, "LAB_APPOINTMENT_STATUS_UPDATED", "LAB_APPOINTMENT", saved.getId(),
                Map.of("status", nextStatus));
        if (notifications != null) {
            notifications.notifyLabAppointmentUpdated(saved, actorId);
        }
        return enrichAppointment(saved);
    }

    @Transactional
    public HealthcareDtos.LabAppointmentResponse submitLabResult(
            Authentication auth,
            UUID appId,
            HealthcareDtos.SubmitLabResultRequest req
    ) {
        UUID actorId = orgGuard.userId(auth);
        LabAppointment app = findAppointment(appId);
        orgGuard.assertLabResultAuthor(auth, app.getLaboratoryId());

        if ("CANCELLED".equalsIgnoreCase(app.getStatus())) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Cannot publish results for a cancelled laboratory appointment");
        }

        app.setResultSummary(req.resultSummary().trim());
        if (req.resultMetrics() != null) {
            app.setResultMetrics(req.resultMetrics());
        }
        if (req.resultFileUrl() != null && !req.resultFileUrl().isBlank()) {
            app.setResultFileUrl(req.resultFileUrl().trim());
        }
        app.setClinicianDisclaimer(NON_DIAGNOSTIC_DISCLAIMER);
        app.setVerifiedBy(actorId);
        app.setCompletedAt(Instant.now());
        app.setStatus("COMPLETED");

        LabAppointment saved = labAppointments.save(app);
        audit.record(actorId, "LAB_RESULT_PUBLISHED", "LAB_APPOINTMENT", saved.getId());
        if (notifications != null) {
            notifications.notifyLabResultAvailable(saved, actorId);
        }
        return enrichAppointment(saved);
    }

    @Transactional
    public HealthcareDtos.LabAppointmentResponse uploadLabResultFile(
            Authentication auth,
            UUID appId,
            MultipartFile file
    ) {
        UUID actorId = orgGuard.userId(auth);
        LabAppointment app = findAppointment(appId);
        orgGuard.assertLabResultAuthor(auth, app.getLaboratoryId());

        if ("CANCELLED".equalsIgnoreCase(app.getStatus())) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Cannot upload result files for a cancelled laboratory appointment");
        }
        if (file == null || file.isEmpty()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_FILE", "Result file must not be empty");
        }
        if (file.getSize() > MultipartUploadConfig.MAX_LAB_RESULT_FILE_BYTES) {
            throw new ApiException(HttpStatus.PAYLOAD_TOO_LARGE, "FILE_TOO_LARGE",
                    "Uploaded file exceeds the maximum allowed size of 10 MB");
        }

        String contentType = file.getContentType() != null ? file.getContentType().toLowerCase(Locale.ROOT) : "";
        if (!ALLOWED_MIME_TYPES.contains(contentType)) {
            throw new ApiException(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "UNSUPPORTED_MEDIA_TYPE",
                    "Allowed laboratory result file types are application/pdf, image/png, and image/jpeg");
        }

        byte[] header = new byte[8];
        try (var in = file.getInputStream()) {
            int read = in.read(header);
            if (!matchesMagicBytes(contentType, header, read)) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_FILE_SIGNATURE",
                        "File content does not match the declared MIME type");
            }
        } catch (IOException ex) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_FILE", "Unable to read uploaded result file");
        }

        String ext = extensionForMime(contentType);
        String safeFileName = UUID.randomUUID() + ext;

        try {
            Files.createDirectories(labResultsRoot);
            Path appDir = labResultsRoot.resolve(appId.toString()).normalize();
            if (!appDir.startsWith(labResultsRoot)) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_PATH", "Invalid storage path");
            }
            Files.createDirectories(appDir);
            try (Stream<Path> existing = Files.list(appDir)) {
                existing.filter(Files::isRegularFile).forEach(p -> {
                    try { Files.deleteIfExists(p); } catch (IOException ignored) { }
                });
            }
            Path target = appDir.resolve(safeFileName).normalize();
            if (!target.startsWith(appDir)) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_PATH", "Invalid target filename");
            }
            try (var in = file.getInputStream()) {
                Files.copy(in, target, StandardCopyOption.REPLACE_EXISTING);
            }
        } catch (ApiException ex) {
            throw ex;
        } catch (IOException ex) {
            throw new ApiException(HttpStatus.INTERNAL_SERVER_ERROR, "FILE_STORAGE_ERROR",
                    "Failed to store laboratory result file");
        }

        app.setResultFileUrl("/api/lab-appointments/" + appId + "/result-file");
        app.setClinicianDisclaimer(NON_DIAGNOSTIC_DISCLAIMER);
        app.setVerifiedBy(actorId);
        LabAppointment saved = labAppointments.save(app);

        audit.record(actorId, "LAB_RESULT_FILE_UPLOADED", "LAB_APPOINTMENT", saved.getId());
        if (notifications != null) {
            notifications.notifyLabResultAvailable(saved, actorId);
        }
        return enrichAppointment(saved);
    }

    @Transactional(readOnly = true)
    public LoadedResultFile downloadLabResultFile(Authentication auth, UUID appId) {
        LabAppointment app = findAppointmentAuthorizedForRead(auth, appId);
        Path appDir = labResultsRoot.resolve(appId.toString()).normalize();
        if (!appDir.startsWith(labResultsRoot) || !Files.isDirectory(appDir)) {
            throw new ApiException(HttpStatus.NOT_FOUND, "LAB_RESULT_FILE_NOT_FOUND",
                    "No uploaded result file found for this laboratory appointment");
        }

        Path storedFile;
        try (Stream<Path> files = Files.list(appDir)) {
            storedFile = files.filter(Files::isRegularFile)
                    .max(Comparator.comparingLong(p -> p.toFile().lastModified()))
                    .orElse(null);
        } catch (IOException ex) {
            throw new ApiException(HttpStatus.INTERNAL_SERVER_ERROR, "FILE_STORAGE_ERROR",
                    "Unable to access laboratory result file");
        }

        if (storedFile == null || !storedFile.normalize().startsWith(appDir)) {
            throw new ApiException(HttpStatus.NOT_FOUND, "LAB_RESULT_FILE_NOT_FOUND",
                    "No uploaded result file found for this laboratory appointment");
        }

        String name = storedFile.getFileName().toString().toLowerCase(Locale.ROOT);
        MediaType mediaType = mediaTypeForFilename(name);
        String ext = name.endsWith(".pdf") ? ".pdf" : (name.endsWith(".png") ? ".png" : ".jpg");
        try {
            Resource resource = new UrlResource(storedFile.toUri());
            if (!resource.exists() || !resource.isReadable()) {
                throw new ApiException(HttpStatus.NOT_FOUND, "LAB_RESULT_FILE_NOT_FOUND",
                        "Laboratory result file is missing or unreadable");
            }
            return new LoadedResultFile(resource, mediaType, "lab-result-" + app.getId() + ext);
        } catch (IOException ex) {
            throw new ApiException(HttpStatus.INTERNAL_SERVER_ERROR, "FILE_STORAGE_ERROR",
                    "Unable to load laboratory result file");
        }
    }

    public record LoadedResultFile(Resource resource, MediaType mediaType, String downloadFilename) { }

    private LabAppointment findAppointmentAuthorizedForRead(Authentication auth, UUID appId) {
        UUID actorId = orgGuard.userId(auth);
        LabAppointment app = findAppointment(appId);
        if (app.getUserId().equals(actorId) || orgGuard.isAdmin(auth) || orgGuard.hasRole(auth, "DOCTOR")) {
            return app;
        }
        if (orgGuard.hasRole(auth, "LAB_STAFF") && orgGuard.ownedLabIds(actorId).contains(app.getLaboratoryId())) {
            return app;
        }
        throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You cannot access another patient's lab record");
    }

    private Laboratory findLab(UUID labId) {
        return laboratories.findById(labId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "LABORATORY_NOT_FOUND", "Laboratory was not found"));
    }

    private LabAppointment findAppointment(UUID appId) {
        return labAppointments.findById(appId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "LAB_APPOINTMENT_NOT_FOUND", "Lab appointment was not found"));
    }

    private static boolean matchesMagicBytes(String mime, byte[] b, int len) {
        if (len < 3) return false;
        return switch (mime) {
            case MediaType.APPLICATION_PDF_VALUE -> len >= 4 && b[0] == '%' && b[1] == 'P' && b[2] == 'D' && b[3] == 'F';
            case MediaType.IMAGE_PNG_VALUE -> len >= 4
                    && (b[0] & 0xFF) == 0x89 && b[1] == 'P' && b[2] == 'N' && b[3] == 'G';
            case MediaType.IMAGE_JPEG_VALUE -> (b[0] & 0xFF) == 0xFF && (b[1] & 0xFF) == 0xD8 && (b[2] & 0xFF) == 0xFF;
            default -> false;
        };
    }

    private static String extensionForMime(String mime) {
        return switch (mime) {
            case MediaType.APPLICATION_PDF_VALUE -> ".pdf";
            case MediaType.IMAGE_PNG_VALUE -> ".png";
            case MediaType.IMAGE_JPEG_VALUE -> ".jpg";
            default -> ".bin";
        };
    }

    private static MediaType mediaTypeForFilename(String name) {
        if (name.endsWith(".pdf")) return MediaType.APPLICATION_PDF;
        if (name.endsWith(".png")) return MediaType.IMAGE_PNG;
        if (name.endsWith(".jpg") || name.endsWith(".jpeg")) return MediaType.IMAGE_JPEG;
        return MediaType.APPLICATION_OCTET_STREAM;
    }

    private HealthcareDtos.LaboratoryResponse toLabResponse(Laboratory l) {
        return new HealthcareDtos.LaboratoryResponse(
                l.getId(), l.getName(), l.getAddress(), l.getLatitude(), l.getLongitude(),
                l.getPhone(), l.isVerified(), l.getOwnerUserId(), l.getVerificationStatus(),
                l.getCreatedAt(), l.getUpdatedAt()
        );
    }

    private HealthcareDtos.LabServiceResponse toServiceResponse(LabServiceEntity s, String labName) {
        return new HealthcareDtos.LabServiceResponse(
                s.getId(), s.getLaboratoryId(), s.getServiceName(), s.getCategory(),
                s.getTurnaroundHours(), s.getPrice(), s.getPreparationInstructions(),
                s.isAvailable(), s.isHomeCollectionSupported(), s.getSampleType(), labName
        );
    }

    private HealthcareDtos.LabAppointmentResponse enrichAppointment(LabAppointment app) {
        return enrichAppointments(List.of(app)).get(0);
    }

    private List<HealthcareDtos.LabAppointmentResponse> enrichAppointments(List<LabAppointment> list) {
        if (list.isEmpty()) return List.of();
        Map<UUID, String> labNames = laboratories.findAllById(
                list.stream().map(LabAppointment::getLaboratoryId).distinct().toList()
        ).stream().collect(Collectors.toMap(Laboratory::getId, Laboratory::getName, (a, b) -> a));
        Map<UUID, String> svcNames = labServices.findAllById(
                list.stream().map(LabAppointment::getLabServiceId).distinct().toList()
        ).stream().collect(Collectors.toMap(LabServiceEntity::getId, LabServiceEntity::getServiceName, (a, b) -> a));
        Map<UUID, String> patientNames = userNameMap(list.stream().map(LabAppointment::getUserId).toList());

        return list.stream().map(a -> new HealthcareDtos.LabAppointmentResponse(
                a.getId(), a.getUserId(), a.getLaboratoryId(), a.getLabServiceId(),
                a.getScheduledAt(), a.getStatus(), a.getResultSummary(),
                a.isHomeCollection(), a.getCollectionAddress(), a.getResultFileUrl(),
                a.getResultMetrics(), a.getClinicianDisclaimer(), a.getVerifiedBy(),
                a.getCompletedAt(), a.getCreatedAt(), a.getUpdatedAt(),
                labNames.get(a.getLaboratoryId()),
                svcNames.get(a.getLabServiceId()),
                patientNames.get(a.getUserId())
        )).toList();
    }

    private Map<UUID, String> userNameMap(Collection<UUID> ids) {
        if (users == null || ids == null || ids.isEmpty()) return Map.of();
        return users.findAllById(ids.stream().filter(Objects::nonNull).distinct().toList()).stream()
                .collect(Collectors.toMap(UserAccount::getId, UserAccount::getDisplayName, (a, b) -> a));
    }
}
