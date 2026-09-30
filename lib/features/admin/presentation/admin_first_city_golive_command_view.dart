import 'package:flutter/material.dart';
import '../data/admin_repository.dart';

class AdminFirstCityGoliveCommandView extends StatefulWidget {
  final AdminRepository repository;
  const AdminFirstCityGoliveCommandView({super.key, required this.repository});

  @override
  State<AdminFirstCityGoliveCommandView> createState() => _AdminFirstCityGoliveCommandViewState();
}

class _AdminFirstCityGoliveCommandViewState extends State<AdminFirstCityGoliveCommandView> {
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _data;
  bool _isActionRunning = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await widget.repository.fetchFirstCityGoliveCommandDashboard();
      if (!mounted) return;
      if (res['success'] == true || res.containsKey('launchCities')) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = res['error'] ?? 'Failed to load First-City Go-Live metrics';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _authorizeGoLive(String cityName) async {
    setState(() => _isActionRunning = true);
    try {
      final res = await widget.repository.authorizeCityGoLive(cityName, 'super_admin_01');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'City authorized for production go-live.'),
          backgroundColor: Colors.green,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Authorization failed: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isActionRunning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('First-City Go-Live Command Center'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Error: $_error', style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 16),
                      ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView(
                    padding: const EdgeInsets.all(16.0),
                    children: [
                      _buildHeaderCard(),
                      const SizedBox(height: 16),
                      _buildFirstDayKpisCard(),
                      const SizedBox(height: 16),
                      _buildCitiesCard(),
                    ],
                  ),
                ),
    );
  }

  Widget _buildHeaderCard() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: const [
            Icon(Icons.rocket_launch, color: Colors.deepPurple, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'First-City Go-Live Authorization & Live Launch Monitoring',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFirstDayKpisCard() {
    final kpis = _data?['firstDayLiveKpis'] ?? {};
    final city = kpis['activeCity'] ?? 'Bengaluru';
    final bookings = kpis['liveBookingsToday'] ?? 0;
    final jobs = kpis['completedJobsToday'] ?? 0;
    final workers = kpis['activeWorkersOnline'] ?? 0;
    final rating = kpis['customerSatisfactionScore'] ?? 4.85;

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('First-Day Live KPIs ($city)', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.deepPurple)),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMiniKpi('Live Bookings', '$bookings'),
                _buildMiniKpi('Completed Jobs', '$jobs'),
                _buildMiniKpi('Online Workers', '$workers'),
                _buildMiniKpi('CSAT Rating', '$rating / 5.0'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniKpi(String title, String val) {
    return Column(
      children: [
        Text(val, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.deepPurple)),
        const SizedBox(height: 2),
        Text(title, style: const TextStyle(fontSize: 11, color: Colors.grey)),
      ],
    );
  }

  Widget _buildCitiesCard() {
    final cities = (_data?['launchCities'] as List?) ?? [];
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('City Go-Live Authorization Matrix', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            cities.isEmpty
                ? const Text('No launch cities configured.')
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: cities.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final item = cities[idx];
                      final isApproved = item['authorizationStatus'] == 'APPROVED';
                      return ListTile(
                        leading: Icon(
                          isApproved ? Icons.verified : Icons.hourglass_top,
                          color: isApproved ? Colors.green : Colors.orange,
                        ),
                        title: Text('${item['cityName']}, ${item['state']}'),
                        subtitle: Text('Target Launch: ${item['targetGoLiveDate']?.substring(0, 10)} | Blockers: ${item['launchBlockersCount']}'),
                        trailing: ElevatedButton.icon(
                          onPressed: (isApproved || _isActionRunning) ? null : () => _authorizeGoLive(item['cityName']),
                          icon: const Icon(Icons.rocket_launch, size: 16),
                          label: Text(isApproved ? 'AUTHORIZED' : 'Authorize Go-Live'),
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
