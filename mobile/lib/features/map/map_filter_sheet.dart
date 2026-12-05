import 'package:flutter/material.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/app_theme.dart';
import 'map_models.dart';

class MapFilterSheet extends StatefulWidget {
  const MapFilterSheet({
    super.key,
    required this.initialFilter,
    required this.canViewAmbulances,
    required this.hasUserLocation,
    required this.onApply,
  });

  final MapFilterState initialFilter;
  final bool canViewAmbulances;
  final bool hasUserLocation;
  final ValueChanged<MapFilterState> onApply;

  @override
  State<MapFilterSheet> createState() => _MapFilterSheetState();
}

class _MapFilterSheetState extends State<MapFilterSheet> {
  late Set<String> _priorities;
  late Set<String> _statuses;
  late Set<String> _emergencyTypes;
  late bool _includeIncidents;
  late bool _includeResponders;
  late bool _includeHospitals;
  late bool _includeAeds;
  late bool _includeAmbulances;
  late bool _includePharmacies;
  late bool _includeBloodBanks;
  late bool _includeLaboratories;
  late bool _includeProviders;
  late bool _includeRoutes;
  double? _radiusKm;

  static const _priorityOptions = ['CRITICAL', 'HIGH', 'STANDARD', 'LOW'];
  static const _typeOptions = [
    'CARDIAC',
    'TRAUMA',
    'ACCIDENT',
    'MEDICAL',
    'OTHER',
  ];
  static const _statusOptions = [
    'NEW',
    'SEARCHING',
    'RESPONDER_ASSIGNED',
    'EMS_ASSIGNED',
    'AMBULANCE_ASSIGNED',
    'IN_TRANSIT',
    'HOSPITAL_SELECTED',
    'AT_HOSPITAL',
  ];
  static const _radiusOptions = <double?>[null, 5, 10, 25, 50, 100];

  @override
  void initState() {
    super.initState();
    _priorities = Set<String>.from(widget.initialFilter.priorities);
    _statuses = Set<String>.from(widget.initialFilter.statuses);
    _emergencyTypes = Set<String>.from(widget.initialFilter.emergencyTypes);
    _includeIncidents = widget.initialFilter.includeIncidents;
    _includeResponders = widget.initialFilter.includeResponders;
    _includeHospitals = widget.initialFilter.includeHospitals;
    _includeAeds = widget.initialFilter.includeAeds;
    _includeAmbulances =
        widget.canViewAmbulances && widget.initialFilter.includeAmbulances;
    _includePharmacies = widget.initialFilter.includePharmacies;
    _includeBloodBanks = widget.initialFilter.includeBloodBanks;
    _includeLaboratories = widget.initialFilter.includeLaboratories;
    _includeProviders = widget.initialFilter.includeProviders;
    _includeRoutes = widget.initialFilter.includeRoutes;
    _radiusKm = widget.initialFilter.radiusKm;
  }

