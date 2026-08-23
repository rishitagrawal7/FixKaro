import 'package:flutter/foundation.dart';

import 'home_repository.dart';

class SavedServicesRepository {
  SavedServicesRepository._internal();

  static final SavedServicesRepository instance =
      SavedServicesRepository._internal();

  final ValueNotifier<Set<String>> savedServiceIdsNotifier =
      ValueNotifier<Set<String>>({});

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
  }

  void saveService(PopularService service) {
    final current = Set<String>.from(savedServiceIdsNotifier.value);
    current.add(service.id);
    savedServiceIdsNotifier.value = current;
  }

  void unsaveService(PopularService service) {
    final current = Set<String>.from(savedServiceIdsNotifier.value);
    current.remove(service.id);
    savedServiceIdsNotifier.value = current;
  }

  void clearSaved() {
    savedServiceIdsNotifier.value = {};
  }

  List<PopularService> getSavedServices(List<PopularService> allServices) {
    return allServices.where((s) => isSaved(s.id)).toList();
  }
}
