class ChatMessageModel {
  final String id;
  final String threadId;
  final String role; // user | assistant
  final String content;
  final DateTime createdAt;
  final String? model;
  final String? childName;
  final String? childId;
  final String? notice;
  final List<String> contextSources;

  const ChatMessageModel({
    required this.id,
    required this.threadId,
    required this.role,
    required this.content,
    required this.createdAt,
    this.model,
    this.childName,
    this.childId,
    this.notice,
    this.contextSources = const [],
  });

  bool get isUser => role == 'user';
  bool get isAssistant => role == 'assistant';

  factory ChatMessageModel.fromJson(Map<String, dynamic> j) => ChatMessageModel(
    id: j['_id'] as String? ?? '',
    threadId: j['thread_id'] as String? ?? '',
    role: j['role'] as String? ?? 'user',
    content: j['content'] as String? ?? '',
    createdAt:
        DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
    model: j['model'] as String?,
    childName: j['child_name'] as String?,
    childId: j['child_id'] as String?,
    notice: j['notice'] as String?,
    contextSources: (j['context_sources'] as List? ?? [])
        .whereType<Map>()
        .map((s) => '${s['label']}: ${s['title']}')
        .toList(),
  );
}

class ChatThreadModel {
  final String id;
  final String parentId;
  final String? childId;
  final String? childName;
  final String? title;
  final bool isActive;
  final DateTime createdAt;

  const ChatThreadModel({
    required this.id,
    required this.parentId,
    this.childId,
    this.childName,
    this.title,
    required this.isActive,
    required this.createdAt,
  });

  factory ChatThreadModel.fromJson(Map<String, dynamic> j) => ChatThreadModel(
    id: j['_id'] as String? ?? '',
    parentId: j['parent_id'] as String? ?? '',
    childId: j['child_id'] as String?,
    childName: j['child_name'] as String?,
    title: j['title'] as String?,
    isActive: j['is_active'] as bool? ?? true,
    createdAt:
        DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
  );
}
