import 'package:flutter/foundation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_config.dart';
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

  Future<void> toggleSave(PopularService service, {ApiClient? apiClient}) async {
    final current = Set<String>.from(savedServiceIdsNotifier.value);
    final wasSaved = current.contains(service.id);
    if (wasSaved) {
      current.remove(service.id);
    } else {
      current.add(service.id);
    }
    savedServiceIdsNotifier.value = current;
    _persist();

    final client = apiClient ?? ApiClient();
    try {
      if (wasSaved) {
        await client.delete(ApiConfig.customerFavoriteById(service.id));
      } else {
        await client.post(ApiConfig.customerFavoriteById(service.id), body: const {});
      }
    } catch (_) {}
  }

  Future<void> saveService(PopularService service, {ApiClient? apiClient}) async {
    final current = Set<String>.from(savedServiceIdsNotifier.value);
    if (current.add(service.id)) {
      savedServiceIdsNotifier.value = current;
      _persist();
      try {
        final client = apiClient ?? ApiClient();
        await client.post(ApiConfig.customerFavoriteById(service.id), body: const {});
      } catch (_) {}
    }
  }

  Future<void> unsaveService(PopularService service, {ApiClient? apiClient}) async {
    final current = Set<String>.from(savedServiceIdsNotifier.value);
    if (current.remove(service.id)) {
      savedServiceIdsNotifier.value = current;
      _persist();
      try {
        final client = apiClient ?? ApiClient();
        await client.delete(ApiConfig.customerFavoriteById(service.id));
      } catch (_) {}
    }
  }

  Future<void> syncOnLogin({ApiClient? apiClient}) async {
    try {
      final client = apiClient ?? ApiClient();
      final res = await client.get(ApiConfig.customerFavorites);
      final serverIds = <String>{};
      if (res is List) {
        for (final item in res) {
          if (item is Map && item['serviceId'] != null) {
            serverIds.add(item['serviceId'].toString());
          }
        }
      }

      final localIds = Set<String>.from(savedServiceIdsNotifier.value);

      for (final localId in localIds) {
        if (!serverIds.contains(localId)) {
          try {
            await client.post(ApiConfig.customerFavoriteById(localId), body: const {});
          } catch (_) {}
        }
      }

      final merged = {...localIds, ...serverIds};
      savedServiceIdsNotifier.value = merged;
      _persist();
    } catch (_) {}
  }

  void clearSaved() {
    savedServiceIdsNotifier.value = {};
    _persist();
  }

  List<PopularService> getSavedServices(List<PopularService> allServices) {
    return allServices.where((s) => isSaved(s.id)).toList();
  }
}
