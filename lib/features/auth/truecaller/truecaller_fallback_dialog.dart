import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/services/localization_service.dart';

const truecallerFallbackFlagKey = 'login_truecaller_fallback_enabled';

enum TruecallerFallbackProblem {
  unavailable,
  offline,
  wrongCode,
  expired,
  limited,
  refused,
}

class TruecallerFallbackFailure implements Exception {
  const TruecallerFallbackFailure(this.problem);
  final TruecallerFallbackProblem problem;
}

class TruecallerFallbackInput {
  const TruecallerFallbackInput(this.phone, this.firstName, this.lastName);
  final String phone;
  final String firstName;
  final String lastName;
}

class TruecallerFallbackProof {
  const TruecallerFallbackProof({
    required this.accessToken,
    required this.requestNonce,
  });
  final String accessToken;
  final String requestNonce;
}

abstract interface class TruecallerFallbackGateway {
  bool get available;

  /// The elapsed time until the SDK challenge expires, supplied by its callback.
  Future<Duration> requestCode(TruecallerFallbackInput input);

  Future<TruecallerFallbackProof> verifyCode(String code);

  /// A future adapter must check [canInstall] before storing a confirmed
  /// FixKaro session, including after any network wait.
  Future<bool> confirmWithServer(
    TruecallerFallbackProof proof, {
    required bool Function() canInstall,
  });
}

/// The installed SDK has no confirmed permissionless SMS initiation, and the
/// FixKaro endpoint does not exist. Even a remotely enabled flag makes no request.
class UnavailableTruecallerFallback implements TruecallerFallbackGateway {
  const UnavailableTruecallerFallback();

  @override
  bool get available => false;

  @override
  Future<Duration> requestCode(TruecallerFallbackInput input) async =>
      throw const TruecallerFallbackFailure(
        TruecallerFallbackProblem.unavailable,
      );

  @override
  Future<TruecallerFallbackProof> verifyCode(String code) async =>
      throw const TruecallerFallbackFailure(
        TruecallerFallbackProblem.unavailable,
      );

  @override
  Future<bool> confirmWithServer(
    TruecallerFallbackProof proof, {
    required bool Function() canInstall,
  }) async => false;
}

class TruecallerFallbackDialog extends StatefulWidget {
  const TruecallerFallbackDialog({
    super.key,
    required this.gateway,
    this.clock = DateTime.now,
  });

  final TruecallerFallbackGateway gateway;
  final DateTime Function() clock;

  @override
  State<TruecallerFallbackDialog> createState() =>
      _TruecallerFallbackDialogState();
}

