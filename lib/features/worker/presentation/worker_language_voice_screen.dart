import 'package:flutter/material.dart';
import '../services/worker_language_voice_service.dart';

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
          content: Text('Executed safe command: ${parsed['label']}'),
          backgroundColor: Colors.green,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unrecognized command. Try saying "Accept", "Start", or "Earnings"'),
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
              const Text('Voice Confirmation'),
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
                        'Action: ${command['label']}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'High-stakes operational actions require manual visual tap to prevent accidental triggers.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Confirmed & Triggered: ${command['label']}'),
                    backgroundColor: Colors.green,
                  ),
                );
              },
              child: const Text('Confirm Action'),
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
        title: const Text('Language & Voice Assist'),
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
                  const Text(
                    'Operational Language',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Choose your preferred language for all worker action buttons, alerts, and instructions.',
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
                              lang == WorkerLanguage.hinglish
                                  ? 'Mix of Hindi & English for easy understanding'
                                  : 'Standard ${lang.name} interface',
                              style: const TextStyle(fontSize: 12),
                            ),
                            value: lang,
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  const Text(
                    'Hands-Free Voice Assist',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        SwitchListTile(
                          title: const Text('Enable Voice Commands'),
                          subtitle: const Text(
                            'Control app flow with voice while driving or working with equipment.',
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
                                title: const Text('Audio Speech Confirmation'),
                                subtitle: const Text('Speak audio acknowledgment after actions.'),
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
                  const Text(
                    'Voice Assist Test & Visual Preview',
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
                          const Text(
                            'Supported Voice Phrases:',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          const Text('• English: "Accept", "Navigate", "Start service", "Complete", "Earnings"'),
                          const Text('• Hindi/Hinglish: "Swikar karo", "Rasta dikhao", "Kaam shuru", "Kamai"'),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _testCommandController,
                            decoration: InputDecoration(
                              labelText: 'Type or simulate voice input',
                              hintText: 'e.g. "Arrived at location" or "Kaam shuru"',
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.mic, color: Colors.indigo),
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
                            label: const Text('Test Simulated Voice Command'),
                            onPressed: () {
                              final text = _testCommandController.text.isNotEmpty
                                  ? _testCommandController.text
                                  : 'Accept job';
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
                                'Recognized Intent: ${_lastParsedCommand!['intent']} • Requires Confirmation: ${_lastParsedCommand!['requiresVisualConfirmation']}',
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
