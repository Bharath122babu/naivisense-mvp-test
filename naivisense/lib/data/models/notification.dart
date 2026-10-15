/// Maps `NotificationModel` (`backend/src/models/notification.model.ts`)
/// exactly — confirmed by direct schema read, not assumed. Only the 5 real
/// fields (`user_id`, `type`, `title`, `body`, `read`) plus the optional
/// `data` map and Mongoose timestamps. No priority, sender name, or
/// expiry field exists on the backend record.
class NotificationModel {
  final String id;
  final String userId;
  final String type; // session_reminder | alert_raised | plan_updated | review_published | general
  final String title;
  final String body;
  final bool read;
  final Map<String, dynamic>? data;
  final DateTime createdAt;

  const NotificationModel({
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    required this.body,
    required this.read,
    this.data,
    required this.createdAt,
  });

  String get typeLabel => switch (type) {
    'session_reminder' => 'Session Reminder',
    'alert_raised' => 'Alert Raised',
    'plan_updated' => 'Plan Updated',
    'review_published' => 'Review Published',
    _ => 'General',
  };

  factory NotificationModel.fromJson(Map<String, dynamic> j) => NotificationModel(
        id: j['_id'] as String? ?? '',
        userId: j['user_id'] as String? ?? '',
        type: j['type'] as String? ?? 'general',
        title: j['title'] as String? ?? '',
        body: j['body'] as String? ?? '',
        read: j['read'] as bool? ?? false,
        data: j['data'] as Map<String, dynamic>?,
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
      );
}