class _TruecallerFallbackDialogState extends State<TruecallerFallbackDialog> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _code = TextEditingController();
  TruecallerFallbackInput? _input;
  Timer? _timer;
  int? _seconds;
  DateTime? _deadline;

  int _secondsLeft() {
    final milliseconds =
        _deadline?.difference(widget.clock()).inMilliseconds ?? 0;
    return milliseconds <= 0 ? 0 : (milliseconds + 999) ~/ 1000;
  }

  bool _busy = false;
  bool _abandoned = false;

  bool get _active =>
      mounted && !_abandoned && ModalRoute.of(context)?.isCurrent == true;

  void _close() {
    _abandoned = true;
    Navigator.of(context).pop(false);
  }

  TruecallerFallbackProblem? _problem;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _firstName.dispose();
    _lastName.dispose();
    _code.dispose();
    super.dispose();
  }

  void _failed(Object error) {
    if (!_active) return;
    setState(() {
      _busy = false;
      _problem = error is TruecallerFallbackFailure
          ? error.problem
          : TruecallerFallbackProblem.unavailable;
      if (_problem == TruecallerFallbackProblem.expired && _seconds != null) {
        _timer?.cancel();
        _seconds = 0;
      }
    });
  }

  Future<void> _request() async {
    if (_busy ||
        !widget.gateway.available ||
        _problem == TruecallerFallbackProblem.limited)
      return;
    if (_input == null && !(_form.currentState?.validate() ?? false)) return;
    final input =
        _input ??
        TruecallerFallbackInput(
          _phone.text.trim(),
          _firstName.text.trim(),
          _lastName.text.trim(),
        );
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final ttl = await widget.gateway.requestCode(input);
      if (!_active) return;
      if (ttl.inSeconds <= 0) {
        throw const TruecallerFallbackFailure(
          TruecallerFallbackProblem.expired,
        );
      }
      _code.clear();
      _timer?.cancel();
      setState(() {
        _input = input;
        _deadline = widget.clock().add(ttl);
        _seconds = _secondsLeft();
        _busy = false;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!_active) return timer.cancel();
        setState(() {
          _seconds = _secondsLeft();
          if (_seconds == 0) {
            if (_problem != TruecallerFallbackProblem.limited) {
              _problem = TruecallerFallbackProblem.expired;
            }
            timer.cancel();
          }
        });
      });
    } catch (error) {
      _failed(error);
    }
  }

  Future<void> _verify() async {
    if (_busy || _problem == TruecallerFallbackProblem.limited) return;
    if (_secondsLeft() == 0) {
      _failed(
        const TruecallerFallbackFailure(TruecallerFallbackProblem.expired),
      );
      return;
    }
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final proof = await widget.gateway.verifyCode(_code.text.trim());
      if (!_active) return;
      if (proof.accessToken.isEmpty || proof.requestNonce.isEmpty) {
        throw const TruecallerFallbackFailure(
          TruecallerFallbackProblem.refused,
        );
      }
      final confirmed = await widget.gateway.confirmWithServer(
        proof,
        canInstall: () => _active,
      );
      if (!_active) return;
      if (!confirmed) {
        throw const TruecallerFallbackFailure(
          TruecallerFallbackProblem.refused,
        );
      }
      Navigator.of(context).pop(true);
    } catch (error) {
      _failed(error);
    }
  }

  String _problemText(TruecallerFallbackProblem problem) =>
      tr(switch (problem) {
        TruecallerFallbackProblem.unavailable =>
          'truecaller.fallback.unavailable',
        TruecallerFallbackProblem.offline => 'err_offline',
        TruecallerFallbackProblem.wrongCode => 'truecaller.fallback.wrong',
        TruecallerFallbackProblem.expired => 'truecaller.fallback.expired',
        TruecallerFallbackProblem.limited => 'truecaller.fallback.limited',
        TruecallerFallbackProblem.refused => 'truecaller.fallback.refused',
      });

  @override
  Widget build(BuildContext context) {
    final available = widget.gateway.available;
    final waiting = _input != null;
    final problem = available
        ? _problem
        : TruecallerFallbackProblem.unavailable;
    final limited = problem == TruecallerFallbackProblem.limited;
    return PopScope<bool>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _abandoned = true;
      },
      child: AlertDialog(
        scrollable: true,
        title: Row(
          children: [
            IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: _close,
              icon: const Icon(Icons.arrow_back),
            ),
            Expanded(child: Text(tr('truecaller.fallback.choice'))),
          ],
        ),
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (available && !waiting) ...[
                TextFormField(
                  key: const Key('tc_fallback_phone'),
                  controller: _phone,
                  enabled: !_busy && !limited,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: tr('truecaller.fallback.phone'),
                  ),
                  validator: (value) =>
                      RegExp(r'^[6-9]\d{9}$').hasMatch(value?.trim() ?? '')
                      ? null
                      : tr('truecaller.fallback.phone_error'),
                ),
                TextFormField(
                  key: const Key('tc_fallback_first_name'),
                  controller: _firstName,
                  enabled: !_busy && !limited,
                  decoration: InputDecoration(
                    labelText: tr('truecaller.fallback.first_name'),
                  ),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? tr('truecaller.fallback.name_error')
                      : null,
                ),
                TextFormField(
                  controller: _lastName,
                  enabled: !_busy && !limited,
                  decoration: InputDecoration(
                    labelText: tr('truecaller.fallback.last_name'),
                  ),
                ),
              ],
              if (waiting) ...[
                if ((_seconds ?? 0) > 0)
                  Text(
                    tr('truecaller.fallback.time_left', {'seconds': _seconds}),
                  ),
                TextFormField(
                  key: const Key('tc_fallback_code'),
                  controller: _code,
                  enabled: !_busy && !limited && (_seconds ?? 0) > 0,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: tr('truecaller.fallback.code'),
                  ),
                  validator: (value) =>
                      RegExp(r'^\d+$').hasMatch(value?.trim() ?? '')
                      ? null
                      : tr('truecaller.fallback.code_error'),
                ),
              ],
              if (_busy) const LinearProgressIndicator(),
              if (problem != null) ...[
                const SizedBox(height: 8),
                Text(
                  _problemText(problem),
                  key: const Key('tc_fallback_problem'),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const Key('tc_fallback_normal_otp'),
            onPressed: _close,
            child: Text(tr('truecaller.fallback.normal_otp')),
          ),
          if (available && !waiting)
            FilledButton(
              key: const Key('tc_fallback_send'),
              onPressed: _busy || limited ? null : _request,
              child: Text(tr('truecaller.fallback.send')),
            ),
          if (available && waiting) ...[
            TextButton(
              key: const Key('tc_fallback_resend'),
              onPressed: _busy || limited || _seconds != 0 ? null : _request,
              child: Text(tr('truecaller.fallback.resend')),
            ),
            FilledButton(
              key: const Key('tc_fallback_verify'),
              onPressed: _busy || limited || (_seconds ?? 0) <= 0
                  ? null
                  : _verify,
              child: Text(tr('truecaller.fallback.verify')),
            ),
          ],
        ],
      ),
    );
  }
}
