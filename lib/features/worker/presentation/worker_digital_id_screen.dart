import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../data/worker_repository.dart';

class WorkerDigitalIdScreen extends StatefulWidget {
  const WorkerDigitalIdScreen({super.key});

  @override
  State<WorkerDigitalIdScreen> createState() => _WorkerDigitalIdScreenState();
}

class _WorkerDigitalIdScreenState extends State<WorkerDigitalIdScreen> {
  final WorkerRepository _repository = WorkerRepository.instance;
  bool _isLoading = true;
  Map<String, dynamic> _idCard = {};

  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color successGreen = FixKaroDesignSystem.successGreen;

  @override
  void initState() {
    super.initState();
    _loadIdCard();
  }

  Future<void> _loadIdCard() async {
    setState(() => _isLoading = true);
    final card = await _repository.fetchWorkerIdCard();
    if (mounted) {
      setState(() {
        _idCard = card;
        _isLoading = false;
      });
    }
  }

  void _showPublicVerificationPreview() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.verified, color: successGreen, size: 28),
                SizedBox(width: 10),
                Text(
                  'Customer Verification Preview',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'When a customer scans your QR code, they see this safe verification record:',
              style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
            ),
            const Divider(height: 24),
            _previewRow('Official Worker ID', _idCard['workerId'] ?? 'FK-W-78210'),
            _previewRow('Full Name', _idCard['workerName'] ?? 'Verified Partner'),
            _previewRow('Verification Status', 'ACTIVE & GOVT ID VERIFIED'),
            _previewRow('Overall Rating', '${_idCard['rating'] ?? 4.8} ★'),
            _previewRow('Jobs Completed', '${_idCard['jobsCompleted'] ?? 124} Services'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.lock_outline, size: 16, color: successGreen),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Privacy Protected: Personal phone, residential address, bank accounts, and Aadhaar numbers are hidden.',
                      style: TextStyle(fontSize: 12, color: successGreen, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: FixKaroTheme.mutedText)),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = List<String>.from((_idCard['primaryServices'] as List?) ?? ['Plumbing', 'Pipe Repair']);
    final workerCode = _idCard['workerId'] as String? ?? 'FK-W-78210';
    final workerName = _idCard['workerName'] as String? ?? 'Verified FixKaro Partner';
    final rating = _idCard['rating'] ?? 4.8;
    final jobs = _idCard['jobsCompleted'] ?? 124;
    final experience = _idCard['experienceYears'] ?? 6;

    return Scaffold(
      appBar: AppBar(
        title: const Text('FixKaro Worker ID'),
        backgroundColor: Colors.white,
        foregroundColor: FixKaroTheme.carbonBlack,
        elevation: 0.5,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.blue.withValues(alpha: 0.3),
                          blurRadius: 15,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    'FIXKARO',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14,
                                      color: Color(0xFF0D47A1),
                                      letterSpacing: 1.5,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'OFFICIAL PARTNER',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ],
                            ),
                            const Icon(Icons.verified, color: Colors.amberAccent, size: 28),
                          ],
                        ),
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 36,
                              backgroundColor: Colors.white,
                              child: CircleAvatar(
                                radius: 33,
                                backgroundColor: Colors.blue.shade100,
                                child: Text(
                                  workerName.isNotEmpty ? workerName[0].toUpperCase() : 'W',
                                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    workerName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'ID: $workerCode',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Row(
                                    children: [
                                      Icon(Icons.check_circle, size: 14, color: Colors.greenAccent),
                                      SizedBox(width: 4),
                                      Text(
                                        'KYC & Police Verified',
                                        style: TextStyle(color: Colors.white70, fontSize: 11),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        const Divider(color: Colors.white24),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _cardStat('Experience', '$experience Yrs'),
                            _cardStat('Rating', '$rating ★'),
                            _cardStat('Completed', '$jobs Jobs'),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Primary Services: ${services.join(' • ')}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  Card(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const Text(
                            'Scan to Verify FixKaro Badge',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Show this QR code to the customer upon arrival at their premises.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: FixKaroTheme.mutedText),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            width: 170,
                            height: 170,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey.shade300, width: 2),
                            ),
                            padding: const EdgeInsets.all(12),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                  children: List.generate(
                                    5,
                                    (_) => Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                      children: List.generate(
                                        5,
                                        (col) => Container(
                                          width: 18,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            color: (col % 2 == 0) ? Colors.black : Colors.grey.shade200,
                                            borderRadius: BorderRadius.circular(2),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 4),
                                    ],
                                  ),
                                  child: const Icon(Icons.qr_code_2, size: 36, color: Color(0xFF0D47A1)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'https://fixkaro.in/verify/worker/$workerCode',
                            style: const TextStyle(
                              fontSize: 11,
                              color: primaryBlue,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            onPressed: _showPublicVerificationPreview,
                            icon: const Icon(Icons.visibility_outlined, size: 16),
                            label: const Text('Preview Customer Verification View'),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amber.shade200),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.security, size: 20, color: Colors.amber),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Zero Private Data Exposure Guarantee: FixKaro Worker ID verifies your partner legitimacy while keeping your private phone number, home address, and bank accounts strictly protected.',
                            style: TextStyle(fontSize: 12, color: Colors.brown, height: 1.3),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _cardStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
      ],
    );
  }
}
