import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../../core/utils/file_helper.dart';
import '../domain/post_model.dart';

class MediaGridCard extends StatefulWidget {
  final PostModel post;
  final VoidCallback onTap;

  const MediaGridCard({super.key, required this.post, required this.onTap});

  @override
  State<MediaGridCard> createState() => _MediaGridCardState();
}

class _MediaGridCardState extends State<MediaGridCard> {
  bool _hovered = false;
  bool _mobileExpanded = false;
  bool _isDownloading = false;

  Future<void> _downloadFirst() async {
    final first = widget.post.attachments.firstOrNull;
    if (first == null || _isDownloading) return;

    setState(() => _isDownloading = true);
    try {
      await FileHelper.downloadOrOpenFile(
        context: context,
        url: first.fileUrl,
        fileName: first.fileName,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('ดาวน์โหลดไม่สำเร็จ: $e')));
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Widget _buildPreview(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final first = widget.post.attachments.firstOrNull;

    if (first != null && first.isImage) {
      return CachedNetworkImage(
        imageUrl: first.fileUrl,
        width: double.infinity,
        fit: BoxFit.fitWidth,
        placeholder: (_, _) => Container(
          height: 180,
          color: colors.surfaceContainerHighest,
          child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
        errorWidget: (_, _, _) => Container(
          height: 150,
          color: colors.surfaceContainerHighest,
          child: const Center(child: Icon(Icons.broken_image_outlined)),
        ),
      );
    }

    if (first != null) {
      final ext = p
          .extension(first.fileName)
          .replaceFirst('.', '')
          .toUpperCase();
      final IconData icon;
      final Color accent;

      if (first.isPdf) {
        icon = Icons.picture_as_pdf_rounded;
        accent = Colors.redAccent;
      } else if (first.isVideo) {
        icon = Icons.play_circle_fill_rounded;
        accent = colors.primary;
      } else if (first.isAudio) {
        icon = Icons.audiotrack_rounded;
        accent = Colors.tealAccent.shade700;
      } else {
        icon = Icons.description_rounded;
        accent = colors.secondary;
      }

      return Container(
        width: double.infinity,
        height: first.isVideo ? 190 : 210,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.surfaceContainerHighest,
              colors.surfaceContainerHigh,
            ],
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 54, color: accent),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                ext.isNotEmpty ? ext : 'FILE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              first.formattedSize,
              style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 150),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 48),
      color: colors.surfaceContainerHighest,
      child: Text(
        widget.post.displayTitle,
        maxLines: 6,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14, height: 1.4),
      ),
    );
  }

  Widget _buildAuthorAvatar(double radius) {
    final size = radius * 2;
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.85),
          width: 1.4,
        ),
      ),
      child: CircleAvatar(
        radius: radius,
        child: widget.post.authorAvatarUrl != null
            ? ClipOval(
                child: CachedNetworkImage(
                  imageUrl: widget.post.authorAvatarUrl!,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => Icon(Icons.person, size: radius),
                ),
              )
            : Icon(Icons.person, size: radius * 1.1),
      ),
    );
  }

  Widget _buildDownloadButton() {
    return Material(
      color: Colors.black.withValues(alpha: 0.58),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: _isDownloading ? null : _downloadFirst,
        child: SizedBox(
          width: 34,
          height: 34,
          child: _isDownloading
              ? const Padding(
                  padding: EdgeInsets.all(8),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(
                  Icons.download_rounded,
                  size: 20,
                  color: Colors.white,
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 700;
    final post = widget.post;
    final first = post.attachments.firstOrNull;
    final extraCount = post.attachments.length - 1;

    if (!isDesktop) {
      // ================================================================
      // MOBILE CARD (ตามแบบร่างมือถือรูปที่ 1 และ 3: ปุ่ม ^ / v มุมขวาล่าง)
      // ================================================================
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: Stack(
            children: [
              GestureDetector(
                onTap: widget.onTap,
                child: _buildPreview(context),
              ),

              // ป้ายจำนวนไฟล์ (+N) กรณีมีหลายไฟล์ (แสดงเฉพาะตอนยังไม่กาง Overlay)
              if (extraCount > 0 && !_mobileExpanded)
                Positioned(
                  top: 8,
                  right: 8,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '+$extraCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),

              // ด้านบนตอนกด ^ กางออก: Avatar + ชื่อคนโพสต์ (ตามรูปที่ 3)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: !_mobileExpanded,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: _mobileExpanded ? 1.0 : 0.0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 22),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xD9000000), Color(0x00000000)],
                        ),
                      ),
                      child: GestureDetector(
                        onTap: () => context.push('/user/${post.authorId}'),
                        child: Row(
                          children: [
                            _buildAuthorAvatar(13),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                post.authorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // เงาไล่ระดับด้านล่างตอนกางออก
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: _mobileExpanded ? 1.0 : 0.0,
                    child: Container(
                      height: 58,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Color(0xCC000000), Color(0x00000000)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // มุมซ้ายล่างตอนกางออก: ปุ่ม Download (ตามรูปที่ 3)
              if (first != null)
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: IgnorePointer(
                    ignoring: !_mobileExpanded,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      opacity: _mobileExpanded ? 1.0 : 0.0,
                      child: _buildDownloadButton(),
                    ),
                  ),
                ),

              // มุมขวาล่าง: ปุ่มลูกศร ^ / v (แตะเพื่อสลับเปิด-ปิด Overlay)
              Positioned(
                right: 6,
                bottom: 6,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () =>
                        setState(() => _mobileExpanded = !_mobileExpanded),
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: AnimatedRotation(
                        duration: const Duration(milliseconds: 180),
                        turns: _mobileExpanded ? 0.5 : 0.0,
                        child: const Icon(
                          Icons.keyboard_arrow_up_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // ==================================================================
    // DESKTOP CARD (คงเดิม 100% ตามแบบร่าง Desktop รูปที่ 1 และ 4)
    // ==================================================================
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          child: Stack(
            children: [
              GestureDetector(
                onTap: widget.onTap,
                child: _buildPreview(context),
              ),
              if (extraCount > 0)
                Positioned(
                  top: 8,
                  right: 8,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '+$extraCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: _hovered ? 1.0 : 0.0,
                    child: Container(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        10,
                        extraCount > 0 ? 48 : 12,
                        22,
                      ),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xCC000000), Color(0x00000000)],
                        ),
                      ),
                      child: Text(
                        post.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: _hovered ? 1.0 : 0.45,
                    child: Container(
                      height: 68,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Color(0xCC000000), Color(0x00000000)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 8,
                bottom: 8,
                right: 52,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    onTap: () => context.push('/user/${post.authorId}'),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildAuthorAvatar(15),
                        if (_hovered) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 150),
                              opacity: _hovered ? 1.0 : 0.0,
                              child: Text(
                                post.authorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  shadows: [
                                    Shadow(
                                      color: Colors.black54,
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (first != null)
                Positioned(right: 8, bottom: 8, child: _buildDownloadButton()),
            ],
          ),
        ),
      ),
    );
  }
}
