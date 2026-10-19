import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';

class WorkerCustomerNotesScreen extends StatefulWidget {
  const WorkerCustomerNotesScreen({
    super.key,
    required this.bookingId,
    required this.customerName,
  });

  final String bookingId;
  final String customerName;

  @override
  State<WorkerCustomerNotesScreen> createState() => _WorkerCustomerNotesScreenState();
}

class _WorkerCustomerNotesScreenState extends State<WorkerCustomerNotesScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  final TextEditingController _noteController = TextEditingController();
  bool _isLoading = true;
  bool _isSubmitting = false;
  Map<String, dynamic> _data = {};

  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color successGreen = FixKaroDesignSystem.successGreen;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchCustomerPreferencesAndNotes(widget.bookingId);
    if (mounted) {
      setState(() {
        _data = res;
        _isLoading = false;
      });
    }
  }

  Future<void> _addNote() async {
    final noteText = _noteController.text.trim();
    if (noteText.isEmpty) return;

    setState(() => _isSubmitting = true);
    final success = await _repository.addCustomerServiceNote(widget.bookingId, noteText);
    if (mounted) {
      setState(() => _isSubmitting = false);
      if (success) {
        _noteController.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Operational note saved successfully.'),
            backgroundColor: successGreen,
          ),
        );
        _loadPreferences();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final callBeforeArrival = _data['callBeforeArrival'] == true;
    final useShoeCovers = _data['useShoeCovers'] == true;
    final gateCodeRequired = _data['gateCodeRequired'] == true;
    final gateCode = _data['gateCode'] as String? ?? '';
    final preferredLanguage = _data['preferredLanguage'] as String? ?? 'English';
    final petAtHome = _data['petAtHome'] == true;
    final petDetails = _data['petDetails'] as String? ?? '';
    final parkingAvailable = _data['parkingAvailable'] == true;
    final parkingType = _data['parkingType'] as String? ?? '';
    final notes = List<Map<String, dynamic>>.from((_data['operationalNotes'] as List?) ?? []);

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.customerName} • Notes'),
        backgroundColor: Colors.white,
        foregroundColor: FixKaroTheme.carbonBlack,
        elevation: 0.5,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Privacy notice banner
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: FixKaroTheme.warmSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: FixKaroDesignSystem.cardBorder),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 18, color: primaryBlue),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Showing only operational details necessary for job completion. Private customer financials and non-service data are restricted.',
                          style: TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Customer Preferences Card
                Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Customer Preferences',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),
                        _buildPreferenceItem(Icons.phone_in_talk_rounded, 'Call before arrival', callBeforeArrival),
                        _buildPreferenceItem(Icons.clean_hands_rounded, 'Use shoe covers inside', useShoeCovers),
                        _buildPreferenceItem(
                          Icons.vpn_key_rounded,
                          gateCodeRequired ? 'Gate code: $gateCode' : 'No gate code required',
                          gateCodeRequired,
                        ),
                        _buildPreferenceItem(
                          Icons.translate_rounded,
                          'Preferred Language: $preferredLanguage',
                          true,
                        ),
                        _buildPreferenceItem(
                          Icons.pets_rounded,
                          petAtHome ? 'Pet at home: $petDetails' : 'No pets reported',
                          petAtHome,
                        ),
                        _buildPreferenceItem(
                          Icons.local_parking_rounded,
                          parkingAvailable ? 'Parking: $parkingType' : 'Street parking only',
                          parkingAvailable,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Operational Notes List
                Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Service & Operational Notes',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 12),
                        if (notes.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Text('No operational notes added yet for this booking.', style: TextStyle(color: FixKaroTheme.mutedText, fontSize: 13)),
                          )
                        else
                          ...notes.map((n) {
                            final text = n['note'] as String? ?? '';
                            final author = n['authorId'] == 'customer' ? 'Customer' : 'Worker Partner';
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: FixKaroTheme.warmSurface,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(author, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: primaryBlue)),
                                      Text(
                                        'Verified Note',
                                        style: TextStyle(fontSize: 10, color: FixKaroTheme.mutedText.withValues(alpha: 0.8)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(text, style: const TextStyle(fontSize: 13)),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Add Note Card
                Card(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Add Operational Note',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _noteController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            hintText: 'e.g. Customer requested arrival after 5 PM...',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryBlue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            icon: _isSubmitting
                                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Icon(Icons.note_add_rounded, size: 16),
                            label: const Text('Save Operational Note'),
                            onPressed: _isSubmitting ? null : _addNote,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildPreferenceItem(IconData icon, String text, bool isActive) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            icon,
            size: 18,
            color: isActive ? primaryBlue : FixKaroTheme.mutedText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                color: isActive ? FixKaroTheme.carbonBlack : FixKaroTheme.mutedText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
