import 'package:flutter/material.dart';
import '../data/worker_repository.dart';

class WorkerEmergencyReplacementScreen extends StatefulWidget {
  final String bookingId;

  const WorkerEmergencyReplacementScreen({
    super.key,
    required this.bookingId,
  });

  @override
  State<WorkerEmergencyReplacementScreen> createState() =>
      _WorkerEmergencyReplacementScreenState();
}

class _WorkerEmergencyReplacementScreenState
    extends State<WorkerEmergencyReplacementScreen> {
  final WorkerRepository _repo = WorkerRepository.instance;
  final TextEditingController _notesController = TextEditingController();

  String _selectedReason = 'MEDICAL_EMERGENCY';
  bool _isSubmitting = false;
  Map<String, dynamic>? _replacementStatus;
  bool _isLoadingStatus = true;

  final List<Map<String, String>> _reasons = [
    {'value': 'MEDICAL_EMERGENCY', 'label': 'Medical or Personal Emergency'},
    {'value': 'VEHICLE_BREAKDOWN', 'label': 'Vehicle Breakdown / Transit Issue'},
    {'value': 'EQUIPMENT_FAILURE', 'label': 'Critical Tool or Equipment Malfunction'},
    {'value': 'EXTREME_WEATHER', 'label': 'Severe Weather / Hazardous Travel'},
    {'value': 'OTHER', 'label': 'Other Unforeseen Emergency'},
  ];

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    setState(() => _isLoadingStatus = true);
    try {
      final res = await _repo.fetchEmergencyReplacementStatus(widget.bookingId);
      setState(() {
        _replacementStatus = res;
        _isLoadingStatus = false;
      });
    } catch (_) {
      setState(() => _isLoadingStatus = false);
    }
  }

  Future<void> _submitRequest() async {
    setState(() => _isSubmitting = true);
    try {
      final res = await _repo.requestEmergencyReplacement(
        widget.bookingId,
        reason: _selectedReason,
        notes: _notesController.text.trim(),
      );
      setState(() {
        _isSubmitting = false;
        _replacementStatus = res;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Emergency replacement submitted. Dispatch has been notified.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      setState(() => _isSubmitting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to submit replacement: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency Job Replacement'),
      ),
      body: _isLoadingStatus
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Info Banner
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.emergency, color: Colors.red.shade800, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'For genuine emergencies only. This hands off booking #${widget.bookingId} to the nearest verified standby partner without cancellation penalties.',
                          style: TextStyle(color: Colors.red.shade900, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                if (_replacementStatus != null &&
                    _replacementStatus!['status'] != 'NOT_REQUESTED') ...[
                  Card(
                    color: Colors.amber.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.pending_actions, color: Colors.amber.shade900),
                              const SizedBox(width: 8),
                              Text(
                                'Request Status: ${_replacementStatus!['status']}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('Reason: ${_replacementStatus!['reason']}'),
                          if (_replacementStatus!['notes'] != null &&
                              _replacementStatus!['notes'].toString().isNotEmpty)
                            Text('Notes: ${_replacementStatus!['notes']}'),
                          const SizedBox(height: 8),
                          const Text(
                            'Dispatch is actively matching an authorized replacement. You will be unassigned once claimed.',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ] else ...[
                  const Text(
                    'Select Emergency Reason',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _selectedReason,
                          isExpanded: true,
                          items: _reasons.map((r) {
                            return DropdownMenuItem<String>(
                              value: r['value'],
                              child: Text(r['label']!),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _selectedReason = val);
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  const Text(
                    'Additional Context / Notes',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _notesController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Briefly explain the emergency for dispatch records...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                        foregroundColor: Colors.white,
                      ),
                      icon: _isSubmitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.send),
                      label: Text(_isSubmitting ? 'Submitting...' : 'Confirm & Request Replacement'),
                      onPressed: _isSubmitting ? null : _submitRequest,
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
