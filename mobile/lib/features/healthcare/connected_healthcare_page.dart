import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_widgets.dart';
import 'healthcare_repository.dart';

class ConnectedHealthcarePage extends ConsumerStatefulWidget {
  const ConnectedHealthcarePage({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  ConsumerState<ConnectedHealthcarePage> createState() =>
      _ConnectedHealthcarePageState();
}

class _ConnectedHealthcarePageState
    extends ConsumerState<ConnectedHealthcarePage> {
  late int _tab;
  final TextEditingController _medicineSearchController = TextEditingController();
  List<MedicineItem>? _medicineResults;
  bool _searchingMedicines = false;

  List<Map<String, dynamic>> _myOrders = const [];
  List<Map<String, dynamic>> _myDonations = const [];
  List<Map<String, dynamic>> _myAssistance = const [];
  Map<String, dynamic>? _donorProfile;
  List<Map<String, dynamic>> _myBloodRequests = const [];
  List<Map<String, dynamic>> _myBloodOffers = const [];
  List<Map<String, dynamic>> _myLabAppointments = const [];
  List<Map<String, dynamic>> _myProviderAppointments = const [];

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    if (!kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST')) {
      Future.microtask(_loadCitizenHistory);
    }
  }

  @override
  void dispose() {
    _medicineSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadCitizenHistory() async {
    final repo = ref.read(healthcareRepositoryProvider);
    try {
      final orders = await repo.myMedicineOrders();
      final donations = await repo.myMedicineDonations();
      final assistance = await repo.myMedicineAssistanceRequests();
      final donor = await repo.getMyBloodDonorProfile();
      final bloodReqs = await repo.listBloodRequests();
      final bloodOffers = await repo.myBloodDonationOffers();
      final labApps = await repo.myLabAppointments();
      final docApps = await repo.myProviderAppointments();
      if (!mounted) return;
      setState(() {
        _myOrders = orders;
        _myDonations = donations;
        _myAssistance = assistance;
        _donorProfile = donor;
        _myBloodRequests = bloodReqs;
        _myBloodOffers = bloodOffers;
        _myLabAppointments = labApps;
        _myProviderAppointments = docApps;
      });
    } catch (_) {}
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _runMedicineSearch() async {
    setState(() => _searchingMedicines = true);
    try {
      final res = await ref
          .read(healthcareRepositoryProvider)
          .searchMedicines(_medicineSearchController.text);
      if (mounted) setState(() => _medicineResults = res);
    } catch (_) {
      if (mounted) {
        _toast(AppLocalizations.of(context).text('networkError'));
      }
    } finally {
      if (mounted) setState(() => _searchingMedicines = false);
    }
  }

  Future<void> _openPharmacyInventorySheet(PharmacyItem pharmacy) async {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;
    List<PharmacyInventoryItem> items;
    try {
      items = await ref
          .read(healthcareRepositoryProvider)
          .getPharmacyInventory(pharmacy.id);
    } catch (_) {
      _toast(l.text('networkError'));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (ctx, sc) => ListView(
            controller: sc,
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                pharmacy.name,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l.text('pharmacyDisclaimer'),
                style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 14),
              if (items.isEmpty)
                EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: isAr ? 'لا يوجد مخزون متاح' : 'No stock listed',
                  message: isAr
                      ? 'لا توجد أصناف مسجلة في هذه الصيدلية حالياً.'
                      : 'No inventory items currently listed for this pharmacy.',
                ),
              for (final item in items)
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
                                item.medicineName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            if (item.unitPrice != null)
                              StatusPill(
                                label: '${item.unitPrice!.toStringAsFixed(2)} EGP',
                                color: const Color(0xFF059669),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.dosageForm ?? ''} • ${isAr ? 'المتوفر' : 'Stock'}: ${item.stockQuantity}${item.prescriptionRequired ? (isAr ? ' • يتطلب روشتة' : ' • Rx Required') : ''}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.tonal(
                          onPressed: item.stockQuantity <= 0
                              ? null
                              : () {
                                  Navigator.pop(ctx);
                                  _openOrderMedicineDialog(pharmacy, item);
                                },
                          child: Text(isAr ? 'طلب الصنف' : 'Order Item'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openOrderMedicineDialog(
    PharmacyItem pharmacy,
    PharmacyInventoryItem item,
  ) async {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;
    final qtyCtrl = TextEditingController(text: '1');
    final addrCtrl = TextEditingController();
    final rxCtrl = TextEditingController();
    bool delivery = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(item.medicineName),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: isAr ? 'الكمية' : 'Quantity',
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.text('requestDelivery')),
                  value: delivery,
                  onChanged: (v) => setDlg(() => delivery = v),
                ),
                if (delivery)
                  TextField(
                    controller: addrCtrl,
                    decoration: InputDecoration(
                      labelText: l.text('deliveryAddress'),
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: rxCtrl,
                  decoration: InputDecoration(
                    labelText: l.text('prescriptionRefOptional'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.text('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(isAr ? 'تأكيد الطلب' : 'Place Order'),
            ),
          ],
        ),
      ),
    );
    final qty = int.tryParse(qtyCtrl.text.trim()) ?? 1;
    final addr = addrCtrl.text.trim();
    final rx = rxCtrl.text.trim();
    qtyCtrl.dispose();
    addrCtrl.dispose();
    rxCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(healthcareRepositoryProvider)
          .placeMedicineOrder(
            pharmacyId: pharmacy.id,
            medicineId: item.medicineId,
            quantity: qty < 1 ? 1 : qty,
            deliveryRequested: delivery,
            deliveryAddress: delivery ? addr : null,
            prescriptionReference: rx.isEmpty ? null : rx,
          );
      _toast(
        isAr
            ? 'تم إرسال الطلب إلى ${pharmacy.name}'
            : 'Order placed with ${pharmacy.name}',
      );
      await _loadCitizenHistory();
    } on ApiFailure catch (e) {
      _toast(e.message ?? l.text('networkError'));
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _openDonateMedicineDialog(List<PharmacyItem> pharmacies) async {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;
    if (pharmacies.isEmpty) return;
    String pharmacyId = pharmacies.first.id;
    final nameCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');
    final expiryCtrl = TextEditingController(
      text: DateTime.now()
          .add(const Duration(days: 180))
          .toIso8601String()
          .split('T')
          .first,
    );
    bool sealed = false;
    bool isRx = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(l.text('donateMedicine')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l.text('pharmacyDisclaimer'),
                  style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: pharmacyId,
                  items: pharmacies
                      .map(
                        (p) => DropdownMenuItem(value: p.id, child: Text(p.name)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => pharmacyId = v);
                  },
                ),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: isAr ? 'اسم الدواء' : 'Medicine name',
                  ),
                ),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: isAr ? 'الكمية' : 'Quantity',
                  ),
                ),
                TextField(
                  controller: expiryCtrl,
                  decoration: InputDecoration(
                    labelText: isAr
                        ? 'تاريخ الانتهاء (YYYY-MM-DD)'
                        : 'Expiry date (YYYY-MM-DD)',
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: sealed,
                  onChanged: (v) => setDlg(() => sealed = v ?? false),
                  title: Text(
                    isAr
                        ? 'أؤكد أن العبوة مغلقة ومختومة ولم تُفتح'
                        : 'Sealed, unopened packaging confirmed',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: isRx,
                  onChanged: (v) => setDlg(() => isRx = v ?? false),
                  title: Text(
                    isAr ? 'دواء يتطلب روشتة' : 'Prescription medicine',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.text('cancel')),
            ),
            FilledButton(
              onPressed: !sealed || nameCtrl.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: Text(l.text('donateMedicine')),
            ),
          ],
        ),
      ),
    );
    final medName = nameCtrl.text.trim();
    final qty = int.tryParse(qtyCtrl.text.trim()) ?? 1;
    final exp = expiryCtrl.text.trim();
    nameCtrl.dispose();
    qtyCtrl.dispose();
    expiryCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(healthcareRepositoryProvider)
          .submitMedicineDonation(
            pharmacyId: pharmacyId,
            medicineName: medName,
            quantity: qty < 1 ? 1 : qty,
            expiryDateIso: exp,
            sealedPackagingConfirmed: sealed,
            isPrescriptionMedicine: isRx,
          );
      _toast(
        isAr
            ? 'تم إرسال تبرع الدواء لمراجعة الصيدلي.'
            : 'Medicine donation submitted for pharmacist review.',
      );
      await _loadCitizenHistory();
    } on ApiFailure catch (e) {
      _toast(e.message ?? l.text('networkError'));
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _openAssistanceDialog(List<PharmacyItem> pharmacies) async {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;
    final nameCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');
    final rxCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String? pharmacyId = pharmacies.isNotEmpty ? pharmacies.first.id : null;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(l.text('assistanceRequests')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (pharmacies.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: pharmacyId,
                    items: pharmacies
                        .map(
                          (p) =>
                              DropdownMenuItem(value: p.id, child: Text(p.name)),
                        )
                        .toList(),
                    onChanged: (v) => setDlg(() => pharmacyId = v),
                  ),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: isAr ? 'الدواء المطلوب' : 'Requested medicine',
                  ),
                ),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: isAr ? 'الكمية' : 'Quantity',
                  ),
                ),
                TextField(
                  controller: rxCtrl,
                  decoration: InputDecoration(
                    labelText: l.text('prescriptionRefOptional'),
                  ),
                ),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(
                    labelText: l.text('optionalNotes'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.text('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(isAr ? 'إرسال الطلب' : 'Submit'),
            ),
          ],
        ),
      ),
    );
    final med = nameCtrl.text.trim();
    final qty = int.tryParse(qtyCtrl.text.trim()) ?? 1;
    final rx = rxCtrl.text.trim();
    final notes = notesCtrl.text.trim();
    nameCtrl.dispose();
    qtyCtrl.dispose();
    rxCtrl.dispose();
    notesCtrl.dispose();
    if (ok != true || med.isEmpty || !mounted) return;
    try {
      await ref
          .read(healthcareRepositoryProvider)
          .createMedicineAssistanceRequest(
            pharmacyId: pharmacyId,
            requestedMedicineName: med,
            quantityRequested: qty < 1 ? 1 : qty,
            prescriptionReference: rx.isEmpty ? null : rx,
            justificationNotes: notes.isEmpty ? null : notes,
          );
      _toast(isAr ? 'تم إرسال طلب المساعدة.' : 'Assistance request submitted.');
      await _loadCitizenHistory();
    } on ApiFailure catch (e) {
      _toast(e.message ?? l.text('networkError'));
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _trackDeliveryDialog(String trackingCode) async {
    final l = AppLocalizations.of(context);
    try {
      final res = await ref
          .read(healthcareRepositoryProvider)
          .trackDelivery(trackingCode);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${l.text('trackCode')}: $trackingCode'),
          content: Text(
            'Status: ${res['deliveryStatus'] ?? 'UNKNOWN'}\nCourier: ${res['courierName'] ?? '—'}\nETA: ${res['etaMinutes'] ?? '—'} min',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l.isArabic ? 'إغلاق' : 'Close'),
            ),
          ],
        ),
      );
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _showBloodRequestDialog(BloodBankItem bank) async {
    final isAr = AppLocalizations.of(context).isArabic;
    String bloodGroup = 'O-';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppTheme.softRed,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.bloodtype_rounded,
                  color: AppTheme.emergencyRed,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isAr ? 'طلب دم عاجل' : 'Urgent Blood Request',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bank.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppTheme.charcoal,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: bloodGroup,
                decoration: InputDecoration(
                  labelText: isAr ? 'فصيلة الدم' : 'Blood Group',
                ),
                items: const ['O-', 'O+', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-']
                    .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => bloodGroup = val);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(isAr ? 'إلغاء' : 'Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44),
                backgroundColor: AppTheme.emergencyRed,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(isAr ? 'إرسال الطلب' : 'Submit Request'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(healthcareRepositoryProvider)
          .createBloodRequest(
            bloodGroup: bloodGroup,
            unitsRequested: 1,
            bloodBankId: bank.id,
          );
      _toast(
        isAr
            ? 'تم إرسال طلب فصيلة $bloodGroup إلى ${bank.name}.'
            : 'Blood request ($bloodGroup) submitted to ${bank.name}.',
      );
      await _loadCitizenHistory();
    } catch (_) {
      _toast(
        isAr
            ? 'تعذر إرسال الطلب؛ تحقق من الاتصال بالخادم.'
            : 'Could not submit request; verify backend connectivity.',
      );
    }
  }

  Future<void> _openDonorProfileDialog() async {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;
    String bloodGroup =
        _donorProfile?['reportedBloodGroup']?.toString() ?? 'O+';
    bool available = _donorProfile?['available'] as bool? ?? true;
    bool disclaimerAccepted =
        _donorProfile?['eligibilityDisclaimerAccepted'] as bool? ?? false;
    final notesCtrl = TextEditingController(
      text: _donorProfile?['notes']?.toString() ?? '',
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(l.text('myDonorProfile')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: bloodGroup,
                  decoration: InputDecoration(labelText: l.text('bloodType')),
                  items: const [
                    'O-',
                    'O+',
                    'A+',
                    'A-',
                    'B+',
                    'B-',
                    'AB+',
                    'AB-',
                  ]
                      .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => bloodGroup = v);
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.text('available')),
                  value: available,
                  onChanged: (v) => setDlg(() => available = v),
                ),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(labelText: l.text('optionalNotes')),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: disclaimerAccepted,
                  onChanged: (v) =>
                      setDlg(() => disclaimerAccepted = v ?? false),
                  title: Text(
                    l.text('eligibilityDisclaimerCheck'),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.text('cancel')),
            ),
            FilledButton(
              onPressed: !disclaimerAccepted
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: Text(l.text('save')),
            ),
          ],
        ),
      ),
    );
    final notes = notesCtrl.text.trim();
    notesCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      final updated = await ref
          .read(healthcareRepositoryProvider)
          .upsertMyBloodDonorProfile(
            reportedBloodGroup: bloodGroup,
            available: available,
            eligibilityDisclaimerAccepted: disclaimerAccepted,
            notes: notes,
          );
      setState(() => _donorProfile = updated);
      _toast(isAr ? 'تم حفظ ملف المتبرع.' : 'Donor profile saved.');
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _openOfferDonationDialog(List<BloodBankItem> banks) async {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;
    String? bankId = banks.isNotEmpty ? banks.first.id : null;
    String bloodGroup =
        _donorProfile?['reportedBloodGroup']?.toString() ?? 'O+';
    int units = 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(l.text('offerDonation')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (banks.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: bankId,
                  items: banks
                      .map(
                        (b) => DropdownMenuItem(value: b.id, child: Text(b.name)),
                      )
                      .toList(),
                  onChanged: (v) => setDlg(() => bankId = v),
                ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: bloodGroup,
                items: const ['O-', 'O+', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-']
                    .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => bloodGroup = v);
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: units,
                items: const [1, 2]
                    .map(
                      (u) => DropdownMenuItem(
                        value: u,
                        child: Text('$u ${isAr ? 'وحدة' : 'unit(s)'}'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => units = v);
                },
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
              child: Text(l.text('offerDonation')),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(healthcareRepositoryProvider)
          .createBloodDonationOffer(
            bloodBankId: bankId,
            reportedBloodGroup: bloodGroup,
            unitsOffered: units,
          );
      _toast(isAr ? 'تم إرسال عرض التبرع.' : 'Blood donation offer submitted.');
      await _loadCitizenHistory();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _openLabCatalogSheet(LaboratoryItem lab) async {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;
    List<LabServiceItem> services;
    try {
      services = await ref
          .read(healthcareRepositoryProvider)
          .listLabServices(lab.id);
    } catch (_) {
      _toast(l.text('networkError'));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (ctx, sc) => ListView(
            controller: sc,
            padding: const EdgeInsets.all(20),
            children: [
              Text(
                '${lab.name} — ${l.text('labCatalog')}',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l.text('labDisclaimer'),
                style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
              ),
              const SizedBox(height: 14),
              for (final s in services)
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
                                s.serviceName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            if (s.price != null)
                              StatusPill(
                                label: '${s.price!.toStringAsFixed(0)} EGP',
                                color: const Color(0xFF6D28D9),
                              ),
                          ],
                        ),
                        if (s.preparationInstructions != null &&
                            s.preparationInstructions!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            s.preparationInstructions!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        FilledButton.tonal(
                          onPressed: !s.available
                              ? null
                              : () {
                                  Navigator.pop(ctx);
                                  _openBookLabDialog(lab, s);
                                },
                          child: Text(isAr ? 'حجز التحليل' : 'Book Test'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openBookLabDialog(
    LaboratoryItem lab,
    LabServiceItem service,
  ) async {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;
    bool homeCollection = false;
    final addrCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(service.serviceName),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (service.homeCollectionSupported)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.text('homeCollection')),
                  value: homeCollection,
                  onChanged: (v) => setDlg(() => homeCollection = v),
                ),
              if (homeCollection)
                TextField(
                  controller: addrCtrl,
                  decoration: InputDecoration(
                    labelText: l.text('collectionAddress'),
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
              child: Text(isAr ? 'تأكيد الحجز' : 'Confirm'),
            ),
          ],
        ),
      ),
    );
    final addr = addrCtrl.text.trim();
    addrCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(healthcareRepositoryProvider)
          .bookLabAppointment(
            labId: lab.id,
            serviceId: service.id,
            homeCollection: homeCollection,
            collectionAddress: homeCollection ? addr : null,
          );
      _toast(
        isAr
            ? 'تم حجز تحليل لدى ${lab.name}'
            : 'Lab appointment booked at ${lab.name}',
      );
      await _loadCitizenHistory();
    } on ApiFailure catch (e) {
      _toast(e.message ?? l.text('networkError'));
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _viewLabReportAndFile(String appId) async {
    final l = AppLocalizations.of(context);
    try {
      final report = await ref
          .read(healthcareRepositoryProvider)
          .getLabReport(appId);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(report['serviceName']?.toString() ?? l.text('viewReport')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  report['resultSummary']?.toString() ?? '—',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (report['resultMetrics'] is Map)
                  Text(jsonEncode(report['resultMetrics'])),
                const SizedBox(height: 10),
                Text(
                  report['clinicianDisclaimer']?.toString() ??
                      l.text('labDisclaimer'),
                  style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
          actions: [
            if (report['resultFileUrl'] != null)
              OutlinedButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await _downloadAuthenticatedLabFile(appId);
                },
                icon: const Icon(Icons.download_rounded),
                label: Text(l.text('downloadResultFile')),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l.isArabic ? 'إغلاق' : 'Close'),
            ),
          ],
        ),
      );
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _downloadAuthenticatedLabFile(String appId) async {
    final l = AppLocalizations.of(context);
    try {
      final file = await ref
          .read(healthcareRepositoryProvider)
          .downloadLabResultFile(appId);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(file.filename),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${file.contentType} • ${file.bytes.length} bytes'),
              const SizedBox(height: 10),
              if (file.contentType.startsWith('image/'))
                Image.memory(file.bytes, height: 220, fit: BoxFit.contain)
              else
                Text(l.text('labDisclaimer')),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l.isArabic ? 'إغلاق' : 'Close'),
            ),
          ],
        ),
      );
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  Future<void> _openBookDoctorDialog(MedicalProviderItem prov) async {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;
    final complaintCtrl = TextEditingController();
    bool telemedicine = prov.telemedicineEnabled;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(prov.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (prov.telemedicineEnabled)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.text('telemedicine')),
                  value: telemedicine,
                  onChanged: (v) => setDlg(() => telemedicine = v),
                ),
              TextField(
                controller: complaintCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: l.text('chiefComplaint'),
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
              child: Text(isAr ? 'حجز' : 'Book'),
            ),
          ],
        ),
      ),
    );
    final complaint = complaintCtrl.text.trim();
    complaintCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await ref
          .read(healthcareRepositoryProvider)
          .bookProviderVisit(
            providerId: prov.id,
            chiefComplaint: complaint.isEmpty
                ? 'Mobile Consultation Request'
                : complaint,
            telemedicine: telemedicine,
          );
      _toast(
        isAr
            ? 'تم حجز موعد لدى ${prov.name}'
            : 'Appointment booked with ${prov.name}',
      );
      await _loadCitizenHistory();
    } catch (_) {
      _toast(l.text('networkError'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = AppLocalizations.of(context).isArabic;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          isAr ? 'شبكة الرعاية الصحية المتصلة' : 'Connected Healthcare Network',
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              ref.invalidate(pharmaciesProvider);
              ref.invalidate(bloodBanksProvider);
              ref.invalidate(laboratoriesProvider);
              ref.invalidate(medicalProvidersProvider);
              _loadCitizenHistory();
            },
          ),
        ],
      ),
      body: QaPageFrame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.sky,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppTheme.blue.withValues(alpha: 0.22),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    color: AppTheme.blue,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isAr
                          ? 'تنبيه: الصيدليات ومقدمو الخدمات لا يغنيان عن الإسعاف في الحالات الحرجة. البيانات المعلّمة بـ DEMO بيانات تجريبية.'
                          : 'Notice: Pharmacies and healthcare directories do not replace emergency medical services. Records marked DEMO are local sandbox fixtures.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.navy,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  _TabPill(
                    label: isAr ? 'الصيدليات' : 'Pharmacies',
                    icon: Icons.local_pharmacy_outlined,
                    accent: const Color(0xFF059669),
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                  const SizedBox(width: 8),
                  _TabPill(
                    label: isAr ? 'بنوك الدم' : 'Blood Banks',
                    icon: Icons.bloodtype_outlined,
                    accent: AppTheme.emergencyRed,
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                  const SizedBox(width: 8),
                  _TabPill(
                    label: isAr ? 'المعامل' : 'Laboratories',
                    icon: Icons.science_outlined,
                    accent: const Color(0xFF6D28D9),
                    selected: _tab == 2,
                    onTap: () => setState(() => _tab = 2),
                  ),
                  const SizedBox(width: 8),
                  _TabPill(
                    label: isAr ? 'الخدمات الطبية' : 'Medical Services',
                    icon: Icons.medical_information_outlined,
                    accent: AppTheme.blue,
                    selected: _tab == 3,
                    onTap: () => setState(() => _tab = 3),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: switch (_tab) {
                0 => _buildPharmacies(isAr),
                1 => _buildBloodBanks(isAr),
                2 => _buildLabs(isAr),
                _ => _buildProviders(isAr),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPharmacies(bool isAr) {
    final l = AppLocalizations.of(context);
    final async = ref.watch(pharmaciesProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => EmptyState(
        icon: Icons.cloud_off_rounded,
        title: isAr ? 'تعذر تحميل الصيدليات' : 'Unable to load pharmacies',
        message: isAr
            ? 'تحقق من الاتصال بالخادم وأعد المحاولة.'
            : 'Verify server connectivity and try again.',
      ),
      data: (items) {
        if (items.isEmpty) {
          return EmptyState(
            icon: Icons.local_pharmacy_outlined,
            title: isAr
                ? 'لا توجد صيدليات مسجلة حالياً'
                : 'No verified pharmacies yet',
            message: isAr
                ? 'ستظهر الصيدليات المعتمدة هنا فور توفرها.'
                : 'Verified partner pharmacies will appear here.',
          );
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _medicineSearchController,
                    onSubmitted: (_) => _runMedicineSearch(),
                    decoration: InputDecoration(
                      hintText: l.text('searchMedicines'),
                      prefixIcon: const Icon(Icons.search_rounded),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _searchingMedicines ? null : _runMedicineSearch,
                  child: Text(isAr ? 'بحث' : 'Search'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _openDonateMedicineDialog(items),
                  icon: const Icon(Icons.volunteer_activism_outlined, size: 16),
                  label: Text(l.text('donateMedicine')),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openAssistanceDialog(items),
                  icon: const Icon(Icons.support_outlined, size: 16),
                  label: Text(l.text('assistanceRequests')),
                ),
              ],
            ),
            if (_medicineResults != null) ...[
              const SizedBox(height: 12),
              SectionHeader(title: l.text('searchMedicines')),
              const SizedBox(height: 6),
              if (_medicineResults!.isEmpty)
                Text(
                  isAr ? 'لا توجد نتائج مطابقة.' : 'No matching medicines.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              for (final m in _medicineResults!)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: QaCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.name,
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                              if (m.activeIngredient != null)
                                Text(
                                  '${m.activeIngredient} • ${m.strength ?? ''} ${m.dosageForm ?? ''}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (m.prescriptionRequired)
                          const StatusPill(label: 'Rx', color: AppTheme.warning),
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            for (final p in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _HealthcareServiceCard(
                  icon: Icons.local_pharmacy_rounded,
                  accent: const Color(0xFF059669),
                  title: p.name,
                  subtitle: p.address,
                  meta: '${p.openingHours} • ${p.phone}',
                  badge: p.emergencySuppliesAvailable
                      ? (isAr ? 'مستلزمات طوارئ' : 'Emergency Kit')
                      : null,
                  actionLabel: l.text('browseInventory'),
                  onAction: () => _openPharmacyInventorySheet(p),
                ),
              ),
            if (_myOrders.isNotEmpty) ...[
              const SizedBox(height: 12),
              SectionHeader(title: l.text('myOrders')),
              const SizedBox(height: 8),
              for (final o in _myOrders)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: QaCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${o['medicineName'] ?? 'Medicine'} × ${o['quantity'] ?? 1}',
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                              Text(
                                '${o['pharmacyName'] ?? ''} • ${o['orderStatus'] ?? ''}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (o['trackingCode'] != null &&
                            o['trackingCode'].toString().isNotEmpty)
                          TextButton(
                            onPressed: () => _trackDeliveryDialog(
                              o['trackingCode'].toString(),
                            ),
                            child: Text(l.text('trackCode')),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
            if (_myDonations.isNotEmpty || _myAssistance.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${l.text('donateMedicine')}: ${_myDonations.length} · ${l.text('assistanceRequests')}: ${_myAssistance.length}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 8),
            Text(
              l.text('pharmacyDisclaimer'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
    );
  }

  Widget _buildBloodBanks(bool isAr) {
    final l = AppLocalizations.of(context);
    final async = ref.watch(bloodBanksProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => EmptyState(
        icon: Icons.cloud_off_rounded,
        title: isAr ? 'تعذر تحميل بنوك الدم' : 'Unable to load blood banks',
        message: isAr
            ? 'تحقق من الاتصال بالخادم وأعد المحاولة.'
            : 'Verify server connectivity and try again.',
      ),
      data: (items) {
        if (items.isEmpty) {
          return EmptyState(
            icon: Icons.bloodtype_outlined,
            title: isAr
                ? 'لا توجد بنوك دم مسجلة'
                : 'No verified blood banks yet',
            message: isAr
                ? 'ستظهر بنوك الدم المعتمدة هنا فور توفرها.'
                : 'Verified blood banks will appear here.',
          );
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            QaCard(
              color: AppTheme.softRed,
              borderColor: AppTheme.emergencyRed.withValues(alpha: 0.25),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.text('myDonorProfile'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _donorProfile == null
                        ? (isAr
                              ? 'سجّل فصيلة دمك وجاهزيتك للتبرع الطوعي.'
                              : 'Register your self-reported blood group and donor availability.')
                        : '${_donorProfile!['reportedBloodGroup']} • ${_donorProfile!['available'] == true ? l.text('available') : l.text('unavailable')}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: _openDonorProfileDialog,
                        child: Text(l.text('myDonorProfile')),
                      ),
                      FilledButton.tonal(
                        onPressed: () => _openOfferDonationDialog(items),
                        child: Text(l.text('offerDonation')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (final b in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _HealthcareServiceCard(
                  icon: Icons.bloodtype_rounded,
                  accent: AppTheme.emergencyRed,
                  title: b.name,
                  subtitle: b.address,
                  meta: b.phone,
                  badge: isAr ? 'طلب دم عاجل' : 'Urgent Blood',
                  actionLabel: isAr ? 'طلب دم' : 'Request',
                  onAction: () => _showBloodRequestDialog(b),
                ),
              ),
            if (_myBloodRequests.isNotEmpty) ...[
              const SizedBox(height: 8),
              SectionHeader(title: l.text('myBloodRequests')),
              const SizedBox(height: 6),
              for (final r in _myBloodRequests)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: QaCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${r['bloodGroup']} • ${r['unitsRequested']}u • ${r['bloodBankName'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        StatusPill(
                          label: r['status']?.toString() ?? 'PENDING',
                          color: AppTheme.emergencyRed,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            if (_myBloodOffers.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${l.text('offerDonation')}: ${_myBloodOffers.length}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 8),
            Text(
              l.text('bloodDisclaimer'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
    );
  }

  Widget _buildLabs(bool isAr) {
    final l = AppLocalizations.of(context);
    final async = ref.watch(laboratoriesProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => EmptyState(
        icon: Icons.cloud_off_rounded,
        title: isAr ? 'تعذر تحميل المعامل' : 'Unable to load laboratories',
        message: isAr
            ? 'تحقق من الاتصال بالخادم وأعد المحاولة.'
            : 'Verify server connectivity and try again.',
      ),
      data: (items) {
        if (items.isEmpty) {
          return EmptyState(
            icon: Icons.science_outlined,
            title: isAr
                ? 'لا توجد معامل مسجلة'
                : 'No verified laboratories yet',
            message: isAr
                ? 'ستظهر معامل التحاليل المعتمدة هنا فور توفرها.'
                : 'Verified diagnostic laboratories will appear here.',
          );
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            for (final lab in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _HealthcareServiceCard(
                  icon: Icons.science_rounded,
                  accent: const Color(0xFF6D28D9),
                  title: lab.name,
                  subtitle: lab.address,
                  meta: lab.phone,
                  badge: isAr ? 'تحاليل معتمدة' : 'Diagnostics',
                  actionLabel: l.text('labCatalog'),
                  onAction: () => _openLabCatalogSheet(lab),
                ),
              ),
            if (_myLabAppointments.isNotEmpty) ...[
              const SizedBox(height: 12),
              SectionHeader(title: l.text('myLabAppointments')),
              const SizedBox(height: 8),
              for (final a in _myLabAppointments)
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
                                '${a['serviceName'] ?? 'Lab Test'} • ${a['labName'] ?? ''}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            StatusPill(
                              label: a['status']?.toString() ?? 'BOOKED',
                              color: const Color(0xFF6D28D9),
                            ),
                          ],
                        ),
                        if (a['status'] == 'COMPLETED') ...[
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _viewLabReportAndFile(a['id'].toString()),
                            icon: const Icon(Icons.description_outlined, size: 16),
                            label: Text(l.text('viewReport')),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            Text(
              l.text('labDisclaimer'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        );
      },
    );
  }

  Widget _buildProviders(bool isAr) {
    final l = AppLocalizations.of(context);
    final async = ref.watch(medicalProvidersProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => EmptyState(
        icon: Icons.cloud_off_rounded,
        title: isAr ? 'تعذر تحميل مقدمي الخدمات' : 'Unable to load medical providers',
        message: isAr
            ? 'تحقق من الاتصال بالخادم وأعد المحاولة.'
            : 'Verify server connectivity and try again.',
      ),
      data: (items) {
        if (items.isEmpty) {
          return EmptyState(
            icon: Icons.medical_services_outlined,
            title: isAr
                ? 'لا يوجد مقدمو خدمات حالياً'
                : 'No verified providers yet',
            message: isAr
                ? 'سيظهر الأطباء والعيادات المعتمدة هنا فور توفرهم.'
                : 'Verified doctors and clinics will appear here.',
          );
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            for (final prov in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _HealthcareServiceCard(
                  icon: Icons.medical_services_rounded,
                  accent: AppTheme.blue,
                  title: prov.name,
                  subtitle: '${prov.providerType} • ${prov.specialty}',
                  meta: prov.address,
                  badge: prov.telemedicineEnabled
                      ? (isAr ? 'استشارة عن بُعد' : 'Telemedicine')
                      : null,
                  actionLabel: isAr ? 'حجز' : 'Book',
                  onAction: () => _openBookDoctorDialog(prov),
                ),
              ),
            if (_myProviderAppointments.isNotEmpty) ...[
              const SizedBox(height: 12),
              SectionHeader(title: l.text('myDoctorAppointments')),
              const SizedBox(height: 8),
              for (final p in _myProviderAppointments)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: QaCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${p['providerName'] ?? 'Doctor'} (${p['appointmentType'] ?? ''})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${p['chiefComplaint'] ?? ''} • ${p['status'] ?? ''}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (p['status'] == 'SCHEDULED' ||
                            p['status'] == 'CONFIRMED')
                          TextButton(
                            onPressed: () async {
                              try {
                                await ref
                                    .read(healthcareRepositoryProvider)
                                    .cancelProviderAppointment(p['id'].toString());
                                await _loadCitizenHistory();
                              } catch (_) {
                                _toast(l.text('networkError'));
                              }
                            },
                            child: Text(l.text('cancelAppointment')),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    required this.label,
    required this.icon,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? accent : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? accent : AppTheme.border,
            width: selected ? 1.5 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: selected ? Colors.white : accent),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : AppTheme.text,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HealthcareServiceCard extends StatelessWidget {
  const _HealthcareServiceCard({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.meta,
    required this.actionLabel,
    required this.onAction,
    this.badge,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final String meta;
  final String? badge;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return QaCard(
      padding: const EdgeInsets.all(15),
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
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: accent.withValues(alpha: 0.2)),
                ),
                child: Icon(icon, color: accent, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppTheme.charcoal),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (badge != null) StatusPill(label: badge!, color: accent),
              const Spacer(),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  backgroundColor: accent.withValues(alpha: 0.12),
                  foregroundColor: accent,
                ),
                onPressed: onAction,
                child: Text(actionLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
