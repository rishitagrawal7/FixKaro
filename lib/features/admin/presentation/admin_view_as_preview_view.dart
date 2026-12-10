import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

/// AdminViewAsPreviewView provides a read-only simulated preview of the Customer or
/// Worker experiences for authorized SUPER_ADMINs.
/// It uses the authenticated Admin identity for all server queries,
/// blocks mutations, and displays an unmistakable preview banner.
class AdminViewAsPreviewView extends StatefulWidget {
  const AdminViewAsPreviewView({super.key});

  @override
  State<AdminViewAsPreviewView> createState() => _AdminViewAsPreviewViewState();
}

class _AdminViewAsPreviewViewState extends State<AdminViewAsPreviewView> {
  final AdminRepository _repository = AdminRepository.instance;
  bool _isLoading = false;
  String _selectedRole = 'CUSTOMER';
  Map<String, dynamic>? _previewData;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  Future<void> _loadPreview() async {
    setState(() => _isLoading = true);
    final data = await _repository.fetchViewAsPreviewData(_selectedRole);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _previewData = data;
    });
  }

  Future<void> _switchPreviewRole(String role) async {
    if (_selectedRole == role) return;
    setState(() => _selectedRole = role);
    await _loadPreview();
  }

  @override
  Widget build(BuildContext context) {
    final activeSession = _repository.viewAsNotifier.value;
    final sessionId = activeSession?['sessionId']?.toString() ?? 'LOCAL-PREVIEW';

    return Column(
      children: [
        // Persistent Watermark / Preview Banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFD97706).withValues(alpha: 0.15),
            border: const Border(
              bottom: BorderSide(color: Color(0xFFD97706), width: 1.5),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.remove_red_eye_rounded, color: Color(0xFFFBBF24), size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'SAFE ADMIN PREVIEW MODE ("VIEW AS")',
                          style: TextStyle(
                            color: Color(0xFFFBBF24),
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD97706).withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Session: ${sessionId.length > 8 ? sessionId.substring(0, 8) : sessionId}...',
                            style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 10, fontFamily: 'monospace'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Read-only preview. Privileged mutations are blocked. Actions are audited under your Super Admin credentials.',
                      style: TextStyle(color: Color(0xFFFDE68A), fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1F2937),
                  foregroundColor: const Color(0xFFFBBF24),
                  side: const BorderSide(color: Color(0xFFD97706)),
                ),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Exit Preview'),
                onPressed: () async {
                  await _repository.endViewAs();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Exited Admin View-As mode.'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),

        // Role Selector and Preview Contents
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Experience Simulation Sandbox',
                        style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Inspect end-user app views without impersonating accounts or altering live user credentials.',
                        style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      ChoiceChip(
                        avatar: const Icon(Icons.person_rounded, size: 16),
                        label: const Text('Customer View'),
                        selected: _selectedRole == 'CUSTOMER',
                        onSelected: (_) => _switchPreviewRole('CUSTOMER'),
                        selectedColor: const Color(0xFF2563EB),
                        labelStyle: TextStyle(
                          color: _selectedRole == 'CUSTOMER' ? Colors.white : const Color(0xFF9CA3AF),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        avatar: const Icon(Icons.handyman_rounded, size: 16),
                        label: const Text('Worker View'),
                        selected: _selectedRole == 'WORKER',
                        onSelected: (_) => _switchPreviewRole('WORKER'),
                        selectedColor: const Color(0xFFD97706),
                        labelStyle: TextStyle(
                          color: _selectedRole == 'WORKER' ? Colors.white : const Color(0xFF9CA3AF),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),

              if (_isLoading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(40),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_previewData == null)
                const FixKaroEmptyState(
                  title: 'No Data',
                  description: 'Could not fetch simulation dataset.',
                )
              else ...[
                // Render simulation items
                Builder(
                  builder: (context) {
                    final bookings = (_previewData!['bookings'] as List?) ?? [];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Live Simulated ${_selectedRole == "CUSTOMER" ? "Customer Bookings" : "Worker Assignments"} (${bookings.length})',
                              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(width: 8),
                            FixKaroStatusBadge(label: 'READ-ONLY', color: const Color(0xFFFBBF24)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (bookings.isEmpty)
                          const FixKaroEmptyState(
                            title: 'No Bookings in Sandbox',
                            description: 'No sample bookings currently exist for this experience.',
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: bookings.length,
                            separatorBuilder: (ctx, idx) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final b = bookings[index] as Map<String, dynamic>;
                              final ref = b['bookingReference']?.toString() ?? 'FXK-REF';
                              final status = b['status']?.toString() ?? 'CREATED';
                              final customer = b['customer']?['fullName']?.toString() ?? 'Customer';
                              final items = (b['bookingItems'] as List?) ?? [];
                              String serviceTitle = 'Service';
                              if (items.isNotEmpty && items[0] is Map) {
                                final firstItem = items[0] as Map;
                                if (firstItem['service'] is Map) {
                                  serviceTitle = (firstItem['service'] as Map)['title']?.toString() ?? 'Service';
                                }
                              }

                              return Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF111827),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: const Color(0xFF1F2937)),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF1F2937),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(
                                        _selectedRole == 'CUSTOMER' ? Icons.home_repair_service_rounded : Icons.engineering_rounded,
                                        color: _selectedRole == 'CUSTOMER' ? const Color(0xFF60A5FA) : const Color(0xFFFBBF24),
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                ref,
                                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                              ),
                                              const SizedBox(width: 8),
                                              FixKaroStatusBadge(label: status, color: FixKaroDesignSystem.successGreen),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            'Service: $serviceTitle • Customer: $customer',
                                            style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF1F2937),
                                        foregroundColor: const Color(0xFF9CA3AF),
                                      ),
                                      onPressed: null, // Disabled in read-only preview mode
                                      child: const Text('Actions Blocked'),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
