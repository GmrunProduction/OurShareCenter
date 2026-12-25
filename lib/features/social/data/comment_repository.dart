import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/storage/b2_storage_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../feed/data/post_repository.dart';
import '../domain/comment_model.dart';
import '../domain/reaction_model.dart';
import 'reaction_repository.dart';

final commentRepositoryProvider = Provider<CommentRepository>((ref) {
  return CommentRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(b2StorageServiceProvider),
  );
});

final commentCountsMapProvider = FutureProvider<Map<String, int>>((ref) async {
  ref.watch(authStateProvider);
  final posts = ref.watch(feedPostsProvider).value;
  if (posts == null || posts.isEmpty) return {};

  final postIds = posts.map((p) => p.id).toList();
  return ref.watch(commentRepositoryProvider).fetchCommentCounts(postIds);
});

final commentCountsRealtimeProvider = Provider<void>((ref) {
  final client = ref.watch(supabaseClientProvider);
  Timer? debounce;

  void scheduleRefresh() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 300), () {
      ref.invalidate(commentCountsMapProvider);
    });
  }

  final channel = client
      .channel('comment-counts-realtime')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'comments',
        callback: (_) => scheduleRefresh(),
      )
      .subscribe();

  ref.onDispose(() {
    debounce?.cancel();
    client.removeChannel(channel);
  });
});

final commentsForPostProvider = FutureProvider.autoDispose
    .family<List<CommentModel>, String>((ref, postId) async {
      return ref.watch(commentRepositoryProvider).fetchComments(postId);
    });

final commentReactionsMapProvider = FutureProvider.autoDispose
    .family<Map<String, List<ReactionModel>>, String>((ref, postId) async {
      final comments = ref.watch(commentsForPostProvider(postId)).value;
      if (comments == null || comments.isEmpty) return {};

      final commentIds = comments.map((c) => c.id).toList();
      return ref
          .watch(reactionRepositoryProvider)
          .fetchReactionsMap(targetType: 'comment', targetIds: commentIds);
    });

final commentsSheetRealtimeProvider = Provider.autoDispose.family<void, String>(
  (ref, postId) {
    final client = ref.watch(supabaseClientProvider);
    Timer? debounceComments;
    Timer? debounceReactions;

    final channel = client
        .channel('comments-sheet-$postId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'comments',
          callback: (_) {
            debounceComments?.cancel();
            debounceComments = Timer(const Duration(milliseconds: 200), () {
              ref.invalidate(commentsForPostProvider(postId));
              ref.invalidate(commentCountsMapProvider);
            });
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'reactions',
          callback: (_) {
            debounceReactions?.cancel();
            debounceReactions = Timer(const Duration(milliseconds: 200), () {
              ref.invalidate(commentReactionsMapProvider(postId));
            });
          },
        )
        .subscribe();

    ref.onDispose(() {
      debounceComments?.cancel();
      debounceReactions?.cancel();
      client.removeChannel(channel);
    });
  },
);

class CommentRepository {
  final SupabaseClient _client;
  final B2StorageService _b2;

  CommentRepository(this._client, this._b2);

  Future<Map<String, int>> fetchCommentCounts(List<String> postIds) async {
    if (postIds.isEmpty) return {};

    final data = await _client
        .from('comments')
        .select('post_id')
        .inFilter('post_id', postIds);

    final counts = <String, int>{};
    for (final row in (data as List)) {
      final postId = (row as Map<String, dynamic>)['post_id'] as String;
      counts[postId] = (counts[postId] ?? 0) + 1;
    }
    return counts;
  }

  Future<List<CommentModel>> fetchComments(String postId) async {
    final data = await _client
        .from('comments')
        .select('*, profiles(display_name, avatar_url)')
        .eq('post_id', postId)
        .order('created_at', ascending: true);

    final rows = data as List;
    final avatarRefs = rows
        .map(
          (r) =>
              ((r as Map<String, dynamic>)['profiles']
                      as Map<String, dynamic>?)?['avatar_url']
                  as String?,
        )
        .toList();
    final resolvedMap = await _b2.resolveUrls(avatarRefs);

    return rows.map((raw) {
      final row = Map<String, dynamic>.from(raw as Map<String, dynamic>);
      if (row['profiles'] is Map) {
        final profile = Map<String, dynamic>.from(
          row['profiles'] as Map<String, dynamic>,
        );
        final rawAvatar = profile['avatar_url'] as String?;
        if (rawAvatar != null && resolvedMap.containsKey(rawAvatar)) {
          profile['avatar_url'] = resolvedMap[rawAvatar];
        }
        row['profiles'] = profile;
      }
      return CommentModel.fromMap(row);
    }).toList();
  }

  Future<void> addComment({
    required String postId,
    required String content,
    String? replyToId,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('ยังไม่ได้เข้าสู่ระบบ');

    final trimmed = content.trim();
    if (trimmed.isEmpty) return;

    await _client.from('comments').insert({
      'post_id': postId,
      'author_id': user.id,
      'content': trimmed,
      'reply_to_id': replyToId,
    });
  }

  Future<void> deleteComment(String commentId) async {
    await _client.from('comments').delete().eq('id', commentId);
  }
}
