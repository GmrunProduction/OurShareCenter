import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/utils/file_helper.dart';

class PdfViewerScreen extends StatefulWidget {
  final String fileUrl;
  final String fileName;

  const PdfViewerScreen({
    super.key,
    required this.fileUrl,
    required this.fileName,
  });

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  bool _isDownloading = false;

  Future<void> _download() async {
    setState(() => _isDownloading = true);
    try {
      await FileHelper.downloadOrOpenFile(
        context: context,
        url: widget.fileUrl,
        fileName: widget.fileName,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('ดาวน์โหลดไม่สำเร็จ: $e')));
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Future<void> _openExternal() async {
    final uri = Uri.parse(widget.fileUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.fileName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'เปิดในเบราว์เซอร์/แอปอื่น',
            onPressed: _openExternal,
            icon: const Icon(Icons.open_in_new_rounded),
          ),
          IconButton(
            tooltip: 'ดาวน์โหลด PDF',
            onPressed: _isDownloading ? null : _download,
            icon: _isDownloading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_rounded),
          ),
        ],
      ),
      body: PdfViewer.uri(Uri.parse(widget.fileUrl)),
    );
  }
}
