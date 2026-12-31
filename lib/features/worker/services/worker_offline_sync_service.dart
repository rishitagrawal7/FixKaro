import '../../../core/services/localization_service.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/user_message.dart';
import '../../../core/services/storage_service.dart';
import '../data/worker_repository.dart';
import 'worker_connectivity_service.dart';

enum WorkerSyncState {
  synced,
  pendingSync,
  failed,
}

class WorkerQueuedAction {
  final String id;
  final String idempotencyKey;
  final String actionType; // 'UPDATE_JOB_STATUS', 'CREATE_EXPENSE', 'ATTACH_PROOF', 'UPDATE_CHECKLIST'
  final String targetId; // e.g. bookingId
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  WorkerSyncState syncStatus;
  int retryCount;
  DateTime? nextRetryAt;
  String? errorMessage;

  /// The server answered with a refusal (4xx) in this pass, not a network or server error
  bool refusedByServer = false;

  WorkerQueuedAction({
    required this.id,
    String? idempotencyKey,
    required this.actionType,
    required this.targetId,
    required this.payload,
    required this.createdAt,
    this.syncStatus = WorkerSyncState.pendingSync,
    this.retryCount = 0,
    this.nextRetryAt,
    this.errorMessage,
  }) : idempotencyKey = idempotencyKey ?? 'idem_$id';

  Map<String, dynamic> toJson() => {
    'id': id,
    'idempotencyKey': idempotencyKey,
    'actionType': actionType,
    'targetId': targetId,
    'payload': payload,
    'createdAt': createdAt.toIso8601String(),
    'syncStatus': syncStatus.name,
    'retryCount': retryCount,
    'nextRetryAt': nextRetryAt?.toIso8601String(),
    'errorMessage': errorMessage,
  };

  factory WorkerQueuedAction.fromJson(Map<String, dynamic> json) => WorkerQueuedAction(
    id: json['id'] as String,
    idempotencyKey: json['idempotencyKey'] as String?,
    actionType: json['actionType'] as String,
    targetId: json['targetId'] as String,
    payload: Map<String, dynamic>.from(json['payload'] as Map),
    createdAt: DateTime.parse(json['createdAt'] as String),
    syncStatus: WorkerSyncState.values.firstWhere(
      (s) => s.name == json['syncStatus'],
      orElse: () => WorkerSyncState.pendingSync,
    ),
    retryCount: (json['retryCount'] as num?)?.toInt() ?? 0,
    nextRetryAt: json['nextRetryAt'] != null ? DateTime.tryParse(json['nextRetryAt'] as String) : null,
    errorMessage: json['errorMessage'] as String?,
  );
}

class WorkerOfflineSyncService {
  WorkerOfflineSyncService._() {
    _loadQueue();
    // Auto-listen to connectivity changes
    WorkerConnectivityService.instance.isOnlineNotifier.addListener(() {
      if (WorkerConnectivityService.instance.isOnlineNotifier.value) {
        processQueue();
      }
    });
  }

  static final WorkerOfflineSyncService instance = WorkerOfflineSyncService._();

  static const String _storageKey = 'worker_offline_sync_queue_v1';
  static const String _cipherKeyName = 'worker_offline_cipher_key_v1';
  final FixKaroStorageService _storage = FixKaroStorageService.instance;

  Future<List<int>> _getOrCreateKey() async {
    final existing = await _storage.getSecureValue(_cipherKeyName);
    if (existing != null && existing.isNotEmpty) {
      return base64Decode(existing);
    }
    final rnd = Random.secure();
    final key = List<int>.generate(32, (_) => rnd.nextInt(256));
    await _storage.setSecureValue(_cipherKeyName, base64Encode(key));
    return key;
  }

  String _xorWithKey(List<int> data, List<int> key) {
    final out = Uint8List(data.length);
    for (var i = 0; i < data.length; i++) {
      out[i] = data[i] ^ key[i % key.length];
    }
    return base64Encode(out);
  }

  List<int> _unxorWithKey(String encoded, List<int> key) {
    final raw = base64Decode(encoded);
    final out = Uint8List(raw.length);
    for (var i = 0; i < raw.length; i++) {
      out[i] = raw[i] ^ key[i % key.length];
    }
    return out;
  }

