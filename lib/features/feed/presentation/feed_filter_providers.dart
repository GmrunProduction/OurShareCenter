import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/post_model.dart';

enum FeedViewMode { list, grid }

enum FeedFileFilter { all, images, videos, pdf, docs }

class FeedViewModeNotifier extends Notifier<FeedViewMode> {
  @override
  FeedViewMode build() => FeedViewMode.list;

  void toggle() {
    state = state == FeedViewMode.list ? FeedViewMode.grid : FeedViewMode.list;
  }
}

final feedViewModeProvider =
    NotifierProvider<FeedViewModeNotifier, FeedViewMode>(
      FeedViewModeNotifier.new,
    );

class FeedFileFilterNotifier extends Notifier<FeedFileFilter> {
  @override
  FeedFileFilter build() => FeedFileFilter.all;

  void select(FeedFileFilter filter) => state = filter;
}

final feedFileFilterProvider =
    NotifierProvider<FeedFileFilterNotifier, FeedFileFilter>(
      FeedFileFilterNotifier.new,
    );

class FeedSearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void update(String query) => state = query;

  void clear() => state = '';
}

final feedSearchQueryProvider =
    NotifierProvider<FeedSearchQueryNotifier, String>(
      FeedSearchQueryNotifier.new,
    );

/// กรองโพสต์ตามประเภทไฟล์และคำค้นหา
List<PostModel> filterFeedPosts({
  required List<PostModel> posts,
  required FeedFileFilter fileFilter,
  required String query,
}) {
  final normalizedQuery = query.trim().toLowerCase();

  return posts.where((post) {
    // 1. กรองตามประเภทไฟล์
    final matchesType = switch (fileFilter) {
      FeedFileFilter.all => true,
      FeedFileFilter.images => post.attachments.any((a) => a.isImage),
      FeedFileFilter.videos => post.attachments.any((a) => a.isVideo),
      FeedFileFilter.pdf => post.attachments.any((a) => a.isPdf),
      FeedFileFilter.docs => post.attachments.any(
        (a) => !a.isImage && !a.isVideo && !a.isPdf,
      ),
    };
    if (!matchesType) return false;

    // 2. กรองตามคำค้นหา (Caption, ชื่อคนโพสต์, ชื่อห้อง, ชื่อไฟล์)
    if (normalizedQuery.isEmpty) return true;
    final inCaption = (post.caption ?? '').toLowerCase().contains(
      normalizedQuery,
    );
    final inAuthor = post.authorName.toLowerCase().contains(normalizedQuery);
    final inChannel = post.channelName.toLowerCase().contains(normalizedQuery);
    final inFiles = post.attachments.any(
      (a) => a.fileName.toLowerCase().contains(normalizedQuery),
    );

    return inCaption || inAuthor || inChannel || inFiles;
  }).toList();
}
