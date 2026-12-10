import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../home/data/home_repository.dart';
import '../../../home/data/saved_services_repository.dart';
import '../../../../core/services/localization_service.dart';

class CustomerWebSavedServicesModal extends StatelessWidget {
  final ValueChanged<PopularService>? onBookService;

  const CustomerWebSavedServicesModal({
    super.key,
    this.onBookService,
  });

  static Future<void> show(
    BuildContext context, {
    ValueChanged<PopularService>? onBookService,
  }) {
    return showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: FixKaroDesignSystem.cardBorder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540, maxHeight: 660),
          child: CustomerWebSavedServicesModal(onBookService: onBookService),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const homeRepo = HomeRepository();
    final savedRepo = SavedServicesRepository.instance;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: FixKaroDesignSystem.errorRose.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: FixKaroDesignSystem.errorRose,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    tr('saved_services'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: FixKaroDesignSystem.brandNavy,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Color(0xFF64748B)),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const Divider(color: FixKaroDesignSystem.cardBorder, height: 24),
          Flexible(
            child: ValueListenableBuilder<Set<String>>(
              valueListenable: savedRepo.savedServiceIdsNotifier,
              builder: (ctx, savedIds, _) {
                final all = homeRepo.getPopularServices();
                final savedServices = savedRepo.getSavedServices(all);

                if (savedServices.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.favorite_border_rounded,
                            size: 60,
                            color: const Color(0xFF64748B).withValues(alpha: 0.35),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            tr('web.saved_services.no_saved_services_yet'),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: FixKaroDesignSystem.brandNavy,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            tr('web.saved_services.bookmark_repairs_and_services_to'),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  shrinkWrap: true,
                  itemCount: savedServices.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (ctx, index) {
                    final service = savedServices[index];
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                        boxShadow: FixKaroDesignSystem.dimensionalShadow(elevation: 2),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: FixKaroDesignSystem.brandNavy.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.build_circle_outlined, color: FixKaroDesignSystem.brandNavy, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  service.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: FixKaroDesignSystem.brandNavy),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tr('web.saved_services.text', {'duration': service.duration, 'price': service.price}),
                                  style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),

                          IconButton(
                            icon: const Icon(Icons.favorite_rounded, size: 18, color: FixKaroDesignSystem.errorRose),
                            tooltip: tr('web.saved_services.remove_from_saved'),
                            onPressed: () => savedRepo.toggleSave(service),
                          ),
                          const SizedBox(width: 4),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.of(context).pop();
                              onBookService?.call(service);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: FixKaroDesignSystem.brandOrange,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              elevation: 2,
                              shadowColor: FixKaroDesignSystem.brandOrange.withValues(alpha: 0.4),
                            ),
                            child: Text(tr('web.saved_services.book'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
