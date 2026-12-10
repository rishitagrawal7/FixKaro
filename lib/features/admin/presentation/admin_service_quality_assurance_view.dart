import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminServiceQualityAssuranceView extends StatefulWidget {
  final AdminRepository repository;
  const AdminServiceQualityAssuranceView({super.key, required this.repository});

  @override
  State<AdminServiceQualityAssuranceView> createState() => _AdminServiceQualityAssuranceViewState();
}

class _AdminServiceQualityAssuranceViewState extends State<AdminServiceQualityAssuranceView> {
  bool _isLoading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final dashboard = await widget.repository.fetchServiceQualityAssuranceDashboard();
    if (mounted) {
      setState(() {
        _data = dashboard;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final scorecards = (_data?['scorecards'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Service Quality Assurance Platform'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              color: Colors.blueGrey.shade900,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    const Icon(Icons.verified, color: Colors.greenAccent, size: 40),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('PLATFORM QUALITY SCORE: ${_data?['overallPlatformQualityScore']}/100', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                        Text('5-Star Rating Share: ${_data?['fiveStarRatingPercentage']}%', style: const TextStyle(color: Colors.white70)),
                        Text('Repeat Issue Rate: ${_data?['repeatIssueRatePercentage']}% | Audits Month: ${_data?['auditsCompletedThisMonth']}', style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Audited Quality Scorecards', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: scorecards.length,
              itemBuilder: (context, index) {
                final card = scorecards[index];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${card['customerRating']}')),
                    title: Text('${card['bookingId']} - ${card['workerName']} (${card['category']})'),
                    subtitle: Text('Tech Score: ${card['technicalQualityScore']}% | Action: ${card['correctiveActionStatus']}'),
                    trailing: Chip(label: Text(card['repeatIssueFlag'] == true ? 'REPEAT ISSUE' : 'CLEAN'), backgroundColor: card['repeatIssueFlag'] == true ? Colors.red.shade100 : Colors.green.shade100),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
