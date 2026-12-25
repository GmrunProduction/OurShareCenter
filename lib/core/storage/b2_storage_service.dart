import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Headers;

import '../supabase/supabase_provider.dart';

final b2StorageServiceProvider = Provider<B2StorageService>((ref) {
  return B2StorageService(ref.watch(supabaseClientProvider));
});

class _CachedUrl {
  final String signedUrl;
  final DateTime expiresAt;

  const _CachedUrl(this.signedUrl, this.expiresAt);

  bool get isValid => DateTime.now().isBefore(expiresAt);
}

class B2StorageService {
  static const String prefix = 'b2://';

  final SupabaseClient _client;
  final Dio _dio = Dio();
  final Map<String, _CachedUrl> _urlCache = {};

  B2StorageService(this._client);

  static bool isB2Ref(String? url) => url != null && url.startsWith(prefix);

  static String extractKey(String b2Ref) => b2Ref.substring(prefix.length);

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is String && data.isNotEmpty) {
      return jsonDecode(data) as Map<String, dynamic>;
    }
    return {};
  }

  /// อัปโหลดไฟล์ตรงขึ้น Backblaze B2 ผ่าน Presigned PUT URL พร้อม % จริง
  Future<({String storagePath, String fileUrl})> uploadFile({
    required Uint8List bytes,
    required String ext,
    required String mimeType,
    bool isAvatar = false,
    void Function(double progress)? onProgress,
  }) async {
    final resp = await _client.functions.invoke(
      'b2-storage',
      body: {
        'action': 'presign_upload',
        'ext': ext,
        'fileSize': bytes.length,
        'isAvatar': isAvatar,
      },
    );

    final data = _asMap(resp.data);
    if (resp.status != 200) {
      throw Exception(data['error'] ?? 'ขอลิงก์อัปโหลด Backblaze B2 ไม่สำเร็จ');
    }

    final uploadUrl = data['uploadUrl'] as String;
    final storagePath = data['storagePath'] as String;
    final fileUrl = data['fileUrl'] as String;

    await _dio.put(
      uploadUrl,
      data: kIsWeb ? bytes : Stream.fromIterable([bytes]),
      options: Options(
        headers: {
          Headers.contentTypeHeader: mimeType,
          if (!kIsWeb) Headers.contentLengthHeader: bytes.length,
        },
      ),
      onSendProgress: (sent, total) {
        final effectiveTotal = total > 0 ? total : bytes.length;
        if (effectiveTotal > 0 && onProgress != null) {
          onProgress((sent / effectiveTotal).clamp(0.0, 1.0));
        }
      },
    );

    return (storagePath: storagePath, fileUrl: fileUrl);
  }

  /// แปลงรายการ `b2://...` หลายไฟล์พร้อมกันเป็น Presigned GET URL (มี Cache 23 ชม.)
  Future<Map<String, String>> resolveUrls(Iterable<String?> rawUrls) async {
    final resolved = <String, String>{};
    final missingKeys = <String>{};

    for (final raw in rawUrls) {
      if (!isB2Ref(raw)) continue;
      final ref = raw!;
      final key = extractKey(ref);

      final cached = _urlCache[key];
      if (cached != null && cached.isValid) {
        resolved[ref] = cached.signedUrl;
      } else {
        missingKeys.add(key);
      }
    }

    if (missingKeys.isEmpty) return resolved;

    final keysList = missingKeys.toList();
    for (var i = 0; i < keysList.length; i += 100) {
      final chunk = keysList.sublist(
        i,
        (i + 100 > keysList.length) ? keysList.length : i + 100,
      );

      final resp = await _client.functions.invoke(
        'b2-storage',
        body: {'action': 'presign_get', 'storagePaths': chunk},
      );

      final data = _asMap(resp.data);
      if (resp.status != 200) {
        throw Exception(data['error'] ?? 'ขอลิงก์ดาวน์โหลด B2 ไม่สำเร็จ');
      }

      final urlsMap = (data['urls'] as Map?) ?? {};
      final expiresInSec = (data['expiresIn'] as num?)?.toInt() ?? 86400;
      final cacheTtl = Duration(
        seconds: (expiresInSec > 3600) ? expiresInSec - 3600 : expiresInSec,
      );
      final expiresAt = DateTime.now().add(cacheTtl);

      urlsMap.forEach((key, value) {
        final k = key.toString();
        final signedUrl = value.toString();
        _urlCache[k] = _CachedUrl(signedUrl, expiresAt);
        resolved['$prefix$k'] = signedUrl;
      });
    }

    return resolved;
  }

  Future<String?> resolveSingle(String? rawUrl) async {
    if (!isB2Ref(rawUrl)) return rawUrl;
    final map = await resolveUrls([rawUrl]);
    return map[rawUrl!] ?? rawUrl;
  }

  /// ลบไฟล์ออกจาก Backblaze B2 ผ่าน Edge Function
  Future<void> deleteFiles(List<String> storagePaths) async {
    if (storagePaths.isEmpty) return;

    final resp = await _client.functions.invoke(
      'b2-storage',
      body: {'action': 'delete', 'storagePaths': storagePaths},
    );

    final data = _asMap(resp.data);
    if (resp.status != 200) {
      throw Exception(data['error'] ?? 'ลบไฟล์บน Backblaze B2 ไม่สำเร็จ');
    }

    for (final path in storagePaths) {
      _urlCache.remove(path);
    }
  }
}
