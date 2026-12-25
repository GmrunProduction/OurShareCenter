import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';

import '../../../core/navigation/app_nav_provider.dart';
import '../../social/data/comment_repository.dart';
import '../../social/data/reaction_repository.dart';
import '../data/post_repository.dart';
import '../domain/post_model.dart';
import 'media_grid_card.dart';
import 'upload_popup.dart';

class FeedScreen extends ConsumerWidget {
  const FeedScreen({super.key});

  List<PostModel> _filterByTab(List<PostModel> posts, AppNavTab tab) {
    return switch (tab) {
      AppNavTab.home => posts,
      AppNavTab.image =>
        posts.where((p) => p.attachments.any((a) => a.isImage)).toList(),
      AppNavTab.document =>
        posts
            .where((p) => p.attachments.any((a) => !a.isImage && !a.isVideo))
            .toList(),
      AppNavTab.video =>
        posts.where((p) => p.attachments.any((a) => a.isVideo)).toList(),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeTab = ref.watch(appNavTabProvider);
    final postsAsync = ref.watch(feedPostsProvider);

    ref.watch(feedRealtimeProvider);
    ref.watch(reactionsRealtimeProvider);
    ref.watch(commentCountsRealtimeProvider);

    void refreshAll() {
      ref.invalidate(feedPostsProvider);
      ref.invalidate(postReactionsMapProvider);
      ref.invalidate(commentCountsMapProvider);
    }

    return Scaffold(
      body: postsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('โหลดข้อมูลไม่สำเร็จ: $err'),
                const SizedBox(height: 12),
                FilledButton.tonal(
                  onPressed: refreshAll,
                  child: const Text('ลองใหม่'),
                ),
              ],
            ),
          ),
        ),
        data: (allPosts) {
          final posts = _filterByTab(allPosts, activeTab);
          if (posts.isEmpty) {
            final label = switch (activeTab) {
              AppNavTab.home => 'ยังไม่มีโพสต์',
              AppNavTab.image => 'ยังไม่มีรูปภาพ',
              AppNavTab.document => 'ยังไม่มีเอกสาร',
              AppNavTab.video => 'ยังไม่มีวิดีโอ',
            };
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.perm_media_outlined,
                    size: 56,
                    color: Theme.of(context).colorScheme.outline,
                  ),
                  const SizedBox(height: 12),
                  Text(label, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  const Text(
                    'กดปุ่ม + มุมขวาล่างเพื่ออัปโหลดไฟล์แรกเลย',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final cols = width >= 1400
                  ? 5
                  : width >= 1050
                  ? 4
                  : width >= 720
                  ? 3
                  : 2;

              return RefreshIndicator(
                onRefresh: () async => refreshAll(),
                child: MasonryGridView.count(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 92),
                  crossAxisCount: cols,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  itemCount: posts.length,
                  itemBuilder: (context, i) {
                    final post = posts[i];
                    return MediaGridCard(
                      post: post,
                      onTap: () => context.push('/post/${post.id}'),
                    );
                  },
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'อัปโหลด',
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        onPressed: () => UploadPopup.show(context),
        child: const Icon(Icons.add_rounded, size: 30),
      ),
    );
  }
}
