class AiDraftModel {
  final String id;
  final String childId;
  final String generatedBy;

  final String type;
  final String status;

  final String content;

  // AI-generated structured JSON.
  //
  // For home_plan this contains:
  // title
  // description
  // general_guidelines
  // tasks
  // dos
  // donts
  // caregiver_instructions
  // safety
  // notes
  final Map<String, dynamic>? structuredContent;

  final String modelUsed;

  final String? approvedBy;
  final DateTime? approvedAt;

  final DateTime createdAt;

  const AiDraftModel({
    required this.id,
    required this.childId,
    required this.generatedBy,
    required this.type,
    required this.status,
    required this.content,
    this.structuredContent,
    required this.modelUsed,
    this.approvedBy,
    this.approvedAt,
    required this.createdAt,
  });

  bool get isPending => status == 'pending';

  bool get isApproved => status == 'approved';

  String get typeLabel => switch (type) {
    'therapy_plan' => 'Therapy Plan',
    'home_plan' => 'Home Plan',
    'home_plan_summary' => 'Home Support Summary',
    'diet_summary' => 'Diet Summary',
    'reinforcement_activities' => 'Reinforcement Activities',
    'insights' => 'Insights',
    _ => type,
  };

  factory AiDraftModel.fromJson(Map<String, dynamic> j) {
    return AiDraftModel(
      id: j['_id'] as String? ?? '',

      childId: j['child_id'] is Map
          ? ((j['child_id'] as Map)['_id'] as String? ?? '')
          : (j['child_id'] as String? ?? ''),

      generatedBy: j['generated_by'] as String? ?? '',

      type: j['type'] as String? ?? '',

      status: j['status'] as String? ?? 'pending',

      content: j['content'] as String? ?? '',

      // -------------------------------------------------------
      // STRUCTURED CONTENT
      // -------------------------------------------------------
      structuredContent:
          j['structured_content'] != null && j['structured_content'] is Map
          ? {
              ...Map<String, dynamic>.from(j['structured_content'] as Map),
              'updated_at': j['updated_at'],
            }
          : null,

      modelUsed: j['model_used'] as String? ?? '',

      approvedBy: j['approved_by'] is Map
          ? (j['approved_by'] as Map)['_id'] as String?
          : j['approved_by'] as String?,

      approvedAt: j['approved_at'] != null
          ? DateTime.tryParse(j['approved_at'].toString())
          : null,

      createdAt:
          DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
