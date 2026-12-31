import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/services/localization_service.dart';
import '../data/worker_repository.dart';

class CashUpiEarningsScreen extends StatefulWidget {
  const CashUpiEarningsScreen({super.key, this.repository});
  final WorkerRepository? repository;

  @override
  State<CashUpiEarningsScreen> createState() => _CashUpiEarningsScreenState();
}

class _CashUpiEarningsScreenState extends State<CashUpiEarningsScreen> with WidgetsBindingObserver {
  late final _repo = widget.repository ?? WorkerRepository.instance;
  int _request = 0;
  bool _loading = true;
  bool _failed = false;
  bool _showQr = false;
  int? _paise;
  String? _since;
  String? _upi;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _repo.isLoggedInNotifier.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _repo.isLoggedInNotifier.removeListener(_reload);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reload();
    } else {
      _request++;
      setState(_clear);
    }
  }

  void _clear() {
    _loading = true;
    _failed = false;
    _showQr = false;
    _paise = null;
    _since = null;
    _upi = null;
  }

  Future<void> _reload({bool pay = false}) async {
    final request = ++_request;
    final previousAmount = _paise;
    final previousId = _upi;
    final token = _repo.api.accessToken;
    setState(_clear);
    try {
      if (!_repo.isLoggedInNotifier.value) return;
      final response = await _repo.api.fetchPerformanceDashboard();
      if (!mounted || request != _request) return;
      if (token == null ||
          token.isEmpty ||
          token != _repo.api.accessToken ||
          response['success'] != true ||
          response['data'] is! Map) {
        throw const FormatException();
      }
      final data = response['data'] as Map;
      // Rolling commission, cash held and payout balance are not a debt.
      final amount = data['dueToFixKaroPaise'];
      if (amount is! int || amount < 0) return;
      _paise = amount;
      if (amount == 0) return;
      final day = data['dueSince'];
      if (day is String &&
          RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) &&
          DateTime.tryParse(day)?.toIso8601String().split('T').first == day) {
        _since = day.split('-').reversed.join('/');
      }
      final config = data['collectionConfig'];
      if (config is! Map || config['enabled'] != true) return;
      final id = config['upiId'];
      if (id is! String || !RegExp(r'^[a-zA-Z0-9._-]+@[a-zA-Z0-9]+$').hasMatch(id)) return;
      _upi = id;
      _showQr = pay && previousAmount == amount && previousId == id;
    } catch (_) {
      if (mounted && request == _request) _failed = true;
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  String _text(String key) => tr('worker.cash_upi_earnings.$key');

  @override
  Widget build(BuildContext context) {
    final profile = _repo.profileNotifier.value;
    final paise = _paise;
    final amount = paise == null ? null : '${paise ~/ 100}.${(paise % 100).toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(
        title: Text(_text('dues')),
        actions: [
          IconButton(
            onPressed: _loading ? null : _reload,
            icon: const Icon(Icons.refresh),
            tooltip: tr('worker.common.retry'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (_failed) ...[
                  Text(_text('failed_to_load_cash')),
                  ElevatedButton(onPressed: _reload, child: Text(tr('worker.common.retry'))),
                ] else ...[
                  Text(_text('total_outstanding'), style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    amount == null ? _text('unavailable') : '₹$amount',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  if (paise != 0) ...[
                    const SizedBox(height: 16),
                    Text(_text('since')),
                    Text(_since ?? _text('unavailable')),
                    const Divider(height: 32),
                    Text(_text('how_to_settle'), style: Theme.of(context).textTheme.titleMedium),
                    if (_upi == null)
                      Text(_text('contact'))
                    else ...[
                      SelectableText(_upi!),
                      if (!_showQr)
                        FilledButton(onPressed: () => _reload(pay: true), child: Text(_text('pay')))
                      else
                        Center(
                          child: QrImageView(
                            backgroundColor: Colors.white,
                            size: 220,
                            data: Uri(
                              scheme: 'upi',
                              host: 'pay',
                              queryParameters: {'pa': _upi!, 'pn': 'FixKaro', 'am': amount!, 'cu': 'INR'},
                            ).toString(),
                          ),
                        ),
                    ],
                  ],
                  if (profile.cashLimit > 0 && profile.cashInHand >= profile.cashLimit)
                    Padding(padding: const EdgeInsets.only(top: 16), child: Text(_text('new_jobs_paused_cash'))),
                ],
              ],
            ),
    );
  }
}
