import 'package:flutter/material.dart';
import 'package:fixkaro_app/features/admin/data/admin_repository.dart';
import 'admin_action_dialog.dart';

class AdminGiftCardsVouchersView extends StatefulWidget {
  const AdminGiftCardsVouchersView({super.key});

  @override
  State<AdminGiftCardsVouchersView> createState() => _AdminGiftCardsVouchersViewState();
}

class _AdminGiftCardsVouchersViewState extends State<AdminGiftCardsVouchersView> {
  final _repository = AdminRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _cards = [];
  String _statusFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final res = await _repository.fetchGiftCards(
      status: _statusFilter == 'ALL' ? null : _statusFilter,
    );
    setState(() {
      _cards = res;
      _isLoading = false;
    });
  }

  void _showCreateCardDialog() {
    final balanceCtrl = TextEditingController(text: '1000');
    final emailCtrl = TextEditingController();
    final validDaysCtrl = TextEditingController(text: '365');

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: const Text('Issue New Gift Card / Voucher', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: balanceCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Initial Balance (₹)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Recipient Email (Optional)', labelStyle: TextStyle(color: Colors.white70)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: validDaysCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(labelText: 'Validity Period (Days)', labelStyle: TextStyle(color: Colors.white70)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
            ),
            ElevatedButton(
              onPressed: () async {
                if (balanceCtrl.text.trim().isEmpty) return;
                if (!adminNumbersOk(context, whole: {'Validity Period': validDaysCtrl}, decimal: {'Initial Balance': balanceCtrl})) return;
                final ok = await _repository.createGiftCard(
                  initialBalance: double.parse(balanceCtrl.text.trim()),
                  recipientEmail: emailCtrl.text.trim().isEmpty ? null : emailCtrl.text.trim(),
                  validDays: int.parse(validDaysCtrl.text.trim()),
                );
                if (ok && mounted) {
                  Navigator.pop(ctx);
                  _loadData();
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
              child: const Text('Issue Gift Card'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Gift Cards & Stored Vouchers Center',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Issue unique gift cards, manage balances, redemptions, expiry, and server-authoritative balance audit',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _showCreateCardDialog,
                  icon: const Icon(Icons.card_giftcard),
                  label: const Text('Issue Gift Card'),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                DropdownButton<String>(
                  dropdownColor: const Color(0xFF1E293B),
                  value: _statusFilter,
                  style: const TextStyle(color: Colors.white),
                  items: const [
                    DropdownMenuItem(value: 'ALL', child: Text('All Statuses')),
                    DropdownMenuItem(value: 'ACTIVE', child: Text('Active')),
                    DropdownMenuItem(value: 'EXPIRED', child: Text('Expired')),
                    DropdownMenuItem(value: 'FULLY_REDEEMED', child: Text('Fully Redeemed')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _statusFilter = val);
                      _loadData();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _cards.isEmpty
                      ? const Center(child: Text('No gift cards or vouchers found.', style: TextStyle(color: Colors.white54)))
                      : ListView.builder(
                          itemCount: _cards.length,
                          itemBuilder: (context, index) {
                            final card = _cards[index];
                            return Card(
                              color: const Color(0xFF1E293B),
                              margin: const EdgeInsets.only(bottom: 12),
                              child: ListTile(
                                title: Row(
                                  children: [
                                    Text(
                                      'Code: ${card['cardCode']}',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontFamily: 'monospace'),
                                    ),
                                    const SizedBox(width: 12),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(color: Colors.blue.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                      child: Text(
                                        card['status'] ?? 'ACTIVE',
                                        style: const TextStyle(color: Colors.blueAccent, fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 6.0),
                                  child: Text(
                                    'Current Balance: ₹${card['currentBalance']} / Initial: ₹${card['initialBalance']}\nRecipient: ${card['recipientEmail'] ?? "N/A"} | Expires: ${card['expiryDate']}',
                                    style: const TextStyle(color: Colors.white70),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
