import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../feed/data/post_repository.dart';
import '../domain/reaction_model.dart';

final reactionRepositoryProvider = Provider<ReactionRepository>((ref) {
  return ReactionRepository(ref.watch(supabaseClientProvider));
});

final postReactionsMapProvider =
    FutureProvider<Map<String, List<ReactionModel>>>((ref) async {
      ref.watch(authStateProvider);
      final posts = ref.watch(feedPostsProvider).value;
      if (posts == null || posts.isEmpty) return {};

      final postIds = posts.map((p) => p.id).toList();
      return ref
          .watch(reactionRepositoryProvider)
          .fetchReactionsMap(targetType: 'post', targetIds: postIds);
    });

/// ดึง Emoji Reaction ของโพสต์เดียวสำหรับหน้า Fullview_media (/post/:id)
final singlePostReactionsProvider = FutureProvider.autoDispose
    .family<List<ReactionModel>, String>((ref, postId) async {
      final map = await ref
          .watch(reactionRepositoryProvider)
          .fetchReactionsMap(targetType: 'post', targetIds: [postId]);
      return map[postId] ?? const [];
    });

/// ดักฟังการเปลี่ยนแปลง Emoji ของโพสต์ที่กำลังเปิดดูใน Fullview แบบ Realtime
final singlePostReactionsRealtimeProvider = Provider.autoDispose
    .family<void, String>((ref, postId) {
      final client = ref.watch(supabaseClientProvider);
      Timer? debounce;

      final channel = client
          .channel('post-reactions-$postId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'reactions',
            callback: (_) {
              debounce?.cancel();
              debounce = Timer(const Duration(milliseconds: 200), () {
                ref.invalidate(singlePostReactionsProvider(postId));
              });
            },
          )
          .subscribe();

      ref.onDispose(() {
        debounce?.cancel();
        client.removeChannel(channel);
      });
    });

final reactionsRealtimeProvider = Provider<void>((ref) {
  final client = ref.watch(supabaseClientProvider);
  Timer? debounce;

  void scheduleRefresh() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 250), () {
      ref.invalidate(postReactionsMapProvider);
    });
  }

  final channel = client
      .channel('reactions-realtime')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'reactions',
        callback: (_) => scheduleRefresh(),
      )
      .subscribe();

  ref.onDispose(() {
    debounce?.cancel();
    client.removeChannel(channel);
  });
});

class ReactionRepository {
  final SupabaseClient _client;

  ReactionRepository(this._client);

  Future<Map<String, List<ReactionModel>>> fetchReactionsMap({
    required String targetType,
    required List<String> targetIds,
  }) async {
    if (targetIds.isEmpty) return {};

    final data = await _client
        .from('reactions')
        .select()
        .eq('target_type', targetType)
        .inFilter('target_id', targetIds);

    final map = <String, List<ReactionModel>>{};
    for (final row in (data as List)) {
      final reaction = ReactionModel.fromMap(row as Map<String, dynamic>);
      map.putIfAbsent(reaction.targetId, () => []).add(reaction);
    }
    return map;
  }

  Future<void> toggleReaction({
    required String targetType,
    required String targetId,
    required String emoji,
    required bool currentlyReacted,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) return;

    if (currentlyReacted) {
      await _client
          .from('reactions')
          .delete()
          .eq('target_type', targetType)
          .eq('target_id', targetId)
          .eq('user_id', user.id)
          .eq('emoji', emoji);
    } else {
      try {
        await _client.from('reactions').insert({
          'target_type': targetType,
          'target_id': targetId,
          'user_id': user.id,
          'emoji': emoji,
        });
      } on PostgrestException catch (e) {
        if (e.code != '23505') rethrow;
      }
    }
  }
}
