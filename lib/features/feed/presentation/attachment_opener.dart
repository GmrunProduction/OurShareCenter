import 'package:flutter/material.dart';

import '../../../core/utils/file_helper.dart';
import '../domain/post_model.dart';
import 'image_viewer_screen.dart';
import 'media_player_screen.dart';
import 'pdf_viewer_screen.dart';

/// เปิดพรีวิวในแอปสำหรับรูปภาพ/PDF/วิดีโอ/เสียง หรือดาวน์โหลดสำหรับไฟล์ประเภทอื่น
Future<void> openAttachmentPreviewOrDownload({
  required BuildContext context,
  required AttachmentModel attachment,
  void Function(double progress)? onProgress,
}) async {
  if (attachment.isImage) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ImageViewerScreen(
          imageUrl: attachment.fileUrl,
          fileName: attachment.fileName,
        ),
      ),
    );
    return;
  }

  if (attachment.isPdf) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PdfViewerScreen(
          fileUrl: attachment.fileUrl,
          fileName: attachment.fileName,
        ),
      ),
    );
    return;
  }

  if (attachment.isVideo || attachment.isAudio) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MediaPlayerScreen(
          fileUrl: attachment.fileUrl,
          fileName: attachment.fileName,
          isAudio: attachment.isAudio,
        ),
      ),
    );
    return;
  }

  await FileHelper.downloadOrOpenFile(
    context: context,
    url: attachment.fileUrl,
    fileName: attachment.fileName,
    onProgress: onProgress,
  );
}