  Map<String, dynamic> _minimizePayload(Map<String, dynamic> payload) {
    final sanitized = Map<String, dynamic>.from(payload);
    sanitized.remove('customerPhone');
    sanitized.remove('clientPhone');
    sanitized.remove('fullAddress');
    sanitized.remove('houseFlat');
    return sanitized;
  }

  Future<void> purgeAll() async {
    queueNotifier.value = [];
    await _storage.remove(_storageKey);
    await _storage.removeSecureValue(_cipherKeyName);
  }

  final ValueNotifier<List<WorkerQueuedAction>> queueNotifier =
      ValueNotifier<List<WorkerQueuedAction>>([]);

  bool _isSyncing = false;

  int get pendingCount => queueNotifier.value
      .where((a) => a.syncStatus == WorkerSyncState.pendingSync)
      .length;

  bool get hasPending => pendingCount > 0;

  WorkerSyncState getSyncStateForTask(String taskId) {
    final actions = queueNotifier.value.where((a) => a.targetId == taskId).toList();
    if (actions.isEmpty) return WorkerSyncState.synced;
    if (actions.any((a) => a.syncStatus == WorkerSyncState.failed)) {
      return WorkerSyncState.failed;
    }
    if (actions.any((a) => a.syncStatus == WorkerSyncState.pendingSync)) {
      return WorkerSyncState.pendingSync;
    }
    return WorkerSyncState.synced;
  }

  String? getFailureMessageForTask(String taskId) {
    final failed = queueNotifier.value.firstWhere(
      (a) => a.targetId == taskId && a.syncStatus == WorkerSyncState.failed,
      orElse: () => WorkerQueuedAction(
        id: '',
        actionType: '',
        targetId: '',
        payload: {},
        createdAt: DateTime.now(),
      ),
    );
    return failed.errorMessage;
  }

