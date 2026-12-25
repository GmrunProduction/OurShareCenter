import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/utils/file_helper.dart';
import '../../../core/widgets/gm_logo.dart';
import '../../media_picker/presentation/custom_photo_picker.dart';
import '../data/post_repository.dart';

class UploadPopup extends ConsumerStatefulWidget {
  final bool isFullPage;

  const UploadPopup({super.key, this.isFullPage = false});

  static Future<void> show(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 700;
    if (isMobile) {
      return Navigator.of(context).push<void>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => const UploadPopup(isFullPage: true),
        ),
      );
    }

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const UploadPopup(isFullPage: false),
    );
  }

  @override
  ConsumerState<UploadPopup> createState() => _UploadPopupState();
}

class _UploadPopupState extends ConsumerState<UploadPopup> {
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final List<PickedUploadFile> _files = [];
  Uint8List? _previewBytes;
  bool _isUploading = false;
  double _progress = 0;
  String _statusText = '';

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  bool get _hasOversizedFile =>
      _files.any((f) => f.size > FileHelper.maxFileSizeBytes);

  bool _isImageName(String fileName) {
    final ext = p.extension(fileName).toLowerCase();
    return const ['.jpg', '.jpeg', '.png', '.gif', '.webp'].contains(ext);
  }

  Future<void> _applyPickedFiles(
    List<PickedUploadFile> nextFiles, {
    required bool replace,
  }) async {
    if (nextFiles.isEmpty) return;

    Uint8List? newPreview = replace ? null : _previewBytes;
    final targetForPreview = replace
        ? nextFiles.first
        : (_files.isEmpty ? nextFiles.first : _files.first);

    if ((replace || _files.isEmpty) &&
        _isImageName(targetForPreview.name) &&
        targetForPreview.size <= 15 * 1024 * 1024) {
      try {
        newPreview = await targetForPreview.readBytes();
      } catch (_) {
        newPreview = null;
      }
    }

    if (!mounted) return;
    setState(() {
      if (replace) {
        _files
          ..clear()
          ..addAll(nextFiles);
      } else {
        _files.addAll(nextFiles);
      }
      _previewBytes = newPreview;
    });
  }

  Future<void> _pickWithCustomGallery({required bool replace}) async {
    final canUseCustomPicker =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    if (!canUseCustomPicker) {
      // กรณีทดสอบจอมือถือบน Chrome/Windows จะสลับไป FilePicker อัตโนมัติ
      await _pickFromFilePicker(replace: replace, type: FileType.image);
      return;
    }

    final picked = await CustomPhotoPicker.show(context);
    if (picked == null || picked.isEmpty) return;
    await _applyPickedFiles(picked, replace: replace);
  }

  Future<void> _pickFromFilePicker({
    required bool replace,
    required FileType type,
  }) async {
    final picked = await FilePicker.pickFiles(type: type);
    if (picked.isEmpty) return;

    final nextFiles = <PickedUploadFile>[];
    for (final f in picked) {
      final size = f.lengthSync() ?? (await f.length()) ?? 0;
      nextFiles.add(
        PickedUploadFile(name: f.name, size: size, readBytes: f.readAsBytes),
      );
    }
    await _applyPickedFiles(nextFiles, replace: replace);
  }

