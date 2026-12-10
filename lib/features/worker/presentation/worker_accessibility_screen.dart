import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/worker_accessibility_service.dart';
import '../../../core/services/localization_service.dart';

class WorkerAccessibilityScreen extends StatelessWidget {
  const WorkerAccessibilityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = WorkerAccessibilityService.instance;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('worker.accessibility.worker_accessibility_readability')),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            tr('worker.accessibility.on_the_job_ergonomics'),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            tr('worker.accessibility.tailored_settings_for_direct'),
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),
          const SizedBox(height: 16),

          // High Readability Mode
          ValueListenableBuilder<bool>(
            valueListenable: service.highReadabilityNotifier,
            builder: (context, enabled, _) {
              return Card(
                child: SwitchListTile(
                  title: Text(
                    tr('worker.accessibility.high_readability_contrast_mode'),
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    tr('worker.accessibility.increases_font_weight_text'),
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
                  title: Text(
                    tr('worker.accessibility.expanded_touch_targets_glove'),
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    tr('worker.accessibility.expands_button_hit_boxes'),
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
                  title: Text(
                    tr('worker.accessibility.haptic_vibration_on_actions'),
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    tr('worker.accessibility.provides_tactile_vibration_confirmation'),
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
                  title: Text(
                    tr('worker.accessibility.simplified_high_focus_job'),
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    tr('worker.accessibility.shows_only_essential_actions'),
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
          Text(
            tr('worker.accessibility.live_button_size_preview'),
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
                                tr('worker.accessibility.tapped_button_with_height', {'minTouchHeight': service.minTouchHeight.toInt()}),
                              ),
                            ),
                          );
                        },
                        child: Text(
                          largeTargets
                              ? tr('worker.accessibility.large_target_button_56px')
                              : tr('worker.accessibility.standard_target_button_44px'),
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
                          ? tr('worker.accessibility.glove_friendly_mode_active')
                          : tr('worker.accessibility.standard_compact_button_mode'),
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
