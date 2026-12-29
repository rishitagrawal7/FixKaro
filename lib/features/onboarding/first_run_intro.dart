/// Three short screens shown once, on the very first open. Each says the same thing in Hindi and in
/// English, so it can be read whichever language the phone starts in. Skipping is always possible.
library;

import '../../core/services/feature_flag_service.dart';
import 'package:flutter/material.dart';

import '../../core/l10n/strings_customer.dart';
import '../../core/services/storage_service.dart';

const introSeenKey = 'customer_intro_seen';

class FirstRunGate extends StatefulWidget {
  const FirstRunGate({super.key, required this.child});

  final Widget child;

  @override
  State<FirstRunGate> createState() => _FirstRunGateState();
}

class _FirstRunGateState extends State<FirstRunGate> {
  late bool _show = FixKaroStorageService.instance.getString(introSeenKey) == null;

  void _done() {
    FixKaroStorageService.instance.setString(introSeenKey, '1');
    setState(() => _show = false);
  }

  @override
  Widget build(BuildContext context) => _show ? FirstRunIntro(onDone: _done) : widget.child;
}

class FirstRunIntro extends StatefulWidget {
  const FirstRunIntro({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<FirstRunIntro> createState() => _FirstRunIntroState();
}

class _FirstRunIntroState extends State<FirstRunIntro> {
  static const _icons = [Icons.home_repair_service_rounded, Icons.payments_rounded, Icons.event_available_rounded];
  int _page = 0;

  static String _hi(String key) => customerStrings['hi']![key]!;
  static String _en(String key) => customerStrings['en']![key]!;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final last = _page == _icons.length - 1;
    final title = 'intro.title${_page + 1}';
    // The cash-only promise holds only while online payment is off
    final cashOnly = !FeatureFlagService.instance.offerOnlinePayment;
    final title2 = _page == 1 && !cashOnly ? '${title}_any' : title;
    final body = _page == 1 && !cashOnly ? 'intro.body2_any' : 'intro.body${_page + 1}';
    Widget both(String key, TextStyle? hi, TextStyle? en) => Column(children: [
          Text(_hi(key), style: hi, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(_en(key), style: en, textAlign: TextAlign.center),
        ]);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  key: const Key('intro_skip'),
                  onPressed: widget.onDone,
                  child: Text('${_hi('intro.skip')} / ${_en('intro.skip')}'),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        Icon(_icons[_page], size: 72),
                        const SizedBox(height: 24),
                        both(title2, theme.headlineSmall, theme.titleMedium),
                        const SizedBox(height: 16),
                        both(body, theme.bodyLarge, theme.bodyMedium),
                      ],
                    ),
                  ),
                ),
              ),
              Text('${_page + 1} / ${_icons.length}', style: theme.bodySmall),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  key: const Key('intro_next'),
                  onPressed: last ? widget.onDone : () => setState(() => _page++),
                  child: Text(last
                      ? '${_hi('intro.start')} / ${_en('intro.start')}'
                      : '${_hi('intro.next')} / ${_en('intro.next')}'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
