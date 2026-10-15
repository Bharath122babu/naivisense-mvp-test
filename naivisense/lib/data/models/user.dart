class UserModel {
  final String centreStatus;
  final String? centreCode;
  final String? centreReason;
  final bool mustChangePassword;
  final String id;
  final String name;
  final String phone;
  // center_head | therapist | lead_therapist | parent | dietician | clinical_psychologist
  final String role;
  final String? centerId;
  final bool isActive;

  // Additive fields for the Therapist Profile screen — all parsed from
  // the same base User document the backend already returns from
  // /auth/login, /auth/me and /users/me. Optional/defaulted so every
  // existing caller across every role is unaffected.
  final String? email;
  final String? photoUrl;
  final bool isVerified;
  final DateTime? createdAt;

  // Additive, same pattern as above: Manage Enrollments' 30-day Recycle
  // Bin needs to know when (if at all) a therapist/parent was soft
  // deleted, to show a countdown — null for every existing caller since
  // the field is absent on an active user's JSON.
  final DateTime? deletedAt;

  const UserModel({
    this.centreStatus = 'active',
    this.centreCode,
    this.centreReason,
    this.mustChangePassword = false,
    required this.id,
    required this.name,
    required this.phone,
    required this.role,
    this.centerId,
    this.isActive = true,
    this.email,
    this.photoUrl,
    this.isVerified = false,
    this.createdAt,
    this.deletedAt,
  });

  factory UserModel.fromJson(Map<String, dynamic> j) => UserModel(
    centreStatus: j['centreStatus'] as String? ?? 'active',
    centreCode: j['centreCode'] as String?,
    centreReason: j['centreReason'] as String?,
    mustChangePassword: j['must_change_password'] == true,
    id: (j['_id'] ?? j['id']) as String? ?? '',
    name: j['name'] as String? ?? '',
    phone: j['phone'] as String? ?? '',
    role: j['role'] as String? ?? 'parent',
    centerId: j['center_id'] as String?,
    isActive: j['is_active'] as bool? ?? true,
    email: j['email'] as String?,
    photoUrl: (j['photo_url_signed'] ?? j['photo_url']) as String?,
    isVerified: j['is_verified'] as bool? ?? false,
    createdAt: j['created_at'] != null
        ? DateTime.tryParse(j['created_at'].toString())
        : null,
    deletedAt: j['deleted_at'] != null
        ? DateTime.tryParse(j['deleted_at'].toString())
        : null,
  );

  UserModel copyWith({String? name, String? email, String? photoUrl}) {
    return UserModel(
      centreStatus: centreStatus,
      centreCode: centreCode,
      centreReason: centreReason,
      mustChangePassword: mustChangePassword,
      id: id,
      name: name ?? this.name,
      phone: phone,
      role: role,
      centerId: centerId,
      isActive: isActive,
      email: email ?? this.email,
      photoUrl: photoUrl ?? this.photoUrl,
      isVerified: isVerified,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'centreStatus': centreStatus,
    'centreCode': centreCode,
    'centreReason': centreReason,
    'must_change_password': mustChangePassword,
    '_id': id,
    'name': name,
    'phone': phone,
    'role': role,
    'center_id': centerId,
    'is_active': isActive,
    'email': email,
    'photo_url': photoUrl,
    'is_verified': isVerified,
    'created_at': createdAt?.toIso8601String(),
  };
}
