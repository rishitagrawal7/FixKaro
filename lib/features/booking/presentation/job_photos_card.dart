import 'package:flutter/material.dart';

import '../../../core/design_system/fixkaro_design_system.dart';
import '../../../core/widgets/fixkaro_widgets.dart';
import '../domain/booking_model.dart';
import '../../../core/services/localization_service.dart';

/// The professional's before and after photos. Shows nothing when there are none.
class JobPhotosCard extends StatelessWidget {
  const JobPhotosCard({super.key, required this.booking});

  final BookingModel booking;

  @override
  Widget build(BuildContext context) {
    if (booking.beforePhotos.isEmpty && booking.afterPhotos.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: FixKaroDesignSystem.spacingLg),
      child: FixKaroSectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _row(context, tr('job_photos_before'), booking.beforePhotos),
            _row(context, tr('job_photos_after'), booking.afterPhotos),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String title, List<String> urls) => urls.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final url in urls)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        url,
                        width: 96,
                        height: 96,
                        cacheWidth: (96 * MediaQuery.devicePixelRatioOf(context)).round(),
                        fit: BoxFit.cover,
                        // The web may show, but not read, another site's image
                        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                        semanticLabel: tr('job_photos.photo', {'title': title}),
                        // Photo links expire: say so, and how to get a fresh one
                        errorBuilder: (_, _, _) => SizedBox(
                          width: 96,
                          height: 96,
                          child: Center(
                            child: Text(
                              tr('job_photos.unavailable'),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
}
