import 'package:flutter/foundation.dart';

import '../../../core/services/storage_service.dart';
import 'home_repository.dart';

class SavedServicesRepository {
  SavedServicesRepository._internal() {
    _loadFromStorage();
  }

  static final SavedServicesRepository instance =
      SavedServicesRepository._internal();

  static const String _storageKey = 'saved_service_ids';

  final ValueNotifier<Set<String>> savedServiceIdsNotifier =
      ValueNotifier<Set<String>>({});

  void _loadFromStorage() {
    try {
      final raw = FixKaroStorageService.instance.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        savedServiceIdsNotifier.value =
            raw.split(',').where((s) => s.isNotEmpty).toSet();
      }
    } catch (_) {}
  }

  void _persist() {
    try {
      FixKaroStorageService.instance.setString(
        _storageKey,
        savedServiceIdsNotifier.value.join(','),
      );
    } catch (_) {}
  }

  bool isSaved(String serviceId) {
    return savedServiceIdsNotifier.value.contains(serviceId);
  }

  void toggleSave(PopularService service) {
    final current = Set<String>.from(savedServiceIdsNotifier.value);
    if (current.contains(service.id)) {
      current.remove(service.id);
    } else {
      current.add(service.id);
    }
    savedServiceIdsNotifier.value = current;
    _persist();
  }

  void saveService(PopularService service) {
    final current = Set<String>.from(savedServiceIdsNotifier.value);
    current.add(service.id);
    savedServiceIdsNotifier.value = current;
    _persist();
  }

  void unsaveService(PopularService service) {
    final current = Set<String>.from(savedServiceIdsNotifier.value);
    current.remove(service.id);
    savedServiceIdsNotifier.value = current;
    _persist();
  }

  void clearSaved() {
    savedServiceIdsNotifier.value = {};
    _persist();
  }

  List<PopularService> getSavedServices(List<PopularService> allServices) {
    return allServices.where((s) => isSaved(s.id)).toList();
  }
}
