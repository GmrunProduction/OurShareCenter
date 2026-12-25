import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/utils/file_helper.dart';
import '../../channels/data/channel_repository.dart';
import '../../channels/domain/channel_model.dart';
import '../data/post_repository.dart';

class UploadSheet extends ConsumerStatefulWidget {
  final List<ChannelModel> channels;
  final String? initialChannelId;

  const UploadSheet({super.key, required this.channels, this.initialChannelId});

  @override
  ConsumerState<UploadSheet> createState() => _UploadSheetState();
}

class _UploadSheetState extends ConsumerState<UploadSheet> {
  final _captionController = TextEditingController();
  late String _selectedChannelId;
  final List<PickedUploadFile> _selectedFiles = [];
  bool _isUploading = false;
  double _progress = 0;
  String _statusText = '';

  @override
  void initState() {
    super.initState();
    _selectedChannelId = widget.initialChannelId ?? widget.channels.first.id;
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _pickAnyFiles() async {
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return;

    final picked = <PickedUploadFile>[];
    for (final f in files) {
      final size = f.lengthSync() ?? (await f.length()) ?? 0;
      picked.add(
        PickedUploadFile(name: f.name, size: size, readBytes: f.readAsBytes),
      );
    }
    if (mounted) setState(() => _selectedFiles.addAll(picked));
  }

  Future<void> _pickImages() async {
    final picker = ImagePicker();
    final images = await picker.pickMultiImage();
    if (images.isEmpty) return;

    final picked = <PickedUploadFile>[];
    for (final img in images) {
      final size = await img.length();
      picked.add(
        PickedUploadFile(
          name: img.name,
          size: size,
          readBytes: img.readAsBytes,
        ),
      );
    }
    if (mounted) setState(() => _selectedFiles.addAll(picked));
  }

  Future<void> _submit() async {
    setState(() {
      _isUploading = true;
      _progress = 0.02;
      _statusText = 'กำลังเริ่มต้น...';
    });

    try {
      await ref
          .read(postRepositoryProvider)
          .createPost(
            channelId: _selectedChannelId,
            caption: _captionController.text,
            files: _selectedFiles,
            onProgress: (p, text) {
              if (!mounted) return;
              setState(() {
                _progress = p;
                _statusText = text;
              });
            },
          );

      ref.read(selectedChannelIdProvider.notifier).select(_selectedChannelId);
      ref.invalidate(feedPostsProvider);

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('แชร์โพสต์เรียบร้อย!')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('อัปโหลดไม่สำเร็จ: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'แชร์ไฟล์ / โพสต์ใหม่',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Spacer(),
                IconButton(
                  onPressed: _isUploading
                      ? null
                      : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedChannelId,
              decoration: const InputDecoration(
                labelText: 'ลงในห้อง',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.tag),
              ),
              items: widget.channels
                  .map(
                    (c) => DropdownMenuItem(value: c.id, child: Text(c.name)),
                  )
                  .toList(),
              onChanged: _isUploading
                  ? null
                  : (val) {
                      if (val != null) setState(() => _selectedChannelId = val);
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _captionController,
              enabled: !_isUploading,
              maxLines: 3,
              minLines: 2,
              decoration: const InputDecoration(
                labelText: 'ข้อความ / คำอธิบาย (Caption)',
                hintText: 'พิมพ์บอกเพื่อนหน่อยว่าไฟล์นี้คืออะไร...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _isUploading ? null : _pickAnyFiles,
                  icon: const Icon(Icons.attach_file),
                  label: const Text('เลือกไฟล์อะไรก็ได้'),
                ),
                OutlinedButton.icon(
                  onPressed: _isUploading ? null : _pickImages,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('เลือกรูปภาพ'),
                ),
              ],
            ),
            if (_selectedFiles.isNotEmpty) ...[
              const SizedBox(height: 12),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _selectedFiles.length,
                  itemBuilder: (context, index) {
                    final f = _selectedFiles[index];
                    final tooBig = f.size > FileHelper.maxFileSizeBytes;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        tooBig ? Icons.warning_amber : Icons.insert_drive_file,
                        color: tooBig ? Colors.orange : null,
                      ),
                      title: Text(
                        f.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        tooBig
                            ? '${FileHelper.formatFileSize(f.size)} (เกิน 50 MB!)'
                            : FileHelper.formatFileSize(f.size),
                        style: TextStyle(color: tooBig ? Colors.orange : null),
                      ),
                      trailing: _isUploading
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () => setState(
                                () => _selectedFiles.removeAt(index),
                              ),
                            ),
                    );
                  },
                ),
              ),
            ],
            if (_isUploading) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 6),
              Text(
                '${(_progress * 100).toInt()}% • $_statusText',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _isUploading ? null : _submit,
              icon: const Icon(Icons.send_rounded),
              label: Text(_isUploading ? 'กำลังอัปโหลด...' : 'โพสต์เลย'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
