import 'package:flutter/foundation.dart';
import '../../../core/services/storage_service.dart';

class SearchRepository {
  SearchRepository._internal();
  static final SearchRepository instance = SearchRepository._internal();

  static const String _recentSearchesKey = 'home_recent_searches';
  static const int _maxRecentSearches = 10;

  final FixKaroStorageService _storage = FixKaroStorageService.instance;

  /// Get all recent searches for the current user (max 10, most recent first)
  List<String> getRecentSearches() {
    try {
      final list = _storage.getJsonList(_recentSearchesKey) ?? [];
      return list
          .map((item) => item['query'] as String? ?? '')
          .where((q) => q.isNotEmpty)
          .toList();
    } catch (e) {
      debugPrint('SearchRepository: Error loading recent searches: $e');
      return [];
    }
  }

  /// Add a search query to recent searches (deduplicates, maintains order)
  Future<void> addRecentSearch(String query) async {
    if (query.trim().isEmpty) return;

    try {
      final queryTrimmed = query.trim();
      final existing = _storage.getJsonList(_recentSearchesKey) ?? [];

      // Remove if already exists (will re-add at top)
      existing.removeWhere((item) => (item['query'] as String?) == queryTrimmed);

      // Add to front with timestamp
      existing.insert(0, {
        'query': queryTrimmed,
        'timestamp': DateTime.now().toIso8601String(),
      });

      // Keep only max recent
      if (existing.length > _maxRecentSearches) {
        existing.removeRange(_maxRecentSearches, existing.length);
      }

      await _storage.setJsonList(_recentSearchesKey, existing);
    } catch (e) {
      debugPrint('SearchRepository: Error adding recent search: $e');
    }
  }

  /// Clear all recent searches
  Future<void> clearRecentSearches() async {
    try {
      await _storage.remove(_recentSearchesKey);
    } catch (e) {
      debugPrint('SearchRepository: Error clearing recent searches: $e');
    }
  }

  /// Remove a specific search from recent
  Future<void> removeRecentSearch(String query) async {
    try {
      final existing = _storage.getJsonList(_recentSearchesKey) ?? [];
      existing.removeWhere((item) => (item['query'] as String?) == query.trim());
      await _storage.setJsonList(_recentSearchesKey, existing);
    } catch (e) {
      debugPrint('SearchRepository: Error removing recent search: $e');
    }
  }
}
