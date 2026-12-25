class ProfileModel {
  final String id;
  final String displayName;
  final String? avatarUrl;
  final String? bio;
  final String role;
  final DateTime createdAt;

  const ProfileModel({
    required this.id,
    required this.displayName,
    this.avatarUrl,
    this.bio,
    required this.role,
    required this.createdAt,
  });

  bool get isAdmin => role == 'admin';

  factory ProfileModel.fromMap(Map<String, dynamic> map) {
    return ProfileModel(
      id: map['id'] as String,
      displayName: map['display_name'] as String,
      avatarUrl: map['avatar_url'] as String?,
      bio: map['bio'] as String?,
      role: (map['role'] as String?) ?? 'member',
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