  void _resetAll() {
    setState(() {
      _priorities = {};
      _statuses = {};
      _emergencyTypes = {};
      _includeIncidents = true;
      _includeResponders = true;
      _includeHospitals = true;
      _includeAeds = true;
      _includeAmbulances = widget.canViewAmbulances;
      _includePharmacies = true;
      _includeBloodBanks = true;
      _includeLaboratories = true;
      _includeProviders = true;
      _includeRoutes = true;
      _radiusKm = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final isAr = l.isArabic;

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (ctx, scrollController) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.border,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l.text('mapFilters'),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _resetAll,
                    child: Text(isAr ? 'إعادة ضبط' : 'Reset'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    isAr ? 'طبقات الخريطة' : 'Map Layers',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.text('showIncidents')),
                    value: _includeIncidents,
                    activeThumbColor: AppTheme.emergencyRed,
                    onChanged: (v) => setState(() => _includeIncidents = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.text('showResponders')),
                    value: _includeResponders,
                    activeThumbColor: AppTheme.blue,
                    onChanged: (v) => setState(() => _includeResponders = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.text('showHospitals')),
                    value: _includeHospitals,
                    activeThumbColor: AppTheme.success,
                    onChanged: (v) => setState(() => _includeHospitals = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.text('showAeds')),
                    value: _includeAeds,
                    activeThumbColor: const Color(0xFFD97706),
                    onChanged: (v) => setState(() => _includeAeds = v),
                  ),
                  if (widget.canViewAmbulances)
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l.text('showAmbulances')),
                      value: _includeAmbulances,
                      activeThumbColor: const Color(0xFF7C3AED),
                      onChanged: (v) => setState(() => _includeAmbulances = v),
                    ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.text('showPharmacies')),
                    value: _includePharmacies,
                    activeThumbColor: const Color(0xFF059669),
                    onChanged: (v) => setState(() => _includePharmacies = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.text('showBloodBanks')),
                    value: _includeBloodBanks,
                    activeThumbColor: const Color(0xFFB91C1C),
                    onChanged: (v) => setState(() => _includeBloodBanks = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.text('showLaboratories')),
                    value: _includeLaboratories,
                    activeThumbColor: const Color(0xFF6D28D9),
                    onChanged: (v) => setState(() => _includeLaboratories = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.text('showProviders')),
                    value: _includeProviders,
                    activeThumbColor: const Color(0xFF0F766E),
                    onChanged: (v) => setState(() => _includeProviders = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.text('showRoutes')),
                    value: _includeRoutes,
                    activeThumbColor: AppTheme.blue,
                    onChanged: (v) => setState(() => _includeRoutes = v),
                  ),
                  const Divider(height: 24),
                  Text(
                    l.text('priority'),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _priorityOptions.map((p) {
                      final selected = _priorities.contains(p);
                      return FilterChip(
                        label: Text(p),
                        selected: selected,
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              _priorities.add(p);
                            } else {
                              _priorities.remove(p);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    l.text('emergencyType'),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _typeOptions.map((t) {
                      final selected = _emergencyTypes.contains(t);
                      return FilterChip(
                        label: Text(t),
                        selected: selected,
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              _emergencyTypes.add(t);
                            } else {
                              _emergencyTypes.remove(t);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    l.text('status'),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _statusOptions.map((s) {
                      final selected = _statuses.contains(s);
                      return FilterChip(
                        label: Text(s),
                        selected: selected,
                        onSelected: (v) {
                          setState(() {
                            if (v) {
                              _statuses.add(s);
                            } else {
                              _statuses.remove(s);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                  if (widget.hasUserLocation) ...[
                    const SizedBox(height: 18),
                    Text(
                      l.text('radiusFilter'),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _radiusOptions.map((r) {
                        final selected = _radiusKm == r;
                        return ChoiceChip(
                          label: Text(
                            r == null
                                ? l.text('allDistances')
                                : '${r.toInt()} ${l.text('kilometers')}',
                          ),
                          selected: selected,
                          onSelected: (_) => setState(() => _radiusKm = r),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    widget.onApply(
                      MapFilterState(
                        priorities: _priorities,
                        statuses: _statuses,
                        emergencyTypes: _emergencyTypes,
                        includeIncidents: _includeIncidents,
                        includeResponders: _includeResponders,
                        includeHospitals: _includeHospitals,
                        includeAeds: _includeAeds,
                        includeAmbulances: _includeAmbulances,
                        includePharmacies: _includePharmacies,
                        includeBloodBanks: _includeBloodBanks,
                        includeLaboratories: _includeLaboratories,
                        includeProviders: _includeProviders,
                        includeRoutes: _includeRoutes,
                        radiusKm: _radiusKm,
                      ),
                    );
                    Navigator.of(context).pop();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.navy,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(isAr ? 'تطبيق التصفية' : 'Apply Filters'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