  Future<void> _openPicker({required bool replace}) async {
    if (_isUploading) return;

    if (!widget.isFullPage) {
      await _pickFromFilePicker(replace: replace, type: FileType.any);
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Upload Image / Video'),
                subtitle: const Text('เปิดคลังรูปแยกหมวดหมู่ + อัลบั้ม'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickWithCustomGallery(replace: replace);
                },
              ),
              ListTile(
                leading: const Icon(Icons.folder_open_outlined),
                title: const Text('Upload File'),
                subtitle: const Text('เลือกจากแอปจัดการไฟล์ของเครื่อง'),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickFromFilePicker(replace: replace, type: FileType.any);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _removeFileAt(int index) async {
    if (_isUploading) return;
    setState(() {
      _files.removeAt(index);
      if (index == 0 || _files.isEmpty) {
        _previewBytes = null;
      }
    });

    if (index == 0 &&
        _files.isNotEmpty &&
        _isImageName(_files.first.name) &&
        _files.first.size <= 15 * 1024 * 1024) {
      try {
        final bytes = await _files.first.readBytes();
        if (mounted) setState(() => _previewBytes = bytes);
      } catch (_) {}
    }
  }

  Future<void> _submit() async {
    if (_isUploading || _hasOversizedFile) return;

    final name = _nameController.text.trim();
    final desc = _descController.text.trim();
    if (_files.isEmpty && name.isEmpty && desc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('กรุณาเลือกไฟล์หรือกรอก Name/Description'),
        ),
      );
      return;
    }

    setState(() {
      _isUploading = true;
      _progress = 0.02;
      _statusText = 'กำลังเริ่มต้น...';
    });

    try {
      await ref
          .read(postRepositoryProvider)
          .createPost(
            channelId: null,
            title: name.isNotEmpty ? name : null,
            caption: desc.isNotEmpty ? desc : null,
            files: _files,
            onProgress: (p, text) {
              if (!mounted) return;
              setState(() {
                _progress = p;
                _statusText = text;
              });
            },
          );

      ref.invalidate(feedPostsProvider);

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('อัปโหลดเรียบร้อย!')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('อัปโหลดไม่สำเร็จ: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  IconData _iconForFile(String fileName) {
    final mime = FileHelper.guessMimeType(fileName);
    if (mime == 'application/pdf') return Icons.picture_as_pdf_rounded;
    if (mime.startsWith('video/')) return Icons.videocam_rounded;
    if (mime.startsWith('audio/')) return Icons.audiotrack_rounded;
    if (mime.contains('zip') || mime.contains('rar')) {
      return Icons.folder_zip_rounded;
    }
    return Icons.description_rounded;
  }

  Widget _buildMediaBox(BuildContext context, {required double height}) {
    final colors = Theme.of(context).colorScheme;
    final hasFiles = _files.isNotEmpty;
    final first = hasFiles ? _files.first : null;
    final borderColor = _hasOversizedFile
        ? colors.error
        : colors.outlineVariant;

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: _isUploading ? null : () => _openPicker(replace: false),
      child: Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: !hasFiles
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: widget.isFullPage ? 64 : 56,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Upload media',
                          style: TextStyle(
                            fontSize: widget.isFullPage ? 18 : 16,
                            fontWeight: FontWeight.w500,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (widget.isFullPage) ...[
                          const SizedBox(height: 22),
                          Text(
                            'Limit 75mb',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    )
                  : _previewBytes != null
                  ? Image.memory(_previewBytes!, fit: BoxFit.contain)
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _iconForFile(first!.name),
                            size: 58,
                            color: colors.primary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            first.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            FileHelper.formatFileSize(first.size),
                            style: TextStyle(
                              fontSize: 12,
                              color: first.size > FileHelper.maxFileSizeBytes
                                  ? colors.error
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),

            if (_files.length > 1)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${_files.length} ไฟล์',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),

            if (!widget.isFullPage || hasFiles)
              Positioned(
                left: 12,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _hasOversizedFile
                        ? colors.errorContainer
                        : colors.surfaceContainerLow.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _hasOversizedFile ? 'เกิน Limit 75MB!' : 'Limit 75MB',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _hasOversizedFile
                          ? colors.onErrorContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),

            Positioned(
              right: 8,
              bottom: 8,
              child: IconButton.filledTonal(
                tooltip: hasFiles ? 'เปลี่ยนไฟล์ใหม่' : 'เลือกไฟล์',
                onPressed: _isUploading
                    ? null
                    : () => _openPicker(replace: hasFiles),
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFieldsColumn({bool showLabelsAbove = false}) {
    final labelStyle = Theme.of(context).textTheme.titleSmall
        ?.copyWith(fontWeight: FontWeight.w600);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showLabelsAbove) ...[
          Text('Name', style: labelStyle),
          const SizedBox(height: 6),
        ],
        TextField(
          controller: _nameController,
          enabled: !_isUploading,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: showLabelsAbove ? null : 'Name',
            hintText: 'ตั้งชื่อโพสต์/ไฟล์ (ไม่ใส่จะใช้ชื่อไฟล์จริง)',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 16),
        if (showLabelsAbove) ...[
          Text('Description', style: labelStyle),
          const SizedBox(height: 6),
        ],
        TextField(
          controller: _descController,
          enabled: !_isUploading,
          minLines: showLabelsAbove ? 5 : 7,
          maxLines: showLabelsAbove ? 8 : 10,
          decoration: InputDecoration(
            labelText: showLabelsAbove ? null : 'Description',
            hintText: 'เพิ่มรายละเอียดเพิ่มเติม...',
            alignLabelWithHint: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        if (_files.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: List.generate(_files.length, (i) {
              final f = _files[i];
              final oversized = f.size > FileHelper.maxFileSizeBytes;
              return InputChip(
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: Text(
                    f.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: oversized
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                  ),
                ),
                onDeleted: _isUploading ? null : () => _removeFileAt(i),
                visualDensity: VisualDensity.compact,
              );
            }),
          ),
        ],
      ],
    );
  }

  Widget _buildFooter(Color dividerColor) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(height: 1, color: dividerColor),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
          child: Row(
            children: [
              Expanded(
                child: _isUploading
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LinearProgressIndicator(value: _progress),
                          const SizedBox(height: 5),
                          Text(
                            '${(_progress * 100).toInt()}% • $_statusText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: 16),
              FilledButton(
                onPressed: (_isUploading || _hasOversizedFile) ? null : _submit,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  _isUploading ? 'Uploading...' : 'Upload',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor.withValues(alpha: 0.25);

    if (widget.isFullPage) {
      return PopScope(
        canPop: !_isUploading,
        child: Scaffold(
          body: Column(
            children: [
              Container(
                color: colors.surfaceContainerLow,
                child: SafeArea(
                  bottom: false,
                  child: Container(
                    height: 54,
                    padding: const EdgeInsets.only(left: 14, right: 4),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: dividerColor)),
                    ),
                    child: Row(
                      children: [
                        const GmLogo(width: 52, height: 24),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Upload',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'ปิด',
                          onPressed: _isUploading
                              ? null
                              : () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded, size: 26),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildMediaBox(context, height: 220),
                      const SizedBox(height: 20),
                      _buildFieldsColumn(showLabelsAbove: true),
                    ],
                  ),
                ),
              ),
              SafeArea(top: false, child: _buildFooter(dividerColor)),
            ],
          ),
        ),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 12, 10),
              child: Row(
                children: [
                  Text(
                    'Upload',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'ปิด',
                    onPressed: _isUploading
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 26),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: dividerColor),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 5,
                      child: _buildMediaBox(context, height: 290),
                    ),
                    const SizedBox(width: 20),
                    Expanded(flex: 6, child: _buildFieldsColumn()),
                  ],
                ),
              ),
            ),
            _buildFooter(dividerColor),
          ],
        ),
      ),
    );
  }
}
