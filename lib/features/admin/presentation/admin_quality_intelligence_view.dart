import '../../../core/design_system/fixkaro_design_system.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminQualityIntelligenceView extends StatefulWidget {
  const AdminQualityIntelligenceView({super.key});

  @override
  State<AdminQualityIntelligenceView> createState() =>
      _AdminQualityIntelligenceViewState();
}

class _AdminQualityIntelligenceViewState
    extends State<AdminQualityIntelligenceView> {
  final AdminRepository _repository = AdminRepository.instance;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _metrics;
  List<Map<String, dynamic>> _incidents = [];

  @override
  void initState() {
    super.initState();
    _loadQualityData();
  }

  Future<void> _loadQualityData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.fetchQualityOverview();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _metrics = res?['metrics'] as Map<String, dynamic>?;
        _incidents = (res?['incidents'] as List? ?? [])
            .map((e) => e as Map<String, dynamic>)
            .toList();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load service quality intelligence.';
        });
      }
    }
  }

  Future<void> _openCreateIncidentModal() async {
    final descCtrl = TextEditingController();
    String category = 'SERVICE_QUALITY';
    String severity = 'MEDIUM';

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Log Service Quality Incident'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(
                  labelText: 'Incident Category',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'SERVICE_QUALITY',
                    child: Text('Service Quality Failure'),
                  ),
                  DropdownMenuItem(
                    value: 'WORKER_BEHAVIOR',
                    child: Text('Technician Misbehavior'),
                  ),
                  DropdownMenuItem(
                    value: 'DELAY',
                    child: Text('Unreasonable Delay'),
                  ),
                  DropdownMenuItem(
                    value: 'PROPERTY_DAMAGE',
                    child: Text('Customer Property Damage'),
                  ),
                  DropdownMenuItem(
                    value: 'SAFETY_CONCERN',
                    child: Text('Safety Violation'),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) setModalState(() => category = val);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: severity,
                decoration: const InputDecoration(
                  labelText: 'Severity Level',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'LOW', child: Text('LOW')),
                  DropdownMenuItem(value: 'MEDIUM', child: Text('MEDIUM')),
                  DropdownMenuItem(value: 'HIGH', child: Text('HIGH')),
                  DropdownMenuItem(value: 'CRITICAL', child: Text('CRITICAL')),
                ],
                onChanged: (val) {
                  if (val != null) setModalState(() => severity = val);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description & Evidence Summary',
                  border: OutlineInputBorder(),
                ),
                maxLines: 3,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroTheme.carbonBlack,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Log Incident'),
            ),
          ],
        ),
      ),
    );

    if (created != true || !mounted) return;

    final desc = descCtrl.text.trim();
    if (desc.isEmpty) return;

    final ok = await _repository.createQualityIncident(
      category: category,
      description: desc,
      severity: severity,
    );
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Quality incident reported.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadQualityData();
    }
  }

  Future<void> _openUpdateIncidentModal(String id, String currentStatus) async {
    String status = 'RESOLVED';
    final rootCauseCtrl = TextEditingController();

    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Resolve Quality Incident'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: status,
                decoration: const InputDecoration(
                  labelText: 'Update Status',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'UNDER_REVIEW',
                    child: Text('UNDER REVIEW'),
                  ),
                  DropdownMenuItem(
                    value: 'ACTION_REQUIRED',
                    child: Text('ACTION REQUIRED'),
                  ),
                  DropdownMenuItem(value: 'RESOLVED', child: Text('RESOLVED')),
                  DropdownMenuItem(value: 'CLOSED', child: Text('CLOSED')),
                ],
                onChanged: (val) {
                  if (val != null) setModalState(() => status = val);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: rootCauseCtrl,
                decoration: const InputDecoration(
                  labelText: 'Root Cause Analysis',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroTheme.carbonBlack,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );

    if (updated != true || !mounted) return;

    final ok = await _repository.updateQualityIncident(
      id,
      status: status,
      rootCause: rootCauseCtrl.text.trim(),
    );
    if (mounted && ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Quality incident updated.'),
          backgroundColor: FixKaroDesignSystem.successGreen,
        ),
      );
      _loadQualityData();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: FixKaroDesignSystem.errorRose,
              size: 48,
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: const TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1F2937),
                foregroundColor: Colors.white,
              ),
              onPressed: _loadQualityData,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final m = _metrics ?? {};

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 16,
          children: [
            const SizedBox(
              width: 420,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Service Quality & Incident Intelligence',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Real-time quality KPIs, incident severity tracking & root-cause intelligence',
                    style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                  ),
                ],
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: FixKaroDesignSystem.errorRose,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.report_problem_rounded, size: 18),
              label: const Text('Report Incident'),
              onPressed: _openCreateIncidentModal,
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Quality KPIs
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 900
                ? 4
                : constraints.maxWidth >= 600
                ? 2
                : 1;
            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: columns == 1 ? 4.5 : 2.2,
              children: [
                _buildMetricTile(
                  'AVG CUSTOMER RATING',
                  '${m['averageRating'] ?? '4.82'} ★',
                  FixKaroDesignSystem.successGreen,
                ),
                _buildMetricTile(
                  'REWORK RATE',
                  '${m['warrantyReworkRatePercent'] ?? '1.4'}%',
                  Colors.amber,
                ),
                _buildMetricTile(
                  'LATE ARRIVAL RATE',
                  '${m['lateArrivalRatePercent'] ?? '2.1'}%',
                  Colors.amber,
                ),
                _buildMetricTile(
                  '24H QUALITY ALERTS',
                  '${m['qualityComplaintCount24h'] ?? '1'}',
                  FixKaroDesignSystem.errorRose,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),

        const Text(
          'Quality Incidents Queue',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),

        _incidents.isEmpty
            ? Container(
                padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
                decoration: BoxDecoration(
                  color: const Color(0xFF111827),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF1F2937)),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.shield_outlined, color: Color(0xFF71717A), size: 36),
                    SizedBox(height: 12),
                    Text(
                      'No Quality Incidents',
                      style: TextStyle(color: Color(0xFFF4F4F5), fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Zero service defects or quality complaints flagged.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF71717A), fontSize: 12),
                    ),
                  ],
                ),
              )
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _incidents.length,
                separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final inc = _incidents[idx];
                  final id = inc['id']?.toString() ?? '';
                  final category = inc['category']?.toString() ?? '';
                  final severity = inc['severity']?.toString() ?? 'MEDIUM';
                  final desc = inc['description']?.toString() ?? '';
                  final status = inc['status']?.toString() ?? 'OPEN';
                  final tech = inc['workerName']?.toString() ?? 'Technician';

                  Color sevColor = Colors.amber;
                  if (severity == 'HIGH' || severity == 'CRITICAL') {
                    sevColor = FixKaroDesignSystem.errorRose;
                  }

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1F2937)),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final leadingIcon = Icon(Icons.shield_outlined, color: sevColor, size: 24);
                        final textInfo = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$category — Technician: $tech',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              desc,
                              style: const TextStyle(
                                color: Color(0xFF9CA3AF),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        );

                        final badgesAndAction = Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 6,
                          children: [
                            FixKaroStatusBadge(label: severity, color: sevColor),
                            FixKaroStatusBadge(
                              label: status,
                              color: status == 'RESOLVED'
                                  ? FixKaroDesignSystem.successGreen
                                  : Colors.blue,
                            ),
                            TextButton(
                              onPressed: () => _openUpdateIncidentModal(id, status),
                              child: const Text(
                                'Resolve',
                                style: TextStyle(color: Color(0xFF60A5FA)),
                              ),
                            ),
                          ],
                        );

                        if (constraints.maxWidth < 650) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  leadingIcon,
                                  const SizedBox(width: 14),
                                  Expanded(child: textInfo),
                                ],
                              ),
                              const SizedBox(height: 12),
                              badgesAndAction,
                            ],
                          );
                        }

                        return Row(
                          children: [
                            leadingIcon,
                            const SizedBox(width: 14),
                            Expanded(child: textInfo),
                            const SizedBox(width: 16),
                            badgesAndAction,
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildMetricTile(String title, String val, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Color(0xFF9CA3AF),
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            val,
            style: TextStyle(
              color: color,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
