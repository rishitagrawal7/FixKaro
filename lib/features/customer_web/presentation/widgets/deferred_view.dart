import 'package:flutter/material.dart';

import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/services/localization_service.dart';

/// Shows a screen whose code is downloaded on first use, so the home page loads faster.
/// While the code arrives it shows a spinner; if the download fails it offers a retry.
class DeferredView extends StatefulWidget {
  const DeferredView({super.key, required this.load, required this.builder});

  /// The deferred library's `loadLibrary`. Safe to call again once loaded.
  final Future<void> Function() load;
  final WidgetBuilder builder;

  /// Libraries already loaded in this session, so a revisit builds without a spinner frame.
  static final Set<Future<void> Function()> _ready = {};

  /// Downloads the given screens in the background, after the first screen is usable.
  static Future<void> prefetch(Iterable<Future<void> Function()> loads) async {
    for (final load in loads) {
      if (_ready.contains(load)) continue;
      try {
        await load();
        _ready.add(load);
      } catch (_) {
        // Offline or slow: the screen loads (with a retry) when the customer opens it
      }
    }
  }

  @override
  State<DeferredView> createState() => _DeferredViewState();
}

class _DeferredViewState extends State<DeferredView> {
  late Future<void> _loading;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(DeferredView old) {
    super.didUpdateWidget(old);
    if (old.load != widget.load) _start();
  }

  void _start() {
    _loading = widget.load().then((_) => DeferredView._ready.add(widget.load));
  }

  @override
  Widget build(BuildContext context) {
    if (DeferredView._ready.contains(widget.load)) return widget.builder(context);
    return FutureBuilder<void>(
      future: _loading,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.done && !snap.hasError) return widget.builder(context);
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(tr('err_offline'), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const Key('deferred_retry'),
                    onPressed: () => setState(_start),
                    child: Text(tr('retry')),
                  ),
                ],
              ),
            ),
          );
        }
        return const Center(child: CircularProgressIndicator(color: FixKaroDesignSystem.brandNavy));
      },
    );
  }
}
