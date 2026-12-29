import 'package:flutter/material.dart';
import '../../../core/theme/fixkaro_theme.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../data/admin_repository.dart';

class AdminLocalizationView extends StatefulWidget {
  const AdminLocalizationView({super.key});

  @override
  State<AdminLocalizationView> createState() => _AdminLocalizationViewState();
}

class _AdminLocalizationViewState extends State<AdminLocalizationView> with SingleTickerProviderStateMixin {
  final AdminRepository _repository = AdminRepository.instance;
  late TabController _tabController;

  bool _isLoading = true;
  Map<String, dynamic>? _dashboard;
  List<Map<String, dynamic>> _locales = [];
  List<Map<String, dynamic>> _translationKeys = [];
  List<Map<String, dynamic>> _missingTranslations = [];
  Map<String, dynamic>? _accessibilityConfig;

  String _searchQuery = '';
  final String _selectedCategory = 'ALL';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadAllData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);
    final dash = await _repository.fetchLocalizationDashboard();
    final locs = await _repository.fetchLocales();
    final keys = await _repository.fetchTranslationKeys(
      search: _searchQuery.isEmpty ? null : _searchQuery,
      category: _selectedCategory == 'ALL' ? null : _selectedCategory,
    );
    final missing = await _repository.fetchMissingTranslations();
    final access = await _repository.fetchAccessibilityConfig();

    if (mounted) {
      setState(() {
        _isLoading = false;
        _dashboard = dash;
        _locales = locs;
        _translationKeys = keys;
        _missingTranslations = missing;
        _accessibilityConfig = access;
      });
    }
  }

  void _showAddLocaleDialog() {
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    bool isDefault = false;
    bool isActive = true;
    String direction = 'LTR';

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              title: const Text('Add Supported Language / Locale', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: codeCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Language Code (e.g. en, hi, ta, mr)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nameCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Language Name (e.g. English, Hindi, Tamil)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text('Text Direction: ', style: TextStyle(color: Colors.white)),
                      ChoiceChip(
                        label: const Text('LTR'),
                        selected: direction == 'LTR',
                        onSelected: (val) => setDlgState(() => direction = 'LTR'),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('RTL'),
                        selected: direction == 'RTL',
                        onSelected: (val) => setDlgState(() => direction = 'RTL'),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    title: const Text('Is Default Fallback', style: TextStyle(color: Colors.white, fontSize: 13)),
                    value: isDefault,
                    onChanged: (val) => setDlgState(() => isDefault = val),
                  ),
                  SwitchListTile(
                    title: const Text('Active in App', style: TextStyle(color: Colors.white, fontSize: 13)),
                    value: isActive,
                    onChanged: (val) => setDlgState(() => isActive = val),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (codeCtrl.text.trim().isEmpty || nameCtrl.text.trim().isEmpty) return;
                    Navigator.pop(ctx);
                    final ok = await _repository.addOrUpdateLocale(
                      code: codeCtrl.text.trim(),
                      name: nameCtrl.text.trim(),
                      isDefault: isDefault,
                      isActive: isActive,
                      direction: direction,
                    );
                    if (!mounted) return;
                    if (!ok) ScaffoldMessenger.of(this.context).showSnackBar(const SnackBar(content: Text('Locale not saved'), backgroundColor: Colors.red));
                    _loadAllData();
                  },
                  child: const Text('Save Locale'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showAddTranslationKeyDialog({Map<String, dynamic>? existingKey}) {
    final keyCtrl = TextEditingController(text: existingKey?['key']?.toString() ?? '');
    final catCtrl = TextEditingController(text: existingKey?['category']?.toString() ?? 'general');
    final defTextCtrl = TextEditingController(text: existingKey?['defaultText']?.toString() ?? '');
    final descCtrl = TextEditingController(text: existingKey?['description']?.toString() ?? '');
    final translationsMap = <String, TextEditingController>{};

    for (final loc in _locales) {
      final code = loc['code'].toString();
      final existingVal = (existingKey?['translations'] as Map?)?[code]?.toString() ?? '';
      translationsMap[code] = TextEditingController(text: existingVal);
    }

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1E293B),
          title: Text(existingKey == null ? 'Add Translation Key' : 'Edit Translation Key', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: keyCtrl,
                    readOnly: existingKey != null,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Key (e.g. common.submit)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: catCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Category (e.g. general, checkout, worker)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: defTextCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Default Text (English)', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(labelText: 'Description / Context for Translators', labelStyle: TextStyle(color: Color(0xFF9CA3AF))),
                  ),
                  const SizedBox(height: 16),
                  const Text('Translations:', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ...translationsMap.entries.map((e) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: TextField(
                        controller: e.value,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: 'Locale (${e.key.toUpperCase()})',
                          labelStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                          filled: true,
                          fillColor: const Color(0xFF0F172A),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Color(0xFF9CA3AF))),
            ),
            ElevatedButton(
              onPressed: () async {
                if (keyCtrl.text.trim().isEmpty || defTextCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);
                final map = <String, String>{};
                translationsMap.forEach((k, v) {
                  if (v.text.trim().isNotEmpty) {
                    map[k] = v.text.trim();
                  }
                });
                final ok = await _repository.addOrUpdateTranslationKey(
                  key: keyCtrl.text.trim(),
                  category: catCtrl.text.trim(),
                  defaultText: defTextCtrl.text.trim(),
                  translations: map,
                  description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
                );
                if (!mounted) return;
                if (!ok) ScaffoldMessenger.of(this.context).showSnackBar(const SnackBar(content: Text('Translation not saved'), backgroundColor: Colors.red));
                _loadAllData();
              },
              child: const Text('Save Key'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(backgroundColor: Color(0xFF0F172A), body: Center(child: CircularProgressIndicator()));

    final supportedCount = _dashboard?['supportedLanguagesCount'] ?? _locales.length;
    final totalKeys = _dashboard?['totalKeys'] ?? _translationKeys.length;
    final missingCount = _dashboard?['missingTranslationsCount'] ?? _missingTranslations.length;
    final fallbackLang = _dashboard?['fallbackLanguage'] ?? 'en';
    final coveragePct = _dashboard?['translationCoveragePct'] ?? 100.0;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Accessibility & Localization Center', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                    Text('Fallback locale ($fallbackLang), translation key registry, text scale governance & ARIA compliance', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: _loadAllData,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Refresh Dashboard'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Metrics Banner
            Row(
              children: [
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$supportedCount', style: const TextStyle(color: Color(0xFF10B981), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Supported Languages', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$totalKeys', style: const TextStyle(color: Color(0xFF3B82F6), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Total Registry Keys', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$missingCount', style: TextStyle(color: missingCount > 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Missing Translations', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FixKaroSectionCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$coveragePct%', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 22, fontWeight: FontWeight.bold)),
                        const Text('Coverage Rate', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 11)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Tabs Header
            TabBar(
              controller: _tabController,
              indicatorColor: const Color(0xFF3B82F6),
              labelColor: Colors.white,
              unselectedLabelColor: FixKaroTheme.mutedText,
              tabs: const [
                Tab(text: 'Translation Registry'),
                Tab(text: 'Locales & Languages'),
                Tab(text: 'Missing Detection'),
                Tab(text: 'Accessibility Settings'),
              ],
            ),
            const SizedBox(height: 16),
            // Tab Contents
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Translation Registry
                  Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              onChanged: (val) {
                                _searchQuery = val;
                                _loadAllData();
                              },
                              style: const TextStyle(color: Colors.white),
                              decoration: InputDecoration(
                                hintText: 'Search translation keys or default text...',
                                hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                                prefixIcon: const Icon(Icons.search, color: Color(0xFF9CA3AF)),
                                filled: true,
                                fillColor: const Color(0xFF1E293B),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          ElevatedButton.icon(
                            onPressed: () => _showAddTranslationKeyDialog(),
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Add Key'),
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView.separated(
                          itemCount: _translationKeys.length,
                          separatorBuilder: (c, i) => const SizedBox(height: 8),
                          itemBuilder: (c, i) {
                            final item = _translationKeys[i];
                            final keyName = item['key']?.toString() ?? '';
                            final cat = item['category']?.toString() ?? 'general';
                            final defText = item['defaultText']?.toString() ?? '';
                            final status = item['status']?.toString() ?? 'COMPLETE';
                            final transMap = item['translations'] as Map? ?? {};

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(keyName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(color: const Color(0xFF1E293B), borderRadius: BorderRadius.circular(4)),
                                              child: Text(cat, style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 10)),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text('Default (en): "$defText"', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 6,
                                          children: transMap.entries.map((entry) {
                                            return Chip(
                                              backgroundColor: const Color(0xFF0F172A),
                                              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                                              label: Text('${entry.key.toUpperCase()}: ${entry.value}', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                                            );
                                          }).toList(),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: (status == 'COMPLETE' ? Colors.green : Colors.amber).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(status, style: TextStyle(color: status == 'COMPLETE' ? const Color(0xFF10B981) : const Color(0xFFF59E0B), fontSize: 11, fontWeight: FontWeight.bold)),
                                  ),
                                  const SizedBox(width: 12),
                                  IconButton(
                                    icon: const Icon(Icons.edit_rounded, color: Color(0xFF3B82F6), size: 18),
                                    onPressed: () => _showAddTranslationKeyDialog(existingKey: item),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  // Tab 2: Locales & Languages
                  Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Supported Application Languages', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                          ElevatedButton.icon(
                            onPressed: _showAddLocaleDialog,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Add Locale'),
                            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: ListView.separated(
                          itemCount: _locales.length,
                          separatorBuilder: (c, i) => const SizedBox(height: 8),
                          itemBuilder: (c, i) {
                            final loc = _locales[i];
                            final code = loc['code']?.toString() ?? '';
                            final name = loc['name']?.toString() ?? '';
                            final isDef = loc['isDefault'] == true;
                            final isActive = loc['isActive'] == true;
                            final dir = loc['direction']?.toString() ?? 'LTR';

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: const Color(0xFF3B82F6),
                                    child: Text(code.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                                            if (isDef) ...[
                                              const SizedBox(width: 8),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(color: const Color(0xFF10B981).withValues(alpha: 0.2), borderRadius: BorderRadius.circular(4)),
                                                child: const Text('DEFAULT FALLBACK', style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.bold)),
                                              ),
                                            ],
                                          ],
                                        ),
                                        Text('Code: $code • Direction: $dir', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                  Switch(
                                    value: isActive,
                                    onChanged: (val) async {
                                      final ok = await _repository.addOrUpdateLocale(code: code, name: name, isActive: val);
                                      if (!mounted) return;
                                      if (!ok) ScaffoldMessenger.of(this.context).showSnackBar(const SnackBar(content: Text('Locale not saved'), backgroundColor: Colors.red));
                                      _loadAllData();
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  // Tab 3: Missing Detection
                  _missingTranslations.isEmpty
                      ? const Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.check_circle_outline_rounded, color: Color(0xFF10B981), size: 48),
                              SizedBox(height: 12),
                              Text('No Missing Translations Detected!', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                              Text('All registered keys have full translations across all active locales.', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                            ],
                          ),
                        )
                      : ListView.separated(
                          itemCount: _missingTranslations.length,
                          separatorBuilder: (c, i) => const SizedBox(height: 8),
                          itemBuilder: (c, i) {
                            final missing = _missingTranslations[i];
                            final keyStr = missing['key']?.toString() ?? '';
                            final missingLocales = (missing['missingLocales'] as List?)?.map((e) => e.toString()).toList() ?? [];

                            return FixKaroSectionCard(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  const Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444), size: 28),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(keyStr, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                        const SizedBox(height: 4),
                                        Text('Missing in locales: ${missingLocales.join(', ')}', style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                  ElevatedButton(
                                    onPressed: () => _showAddTranslationKeyDialog(existingKey: missing),
                                    child: const Text('Add Translations'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                  // Tab 4: Accessibility Settings
                  SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FixKaroSectionCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Accessibility Governance Settings', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                              const SizedBox(height: 4),
                              const Text('Configure platform-wide screen reader tags, contrast defaults, and dynamic font scale limits.', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                              const SizedBox(height: 20),
                              Text('Max Allowed Font Scale Factor: ${(_accessibilityConfig?['maxFontScale'] ?? 2.0).toStringAsFixed(1)}x', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                              Slider(
                                value: (_accessibilityConfig?['maxFontScale'] as num?)?.toDouble() ?? 2.0,
                                min: 1.0,
                                max: 3.0,
                                divisions: 20,
                                label: '${(_accessibilityConfig?['maxFontScale'] ?? 2.0).toStringAsFixed(1)}x',
                                onChanged: (val) async {
                                  setState(() {
                                    _accessibilityConfig?['maxFontScale'] = val;
                                  });
                                  await _repository.updateAccessibilityConfig(maxFontScale: val);
                                },
                              ),
                              const Divider(color: Color(0xFF334155)),
                              SwitchListTile(
                                title: const Text('High-Contrast Theme Default', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                subtitle: const Text('Enforce WCAG AAA contrast compliance by default for accessible themes', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                value: _accessibilityConfig?['highContrastDefault'] == true,
                                onChanged: (val) async {
                                  setState(() => _accessibilityConfig?['highContrastDefault'] = val);
                                  await _repository.updateAccessibilityConfig(highContrastDefault: val);
                                },
                              ),
                              SwitchListTile(
                                title: const Text('Screen Reader & ARIA Tag Generation', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                subtitle: const Text('Automatically append semantic accessibility identifiers for TalkBack / VoiceOver', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                value: _accessibilityConfig?['screenReaderAriaEnabled'] == true,
                                onChanged: (val) async {
                                  setState(() => _accessibilityConfig?['screenReaderAriaEnabled'] = val);
                                  await _repository.updateAccessibilityConfig(screenReaderAriaEnabled: val);
                                },
                              ),
                              SwitchListTile(
                                title: const Text('Voice Guidance Support', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                subtitle: const Text('Enable interactive voice prompts for app action buttons & step navigation', style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 12)),
                                value: _accessibilityConfig?['voiceGuidanceSupported'] == true,
                                onChanged: (val) async {
                                  setState(() => _accessibilityConfig?['voiceGuidanceSupported'] = val);
                                  await _repository.updateAccessibilityConfig(voiceGuidanceSupported: val);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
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
}
