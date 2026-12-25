import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/storage/b2_storage_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../../../core/utils/file_helper.dart';
import '../domain/post_model.dart';

class PickedUploadFile {
  final String name;
  final int size;
  final Future<Uint8List> Function() readBytes;

  const PickedUploadFile({
    required this.name,
    required this.size,
    required this.readBytes,
  });
}

final postRepositoryProvider = Provider<PostRepository>((ref) {
  return PostRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(b2StorageServiceProvider),
  );
});

/// ดึงโพสต์ทั้งหมดในฟีด (Home / Image / Document / Video จะกรองฝั่ง UI เพื่อสลับแท็บได้ทันที)
final feedPostsProvider = FutureProvider<List<PostModel>>((ref) async {
  ref.watch(authStateProvider);
  return ref.watch(postRepositoryProvider).fetchPosts();
});

final postsByAuthorProvider = FutureProvider.autoDispose
    .family<List<PostModel>, String>((ref, authorId) async {
      return ref.watch(postRepositoryProvider).fetchPostsByAuthor(authorId);
    });

final postByIdProvider = FutureProvider.autoDispose.family<PostModel?, String>((
  ref,
  postId,
) async {
  return ref.watch(postRepositoryProvider).fetchPostById(postId);
});

final feedRealtimeProvider = Provider<void>((ref) {
  final client = ref.watch(supabaseClientProvider);
  Timer? debounce;

  void scheduleRefresh() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 300), () {
      ref.invalidate(feedPostsProvider);
    });
  }

  final channel = client
      .channel('feed-realtime')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'posts',
        callback: (_) => scheduleRefresh(),
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'attachments',
        callback: (_) => scheduleRefresh(),
      )
      .subscribe();

  ref.onDispose(() {
    debounce?.cancel();
    client.removeChannel(channel);
  });
});

class PostRepository {
  final SupabaseClient _client;
  final B2StorageService _b2;

  PostRepository(this._client, this._b2);

  Future<List<PostModel>> _resolvePosts(List rawRows) async {
    final refs = <String?>[];
    for (final raw in rawRows) {
      final row = raw as Map<String, dynamic>;
      final profile = row['profiles'] as Map<String, dynamic>?;
      refs.add(profile?['avatar_url'] as String?);
      final attachments = (row['attachments'] as List?) ?? const [];
      for (final att in attachments) {
        refs.add((att as Map<String, dynamic>)['file_url'] as String?);
      }
    }

    final resolvedMap = await _b2.resolveUrls(refs);

    return rawRows.map((raw) {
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

      if (row['attachments'] is List) {
        row['attachments'] = (row['attachments'] as List).map((attRaw) {
          final att = Map<String, dynamic>.from(attRaw as Map<String, dynamic>);
          final rawUrl = att['file_url'] as String?;
          if (rawUrl != null && resolvedMap.containsKey(rawUrl)) {
            att['file_url'] = resolvedMap[rawUrl];
          }
          return att;
        }).toList();
      }

      return PostModel.fromMap(row);
    }).toList();
  }

  Future<List<PostModel>> fetchPosts({String? channelId}) async {
    var query = _client
        .from('posts')
        .select(
          '*, profiles(display_name, avatar_url), channels(name), attachments(*)',
        );

    if (channelId != null) {
      query = query.eq('channel_id', channelId);
    }

    final data = await query.order('created_at', ascending: false).limit(100);
    return _resolvePosts(data as List);
  }

  Future<PostModel?> fetchPostById(String postId) async {
    final data = await _client
        .from('posts')
        .select(
          '*, profiles(display_name, avatar_url), channels(name), attachments(*)',
        )
        .eq('id', postId)
        .maybeSingle();

    if (data == null) return null;
    final list = await _resolvePosts([data]);
    return list.firstOrNull;
  }

  Future<List<PostModel>> fetchPostsByAuthor(String authorId) async {
    final data = await _client
        .from('posts')
        .select(
          '*, profiles(display_name, avatar_url), channels(name), attachments(*)',
        )
        .eq('author_id', authorId)
        .order('created_at', ascending: false)
        .limit(100);

    return _resolvePosts(data as List);
  }

