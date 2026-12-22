import 'package:flutter/material.dart';
import '../services/worker_language_voice_service.dart';
import '../../../core/services/localization_service.dart';

class WorkerLanguageVoiceScreen extends StatefulWidget {
  const WorkerLanguageVoiceScreen({super.key});

  @override
  State<WorkerLanguageVoiceScreen> createState() =>
      _WorkerLanguageVoiceScreenState();
}

class _WorkerLanguageVoiceScreenState extends State<WorkerLanguageVoiceScreen> {
  final WorkerLanguageVoiceService _service =
      WorkerLanguageVoiceService.instance;
  final TextEditingController _testCommandController =
      TextEditingController();
  Map<String, dynamic>? _lastParsedCommand;

  @override
  void dispose() {
    _testCommandController.dispose();
    super.dispose();
  }

  void _handleSimulateVoiceInput(String text) {
    final parsed = _service.parseVoiceCommand(text);
    setState(() {
      _lastParsedCommand = parsed;
    });

    if (parsed != null && parsed['requiresVisualConfirmation'] == true) {
      _showConfirmationDialog(parsed);
    } else if (parsed != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('worker.language_voice.executed_safe', {'label': parsed['label']})),
          backgroundColor: Colors.green,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr('worker.language_voice.unrecognized_command_try_saying')),
          backgroundColor: Colors.orange,
        ),
      );
    }
  }

  void _showConfirmationDialog(Map<String, dynamic> command) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.record_voice_over, color: Colors.indigo),
              const SizedBox(width: 8),
              Text(tr('worker.language_voice.voice_confirmation')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_service.t('confirm_action')),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.indigo.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.touch_app, color: Colors.indigo),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr('worker.language_voice.action_label', {'label': command['label']}),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr('worker.language_voice.high_stakes_operational_actions'),
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('worker.common.cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                // Practice only: nothing is sent, so never a green "done"
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    key: const Key('voice_practice_only'),
                    content: Text(tr('voice.practice_only')),
                  ),
                );
              },
              child: Text(tr('worker.language_voice.confirm_action')),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.language_voice.language_voice_assist')),
      ),
      body: ValueListenableBuilder<WorkerLanguage>(
        valueListenable: _service.currentLanguageNotifier,
        builder: (context, currentLang, _) {
          return ValueListenableBuilder<bool>(
            valueListenable: _service.voiceAssistEnabledNotifier,
            builder: (context, voiceEnabled, _) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    tr('worker.language_voice.operational_language'),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('worker.language_voice.choose_your_preferred_language'),
                    style: TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: RadioGroup<WorkerLanguage>(
                      groupValue: currentLang,
                      onChanged: (val) {
                        if (val != null) _service.setLanguage(val);
                      },
                      child: Column(
                        children: WorkerLanguage.values.map((lang) {
                          return RadioListTile<WorkerLanguage>(
                            title: Text(lang.label),
                            subtitle: Text(
                              lang == WorkerLanguage.hindi
                                  ? tr('worker.language_voice.use_hindi')
                                  : tr('worker.language_voice.use_english'),
                              style: const TextStyle(fontSize: 12),
                            ),
                            value: lang,
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  Text(
                    tr('worker.language_voice.hands_free_voice_assist'),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        SwitchListTile(
                          title: Text(tr('worker.language_voice.enable_voice_commands')),
                          subtitle: Text(
                            tr('worker.language_voice.control_app_flow_with'),
                          ),
                          value: voiceEnabled,
                          onChanged: (val) => _service.setVoiceAssistEnabled(val),
                        ),
                        if (voiceEnabled) ...[
                          const Divider(height: 1),
                          ValueListenableBuilder<bool>(
                            valueListenable: _service.voiceFeedbackNotifier,
                            builder: (context, audioFeedback, _) {
                              return SwitchListTile(
                                title: Text(tr('worker.language_voice.audio_speech_confirmation')),
                                subtitle: Text(tr('worker.language_voice.speak_audio_acknowledgment_after')),
                                value: audioFeedback,
                                onChanged: (val) =>
                                    _service.setVoiceFeedbackEnabled(val),
                              );
                            },
                          ),
                        ]
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Simulation & Live Preview Section
                  Text(
                    tr('worker.language_voice.voice_assist_test_visual'),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    elevation: 1,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('worker.language_voice.supported_voice_phrases'),
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          Text(tr('worker.language_voice.english_accept_navigate_start')),
                          Text(tr('worker.language_voice.hindi_hinglish_swikar_karo')),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _testCommandController,
                            decoration: InputDecoration(
                              labelText: tr('worker.language_voice.type_or_simulate_voice'),
                              hintText: tr('worker.language_voice.e_g_arrived_at'),
                              helperText: tr('voice.typing_only'),
                              helperMaxLines: 3,
                              // No microphone: voice input is not built yet, so the button only checks the typed text
                              suffixIcon: IconButton(
                                key: const Key('voice_check_typed'),
                                tooltip: tr('voice.check_typed'),
                                icon: const Icon(Icons.keyboard_return_rounded, color: Colors.indigo),
                                onPressed: () {
                                  if (_testCommandController.text.isNotEmpty) {
                                    _handleSimulateVoiceInput(
                                        _testCommandController.text);
                                  }
                                },
                              ),
                              border: const OutlineInputBorder(),
                            ),
                            onSubmitted: _handleSimulateVoiceInput,
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.play_arrow),
                            label: Text(tr('worker.language_voice.test_simulated_voice_command')),
                            onPressed: () {
                              final text = _testCommandController.text.isNotEmpty
                                  ? _testCommandController.text
                                  : tr('worker.language_voice.accept_job');
                              _handleSimulateVoiceInput(text);
                            },
                          ),
                          if (_lastParsedCommand != null) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                tr('worker.language_voice.recognized_intent', {'intent': _lastParsedCommand!['intent'], 'confirm': _lastParsedCommand!['requiresVisualConfirmation']}),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            )
                          ]
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
