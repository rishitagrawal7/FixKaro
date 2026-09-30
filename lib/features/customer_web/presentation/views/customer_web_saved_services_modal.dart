import 'package:flutter/material.dart';
import '../../../../core/design_system/fixkaro_design_system.dart';
import '../../../../core/theme/fixkaro_theme.dart';
import '../../../cart/data/cart_repository.dart';
import '../../../home/data/home_repository.dart';
import '../../../home/data/saved_services_repository.dart';
import 'customer_web_cart_modal.dart';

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
        backgroundColor: FixKaroDesignSystem.cardSurface,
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
                  const Text(
                    'Saved Services',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: FixKaroTheme.carbonBlack,
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.close, color: FixKaroTheme.mutedText),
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
                            color: FixKaroTheme.mutedText.withValues(alpha: 0.35),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'No saved services yet',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: FixKaroTheme.carbonBlack,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Bookmark repairs and services to easily find and book them later.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: FixKaroTheme.mutedText),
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
                        color: FixKaroDesignSystem.heroSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: FixKaroDesignSystem.cardBorder),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: FixKaroTheme.softFawn.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.build_circle_outlined, color: FixKaroTheme.carbonBlack, size: 20),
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
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: FixKaroTheme.carbonBlack),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${service.categoryId.toUpperCase()} • ${service.price}',
                                  style: const TextStyle(fontSize: 11, color: FixKaroTheme.mutedText),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add_shopping_cart_outlined, size: 18, color: FixKaroTheme.carbonBlack),
                            tooltip: 'Add to Cart',
                            onPressed: () {
                              CartRepository.instance.addToCart(service);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('${service.name} added to cart'),
                                  duration: const Duration(seconds: 2),
                                  action: SnackBarAction(
                                    label: 'View Cart',
                                    onPressed: () => CustomerWebCartModal.show(context, onProceedToBooking: onBookService),
                                  ),
                                ),
                              );
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.favorite_rounded, size: 18, color: FixKaroDesignSystem.errorRose),
                            tooltip: 'Remove from Saved',
                            onPressed: () => savedRepo.toggleSave(service),
                          ),
                          const SizedBox(width: 4),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.of(context).pop();
                              onBookService?.call(service);
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: FixKaroTheme.softFawn,
                              foregroundColor: FixKaroTheme.carbonBlack,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              elevation: 0,
                            ),
                            child: const Text('Book', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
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
