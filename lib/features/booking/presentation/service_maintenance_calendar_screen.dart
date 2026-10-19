import 'package:flutter/material.dart';
import '../data/booking_repository.dart';

class ServiceMaintenanceCalendarScreen extends StatefulWidget {
  const ServiceMaintenanceCalendarScreen({super.key});

  @override
  State<ServiceMaintenanceCalendarScreen> createState() =>
      _ServiceMaintenanceCalendarScreenState();
}

class _ServiceMaintenanceCalendarScreenState
    extends State<ServiceMaintenanceCalendarScreen> {
  final BookingRepository _repo = BookingRepository.instance;
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic>? _calendarData;

  @override
  void initState() {
    super.initState();
    _loadCalendar();
  }

  Future<void> _loadCalendar() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final res = await _repo.fetchMaintenanceCalendar();
      setState(() {
        _calendarData = res;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleReminder(String serviceId, bool currentVal) async {
    final nextVal = !currentVal;
    await _repo.toggleMaintenanceReminder(serviceId, nextVal);
    _loadCalendar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Maintenance Calendar'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loadCalendar,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _calendarData == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            Text('Error loading calendar: $_error'),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadCalendar, child: const Text('Retry')),
          ],
        ),
      );
    }

    final items = (_calendarData?['items'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Intro Card
        Card(
          elevation: 1,
          color: Colors.blue.shade50,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.calendar_month, color: Colors.blue.shade800, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Preventive Home Health',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade900,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Track equipment service cycles based on past completions. Enable reminders and book again in 1 tap.',
                        style: TextStyle(color: Colors.blue.shade900, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        const Text(
          'Service Recurrence Schedules',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),

        if (items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'No past completed services found. Completed bookings will appear here with recommended checkup dates.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ),
          )
        else
          ...items.map((item) {
            final title = item['serviceTitle'] ?? 'Home Service';
            final lastDate = item['lastServiceDate'] ?? '';
            final nextDate = item['recommendedNextServiceDate'] ?? '';
            final interval = item['recommendedIntervalDays'] ?? 90;
            final remindersEnabled = item['remindersEnabled'] == true;
            final serviceId = item['serviceId'] ?? '';

            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            title.toString(),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.indigo.shade50,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Cycle: $interval Days',
                            style: TextStyle(color: Colors.indigo.shade900, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Last Serviced', style: TextStyle(color: Colors.grey, fontSize: 12)),
                            Text(lastDate.toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text('Recommended Next', style: TextStyle(color: Colors.grey, fontSize: 12)),
                            Text(
                              nextDate.toString(),
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.indigo),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Switch(
                              value: remindersEnabled,
                              onChanged: (_) => _toggleReminder(serviceId, remindersEnabled),
                            ),
                            Text(
                              remindersEnabled ? 'Reminders On' : 'Reminders Off',
                              style: TextStyle(
                                fontSize: 12,
                                color: remindersEnabled ? Colors.green.shade800 : Colors.grey,
                              ),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.replay, size: 16),
                          label: const Text('Book Again'),
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Starting rebooking for $title...')),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
