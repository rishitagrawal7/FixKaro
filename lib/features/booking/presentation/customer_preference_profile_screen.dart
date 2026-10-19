import 'package:flutter/material.dart';
import '../data/booking_repository.dart';

class CustomerPreferenceProfileScreen extends StatefulWidget {
  const CustomerPreferenceProfileScreen({super.key});

  @override
  State<CustomerPreferenceProfileScreen> createState() =>
      _CustomerPreferenceProfileScreenState();
}

class _CustomerPreferenceProfileScreenState
    extends State<CustomerPreferenceProfileScreen> {
  final BookingRepository _repo = BookingRepository.instance;
  bool _isLoading = true;
  bool _isSaving = false;

  final TextEditingController _petNotesController = TextEditingController();
  final TextEditingController _parkingController = TextEditingController();
  final TextEditingController _instructionsController = TextEditingController();

  String _timePref = 'MORNING_10_TO_1';
  String _langPref = 'English / Hindi';
  String _commPref = 'CALL_BEFORE_ARRIVAL';
  bool _petsAtHome = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  @override
  void dispose() {
    _petNotesController.dispose();
    _parkingController.dispose();
    _instructionsController.dispose();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    setState(() => _isLoading = true);
    try {
      final res = await _repo.fetchPreferenceProfile();
      setState(() {
        _timePref = res['appointmentTimePreference'] ?? 'MORNING_10_TO_1';
        _langPref = res['preferredLanguage'] ?? 'English / Hindi';
        _commPref = res['communicationPreference'] ?? 'CALL_BEFORE_ARRIVAL';
        _petsAtHome = res['petsAtHome'] == true;
        _petNotesController.text = res['petNotes'] ?? '';
        _parkingController.text = res['parkingAccessNotes'] ?? '';
        _instructionsController.text = res['serviceInstructions'] ?? '';
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _savePreferences() async {
    setState(() => _isSaving = true);
    try {
      await _repo.updatePreferenceProfile({
        'appointmentTimePreference': _timePref,
        'preferredLanguage': _langPref,
        'communicationPreference': _commPref,
        'petsAtHome': _petsAtHome,
        'petNotes': _petNotesController.text.trim(),
        'parkingAccessNotes': _parkingController.text.trim(),
        'serviceInstructions': _instructionsController.text.trim(),
      });
      setState(() => _isSaving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Preferences saved. Assigned technicians will be guided accordingly.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      setState(() => _isSaving = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save preferences: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Service Preference Profile'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.teal.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.tune, color: Colors.teal.shade800),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Set household preferences once. Only necessary operational guidance is shared with assigned partners.',
                          style: TextStyle(color: Colors.teal.shade900, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Preferred Time Window
                const Text('Preferred Arrival Window', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _timePref,
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(value: 'MORNING_10_TO_1', child: Text('Morning (10:00 AM - 1:00 PM)')),
                          DropdownMenuItem(value: 'AFTERNOON_1_TO_5', child: Text('Afternoon (1:00 PM - 5:00 PM)')),
                          DropdownMenuItem(value: 'EVENING_5_TO_8', child: Text('Evening (5:00 PM - 8:00 PM)')),
                          DropdownMenuItem(value: 'ANYTIME', child: Text('Anytime during the day')),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _timePref = val);
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Preferred Language
                const Text('Communication Language', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _langPref,
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(value: 'English / Hindi', child: Text('English / Hindi (Bilingual)')),
                          DropdownMenuItem(value: 'English', child: Text('English Only')),
                          DropdownMenuItem(value: 'Hindi', child: Text('Hindi Only (हिंदी)')),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _langPref = val);
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Communication Mode
                const Text('Communication Preference', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _commPref,
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(value: 'CALL_BEFORE_ARRIVAL', child: Text('Call 15 mins prior to arrival')),
                          DropdownMenuItem(value: 'APP_NOTIFICATION', child: Text('In-app notification / chat only')),
                          DropdownMenuItem(value: 'DIRECT_DOORSTEP', child: Text('Direct arrival at booked slot')),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _commPref = val);
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Pets at Home
                Card(
                  child: SwitchListTile(
                    title: const Text('Pets at Home', style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text('Informs technician to close gates carefully.'),
                    value: _petsAtHome,
                    onChanged: (val) => setState(() => _petsAtHome = val),
                  ),
                ),
                if (_petsAtHome) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _petNotesController,
                    decoration: const InputDecoration(
                      labelText: 'Pet Details / Instructions',
                      hintText: 'e.g. Dog in balcony, will not disturb',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 12),

                // Parking / Entry Notes
                const Text('Parking & Building Access Notes', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                TextField(
                  controller: _parkingController,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Visitor parking in basement, elevator code 429',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),

                // Doorstep Instructions
                const Text('Doorstep Service Instructions', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                TextField(
                  controller: _instructionsController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Please ring bell twice, remove footwear outside',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),

                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    icon: _isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save),
                    label: Text(_isSaving ? 'Saving...' : 'Save Service Preferences'),
                    onPressed: _isSaving ? null : _savePreferences,
                  ),
                ),
              ],
            ),
    );
  }
}
