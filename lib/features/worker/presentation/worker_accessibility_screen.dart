import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/worker_accessibility_service.dart';

class WorkerAccessibilityScreen extends StatelessWidget {
  const WorkerAccessibilityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = WorkerAccessibilityService.instance;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Worker Accessibility & Readability'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'On-The-Job Ergonomics & Readability',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'Tailored settings for direct sunlight, gloved hands, or one-handed field operations.',
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),
          const SizedBox(height: 16),

          // High Readability Mode
          ValueListenableBuilder<bool>(
            valueListenable: service.highReadabilityNotifier,
            builder: (context, enabled, _) {
              return Card(
                child: SwitchListTile(
                  title: const Text(
                    'High Readability & Contrast Mode',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Increases font weight, text scale, and screen contrast for bright outdoors or dim areas.',
                  ),
                  value: enabled,
                  onChanged: (val) {
                    service.setHighReadability(val);
                    if (service.hapticFeedbackNotifier.value) {
                      HapticFeedback.lightImpact();
                    }
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 12),

          // Large Touch Targets
          ValueListenableBuilder<bool>(
            valueListenable: service.largeTouchTargetsNotifier,
            builder: (context, enabled, _) {
              return Card(
                child: SwitchListTile(
                  title: const Text(
                    'Expanded Touch Targets (Glove-Friendly)',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Expands button hit-boxes to a minimum of 56px height to prevent missed taps while working.',
                  ),
                  value: enabled,
                  onChanged: (val) {
                    service.setLargeTouchTargets(val);
                    if (service.hapticFeedbackNotifier.value) {
                      HapticFeedback.lightImpact();
                    }
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 12),

          // Haptic Vibration Feedback
          ValueListenableBuilder<bool>(
            valueListenable: service.hapticFeedbackNotifier,
            builder: (context, enabled, _) {
              return Card(
                child: SwitchListTile(
                  title: const Text(
                    'Haptic Vibration on Actions',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Provides tactile vibration confirmation when accepting, starting, or completing jobs.',
                  ),
                  value: enabled,
                  onChanged: (val) {
                    service.setHapticFeedback(val);
                    if (val) HapticFeedback.heavyImpact();
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 12),

          // Simplified Action Layout
          ValueListenableBuilder<bool>(
            valueListenable: service.simplifiedLayoutNotifier,
            builder: (context, enabled, _) {
              return Card(
                child: SwitchListTile(
                  title: const Text(
                    'Simplified High-Focus Job View',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Shows only essential actions (Navigate, Call, Update Status) during active service execution.',
                  ),
                  value: enabled,
                  onChanged: (val) {
                    service.setSimplifiedLayout(val);
                    if (service.hapticFeedbackNotifier.value) {
                      HapticFeedback.lightImpact();
                    }
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 24),

          // Interactive Target Preview
          const Text(
            'Live Button Size Preview',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<bool>(
            valueListenable: service.largeTouchTargetsNotifier,
            builder: (context, largeTargets, _) {
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Column(
                  children: [
                    SizedBox(
                      height: service.minTouchHeight,
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.indigo,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(
                            vertical: service.buttonPaddingVertical,
                          ),
                        ),
                        onPressed: () {
                          if (service.hapticFeedbackNotifier.value) {
                            HapticFeedback.mediumImpact();
                          }
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Tapped button with height ${service.minTouchHeight.toInt()}px!',
                              ),
                            ),
                          );
                        },
                        child: Text(
                          largeTargets
                              ? 'Large Target Button (56px Height)'
                              : 'Standard Target Button (44px Height)',
                          style: TextStyle(
                            fontSize: largeTargets ? 16 : 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      largeTargets
                          ? 'Glove-friendly mode active: Easy to tap with one hand or thumb.'
                          : 'Standard compact button mode active.',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
