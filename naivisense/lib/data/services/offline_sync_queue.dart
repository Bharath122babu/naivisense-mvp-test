import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';
import 'socket_service.dart';
import 'storage_service.dart';

class QueuedLogItem {
  final String id;
  final String type; // 'home_task' or 'meal'
  final String actorId;
  final String childId;
  final String planId;
  final String itemId; // taskId or mealId
  final String idempotencyKey;
  final String logDate;
  final String note;
  final int timestamp;

  const QueuedLogItem({
    required this.id,
    required this.type,
    required this.actorId,
    required this.childId,
    required this.planId,
    required this.itemId,
    required this.idempotencyKey,
    required this.logDate,
    required this.note,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'actor_id': actorId,
        'child_id': childId,
        'plan_id': planId,
        'item_id': itemId,
        'idempotency_key': idempotencyKey,
        'log_date': logDate,
        'note': note,
        'timestamp': timestamp,
      };

  factory QueuedLogItem.fromJson(Map<String, dynamic> j) => QueuedLogItem(
        id: j['id'] as String,
        type: j['type'] as String,
        actorId: j['actor_id'] as String,
        childId: j['child_id'] as String,
        planId: j['plan_id'] as String,
        itemId: j['item_id'] as String,
        idempotencyKey: j['idempotency_key'] as String,
        logDate: j['log_date'] as String? ?? '',
        note: j['note'] as String? ?? 'Completed',
        timestamp: (j['timestamp'] as num?)?.toInt() ?? 0,
      );
}

class OfflineSyncQueue {
  OfflineSyncQueue._();
  static final OfflineSyncQueue instance = OfflineSyncQueue._();

  static const String _queueKey = 'ns_offline_sync_queue';
  bool _isReplaying = false;

  void init(ApiService api) {
    SocketService.instance.onConnectionRestored(() {
      unawaited(replayPending(api));
    });
  }

  static String generateIdempotencyKey({
    required String childId,
    required String itemId,
    required String logDate,
  }) {
    return sha256
        .convert(utf8.encode('$childId:$itemId:$logDate'))
        .toString()
        .substring(0, 32);
  }

  Future<void> enqueueHomeTask({
    required String childId,
    required String planId,
    required String taskId,
    required String logDate,
    String note = 'Completed',
  }) async {
    final actorId = await StorageService.instance.getUserId() ?? 'anonymous';
    final key = generateIdempotencyKey(
      childId: childId,
      itemId: taskId,
      logDate: logDate,
    );
    final item = QueuedLogItem(
      id: 'task_${DateTime.now().millisecondsSinceEpoch}_$taskId',
      type: 'home_task',
      actorId: actorId,
      childId: childId,
      planId: planId,
      itemId: taskId,
      idempotencyKey: key,
      logDate: logDate,
      note: note,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );
    await _addItem(item);
  }

  Future<void> enqueueMeal({
    required String childId,
    required String planId,
    required String mealId,
    required String logDate,
    String note = 'Completed',
  }) async {
    final actorId = await StorageService.instance.getUserId() ?? 'anonymous';
    final key = generateIdempotencyKey(
      childId: childId,
      itemId: mealId,
      logDate: logDate,
    );
    final item = QueuedLogItem(
      id: 'meal_${DateTime.now().millisecondsSinceEpoch}_$mealId',
      type: 'meal',
      actorId: actorId,
      childId: childId,
      planId: planId,
      itemId: mealId,
      idempotencyKey: key,
      logDate: logDate,
      note: note,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );
    await _addItem(item);
  }

  Future<void> _addItem(QueuedLogItem item) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_queueKey) ?? <String>[];
    raw.add(jsonEncode(item.toJson()));
    await prefs.setStringList(_queueKey, raw);
  }

  Future<List<QueuedLogItem>> getPending() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_queueKey) ?? <String>[];
    final items = <QueuedLogItem>[];
    for (final s in raw) {
      try {
        final j = jsonDecode(s) as Map<String, dynamic>;
        items.add(QueuedLogItem.fromJson(j));
      } catch (_) {}
    }
    return items;
  }

  Future<int> getPendingCount() async {
    final items = await getPending();
    return items.length;
  }

  Future<int> replayPending(ApiService api) async {
    if (_isReplaying) return 0;
    _isReplaying = true;
    var synced = 0;
    try {
      final items = await getPending();
      if (items.isEmpty) return 0;

      final remaining = <QueuedLogItem>[];

      for (final item in items) {
        try {
          if (item.type == 'home_task') {
            final form = FormData.fromMap({'note': item.note});
            await api.postForm(
              '/home-plans/${item.planId}/tasks/${item.itemId}/log',
              form,
            );
            synced++;
          } else if (item.type == 'meal') {
            await api.post(
              '/diet-plans/${item.planId}/meals/${item.itemId}/log',
              data: {
                'notes': item.note,
                'status': 'completed',
                if (item.logDate.isNotEmpty) 'log_date': item.logDate,
              },
            );
            synced++;
          }
        } on DioException catch (e) {
          // If status code is 4xx (client error), discard to avoid clogging queue
          if (e.response != null && e.response!.statusCode! >= 400 && e.response!.statusCode! < 500) {
            continue; // Dropped invalid payload
          }
          // Server error or still offline: keep remaining
          remaining.add(item);
        } catch (_) {
          remaining.add(item);
        }
      }

      final prefs = await SharedPreferences.getInstance();
      if (remaining.isEmpty) {
        await prefs.remove(_queueKey);
      } else {
        await prefs.setStringList(
          _queueKey,
          remaining.map((i) => jsonEncode(i.toJson())).toList(),
        );
      }
    } finally {
      _isReplaying = false;
    }
    return synced;
  }

  Future<void> clearQueue() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_queueKey);
  }
}
