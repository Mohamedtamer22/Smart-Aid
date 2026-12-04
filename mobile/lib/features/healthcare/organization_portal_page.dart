import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_widgets.dart';
import '../../shared/widgets/language_toggle_button.dart';
import '../../shared/widgets/notification_bell_button.dart';
import '../../shared/widgets/quick_role_switcher.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_repository.dart';

/// Dedicated mobile operational portal for the 5 healthcare provider roles:
/// HOSPITAL, PHARMACIST, BLOOD_BANK_STAFF, LAB_STAFF, and DOCTOR.
class OrganizationPortalPage extends ConsumerStatefulWidget {
  const OrganizationPortalPage({super.key, required this.session});

  final Session session;

  @override
  ConsumerState<OrganizationPortalPage> createState() =>
      _OrganizationPortalPageState();
}

class _OrganizationPortalPageState
    extends ConsumerState<OrganizationPortalPage> {
  bool _loading = true;
  String? _error;
  Timer? _syncTimer;

  // Hospital state
  List<Map<String, dynamic>> _hospitals = const [];
  List<Map<String, dynamic>> _handovers = const [];
  List<Map<String, dynamic>> _hospitalCases = const [];
  Map<String, dynamic>? _hospitalPartner;

  // Pharmacy state
  List<Map<String, dynamic>> _orders = const [];
  List<Map<String, dynamic>> _deliveries = const [];
  List<Map<String, dynamic>> _pharmacies = const [];
  List<Map<String, dynamic>> _pharmacyInventory = const [];
  List<Map<String, dynamic>> _medicineDonations = const [];
  List<Map<String, dynamic>> _medicineAssistance = const [];

  // Blood bank state
  List<Map<String, dynamic>> _bloodBanks = const [];
  List<Map<String, dynamic>> _bloodInventory = const [];
  List<Map<String, dynamic>> _bloodRequests = const [];
  List<Map<String, dynamic>> _bloodOffers = const [];

  // Lab state
  List<Map<String, dynamic>> _laboratories = const [];
  List<Map<String, dynamic>> _labServices = const [];
  List<Map<String, dynamic>> _labAppointments = const [];

  // Doctor state
  List<Map<String, dynamic>> _providerAppointments = const [];
  Map<String, dynamic>? _doctorProfile;
  List<Map<String, dynamic>> _doctorCases = const [];

  String get _primaryRole {
    final roles = widget.session.roles;
    if (roles.contains('HOSPITAL')) return 'HOSPITAL';
    if (roles.contains('PHARMACIST')) return 'PHARMACIST';
    if (roles.contains('BLOOD_BANK_STAFF')) return 'BLOOD_BANK_STAFF';
    if (roles.contains('LAB_STAFF')) return 'LAB_STAFF';
    if (roles.contains('DOCTOR')) return 'DOCTOR';
    return 'HOSPITAL';
  }

  Color get _roleColor => switch (_primaryRole) {
    'HOSPITAL' => AppTheme.blue,
    'PHARMACIST' => const Color(0xFF059669),
    'BLOOD_BANK_STAFF' => const Color(0xFFB91C1C),
    'LAB_STAFF' => const Color(0xFF6D28D9),
    'DOCTOR' => const Color(0xFF0F766E),
    _ => AppTheme.navy,
  };

  IconData get _roleIcon => switch (_primaryRole) {
    'HOSPITAL' => Icons.local_hospital_rounded,
    'PHARMACIST' => Icons.local_pharmacy_rounded,
    'BLOOD_BANK_STAFF' => Icons.bloodtype_rounded,
    'LAB_STAFF' => Icons.science_rounded,
    'DOCTOR' => Icons.medical_services_rounded,
    _ => Icons.verified_user_rounded,
  };

  @override
  void initState() {
    super.initState();
    _loadData();
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _syncTimer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (mounted && !_loading) {
          _loadData(silent: true);
        }
      });
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _getList(String path) async {
    final api = ref.read(apiClientProvider);
    final res = await api.get<dynamic>(path);
    final raw = res.data;
    if (raw is List) {
      return raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> _safeGetList(String path) async {
    try {
      return await _getList(path);
    } catch (_) {
      return const [];
    }
  }

  Future<Map<String, dynamic>?> _safeGetMap(String path) async {
    try {
      final res = await ref.read(apiClientProvider).get<dynamic>(path);
      final raw = res.data;
      if (raw is Map<String, dynamic>) return raw;
      if (raw is Map) return Map<String, dynamic>.from(raw);
    } catch (_) {}
    return null;
  }

  String? _ownedId(List<Map<String, dynamic>> orgs) {
    final uid = widget.session.resolvedUserId;
    if (uid != null) {
      for (final org in orgs) {
        if (org['ownerUserId']?.toString() == uid) {
          return org['id']?.toString();
        }
      }
    }
    return orgs.isNotEmpty ? orgs.first['id']?.toString() : null;
  }

  Future<void> _loadData({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      switch (_primaryRole) {
        case 'HOSPITAL':
          _hospitals = await _getList('/api/hospitals');
          _handovers = await _getList('/api/handovers/pending');
          _hospitalPartner = await _safeGetMap('/api/hospital-partner/me');
          final casesResp = await _safeGetMap('/api/hospitals/me/cases');
          final casesRaw = casesResp?['cases'];
          _hospitalCases = casesRaw is List
              ? casesRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList()
              : const [];
          break;
        case 'PHARMACIST':
          _orders = await _getList('/api/pharmacies/orders/pending');
          _deliveries = await _getList('/api/medical-deliveries');
          _pharmacies = await _safeGetList('/api/pharmacies');
          final pid = _ownedId(_pharmacies);
          if (pid != null) {
            final scopedOrders = await _safeGetList('/api/pharmacies/$pid/orders');
            if (scopedOrders.isNotEmpty) {
              _orders = scopedOrders;
            }
            _pharmacyInventory = await _safeGetList(
              '/api/pharmacies/$pid/inventory',
            );
          }
          _medicineDonations = await _safeGetList('/api/medicine-donations');
          _medicineAssistance = await _safeGetList(
            '/api/medicine-assistance-requests',
          );
          break;
        case 'BLOOD_BANK_STAFF':
          _bloodInventory = await _getList('/api/blood-banks/inventory');
          _bloodRequests = await _getList('/api/blood-requests');
          _bloodBanks = await _safeGetList('/api/blood-banks');
          _bloodOffers = await _safeGetList('/api/blood-donation-offers');
          break;
        case 'LAB_STAFF':
          _labAppointments = await _getList('/api/lab-appointments');
          _laboratories = await _safeGetList('/api/laboratories');
          final lid = _ownedId(_laboratories);
          if (lid != null) {
            _labServices = await _safeGetList('/api/laboratories/$lid/services');
          }
          break;
        case 'DOCTOR':
          _providerAppointments = await _getList('/api/provider-appointments');
          _handovers = await _getList('/api/handovers/pending');
          _doctorProfile = await _safeGetMap('/api/medical-providers/me');
          final docCasesResp = await _safeGetMap('/api/doctors/me/cases');
          final docRaw = docCasesResp?['cases'];
          _doctorCases = docRaw is List
              ? docRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList()
              : const [];
          break;
      }
    } catch (_) {
      if (mounted) {
        final isAr = AppLocalizations.of(context).isArabic;
        _error = isAr
            ? 'تعذّر مزامنة البيانات المباشرة من الخادم.'
            : 'Could not sync live data from server.';
      }
    } finally {
      if (mounted) {
        setState(() {
          if (!silent) _loading = false;
        });
      }
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _updateHospitalCapacity(String hospitalId, int pct) async {
    final isAr = AppLocalizations.of(context).isArabic;
    try {
      await ref
          .read(apiClientProvider)
          .patch<Map<String, dynamic>>(
            '/api/hospitals/$hospitalId/capacity',
            data: {
              'estimatedCongestion': pct,
              'sourceNote': 'Mobile Hospital App',
            },
          );
      _toast(
        isAr
            ? 'تم تحديث نسبة الإشغال إلى $pct% (متزامن مع ECC)'
            : 'Capacity updated to $pct% (synced to ECC)',
      );
      await _loadData();
    } catch (_) {
      _toast(
        isAr
            ? 'تعذّر تحديث سعة المستشفى.'
            : 'Failed to update hospital capacity.',
      );
    }
  }

  Future<void> _editHospitalBedsDialog(Map<String, dynamic> hospital) async {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;
    final erCtrl = TextEditingController(
      text: (hospital['erBedsAvailable'] ?? '').toString(),
    );
    final icuCtrl = TextEditingController(
      text: (hospital['icuBedsAvailable'] ?? '').toString(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(hospital['name']?.toString() ?? 'Hospital'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: erCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: l.text('erBedsAvailable')),
            ),
            TextField(
              controller: icuCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l.text('icuBedsAvailable'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.text('save')),
          ),
        ],
      ),
    );
    final erBeds = int.tryParse(erCtrl.text.trim());
    final icuBeds = int.tryParse(icuCtrl.text.trim());
    erCtrl.dispose();
    icuCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(apiClientProvider)
          .patch<Map<String, dynamic>>(
            '/api/hospitals/${hospital['id']}/capabilities',
            data: {
              'erBedsAvailable': ?erBeds,
              'icuBedsAvailable': ?icuBeds,
            },
          );
      _toast(isAr ? 'تم تحديث الأسرّة.' : 'Hospital beds updated.');
      await _loadData();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _acknowledgeHospitalCase(String incidentId) async {
    final l = AppLocalizations.of(context);
    try {
      await ref
          .read(apiClientProvider)
          .post<Map<String, dynamic>>(
            '/api/hospitals/me/cases/$incidentId/acknowledge',
            data: {'accepted': true, 'notes': 'Hospital team ready'},
          );
      _toast(l.text('acknowledge'));
      await _loadData();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _acknowledgeHandover(String handoverId) async {
    final isAr = AppLocalizations.of(context).isArabic;
    try {
      await ref
          .read(apiClientProvider)
          .post<Map<String, dynamic>>(
            '/api/handovers/$handoverId/acknowledge',
            data: {'receivingStaffName': widget.session.displayName},
          );
      _toast(
        isAr
            ? 'تم تأكيد استلام الحالة (متزامن مع ECC)'
            : 'Handover acknowledged (synced to ECC)',
      );
      await _loadData();
    } catch (_) {
      _toast(
        isAr ? 'تعذّر تأكيد استلام الحالة.' : 'Failed to acknowledge handover.',
      );
    }
  }

  Future<void> _updateOrderStatus(String orderId, String status) async {
    final isAr = AppLocalizations.of(context).isArabic;
    try {
      await ref
          .read(apiClientProvider)
          .patch<Map<String, dynamic>>(
            '/api/pharmacies/orders/$orderId/status',
            data: {'status': status},
          );
      _toast(
        isAr ? 'تم تحديث حالة الطلب إلى $status' : 'Order updated to $status',
      );
      await _loadData();
    } catch (_) {
      _toast(
        isAr ? 'تعذّر تحديث حالة الطلب.' : 'Failed to update order status.',
      );
    }
  }

  Future<void> _verifyOrderPrescription(String orderId, bool approved) async {
    final l = AppLocalizations.of(context);
    try {
      await ref
          .read(apiClientProvider)
          .post<Map<String, dynamic>>(
            '/api/pharmacies/orders/$orderId/verify-prescription',
            data: {
              'approved': approved,
              'reason': approved ? 'Verified by pharmacist' : 'Rejected Rx',
            },
          );
      _toast(approved ? l.text('approve') : l.text('reject'));
      await _loadData();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _reviewDonation(String id, String status) async {
    final l = AppLocalizations.of(context);
    try {
      await ref
          .read(apiClientProvider)
          .patch<Map<String, dynamic>>(
            '/api/medicine-donations/$id/review',
            data: {'status': status},
          );
      await _loadData();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _allocateAssistance(String id, String status) async {
    final l = AppLocalizations.of(context);
    try {
      await ref
          .read(apiClientProvider)
          .patch<Map<String, dynamic>>(
            '/api/medicine-assistance-requests/$id/allocate',
            data: {'status': status},
          );
      await _loadData();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _editPharmacyStockDialog(Map<String, dynamic> item) async {
    final l = AppLocalizations.of(context);
    final qtyCtrl = TextEditingController(
      text: (item['stockQuantity'] ?? 0).toString(),
    );
    final priceCtrl = TextEditingController(
      text: (item['unitPrice'] ?? '').toString(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item['medicineName']?.toString() ?? 'Inventory'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: qtyCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l.isArabic ? 'الكمية المتاحة' : 'Stock Quantity',
              ),
            ),
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l.isArabic ? 'سعر الوحدة' : 'Unit Price',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.text('save')),
          ),
        ],
      ),
    );
    final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
    final price = double.tryParse(priceCtrl.text.trim());
    qtyCtrl.dispose();
    priceCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(apiClientProvider)
          .put<Map<String, dynamic>>(
            '/api/pharmacies/${item['pharmacyId']}/inventory/${item['medicineId']}',
            data: {'stockQuantity': qty, 'unitPrice': ?price},
          );
      await _loadData();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _markDelivered(String trackingCode) async {
    final isAr = AppLocalizations.of(context).isArabic;
    try {
      await ref
          .read(apiClientProvider)
          .patch<Map<String, dynamic>>(
            '/api/medical-deliveries/${Uri.encodeComponent(trackingCode)}/status',
            data: {'status': 'DELIVERED'},
          );
      _toast(
        isAr
            ? 'تم تسجيل التوصيل $trackingCode كمكتمل'
            : 'Delivery $trackingCode marked DELIVERED',
      );
      await _loadData();
    } catch (_) {
      _toast(
        isAr
            ? 'تعذّر تحديث حالة التوصيل.'
            : 'Failed to update delivery status.',
      );
    }
  }

  Future<void> _updateBloodInventoryDialog(Map<String, dynamic> inv) async {
    final l = AppLocalizations.of(context);
    final unitsCtrl = TextEditingController(
      text: (inv['unitsAvailable'] ?? 0).toString(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${inv['bloodGroup']}'),
        content: TextField(
          controller: unitsCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: l.isArabic ? 'الوحدات المتاحة' : 'Units Available',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.text('save')),
          ),
        ],
      ),
    );
    final units = int.tryParse(unitsCtrl.text.trim());
    unitsCtrl.dispose();
    if (ok != true || units == null || !mounted) return;
    final bankId = inv['bloodBankId']?.toString() ?? _ownedId(_bloodBanks);
    if (bankId == null) return;
    try {
      await ref
          .read(apiClientProvider)
          .put<Map<String, dynamic>>(
            '/api/blood-banks/$bankId/inventory/${Uri.encodeComponent(inv['bloodGroup'].toString())}',
            data: {'unitsAvailable': units},
          );
      await _loadData();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _updateBloodRequestStatus(String reqId, String status) async {
    final isAr = AppLocalizations.of(context).isArabic;
    final bankId = _ownedId(_bloodBanks);
    try {
      await ref
          .read(apiClientProvider)
          .patch<Map<String, dynamic>>(
            '/api/blood-requests/$reqId/status',
            data: {'status': status, 'bloodBankId': ?bankId},
          );
      _toast(
        isAr
            ? 'تم تحديث طلب الدم إلى $status'
            : 'Blood request updated to $status',
      );
      await _loadData();
    } catch (_) {
      _toast(
        isAr ? 'تعذّر تنفيذ طلب الدم.' : 'Failed to update blood request.',
      );
    }
  }

  Future<void> _showMatchingDonorsDialog(String reqId) async {
    final l = AppLocalizations.of(context);
    final res = await _safeGetMap('/api/blood-requests/$reqId/matching-donors');
    if (!mounted || res == null) return;
    final donors = res['donors'] as List<dynamic>? ?? const [];
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.text('matchingDonors')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Eligible donors: ${res['totalEligibleDonors'] ?? donors.length}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final d in donors)
                if (d is Map)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${d['candidateLabel'] ?? 'Donor'} • ${d['reportedBloodGroup'] ?? ''}',
                    ),
                  ),
              const SizedBox(height: 8),
              Text(
                res['preliminaryMatchDisclaimer']?.toString() ??
                    l.text('bloodDisclaimer'),
                style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.isArabic ? 'إغلاق' : 'Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _updateBloodOffer(String offerId, String status) async {
    final l = AppLocalizations.of(context);
    try {
      await ref
          .read(apiClientProvider)
          .patch<Map<String, dynamic>>(
            '/api/blood-donation-offers/$offerId/status',
            data: {
              'status': status,
              'creditInventory': status == 'COMPLETED',
            },
          );
      await _loadData();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _publishLabResult(String appId) async {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;
    final controller = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(l.text('publishLabResult')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l.text('prototypeBannerGeneral'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  maxLines: 3,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(
                    labelText: l.text('labResultSummaryLabel'),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () {
                    controller.text = isAr
                        ? '[LOCAL_SANDBOX PROTOTYPE] عينة تحليل مخبري تجريبية — ضمن النطاق المرجعي'
                        : '[LOCAL_SANDBOX PROTOTYPE] Sample prototype lab summary — within reference range';
                    setDialogState(() {});
                  },
                  icon: const Icon(Icons.science_outlined, size: 16),
                  label: Text(l.text('insertSandboxSample')),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l.text('cancel')),
            ),
            FilledButton(
              onPressed: controller.text.trim().isEmpty
                  ? null
                  : () => Navigator.of(ctx).pop(controller.text.trim()),
              child: Text(l.text('publishLabResult')),
            ),
          ],
        ),
      ),
    );
    controller.dispose();

    if (submitted == null || submitted.isEmpty) return;

    try {
      await ref
          .read(apiClientProvider)
          .put<Map<String, dynamic>>(
            '/api/lab-appointments/$appId/result',
            data: {'resultSummary': submitted},
          );
      _toast(
        isAr
            ? 'تم نشر نتيجة التحليل (COMPLETED)'
            : 'Lab result published (COMPLETED)',
      );
      await _loadData();
    } catch (_) {
      _toast(
        isAr ? 'تعذّر نشر نتيجة التحليل.' : 'Failed to publish lab result.',
      );
    }
  }

  Future<void> _updateLabStatus(String appId, String status) async {
    final l = AppLocalizations.of(context);
    try {
      await ref
          .read(apiClientProvider)
          .patch<Map<String, dynamic>>(
            '/api/lab-appointments/$appId/status',
            data: {'status': status},
          );
      await _loadData();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _toggleLabServiceAvailable(Map<String, dynamic> svc) async {
    final l = AppLocalizations.of(context);
    final labId = svc['laboratoryId']?.toString() ?? _ownedId(_laboratories);
    if (labId == null) return;
    try {
      await ref
          .read(apiClientProvider)
          .patch<Map<String, dynamic>>(
            '/api/laboratories/$labId/services/${svc['id']}',
            data: {'available': !(svc['available'] as bool? ?? true)},
          );
      await _loadData();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _updateDoctorDuty({
    required bool onDuty,
    required bool telemedicineEnabled,
  }) async {
    final l = AppLocalizations.of(context);
    try {
      final updated = await ref
          .read(apiClientProvider)
          .put<Map<String, dynamic>>(
            '/api/medical-providers/me/duty',
            data: {
              'onDuty': onDuty,
              'telemedicineEnabled': telemedicineEnabled,
            },
          );
      setState(() {
        _doctorProfile = Map<String, dynamic>.from(updated.data ?? const {});
      });
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _updateProviderAppointmentStatus(
    String appId,
    String status,
  ) async {
    final isAr = AppLocalizations.of(context).isArabic;
    try {
      await ref
          .read(apiClientProvider)
          .patch<Map<String, dynamic>>(
            '/api/provider-appointments/$appId/status',
            data: {'status': status},
          );
      _toast(
        isAr
            ? 'تم تحديث الموعد إلى $status (متزامن مع ECC)'
            : 'Appointment $status (synced to ECC)',
      );
      await _loadData();
    } catch (_) {
      _toast(isAr ? 'تعذّر تحديث الموعد.' : 'Failed to update appointment.');
    }
  }

  bool get _isSandbox =>
      widget.session.email.endsWith('.local') ||
      widget.session.email.startsWith('demo.');

  String _shortId(Object? raw) {
    final value = (raw ?? '').toString().trim();
    if (value.isEmpty) return '—';
    return value.length <= 8 ? value : value.substring(0, 8);
  }

  StatusPill _statusPill(Object? rawStatus, bool isAr) {
    final code = (rawStatus ?? 'UNKNOWN').toString().toUpperCase();
    final (String label, Color color) = switch (code) {
      'FULFILLED' => (isAr ? 'مكتمل' : 'FULFILLED', AppTheme.success),
      'COMPLETED' => (isAr ? 'مكتمل' : 'COMPLETED', AppTheme.success),
      'CONFIRMED' => (isAr ? 'مؤكد' : 'CONFIRMED', AppTheme.success),
      'APPROVED' => (isAr ? 'معتمد' : 'APPROVED', AppTheme.success),
      'APPROVED_STOCKED' => (
        isAr ? 'معتمد بالمخزون' : 'APPROVED_STOCKED',
        AppTheme.success,
      ),
      'DELIVERED' => (isAr ? 'تم التوصيل' : 'DELIVERED', AppTheme.success),
      'ALLOCATED' => (isAr ? 'مخصص' : 'ALLOCATED', AppTheme.blue),
      'DISPATCHED' => (isAr ? 'تم الشحن' : 'DISPATCHED', AppTheme.blue),
      'IN_TRANSIT' => (isAr ? 'في الطريق' : 'IN_TRANSIT', AppTheme.blue),
      'SCHEDULED' => (isAr ? 'مجدول' : 'SCHEDULED', AppTheme.warning),
      'RX_PENDING' => (isAr ? 'مراجعة روشتة' : 'RX_PENDING', AppTheme.warning),
      'PENDING' => (isAr ? 'معلق' : 'PENDING', AppTheme.warning),
      'CANCELLED' => (isAr ? 'ملغي' : 'CANCELLED', AppTheme.emergencyRed),
      'REJECTED' => (isAr ? 'مرفوض' : 'REJECTED', AppTheme.emergencyRed),
      'EXPIRED_BLOCKED' => (
        isAr ? 'محجوب للانتهاء' : 'EXPIRED_BLOCKED',
        AppTheme.emergencyRed,
      ),
      _ => (code, AppTheme.textMuted),
    };
    return StatusPill(label: label, color: color);
  }

  String _roleTitle(bool isAr) => switch (_primaryRole) {
    'HOSPITAL' => isAr ? 'بوابة طاقم المستشفى' : 'Hospital Staff Portal',
    'PHARMACIST' => isAr ? 'بوابة الصيدلي والتوصيل' : 'Pharmacist Portal',
    'BLOOD_BANK_STAFF' => isAr ? 'بوابة بنك الدم' : 'Blood Bank Portal',
    'LAB_STAFF' => isAr ? 'بوابة المعمل الطبي' : 'Laboratory Portal',
    'DOCTOR' => isAr ? 'بوابة الطبيب والاستشارات' : 'Doctor Portal',
    _ => 'Smart Aid Portal',
  };

  String _roleSubtitle(bool isAr) => switch (_primaryRole) {
    'HOSPITAL' =>
      isAr
          ? 'تحديث سعة الطوارئ واستلام حالات الإسعاف فورياً مع ECC'
          : 'Real-time ER congestion control and EMS handover reception',
    'PHARMACIST' =>
      isAr
          ? 'إدارة طلبات المستلزمات الطبية وتتبع التوصيل المباشر'
          : 'Manage emergency supply orders and active medical deliveries',
    'BLOOD_BANK_STAFF' =>
      isAr
          ? 'متابعة مخزون فصائل الدم وتلبية الطلبات العاجلة'
          : 'Monitor blood group stock levels and fulfill urgent requests',
    'LAB_STAFF' =>
      isAr
          ? 'إدارة حجوزات التحاليل المخبرية ونشر النتائج المعتمدة'
          : 'Manage diagnostic appointments and publish verified results',
    'DOCTOR' =>
      isAr
          ? 'تأكيد مواعيد المرضى والاستشارات الطبية والتسليمات'
          : 'Confirm patient consultations and review medical handovers',
    _ => 'Smart Aid Connected Healthcare Operations',
  };

  @override
  Widget build(BuildContext context) {
    final isAr = AppLocalizations.of(context).isArabic;
    return Scaffold(
      appBar: AppBar(
        title: Text(_roleTitle(isAr)),
        actions: [
          const LanguageToggleButton(isCompact: true),
          const NotificationBellButton(),
          IconButton(
            tooltip: isAr ? 'تبديل الدور' : 'Switch Role',
            icon: const Icon(Icons.swap_horiz_rounded),
            onPressed: () => QuickRoleSwitcher.show(context),
          ),
          IconButton(
            tooltip: isAr ? 'تحديث' : 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadData,
          ),
          IconButton(
            tooltip: isAr ? 'تسجيل الخروج' : 'Sign Out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () =>
                ref.read(sessionControllerProvider.notifier).logout(),
          ),
        ],
      ),
      body: QaPageFrame(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadData,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    QaHeroCard(
                      eyebrow:
                          '${_isSandbox ? 'DEMO • ' : ''}ECC LIVE SYNC • $_primaryRole',
                      title: widget.session.displayName.isEmpty
                          ? _roleTitle(isAr)
                          : widget.session.displayName,
                      message: _roleSubtitle(isAr),
                      icon: _roleIcon,
                      color: _roleColor,
                      footer: Row(
                        children: [
                          const Icon(
                            Icons.alternate_email_rounded,
                            size: 15,
                            color: Colors.white70,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              widget.session.email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    QaCard(
                      color: AppTheme.sky,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            color: AppTheme.navyBlue,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              AppLocalizations.of(
                                context,
                              ).text('prototypeBannerGeneral'),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppTheme.navyBlue,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: QaCard(
                          color: AppTheme.softRed,
                          borderColor: AppTheme.emergencyRed.withValues(
                            alpha: 0.35,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.cloud_off_rounded,
                                color: AppTheme.emergencyRed,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: AppTheme.emergencyRed,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ...switch (_primaryRole) {
                      'HOSPITAL' => _buildHospitalBody(isAr),
                      'PHARMACIST' => _buildPharmacistBody(isAr),
                      'BLOOD_BANK_STAFF' => _buildBloodBankBody(isAr),
                      'LAB_STAFF' => _buildLabBody(isAr),
                      _ => _buildDoctorBody(isAr),
                    },
                  ],
                ),
              ),
      ),
    );
  }

  List<Widget> _buildHospitalBody(bool isAr) => [
    if (_hospitalPartner != null) ...[
      QaCard(
        child: Row(
          children: [
            Expanded(
              child: Text(
                '${_hospitalPartner!['organizationName'] ?? 'Partner'}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            _statusPill(_hospitalPartner!['status'], isAr),
          ],
        ),
      ),
      const SizedBox(height: 12),
    ],
    Row(
      children: [
        Expanded(
          child: QaMetricCard(
            icon: Icons.local_hospital_rounded,
            label: isAr ? 'المستشفيات المسجلة' : 'Hospitals',
            value: '${_hospitals.length}',
            color: AppTheme.blue,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: QaMetricCard(
            icon: Icons.medical_information_rounded,
            label: isAr ? 'تسليمات معلقة' : 'Pending Handovers',
            value: '${_handovers.length}',
            color: _handovers.isEmpty ? AppTheme.success : AppTheme.warning,
          ),
        ),
      ],
    ),
    if (_hospitalCases.isNotEmpty) ...[
      const SizedBox(height: 20),
      SectionHeader(
        title: isAr
            ? 'الحالات المتجهة للمستشفى (${_hospitalCases.length})'
            : 'Incoming En-Route Cases (${_hospitalCases.length})',
      ),
      const SizedBox(height: 10),
      for (final c in _hospitalCases)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: QaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${c['emergencyType']} • ${c['priority']}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    _statusPill(c['status'], isAr),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Ambulance: ${c['ambulanceCallSign'] ?? '—'} • ETA: ${c['etaToHospitalMinutes'] ?? '—'}m',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.tonal(
                  onPressed: () =>
                      _acknowledgeHospitalCase(c['incidentId'].toString()),
                  child: Text(AppLocalizations.of(context).text('acknowledge')),
                ),
              ],
            ),
          ),
        ),
    ],
    const SizedBox(height: 20),
    SectionHeader(
      title: isAr
          ? 'تحديث سعة وازدحام المستشفيات (${_hospitals.length})'
          : 'Hospital Capacity Control (${_hospitals.length})',
    ),
    const SizedBox(height: 10),
    for (final h in _hospitals)
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: QaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppTheme.blue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.local_hospital_rounded,
                      color: AppTheme.blue,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          h['name']?.toString() ?? 'Hospital',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'ER ${h['erBedsAvailable'] ?? '—'} • ICU ${h['icuBedsAvailable'] ?? '—'}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _editHospitalBedsDialog(h),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      foregroundColor: AppTheme.success,
                      side: BorderSide(
                        color: AppTheme.success.withValues(alpha: 0.5),
                      ),
                    ),
                    onPressed: () =>
                        _updateHospitalCapacity(h['id'].toString(), 25),
                    child: Text(isAr ? 'منخفض 25%' : 'Low 25%'),
                  ),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40),
                    ),
                    onPressed: () =>
                        _updateHospitalCapacity(h['id'].toString(), 60),
                    child: Text(isAr ? 'متوسط 60%' : 'Moderate 60%'),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      foregroundColor: AppTheme.emergencyRed,
                      side: BorderSide(
                        color: AppTheme.emergencyRed.withValues(alpha: 0.45),
                      ),
                    ),
                    onPressed: () =>
                        _updateHospitalCapacity(h['id'].toString(), 85),
                    child: Text(isAr ? 'مرتفع 85%' : 'High 85%'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    const SizedBox(height: 16),
    SectionHeader(
      title: isAr
          ? 'التسليمات الطبية الواردة من الإسعاف (${_handovers.length})'
          : 'Incoming EMS Handovers (${_handovers.length})',
    ),
    const SizedBox(height: 10),
    if (_handovers.isEmpty)
      QaCard(
        child: EmptyState(
          icon: Icons.check_circle_outline_rounded,
          title: isAr ? 'لا توجد تسليمات معلقة' : 'No Pending Handovers',
          message: isAr
              ? 'جميع التسليمات الطبية الواردة من فرق الإسعاف تم استلامها.'
              : 'All incoming EMS handovers have been acknowledged.',
        ),
      ),
    for (final ho in _handovers)
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: QaCard(
          borderColor: AppTheme.warning.withValues(alpha: 0.4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ho['triageSummary']?.toString() ?? 'EMS Handover',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  StatusPill(
                    label: isAr ? 'بانتظار الاستلام' : 'PENDING',
                    color: AppTheme.warning,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if ((ho['vitalSigns']?.toString() ?? '').isNotEmpty)
                Text(
                  ho['vitalSigns'].toString(),
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.charcoal,
                  ),
                ),
              if ((ho['interventionsAdministered']?.toString() ?? '')
                  .isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  ho['interventionsAdministered'].toString(),
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _acknowledgeHandover(ho['id'].toString()),
                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: Text(
                  isAr ? 'تأكيد استلام الحالة' : 'Acknowledge Handover',
                ),
              ),
            ],
          ),
        ),
      ),
  ];

  List<Widget> _buildPharmacistBody(bool isAr) {
    final l = AppLocalizations.of(context);
    return [
      Row(
        children: [
          Expanded(
            child: QaMetricCard(
              icon: Icons.inventory_2_outlined,
              label: isAr ? 'طلبات معلقة' : 'Pending Orders',
              value: '${_orders.length}',
              color: const Color(0xFF059669),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: QaMetricCard(
              icon: Icons.local_shipping_outlined,
              label: isAr ? 'توصيلات نشطة' : 'Deliveries',
              value: '${_deliveries.length}',
              color: AppTheme.blue,
            ),
          ),
        ],
      ),
      const SizedBox(height: 20),
      SectionHeader(
        title: isAr
            ? 'طلبات الصيدلية المعلقة (${_orders.length})'
            : 'Pending Pharmacy Orders (${_orders.length})',
      ),
      const SizedBox(height: 10),
      if (_orders.isEmpty)
        QaCard(
          child: EmptyState(
            icon: Icons.local_pharmacy_outlined,
            title: isAr ? 'لا توجد طلبات معلقة' : 'No Pending Orders',
            message: isAr
                ? 'ستظهر طلبات المستلزمات الطبية الجديدة من تطبيق المواطن هنا فورياً.'
                : 'New citizen emergency supply orders will appear here live.',
          ),
        ),
      for (final o in _orders)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: QaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF059669).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.local_pharmacy_rounded,
                        color: Color(0xFF059669),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Order #${_shortId(o['id'])} • Qty ${o['quantity'] ?? 1}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${o['medicineName'] ?? ''} ${o['deliveryAddress'] ?? 'Pickup'}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _statusPill(o['orderStatus'], isAr),
                    if (o['orderStatus'] == 'RX_PENDING') ...[
                      FilledButton.tonal(
                        onPressed: () =>
                            _verifyOrderPrescription(o['id'].toString(), true),
                        child: Text(l.text('approve')),
                      ),
                      OutlinedButton(
                        onPressed: () =>
                            _verifyOrderPrescription(o['id'].toString(), false),
                        child: Text(l.text('reject')),
                      ),
                    ],
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        backgroundColor: const Color(0xFF059669),
                      ),
                      onPressed: () =>
                          _updateOrderStatus(o['id'].toString(), 'DISPATCHED'),
                      child: Text(isAr ? 'شحن' : 'Dispatch'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      if (_pharmacyInventory.isNotEmpty) ...[
        const SizedBox(height: 16),
        SectionHeader(title: l.text('browseInventory')),
        const SizedBox(height: 8),
        for (final inv in _pharmacyInventory)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: QaCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${inv['medicineName']} • ${inv['stockQuantity']}u',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _editPharmacyStockDialog(inv),
                  ),
                ],
              ),
            ),
          ),
      ],
      if (_medicineDonations.isNotEmpty) ...[
        const SizedBox(height: 16),
        SectionHeader(
          title: '${l.text('donateMedicine')} (${_medicineDonations.length})',
        ),
        const SizedBox(height: 8),
        for (final don in _medicineDonations)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: QaCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${don['medicineName']} × ${don['quantity']}',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      _statusPill(don['status'], isAr),
                    ],
                  ),
                  if (don['status'] == 'PENDING_REVIEW') ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.tonal(
                          onPressed: () => _reviewDonation(
                            don['id'].toString(),
                            'APPROVED_STOCKED',
                          ),
                          child: Text(l.text('approve')),
                        ),
                        OutlinedButton(
                          onPressed: () => _reviewDonation(
                            don['id'].toString(),
                            'REJECTED',
                          ),
                          child: Text(l.text('reject')),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
      if (_medicineAssistance.isNotEmpty) ...[
        const SizedBox(height: 16),
        SectionHeader(
          title:
              '${l.text('assistanceRequests')} (${_medicineAssistance.length})',
        ),
        const SizedBox(height: 8),
        for (final req in _medicineAssistance)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: QaCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${req['requestedMedicineName']} × ${req['quantityRequested']}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  _statusPill(req['status'], isAr),
                  if (req['status'] == 'PENDING')
                    TextButton(
                      onPressed: () => _allocateAssistance(
                        req['id'].toString(),
                        'ALLOCATED',
                      ),
                      child: Text(l.text('approve')),
                    ),
                ],
              ),
            ),
          ),
      ],
      const SizedBox(height: 16),
      SectionHeader(
        title: isAr
            ? 'التوصيلات الطبية النشطة (${_deliveries.length})'
            : 'Active Medical Deliveries (${_deliveries.length})',
      ),
      const SizedBox(height: 10),
      for (final d in _deliveries)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: QaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppTheme.sky,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.local_shipping_rounded,
                        color: AppTheme.blue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            d['trackingCode']?.toString() ?? '',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'ETA ${d['etaMinutes'] ?? '—'} min',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _statusPill(d['deliveryStatus'], isAr),
                    if (d['deliveryStatus'] != 'DELIVERED')
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 38),
                        ),
                        onPressed: () =>
                            _markDelivered(d['trackingCode'].toString()),
                        child: Text(isAr ? 'تم التوصيل' : 'Deliver'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
  }

  List<Widget> _buildBloodBankBody(bool isAr) {
    final l = AppLocalizations.of(context);
    return [
      SectionHeader(
        title: isAr ? 'مخزون فصائل الدم المتاح' : 'Blood Group Inventory',
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final inv in _bloodInventory)
            InkWell(
              onTap: () => _updateBloodInventoryDialog(inv),
              borderRadius: BorderRadius.circular(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 112, maxWidth: 136),
                child: QaCard(
                  padding: const EdgeInsets.all(12),
                  color: AppTheme.softRed,
                  borderColor: AppTheme.emergencyRed.withValues(alpha: 0.28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                inv['bloodGroup']?.toString() ?? '?',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: AppTheme.emergencyRed,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.bloodtype_rounded,
                            size: 18,
                            color: AppTheme.emergencyRed,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${inv['unitsAvailable']} ${isAr ? 'وحدة' : 'units'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF7F1D1D),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 20),
      SectionHeader(
        title: isAr
            ? 'طلبات الدم العاجلة (${_bloodRequests.length})'
            : 'Urgent Blood Requests (${_bloodRequests.length})',
      ),
      const SizedBox(height: 10),
      for (final r in _bloodRequests)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: QaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppTheme.softRed,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: AppTheme.emergencyRed.withValues(alpha: 0.3),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            r['bloodGroup']?.toString() ?? '?',
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: AppTheme.emergencyRed,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${r['bloodGroup']} • ${r['unitsRequested']} ${isAr ? 'وحدة' : 'units'} (${r['urgency']})',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _statusPill(r['status'], isAr),
                              if (r['status'] == 'PENDING') ...[
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 38),
                                    backgroundColor: AppTheme.emergencyRed,
                                  ),
                                  onPressed: () => _updateBloodRequestStatus(
                                    r['id'].toString(),
                                    'FULFILLED',
                                  ),
                                  child: Text(isAr ? 'تنفيذ' : 'Fulfill'),
                                ),
                                OutlinedButton(
                                  onPressed: () => _showMatchingDonorsDialog(
                                    r['id'].toString(),
                                  ),
                                  child: Text(l.text('matchingDonors')),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      if (_bloodOffers.isNotEmpty) ...[
        const SizedBox(height: 16),
        SectionHeader(
          title: '${l.text('offerDonation')} (${_bloodOffers.length})',
        ),
        const SizedBox(height: 8),
        for (final offer in _bloodOffers)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: QaCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${offer['reportedBloodGroup']} • ${offer['unitsOffered']}u',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  _statusPill(offer['status'], isAr),
                  if (offer['status'] == 'OFFERED')
                    TextButton(
                      onPressed: () => _updateBloodOffer(
                        offer['id'].toString(),
                        'COMPLETED',
                      ),
                      child: Text(l.text('approve')),
                    ),
                ],
              ),
            ),
          ),
      ],
    ];
  }

  List<Widget> _buildLabBody(bool isAr) {
    final l = AppLocalizations.of(context);
    return [
      if (_labServices.isNotEmpty) ...[
        SectionHeader(
          title: '${l.text('labCatalog')} (${_labServices.length})',
        ),
        const SizedBox(height: 8),
        for (final svc in _labServices)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: QaCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      svc['serviceName']?.toString() ?? 'Test',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Switch.adaptive(
                    value: svc['available'] as bool? ?? true,
                    onChanged: (_) => _toggleLabServiceAvailable(svc),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
      ],
      SectionHeader(
        title: isAr
            ? 'حجوزات التحاليل المخبرية (${_labAppointments.length})'
            : 'Laboratory Appointments (${_labAppointments.length})',
      ),
      const SizedBox(height: 10),
      if (_labAppointments.isEmpty)
        QaCard(
          child: EmptyState(
            icon: Icons.science_outlined,
            title: isAr
                ? 'لا توجد حجوزات تحاليل بعد'
                : 'No Lab Appointments Yet',
            message: isAr
                ? 'ستظهر حجوزات التحاليل الواردة من المرضى هنا للمعالجة.'
                : 'Diagnostic bookings submitted by citizens will appear here.',
          ),
        ),
      for (final a in _labAppointments)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: QaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF6D28D9).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.science_rounded,
                        color: Color(0xFF6D28D9),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Lab #${_shortId(a['id'])}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            a['resultSummary']?.toString() ??
                                (isAr ? 'بانتظار النتيجة' : 'Pending result'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _statusPill(a['status'], isAr),
                    if (a['status'] == 'BOOKED' || a['status'] == 'SCHEDULED')
                      OutlinedButton(
                        onPressed: () =>
                            _updateLabStatus(a['id'].toString(), 'IN_PROGRESS'),
                        child: Text(isAr ? 'قيد التنفيذ' : 'In Progress'),
                      ),
                    if (a['status'] != 'COMPLETED' && a['status'] != 'CANCELLED')
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          backgroundColor: const Color(0xFF6D28D9),
                        ),
                        onPressed: () => _publishLabResult(a['id'].toString()),
                        child: Text(isAr ? 'نشر النتيجة' : 'Publish'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
  }

  List<Widget> _buildDoctorBody(bool isAr) {
    final l = AppLocalizations.of(context);
    final onDuty = _doctorProfile?['onDuty'] as bool? ?? false;
    final tele = _doctorProfile?['telemedicineEnabled'] as bool? ?? false;
    return [
      if (_doctorProfile != null) ...[
        QaCard(
          child: SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(
              _doctorProfile!['name']?.toString() ?? 'Doctor Profile',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(onDuty ? l.text('onDuty') : l.text('offDuty')),
            value: onDuty,
            onChanged: (v) =>
                _updateDoctorDuty(onDuty: v, telemedicineEnabled: tele),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (_doctorCases.isNotEmpty) ...[
        SectionHeader(
          title: '${l.text('myAssignedCases')} (${_doctorCases.length})',
        ),
        const SizedBox(height: 8),
        for (final c in _doctorCases)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: QaCard(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${c['emergencyType']} • ${c['assignedHospitalName'] ?? ''}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  _statusPill(c['status'], isAr),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
      ],
      SectionHeader(
        title: isAr
            ? 'مواعيد المرضى والاستشارات (${_providerAppointments.length})'
            : 'Patient & Telemedicine Appointments (${_providerAppointments.length})',
      ),
      const SizedBox(height: 10),
      if (_providerAppointments.isEmpty)
        QaCard(
          child: EmptyState(
            icon: Icons.medical_services_outlined,
            title: isAr ? 'لا توجد مواعيد حالياً' : 'No Appointments Scheduled',
            message: isAr
                ? 'ستظهر حجوزات الاستشارات والمتابعة الطبية هنا فور إنشائها.'
                : 'New patient and telemedicine bookings will appear here live.',
          ),
        ),
      for (final p in _providerAppointments)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: QaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F766E).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.medical_services_rounded,
                        color: Color(0xFF0F766E),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${p['appointmentType'] ?? 'CONSULTATION'}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            p['chiefComplaint']?.toString() ?? 'Consultation',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _statusPill(p['status'], isAr),
                    if (p['status'] == 'SCHEDULED')
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 38),
                          backgroundColor: const Color(0xFF0F766E),
                        ),
                        onPressed: () => _updateProviderAppointmentStatus(
                          p['id'].toString(),
                          'CONFIRMED',
                        ),
                        child: Text(isAr ? 'تأكيد' : 'Confirm'),
                      ),
                    if (p['status'] == 'CONFIRMED')
                      FilledButton.tonal(
                        onPressed: () => _updateProviderAppointmentStatus(
                          p['id'].toString(),
                          'COMPLETED',
                        ),
                        child: Text(l.text('statusCompleted')),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      const SizedBox(height: 16),
      SectionHeader(
        title: isAr
            ? 'التسليمات الطبية الواردة (${_handovers.length})'
            : 'Pending Medical Handovers (${_handovers.length})',
      ),
      const SizedBox(height: 10),
      if (_handovers.isEmpty)
        QaCard(
          child: EmptyState(
            icon: Icons.check_circle_outline_rounded,
            title: isAr ? 'لا توجد تسليمات معلقة' : 'No Pending Handovers',
            message: isAr
                ? 'جميع التسليمات الطبية الواردة تم استلامها.'
                : 'All incoming medical handovers have been acknowledged.',
          ),
        ),
      for (final ho in _handovers)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: QaCard(
            borderColor: AppTheme.warning.withValues(alpha: 0.4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ho['triageSummary']?.toString() ?? 'Medical Handover',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    StatusPill(
                      label: isAr ? 'معلق' : 'PENDING',
                      color: AppTheme.warning,
                    ),
                  ],
                ),
                if ((ho['vitalSigns']?.toString() ?? '').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    ho['vitalSigns'].toString(),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.charcoal,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0F766E),
                  ),
                  onPressed: () => _acknowledgeHandover(ho['id'].toString()),
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 18,
                  ),
                  label: Text(isAr ? 'تأكيد الاستلام' : 'Acknowledge Handover'),
                ),
              ],
            ),
          ),
        ),
    ];
  }
}
