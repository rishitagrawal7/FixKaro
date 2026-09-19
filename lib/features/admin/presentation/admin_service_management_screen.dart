import 'package:flutter/material.dart';
import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/network/api_config.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class AdminServiceManagementScreen extends StatefulWidget {
  const AdminServiceManagementScreen({super.key});
  @override
  State<AdminServiceManagementScreen> createState() => _AdminServiceManagementScreenState();
}

class _AdminServiceManagementScreenState extends State<AdminServiceManagementScreen> {
  bool _loading = true;
  String? _error;
  List<dynamic> _services = [];
  String _search = '';
  String _categoryFilter = 'All';

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/api/v1/services');
      final res = await http.get(uri, headers: {'Content-Type':'application/json'});
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        _services = (body['data'] ?? body) as List<dynamic>;
      }
      setState(() => _error = null);
    } catch (_) { setState(() => _error = 'Failed to load services'); }
    finally { setState(() => _loading = false); }
  }

  List<dynamic> get _filtered => _services.where((s) {
    final name = (s['name'] ?? '').toString().toLowerCase();
    final active = s['isActive'] ?? s['active'] ?? true;
    final cat = s['category']?.toString() ?? s['categoryId'] ?? '';
    if (_search.isNotEmpty && !name.contains(_search.toLowerCase())) return false;
    if (_categoryFilter != 'All' && cat != _categoryFilter) return false;
    return true;
  }).toList();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Service Management'), actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)]),
      body: _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text(_error!), ElevatedButton(onPressed: _load, child: const Text('Retry'))]))
        : SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(decoration: InputDecoration(labelText: 'Search', prefixIcon: const Icon(Icons.search), border: OutlineInputBorder())),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: ['All','Active','Inactive'].map((f) => ChoiceChip(label: Text(f), selected: _categoryFilter == f, onSelected: (_) { setState(() => _categoryFilter = f); })).toList()),
            const SizedBox(height: 16),
            ..._filtered.map((s) => Card(child: ListTile(
              title: Text(s['name']?.toString() ?? 'Service'),
              subtitle: Text('${s['category']?.toString() ?? ''}  •  ₹${s['basePricePaise'] != null ? (s['basePricePaise']/100).toString() : '—'}'),
              trailing: Chip(label: Text((s['isActive'] ?? true) ? 'Active' : 'Inactive'), backgroundColor: (s['isActive'] ?? true) ? FixKaroDesignSystem.successGreen.withOpacity(0.15) : FixKaroTheme.softFawn.withOpacity(0.15)),
            ))).toList(),
          ])),
    );
  }
}
