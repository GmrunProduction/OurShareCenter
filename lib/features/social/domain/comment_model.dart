class CommentModel {
  final String id;
  final String postId;
  final String authorId;
  final String authorName;
  final String? authorAvatarUrl;
  final String content;
  final String? replyToId;
  final DateTime createdAt;

  const CommentModel({
    required this.id,
    required this.postId,
    required this.authorId,
    required this.authorName,
    this.authorAvatarUrl,
    required this.content,
    this.replyToId,
    required this.createdAt,
  });

  factory CommentModel.fromMap(Map<String, dynamic> map) {
    final profileMap = map['profiles'] as Map<String, dynamic>?;
    return CommentModel(
      id: map['id'] as String,
      postId: map['post_id'] as String,
      authorId: map['author_id'] as String,
      authorName: (profileMap?['display_name'] as String?) ?? 'สมาชิก',
      authorAvatarUrl: profileMap?['avatar_url'] as String?,
      content: map['content'] as String,
      replyToId: map['reply_to_id'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
