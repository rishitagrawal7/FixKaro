import 'package:flutter/material.dart';
import '../data/worker_repository.dart';

class WorkerJobQualityReportScreen extends StatefulWidget {
  final String bookingId;

  const WorkerJobQualityReportScreen({
    super.key,
    required this.bookingId,
  });

  @override
  State<WorkerJobQualityReportScreen> createState() =>
      _WorkerJobQualityReportScreenState();
}

class _WorkerJobQualityReportScreenState
    extends State<WorkerJobQualityReportScreen> {
  final WorkerRepository _repo = WorkerRepository.instance;
  final TextEditingController _descController = TextEditingController();

  String _selectedCategory = 'SCOPE_MISMATCH';
  bool _isSubmitting = false;
  bool _isLoadingHistory = true;
  List<dynamic> _reports = [];

  final List<Map<String, String>> _categories = [
    {'value': 'SCOPE_MISMATCH', 'label': 'Scope Mismatch / More Work Needed'},
    {'value': 'ADDITIONAL_WORK_REQUESTED', 'label': 'Customer Requested Extra Tasks'},
    {'value': 'MISSING_MATERIALS', 'label': 'Missing Spare Parts / Customer Materials'},
    {'value': 'CUSTOMER_UNAVAILABLE', 'label': 'Customer Unavailable at Location'},
    {'value': 'ACCESS_PROBLEM', 'label': 'Premises Access Problem / Gated Entry'},
    {'value': 'WRONG_SERVICE_DESCRIPTION', 'label': 'Incorrect Problem Description'},
    {'value': 'UNSAFE_CONDITION', 'label': 'Unsafe Physical or Electrical Conditions'},
    {'value': 'PRICING_SCOPE_MISMATCH', 'label': 'Pricing Dispute / Scope Clarification'},
    {'value': 'OTHER', 'label': 'Other Operational Concern'},
  ];

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
  }

  Future<void> _loadReports() async {
    setState(() => _isLoadingHistory = true);
    try {
      final list = await _repo.fetchJobQualityReports(widget.bookingId);
      setState(() {
        _reports = list;
        _isLoadingHistory = false;
      });
    } catch (_) {
      setState(() => _isLoadingHistory = false);
    }
  }

  Future<void> _submitReport() async {
    final text = _descController.text.trim();
    if (text.length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please provide at least 5 characters description.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final report = await _repo.submitJobQualityReport(
        widget.bookingId,
        category: _selectedCategory,
        description: text,
      );
      setState(() {
        _isSubmitting = false;
        _descController.clear();
        _reports.insert(0, report);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Quality issue reported. Operations review in progress.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      setState(() => _isSubmitting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to submit report: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Job Quality & Scope Report'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Banner
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blueGrey.shade50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.blueGrey.shade200),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.assignment_late_outlined, color: Colors.blueGrey.shade800),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Log post-job site conditions, extra work requests, or discrepancies for Booking #${widget.bookingId}. Operations evaluates these for partner protection.',
                    style: TextStyle(color: Colors.blueGrey.shade900, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Issue Category
          const Text('Issue Category', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 6),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedCategory,
                  isExpanded: true,
                  items: _categories.map((c) {
                    return DropdownMenuItem<String>(
                      value: c['value'],
                      child: Text(c['label']!),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedCategory = val);
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Description Input
          const Text('Detailed Observation', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 6),
          TextField(
            controller: _descController,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Describe clearly what happened at the job site...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),

          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.flag_outlined),
              label: Text(_isSubmitting ? 'Submitting...' : 'Submit Job Quality Report'),
              onPressed: _isSubmitting ? null : _submitReport,
            ),
          ),
          const SizedBox(height: 24),

          // Prior Reports List
          const Text(
            'Report History for this Job',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),

          if (_isLoadingHistory)
            const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
          else if (_reports.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No prior quality reports logged for this booking.'),
            )
          else
            ..._reports.map((r) {
              final cat = r['category'] ?? 'REPORT';
              final desc = r['description'] ?? '';
              final status = r['status'] ?? 'SUBMITTED';
              final date = r['submittedAt']?.toString().split('T').first ?? '';

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(cat, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text('$desc\nLogged: $date'),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: status == 'RESOLVED' ? Colors.green.shade50 : Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: status == 'RESOLVED' ? Colors.green : Colors.amber.shade800,
                      ),
                    ),
                    child: Text(
                      status,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: status == 'RESOLVED' ? Colors.green.shade800 : Colors.amber.shade900,
                      ),
                    ),
                  ),
                  isThreeLine: true,
                ),
              );
            }),
        ],
      ),
    );
  }
}
