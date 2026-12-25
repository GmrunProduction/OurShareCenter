import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:gal/gal.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

class FileHelper {
  static const int maxFileSizeBytes = 75 * 1024 * 1024; // 75 MB
  static const String mobileAlbumName = 'OurImages';

  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  static String guessMimeType(String fileName) {
    final ext = p.extension(fileName).toLowerCase().replaceFirst('.', '');
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'mp4' => 'video/mp4',
      'mov' => 'video/quicktime',
      'webm' => 'video/webm',
      'mkv' => 'video/x-matroska',
      'mp3' => 'audio/mpeg',
      'wav' => 'audio/wav',
      'm4a' => 'audio/mp4',
      'pdf' => 'application/pdf',
      'doc' => 'application/msword',
      'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls' => 'application/vnd.ms-excel',
      'xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt' => 'application/vnd.ms-powerpoint',
      'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'zip' => 'application/zip',
      'rar' => 'application/vnd.rar',
      '7z' => 'application/x-7z-compressed',
      'txt' => 'text/plain',
      'json' => 'application/json',
      _ => 'application/octet-stream',
    };
  }

  static bool isImageFile(String fileName) =>
      guessMimeType(fileName).startsWith('image/');

  static bool isVideoFile(String fileName) =>
      guessMimeType(fileName).startsWith('video/');

  static bool isDangerousExecutable(String fileName) {
    final ext = p.extension(fileName).toLowerCase();
    return const [
      '.apk',
      '.exe',
      '.msi',
      '.bat',
      '.cmd',
      '.sh',
      '.dmg',
    ].contains(ext);
  }

  static Future<({Uint8List bytes, String ext, String mimeType})>
  prepareFileForUpload({
    required Uint8List originalBytes,
    required String fileName,
  }) async {
    var ext = p.extension(fileName).toLowerCase().replaceFirst('.', '');
    if (ext.isEmpty) ext = 'bin';
    var mimeType = guessMimeType(fileName);

    final isCompressibleImage = const [
      'jpg',
      'jpeg',
      'png',
      'webp',
    ].contains(ext);
    final canCompressPlatform =
        kIsWeb ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;

    if (isCompressibleImage &&
        canCompressPlatform &&
        originalBytes.length > 250 * 1024) {
      try {
        final compressed = await FlutterImageCompress.compressWithList(
          originalBytes,
          minWidth: 1920,
          minHeight: 1920,
          quality: 82,
        );
        return (bytes: compressed, ext: 'jpg', mimeType: 'image/jpeg');
      } catch (_) {}
    }

    return (bytes: originalBytes, ext: ext, mimeType: mimeType);
  }

  static Future<void> downloadOrOpenFile({
    required BuildContext context,
    required String url,
    required String fileName,
    void Function(double progress)? onProgress,
  }) async {
    if (kIsWeb) {
      final uri = Uri.parse(url);
      final isSignedUrl = uri.queryParameters.containsKey('X-Amz-Signature');
      final targetUri = isSignedUrl
          ? uri
          : uri.replace(
              queryParameters: {...uri.queryParameters, 'download': fileName},
            );
      if (!await launchUrl(targetUri, mode: LaunchMode.externalApplication)) {
        throw Exception('ไม่สามารถเปิดลิงก์ดาวน์โหลดได้');
      }
      return;
    }

    if (isDangerousExecutable(fileName)) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('คำเตือนความปลอดภัย'),
          content: Text(
            'ไฟล์ "$fileName" เป็นไฟล์ติดตั้งหรือโปรแกรม\n'
            'แอปจะดาวน์โหลดเก็บไว้ให้เท่านั้น กรุณาตรวจสอบความปลอดภัยก่อนกดเปิดเอง',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ดาวน์โหลด'),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }

    final dir = await getTemporaryDirectory();
    final safeName = p.basename(fileName);
    final savePath = p.join(dir.path, safeName);

    await Dio().download(
      url,
      savePath,
      onReceiveProgress: (received, total) {
        if (total > 0 && onProgress != null) {
          onProgress(received / total);
        }
      },
    );

    final isMobile =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    final isImage = isImageFile(safeName);
    final isVideo = isVideoFile(safeName);

    // บนมือถือ: บันทึกรูป/วิดีโอลงอัลบั้ม OurImages/ ผ่าน MediaStore เพื่อให้ Google Photos เห็นทันที
    if (isMobile && (isImage || isVideo)) {
      try {
        final hasPermission = await Gal.hasPermission(toAlbum: true);
        if (!hasPermission) {
          final granted = await Gal.requestPermission(toAlbum: true);
          if (!granted) {
            throw Exception('ไม่ได้รับอนุญาตให้บันทึกลงอัลบั้ม OurImages');
          }
        }

        if (isImage) {
          await Gal.putImage(savePath, album: mobileAlbumName);
        } else {
          await Gal.putVideo(savePath, album: mobileAlbumName);
        }

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'บันทึกลงโฟลเดอร์ $mobileAlbumName แล้ว (ดูใน Google Photos ได้เลย)',
              ),
            ),
          );
        }
        return;
      } on GalException catch (e) {
        throw Exception(
          'บันทึกลง $mobileAlbumName ไม่สำเร็จ: ${e.type.message}',
        );
      }
    }

    // ไฟล์เอกสารอื่นๆ หรือบน Desktop: เปิดไฟล์ตามปกติ (ยกเว้นไฟล์ติดตั้ง/โปรแกรม)
    if (!isDangerousExecutable(safeName)) {
      await OpenFilex.open(savePath);
    } else if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('ดาวน์โหลดไฟล์ไว้ที่: $savePath')));
    }
  }

  static String formatRelativeTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final diff = DateTime.now().difference(local);
    if (diff.inSeconds < 60) return 'เมื่อสักครู่';
    if (diff.inMinutes < 60) return '${diff.inMinutes} นาทีที่แล้ว';
    if (diff.inHours < 24) return '${diff.inHours} ชั่วโมงที่แล้ว';
    if (diff.inDays < 7) return '${diff.inDays} วันที่แล้ว';
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}