  Future<void> createPost({
    String? channelId,
    String? title,
    String? caption,
    required List<PickedUploadFile> files,
    void Function(double progress, String statusText)? onProgress,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('ยังไม่ได้เข้าสู่ระบบ');

    final trimmedTitle = title?.trim();
    final trimmedCaption = caption?.trim();
    if ((trimmedTitle == null || trimmedTitle.isEmpty) &&
        (trimmedCaption == null || trimmedCaption.isEmpty) &&
        files.isEmpty) {
      throw Exception('กรุณาเลือกไฟล์หรือกรอกข้อมูลอย่างน้อย 1 อย่าง');
    }

    for (final file in files) {
      if (file.size > FileHelper.maxFileSizeBytes) {
        throw Exception(
          'ไฟล์ "${file.name}" มีขนาดเกิน ${FileHelper.formatFileSize(FileHelper.maxFileSizeBytes)}',
        );
      }
    }

    onProgress?.call(0.03, 'กำลังสร้างโพสต์...');
    final postData = await _client
        .from('posts')
        .insert({
          'channel_id': channelId,
          'author_id': user.id,
          'title': (trimmedTitle != null && trimmedTitle.isNotEmpty)
              ? trimmedTitle
              : null,
          'caption': (trimmedCaption != null && trimmedCaption.isNotEmpty)
              ? trimmedCaption
              : null,
        })
        .select('id')
        .single();

    final postId = postData['id'] as String;
    final uploadedB2Paths = <String>[];

    try {
      final attachmentRows = <Map<String, dynamic>>[];

      for (var i = 0; i < files.length; i++) {
        final file = files[i];
        final baseProgress = 0.05 + (i / files.length) * 0.88;
        final fileSlice = 0.88 / files.length;

        onProgress?.call(
          baseProgress,
          'กำลังเตรียมไฟล์ (${i + 1}/${files.length}): ${file.name}',
        );

        final rawBytes = await file.readBytes();
        final prepared = await FileHelper.prepareFileForUpload(
          originalBytes: rawBytes,
          fileName: file.name,
        );

        final uploaded = await _b2.uploadFile(
          bytes: prepared.bytes,
          ext: prepared.ext,
          mimeType: prepared.mimeType,
          onProgress: (p) {
            onProgress?.call(
              baseProgress + (p * fileSlice),
              'กำลังอัปโหลด (${i + 1}/${files.length}): ${file.name}',
            );
          },
        );
        uploadedB2Paths.add(uploaded.storagePath);

        attachmentRows.add({
          'post_id': postId,
          'file_name': file.name,
          'storage_path': uploaded.storagePath,
          'file_url': uploaded.fileUrl,
          'mime_type': prepared.mimeType,
          'file_size': prepared.bytes.length,
        });
      }

      if (attachmentRows.isNotEmpty) {
        onProgress?.call(0.95, 'กำลังบันทึกข้อมูลไฟล์...');
        await _client.from('attachments').insert(attachmentRows);
      }

      onProgress?.call(1.0, 'เสร็จสิ้น!');
    } catch (e) {
      if (uploadedB2Paths.isNotEmpty) {
        try {
          await _b2.deleteFiles(uploadedB2Paths);
        } catch (_) {}
      }
      await _client.from('posts').delete().eq('id', postId);
      rethrow;
    }
  }

  Future<void> deletePost(PostModel post) async {
    final supabasePaths = <String>[];
    final b2Paths = <String>[];

    for (final a in post.attachments) {
      if (a.fileUrl.contains('supabase.co/storage')) {
        supabasePaths.add(a.storagePath);
      } else {
        b2Paths.add(a.storagePath);
      }
    }

    if (supabasePaths.isNotEmpty) {
      await _client.storage.from('uploads').remove(supabasePaths);
    }
    if (b2Paths.isNotEmpty) {
      await _b2.deleteFiles(b2Paths);
    }

    await _client.from('posts').delete().eq('id', post.id);
  }
}