  Future<void> _loadQueue() async {
    try {
      final rawStr = _storage.getString(_storageKey);
      if (rawStr != null && rawStr.isNotEmpty) {
        final key = await _getOrCreateKey();
        final decodedJson = utf8.decode(_unxorWithKey(rawStr, key));
        final list = jsonDecode(decodedJson) as List<dynamic>;
        queueNotifier.value = list
            .map((item) => WorkerQueuedAction.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList();
        return;
      }
      final legacyList = _storage.getJsonList(_storageKey);
      if (legacyList != null) {
        queueNotifier.value = legacyList
            .map((item) => WorkerQueuedAction.fromJson(Map<String, dynamic>.from(item as Map)))
            .toList();
      }
    } catch (e) {
      debugPrint('[WorkerOfflineSync] Error loading queue: $e');
    }
  }

  Future<void> _persistQueue() async {
    try {
      final jsonList = queueNotifier.value.map((a) => a.toJson()).toList();
      final encoded = jsonEncode(jsonList);
      final key = await _getOrCreateKey();
      final cipher = _xorWithKey(utf8.encode(encoded), key);
      await _storage.setString(_storageKey, cipher);
    } catch (e) {
      debugPrint('[WorkerOfflineSync] Error saving queue: $e');
    }
  }

  /// Forgets queued actions of one type: a newer one has already reached the server.
  Future<void> dropQueued(String actionType) async {
    final kept = queueNotifier.value.where((a) => a.actionType != actionType).toList();
    if (kept.length == queueNotifier.value.length) return;
    queueNotifier.value = kept;
    await _persistQueue();
  }

  Future<WorkerQueuedAction> enqueueAction({
    required String actionType,
    required String targetId,
    required Map<String, dynamic> payload,
  }) async {
    final safePayload = _minimizePayload(payload);
    final current = List<WorkerQueuedAction>.from(queueNotifier.value);

    // Guard: Deduplicate pending action if identical actionType and targetId is already queued
    final existingIndex = current.indexWhere(
      (a) => a.actionType == actionType && a.targetId == targetId && a.syncStatus == WorkerSyncState.pendingSync,
    );

    if (existingIndex >= 0) {
      final existing = current[existingIndex];
      final updated = WorkerQueuedAction(
        id: existing.id,
        actionType: actionType,
        targetId: targetId,
        payload: safePayload,
        createdAt: DateTime.now(),
        syncStatus: WorkerSyncState.pendingSync,
        retryCount: existing.retryCount,
      );
      current[existingIndex] = updated;
      queueNotifier.value = current;
      await _persistQueue();

      if (WorkerConnectivityService.instance.isOnlineNotifier.value) {
        unawaited(processQueue());
      }
      return updated;
    }

    final action = WorkerQueuedAction(
      id: 'sync_${DateTime.now().millisecondsSinceEpoch}_${targetId.hashCode.abs()}',
      actionType: actionType,
      targetId: targetId,
      payload: safePayload,
      createdAt: DateTime.now(),
      syncStatus: WorkerSyncState.pendingSync,
    );

    current.add(action);
    queueNotifier.value = current;
    await _persistQueue();

    // Trigger process attempt if online
    if (WorkerConnectivityService.instance.isOnlineNotifier.value) {
      unawaited(processQueue());
    }

    return action;
  }

  static Duration backoffDurationForRetry(int retryCount) {
    final seconds = (1 << retryCount.clamp(0, 6)).clamp(1, 60);
    return Duration(seconds: seconds);
  }

  Future<void> processQueue({bool ignoreBackoff = false}) async {
    if (_isSyncing) return;
    if (!WorkerConnectivityService.instance.isOnlineNotifier.value) return;

    final now = DateTime.now();
    final pending = queueNotifier.value
        .where((a) =>
            a.syncStatus == WorkerSyncState.pendingSync &&
            (ignoreBackoff || a.nextRetryAt == null || !a.nextRetryAt!.isAfter(now)))
        .toList();

    if (pending.isEmpty) return;

    _isSyncing = true;
    debugPrint('[WorkerOfflineSync] Processing ${pending.length} pending offline actions...');

    try {
      for (final action in pending) {
        final oldVerification = action.actionType == 'UPDATE_JOB_STATUS' &&
            (action.payload.containsKey('startJobOtp') ||
                action.payload.containsKey('completionPin'));
        if (action.actionType == 'UPDATE_AVAILABILITY' || oldVerification) {
          // Current availability and job codes need an active request. Never
          // replay a choice or code previously queued by an older app.
          action.syncStatus = WorkerSyncState.synced;
          continue;
        }
        try {
          action.retryCount++;
          final success = await _executeAction(action);
          if (success) {
            action.syncStatus = WorkerSyncState.synced;
            action.nextRetryAt = null;
            action.errorMessage = null;
          }
        } on ApiException catch (e) {
          if (e.statusCode == 0 || e.statusCode == 408) {
            final delay = backoffDurationForRetry(action.retryCount);
            action.nextRetryAt = DateTime.now().add(delay);
            debugPrint('[WorkerOfflineSync] Network error on action ${action.id}, backoff ${delay.inSeconds}s: ${e.message}');
            break; // the others stay queued, untouched, and go out on the next pass
          } else if (e.statusCode == 409 || e.statusCode == 422) {
            action.syncStatus = WorkerSyncState.failed;
            action.refusedByServer = true;
            action.errorMessage = tr('worker.sync.conflict', {'message': e.message});
            debugPrint('[WorkerOfflineSync] Conflict for action ${action.id}: ${e.message}');
          } else {
            action.syncStatus = WorkerSyncState.failed;
            // 4xx: the server said no. A 5xx may have saved it anyway: no rollback, the next refresh decides
            action.refusedByServer = e.statusCode >= 400 && e.statusCode < 500;
            action.errorMessage = userMessage(e); // never the server's own text
            debugPrint('[WorkerOfflineSync] Fatal rejection for action ${action.id}: ${e.message}');
          }
        } catch (e) {
          action.syncStatus = WorkerSyncState.failed;
          action.errorMessage = userMessage(e);
          debugPrint('[WorkerOfflineSync] Action ${action.id} failed: $e');
        }
      }

      // PJ-16: a status change the server refused (e.g. a complete without the right PIN) must not stay
      // shown as done and credited: put the job back as the server has it
      for (final a in pending) {
        if (a.syncStatus == WorkerSyncState.failed && a.actionType == 'UPDATE_JOB_STATUS' && a.refusedByServer) {
          unawaited(onStatusRefused(a.targetId, a.payload['status']?.toString() ?? ''));
        }
      }

      // Take the queue as it is NOW: anything added, or replaced with a newer version of the same action,
      // while this pass was running is kept. Only the exact actions this pass finished are removed.
      final finished = {for (final a in pending) if (a.syncStatus == WorkerSyncState.synced) a};
      queueNotifier.value = queueNotifier.value.where((a) => !finished.contains(a)).toList();
      await _persistQueue();
    } finally {
      // Whatever went wrong above, the next pass must be able to run
      _isSyncing = false;
    }
    // Something was added or replaced while this pass ran (its own enqueue found the pass busy and returned):
    // send it now instead of leaving it until the next connectivity change
    final late = queueNotifier.value.any((a) => a.syncStatus == WorkerSyncState.pendingSync && !pending.contains(a));
    if (late && WorkerConnectivityService.instance.isOnlineNotifier.value) unawaited(processQueue());
  }

  Future<bool> Function(WorkerQueuedAction action)? testActionExecutor;

  /// Runs when the server refused a queued job status change. Tests may replace it.
  Future<void> Function(String taskId, String status) onStatusRefused =
      (taskId, status) => WorkerRepository.instance.revertRefusedStatus(taskId, status);

  Future<bool> _executeAction(WorkerQueuedAction action) async {
    if (testActionExecutor != null) {
      return testActionExecutor!(action);
    }
    final repo = WorkerRepository.instance;

    switch (action.actionType) {
      case 'UPDATE_JOB_STATUS':
        final status = action.payload['status'] as String;
        final startOtp = action.payload['startJobOtp'] as String?;
        await repo.api.updateJobStatus(
          action.targetId,
          status,
          startJobOtp: startOtp,
          completionPin: action.payload['completionPin'] as String?,
        );
        return true;

      case 'CREATE_EXPENSE':
        final amountPaise = action.payload['amountPaise'] as int;
        final desc = action.payload['description'] as String;
        final cat = action.payload['category'] as String?;
        await repo.api.createJobExpense(
          action.targetId,
          amountPaise: amountPaise,
          description: desc,
          category: cat,
        );
        return true;

      case 'ATTACH_PROOF':
        final fileUrl = action.payload['fileUrl'] as String;
        final proofType = action.payload['proofType'] as String?;
        await repo.api.attachJobProof(
          action.targetId,
          fileUrl: fileUrl,
          proofType: proofType,
        );
        return true;

      case 'UPDATE_CHECKLIST':
        final itemId = action.payload['itemId'] as String;
        final completed = action.payload['completed'] as bool;
        await repo.api.updateJobChecklistItem(
          action.targetId,
          itemId,
          completed: completed,
        );
        return true;

      case 'TRIGGER_SOS':
        // An SOS queued by an older app version is dropped, never sent: nobody would receive it, and
        // sending it hours later would be misleading. In an emergency the app offers Call 112 instead.
        return true;

      case 'WORKER_ARRIVED':
        await repo.api.arriveAtJob(
          action.targetId,
          latitude: (action.payload['latitude'] as num?)?.toDouble(),
          longitude: (action.payload['longitude'] as num?)?.toDouble(),
          manualOverride: action.payload['manualOverride'] as bool?,
          isMockLocation: action.payload['isMockLocation'] as bool?,
          accuracyMeters: (action.payload['accuracyMeters'] as num?)?.toDouble(),
        );
        return true;

      default:
        debugPrint('[WorkerOfflineSync] Unknown action type: ${action.actionType}');
        return true;
    }
  }

  void clearFailedAction(String actionId) {
    queueNotifier.value = queueNotifier.value.where((a) => a.id != actionId).toList();
    _persistQueue();
  }

  void retryFailedAction(String actionId) {
    for (final a in queueNotifier.value) {
      if (a.id == actionId) {
        a.syncStatus = WorkerSyncState.pendingSync;
        a.errorMessage = null;
      }
    }
    queueNotifier.value = List.from(queueNotifier.value);
    _persistQueue();
    processQueue();
  }
}
