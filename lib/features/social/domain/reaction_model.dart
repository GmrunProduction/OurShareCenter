class ReactionModel {
  final String id;
  final String targetType; // 'post' หรือ 'comment'
  final String targetId;
  final String userId;
  final String emoji;
  final DateTime createdAt;

  const ReactionModel({
    required this.id,
    required this.targetType,
    required this.targetId,
    required this.userId,
    required this.emoji,
    required this.createdAt,
  });

  factory ReactionModel.fromMap(Map<String, dynamic> map) {
    return ReactionModel(
      id: map['id'] as String,
      targetType: map['target_type'] as String,
      targetId: map['target_id'] as String,
      userId: map['user_id'] as String,
      emoji: map['emoji'] as String,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class ReactionSummary {
  final String emoji;
  final int count;
  final bool reactedByMe;

  const ReactionSummary({
    required this.emoji,
    required this.count,
    required this.reactedByMe,
  });

  static List<ReactionSummary> group(
    List<ReactionModel> reactions,
    String? currentUserId,
  ) {
    final counts = <String, int>{};
    final mine = <String>{};

    for (final r in reactions) {
      counts[r.emoji] = (counts[r.emoji] ?? 0) + 1;
      if (currentUserId != null && r.userId == currentUserId) {
        mine.add(r.emoji);
      }
    }

    final result =
        counts.entries
            .map(
              (e) => ReactionSummary(
                emoji: e.key,
                count: e.value,
                reactedByMe: mine.contains(e.key),
              ),
            )
            .toList()
          ..sort((a, b) => b.count.compareTo(a.count));

    return result;
  }
}
