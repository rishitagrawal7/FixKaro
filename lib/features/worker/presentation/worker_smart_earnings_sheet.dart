import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';

class WorkerSmartEarningsPreviewSheet extends StatefulWidget {
  const WorkerSmartEarningsPreviewSheet({
    super.key,
    required this.bookingId,
    required this.taskTitle,
    this.onAccept,
  });

  final String bookingId;
  final String taskTitle;
  final VoidCallback? onAccept;

  static Future<void> show(
    BuildContext context, {
    required String bookingId,
    required String taskTitle,
    VoidCallback? onAccept,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => WorkerSmartEarningsPreviewSheet(
        bookingId: bookingId,
        taskTitle: taskTitle,
        onAccept: onAccept,
      ),
    );
  }

  @override
  State<WorkerSmartEarningsPreviewSheet> createState() => _WorkerSmartEarningsPreviewSheetState();
}

class _WorkerSmartEarningsPreviewSheetState extends State<WorkerSmartEarningsPreviewSheet> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic> _data = {};

  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color successGreen = FixKaroDesignSystem.successGreen;
  static const Color errorRose = FixKaroDesignSystem.errorRose;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  Future<void> _loadPreview() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchSmartEarningsPreview(widget.bookingId);
    if (mounted) {
      setState(() {
        _data = res;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAvailable = _data['isEstimateAvailable'] == true;
    final serviceEarning = (_data['serviceEarning'] as num?)?.toDouble() ?? 0;
    final travelAllowance = (_data['travelAllowance'] as num?)?.toDouble() ?? 0;
    final platformFee = (_data['estimatedPlatformFee'] as num?)?.toDouble() ?? 0;
    final netEarning = (_data['estimatedNetEarning'] as num?)?.toDouble() ?? 0;
    final distanceKm = (_data['estimatedDistanceKm'] as num?)?.toDouble() ?? 0;
    final travelMinutes = (_data['estimatedTravelTimeMinutes'] as num?)?.toInt() ?? 0;
    final totalMinutes = (_data['estimatedTotalTimeMinutes'] as num?)?.toInt() ?? 0;
    final hourlyRate = (_data['effectiveHourlyRate'] as num?)?.toDouble() ?? 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: _isLoading
          ? const SizedBox(
              height: 250,
              child: Center(child: CircularProgressIndicator()),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.monetization_on_rounded, color: successGreen, size: 24),
                          SizedBox(width: 8),
                          Text(
                            'Smart Job Earnings Preview',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: FixKaroTheme.carbonBlack,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.taskTitle,
                    style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
                  ),
                  const SizedBox(height: 16),
                  if (!isAvailable) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.warmSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: Text(
                          'Estimate unavailable for this location.',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ] else ...[
                    // Transparent breakdown card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: FixKaroTheme.warmSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'JOB EARNINGS BREAKDOWN',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: FixKaroTheme.mutedText,
                              letterSpacing: 1.1,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildRow('Service earning', '₹${serviceEarning.toStringAsFixed(0)}'),
                          const SizedBox(height: 8),
                          _buildRow('Travel allowance', '+₹${travelAllowance.toStringAsFixed(0)}', color: successGreen),
                          const SizedBox(height: 8),
                          _buildRow('Estimated platform fee', '-₹${platformFee.toStringAsFixed(0)}', color: errorRose),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: Divider(height: 1),
                          ),
                          _buildRow(
                            'Estimated net earning',
                            '₹${netEarning.toStringAsFixed(0)}',
                            isBold: true,
                            fontSize: 16,
                            color: successGreen,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Travel and Time Estimates
                    Row(
                      children: [
                        Expanded(
                          child: _buildMetricTile(
                            'Estimated travel',
                            '${distanceKm.toStringAsFixed(1)} km',
                            Icons.directions_car_rounded,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildMetricTile(
                            'Estimated travel time',
                            '$travelMinutes min',
                            Icons.access_time_rounded,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _buildMetricTile(
                            'Estimated total time',
                            '${totalMinutes ~/ 60}h ${totalMinutes % 60}m',
                            Icons.timelapse_rounded,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildMetricTile(
                            'Effective earning',
                            '₹${hourlyRate.toStringAsFixed(0)}/hour',
                            Icons.trending_up_rounded,
                            valueColor: primaryBlue,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: successGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onAccept?.call();
                      },
                      child: const Text('Proceed to Accept Job', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildRow(String label, String value, {bool isBold = false, double fontSize = 14, Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            color: FixKaroTheme.carbonBlack,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
            color: color ?? FixKaroTheme.carbonBlack,
          ),
        ),
      ],
    );
  }

  Widget _buildMetricTile(String label, String value, IconData icon, {Color? valueColor}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: FixKaroTheme.warmSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: FixKaroDesignSystem.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: FixKaroTheme.mutedText),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: valueColor ?? FixKaroTheme.carbonBlack,
            ),
          ),
        ],
      ),
    );
  }
}
