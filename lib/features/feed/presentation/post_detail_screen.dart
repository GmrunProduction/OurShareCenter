import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../../core/supabase/supabase_provider.dart';
import '../../../core/utils/file_helper.dart';
import '../../profile/data/profile_repository.dart';
import '../../social/data/comment_repository.dart';
import '../../social/data/reaction_repository.dart';
import '../../social/domain/comment_model.dart';
import '../../social/presentation/reaction_bar.dart';
import '../data/post_repository.dart';
import '../domain/post_model.dart';
import 'attachment_opener.dart';

class PostDetailScreen extends ConsumerStatefulWidget {
  final String postId;

  const PostDetailScreen({super.key, required this.postId});

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  final _commentController = TextEditingController();
  final _commentFocus = FocusNode();
  int _selectedAttachmentIndex = 0;
  bool _isDownloading = false;
  bool _isSending = false;
  bool _descExpanded = false;
  CommentModel? _replyingTo;

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  String _formatClockTime(DateTime dt) {
    final local = dt.toLocal();
    final period = local.hour >= 12 ? 'PM' : 'AM';
    final h12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final m = local.minute.toString().padLeft(2, '0');
    return '$h12:$m $period';
  }

  String _formatFullTimestamp(DateTime dt) {
    final local = dt.toLocal();
    return '${_formatClockTime(dt)} • '
        '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/feed');
    }
  }

  Future<void> _downloadAttachment(AttachmentModel attachment) async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);
    try {
      await FileHelper.downloadOrOpenFile(
        context: context,
        url: attachment.fileUrl,
        fileName: attachment.fileName,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('ดาวน์โหลดไม่สำเร็จ: $e')));
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Future<void> _confirmDeletePost(PostModel post) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบโพสต์นี้?'),
        content: const Text('ไฟล์และข้อความทั้งหมดในโพสต์นี้จะถูกลบถาวร'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ลบเลย'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await ref.read(postRepositoryProvider).deletePost(post);
      ref.invalidate(feedPostsProvider);
      if (!mounted) return;
      context.go('/feed');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('ลบโพสต์ไม่สำเร็จ: $e')));
    }
  }

  Future<void> _sendComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    try {
      await ref
          .read(commentRepositoryProvider)
          .addComment(
            postId: widget.postId,
            content: text,
            replyToId: _replyingTo?.id,
          );
      _commentController.clear();
      setState(() => _replyingTo = null);
      ref.invalidate(commentsForPostProvider(widget.postId));
      ref.invalidate(commentCountsMapProvider);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('ส่งคอมเมนต์ไม่สำเร็จ: $e')));
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _deleteComment(CommentModel comment) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบคอมเมนต์นี้?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ลบ'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await ref.read(commentRepositoryProvider).deleteComment(comment.id);
      if (_replyingTo?.id == comment.id) {
        setState(() => _replyingTo = null);
      }
      ref.invalidate(commentsForPostProvider(widget.postId));
      ref.invalidate(commentCountsMapProvider);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('ลบคอมเมนต์ไม่สำเร็จ: $e')));
    }
  }

  Widget _buildMediaBox(
    BuildContext context,
    PostModel post,
    AttachmentModel? selected, {
    required double height,
  }) {
    final colors = Theme.of(context).colorScheme;

    if (selected == null) {
      return Container(
        height: 260,
        width: double.infinity,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: SelectableText(
            post.displayTitle,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    Widget content;
    if (selected.isImage) {
      content = CachedNetworkImage(
        imageUrl: selected.fileUrl,
        fit: BoxFit.contain,
        placeholder: (_, _) => const Center(child: CircularProgressIndicator()),
        errorWidget: (_, _, _) =>
            const Center(child: Icon(Icons.broken_image_outlined, size: 56)),
      );
    } else {
      final ext = p
          .extension(selected.fileName)
          .replaceFirst('.', '')
          .toUpperCase();
      final IconData icon;
      final String actionLabel;
      if (selected.isPdf) {
        icon = Icons.picture_as_pdf_rounded;
        actionLabel = 'เปิดอ่าน PDF เต็มจอ';
      } else if (selected.isVideo) {
        icon = Icons.play_circle_fill_rounded;
        actionLabel = 'เล่นวิดีโอ';
      } else if (selected.isAudio) {
        icon = Icons.audiotrack_rounded;
        actionLabel = 'เล่นไฟล์เสียง';
      } else {
        icon = Icons.description_rounded;
        actionLabel = 'ดาวน์โหลดไฟล์';
      }

      content = Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 74, color: colors.primary),
            const SizedBox(height: 12),
            Text(
              selected.fileName,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              '${ext.isNotEmpty ? "$ext • " : ""}${selected.formattedSize}',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            FilledButton.tonalIcon(
              onPressed: () => openAttachmentPreviewOrDownload(
                context: context,
                attachment: selected,
              ),
              icon: Icon(
                selected.isVideo || selected.isAudio
                    ? Icons.play_arrow_rounded
                    : selected.isPdf
                    ? Icons.menu_book_rounded
                    : Icons.download_rounded,
              ),
              label: Text(actionLabel),
            ),
          ],
        ),
      );
    }

    return Container(
      height: height,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: selected.isImage
            ? Colors.black87
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.2),
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => openAttachmentPreviewOrDownload(
                context: context,
                attachment: selected,
              ),
              child: content,
            ),
          ),
          Positioned(
            top: 10,
            right: 10,
            child: Material(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
              child: IconButton(
                tooltip: 'ขยายเต็มจอ',
                color: Colors.white,
                icon: const Icon(Icons.open_in_full_rounded, size: 20),
                onPressed: () => openAttachmentPreviewOrDownload(
                  context: context,
                  attachment: selected,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoSection(
    BuildContext context,
    PostModel post,
    AttachmentModel? selected,
    bool canDelete, {
    required bool isMobile,
  }) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final desc = (post.caption ?? '').trim();
    final isLongDesc = desc.length > 90 || desc.contains('\n');

    if (isMobile) {
      // Mobile Layout ตามแบบร่างรูปที่ 8
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(
            post.displayTitle,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          if (desc.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  desc,
                  maxLines: _descExpanded ? null : 2,
                  overflow: _descExpanded
                      ? TextOverflow.visible
                      : TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                if (isLongDesc)
                  GestureDetector(
                    onTap: () => setState(() => _descExpanded = !_descExpanded),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 5),
                      child: Text(
                        _descExpanded ? 'less' : 'more',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => context.push('/user/${post.authorId}'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 13,
                          child: post.authorAvatarUrl != null
                              ? ClipOval(
                                  child: CachedNetworkImage(
                                    imageUrl: post.authorAvatarUrl!,
                                    width: 26,
                                    height: 26,
                                    fit: BoxFit.cover,
                                  ),
                                )
                              : const Icon(Icons.person, size: 15),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            post.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _formatClockTime(post.createdAt),
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (canDelete)
                IconButton(
                  tooltip: 'ลบโพสต์นี้',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _confirmDeletePost(post),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: colors.error,
                  ),
                ),
            ],
          ),
        ],
      );
    }

    // Desktop Layout (คงเดิมตามแบบร่าง Desktop รูปที่ 6)
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          post.displayTitle,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        if (selected != null && selected.fileName != post.displayTitle) ...[
          const SizedBox(height: 4),
          Text(
            '${selected.fileName} • ${selected.formattedSize}',
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
        ],
        const SizedBox(height: 12),
        if (desc.isNotEmpty) ...[
          SelectableText(
            desc,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
        ] else ...[
          Text(
            'ไม่มีคำอธิบายเพิ่มเติม',
            style: TextStyle(
              color: colors.onSurfaceVariant.withValues(alpha: 0.6),
              fontStyle: FontStyle.italic,
            ),
          ),
          const SizedBox(height: 20),
        ],
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => context.push('/user/${post.authorId}'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 20,
                  child: post.authorAvatarUrl != null
                      ? ClipOval(
                          child: CachedNetworkImage(
                            imageUrl: post.authorAvatarUrl!,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                          ),
                        )
                      : const Icon(Icons.person, size: 22),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.authorName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatFullTimestamp(post.createdAt),
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (canDelete) ...[
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => _confirmDeletePost(post),
            icon: const Icon(Icons.delete_outline_rounded, size: 18),
            label: const Text('ลบโพสต์นี้'),
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.error,
              side: BorderSide(color: colors.error.withValues(alpha: 0.5)),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(singlePostReactionsRealtimeProvider(widget.postId));
    ref.watch(commentsSheetRealtimeProvider(widget.postId));

    final postAsync = ref.watch(postByIdProvider(widget.postId));
    final reactions =
        ref.watch(singlePostReactionsProvider(widget.postId)).value ?? const [];
    final commentsAsync = ref.watch(commentsForPostProvider(widget.postId));
    final commentReactionsMap =
        ref.watch(commentReactionsMapProvider(widget.postId)).value ?? {};
    final myProfile = ref.watch(myProfileProvider).value;
    final currentUserId = ref
        .watch(supabaseClientProvider)
        .auth
        .currentUser
        ?.id;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final isDesktopShell = screenWidth >= 700;
    final isTwoColumn = screenWidth >= 820;
    final colors = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor.withValues(alpha: 0.25);

    return Scaffold(
      body: postAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('โหลดโพสต์ไม่สำเร็จ: $err'),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: _goBack,
                child: const Text('กลับหน้าหลัก'),
              ),
            ],
          ),
        ),
        data: (post) {
          if (post == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('ไม่พบโพสต์นี้ (อาจถูกลบไปแล้ว)'),
                  const SizedBox(height: 12),
                  FilledButton.tonal(
                    onPressed: _goBack,
                    child: const Text('กลับหน้าหลัก'),
                  ),
                ],
              ),
            );
          }

          final safeIdx = post.attachments.isEmpty
              ? 0
              : _selectedAttachmentIndex.clamp(0, post.attachments.length - 1);
          final selected = post.attachments.isEmpty
              ? null
              : post.attachments[safeIdx];
          final canDelete =
              post.authorId == currentUserId || (myProfile?.isAdmin ?? false);

          final mediaSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildMediaBox(
                context,
                post,
                selected,
                height: isTwoColumn ? 400 : 300,
              ),
              if (post.attachments.length > 1) ...[
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: List.generate(post.attachments.length, (i) {
                      final att = post.attachments[i];
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          selected: i == safeIdx,
                          avatar: Icon(
                            att.isImage
                                ? Icons.image_outlined
                                : att.isVideo
                                ? Icons.videocam_outlined
                                : att.isPdf
                                ? Icons.picture_as_pdf_outlined
                                : Icons.description_outlined,
                            size: 16,
                          ),
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 140),
                            child: Text(
                              att.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          onSelected: (_) =>
                              setState(() => _selectedAttachmentIndex = i),
                        ),
                      );
                    }),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ReactionBar(
                      targetType: 'post',
                      targetId: post.id,
                      reactions: reactions,
                      onChanged: () => ref.invalidate(
                        singlePostReactionsProvider(widget.postId),
                      ),
                    ),
                  ),
                  if (selected != null) ...[
                    const SizedBox(width: 12),
                    IconButton.filledTonal(
                      tooltip: 'ดาวน์โหลดไฟล์นี้',
                      onPressed: _isDownloading
                          ? null
                          : () => _downloadAttachment(selected),
                      style: IconButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.all(10),
                      ),
                      icon: _isDownloading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download_rounded, size: 22),
                    ),
                  ],
                ],
              ),
            ],
          );

          return SafeArea(
            top: isDesktopShell,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                isDesktopShell ? 20 : 14,
                isDesktopShell ? 12 : 12,
                isDesktopShell ? 20 : 14,
                32,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // มือถือมีปุ่ม X บน AppShell Header แล้ว จึงโชว์ปุ่มย้อนกลับเฉพาะ Desktop
                      if (isDesktopShell) ...[
                        IconButton.filledTonal(
                          tooltip: 'กลับ',
                          onPressed: _goBack,
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        const SizedBox(height: 14),
                      ],

                      if (isTwoColumn)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 6, child: mediaSection),
                            const SizedBox(width: 28),
                            Expanded(
                              flex: 5,
                              child: _buildInfoSection(
                                context,
                                post,
                                selected,
                                canDelete,
                                isMobile: false,
                              ),
                            ),
                          ],
                        )
                      else
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            mediaSection,
                            const SizedBox(height: 14),
                            _buildInfoSection(
                              context,
                              post,
                              selected,
                              canDelete,
                              isMobile: true,
                            ),
                          ],
                        ),

                      SizedBox(height: isDesktopShell ? 24 : 14),
                      Divider(color: dividerColor),
                      const SizedBox(height: 10),

                      if (_replyingTo != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: colors.primaryContainer.withValues(
                              alpha: 0.4,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.reply_rounded,
                                size: 16,
                                color: colors.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'ตอบกลับ @${_replyingTo!.authorName}: ${_replyingTo!.content}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close, size: 16),
                                onPressed: () =>
                                    setState(() => _replyingTo = null),
                              ),
                            ],
                          ),
                        ),

                      // ช่อง Comment + ปุ่มส่ง ▷ (ตามรูปที่ 6 & 8)
                      Row(
                        children: [
                          CircleAvatar(
                            radius: isDesktopShell ? 19 : 17,
                            child: myProfile?.avatarUrl != null
                                ? ClipOval(
                                    child: CachedNetworkImage(
                                      imageUrl: myProfile!.avatarUrl!,
                                      width: isDesktopShell ? 38 : 34,
                                      height: isDesktopShell ? 38 : 34,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : const Icon(Icons.person, size: 18),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _commentController,
                              focusNode: _commentFocus,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => _sendComment(),
                              decoration: InputDecoration(
                                hintText: _replyingTo != null
                                    ? 'ตอบกลับ @${_replyingTo!.authorName}...'
                                    : 'Comment',
                                border: const UnderlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'ส่งความคิดเห็น',
                            onPressed: _isSending ? null : _sendComment,
                            icon: _isSending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded, size: 24),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      // รายการคอมเมนต์
                      commentsAsync.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        error: (err, _) => Text('โหลดคอมเมนต์ไม่สำเร็จ: $err'),
                        data: (comments) {
                          if (comments.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Text(
                                'ยังไม่มีคอมเมนต์ เริ่มคุยกันได้เลย!',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            );
                          }

                          final byId = {for (final c in comments) c.id: c};

                          return ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: comments.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 14),
                            itemBuilder: (context, index) {
                              final c = comments[index];
                              final replied = c.replyToId != null
                                  ? byId[c.replyToId!]
                                  : null;
                              final canDeleteComment =
                                  c.authorId == currentUserId ||
                                  (myProfile?.isAdmin ?? false);
                              final cReactions =
                                  commentReactionsMap[c.id] ?? const [];

                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  GestureDetector(
                                    onTap: () =>
                                        context.push('/user/${c.authorId}'),
                                    child: CircleAvatar(
                                      radius: 17,
                                      child: c.authorAvatarUrl != null
                                          ? ClipOval(
                                              child: CachedNetworkImage(
                                                imageUrl: c.authorAvatarUrl!,
                                                width: 34,
                                                height: 34,
                                                fit: BoxFit.cover,
                                              ),
                                            )
                                          : const Icon(Icons.person, size: 18),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (replied != null)
                                          Container(
                                            margin: const EdgeInsets.only(
                                              bottom: 4,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              border: Border(
                                                left: BorderSide(
                                                  color: colors.primary,
                                                  width: 2.5,
                                                ),
                                              ),
                                              color: colors
                                                  .surfaceContainerHighest
                                                  .withValues(alpha: 0.45),
                                            ),
                                            child: Text(
                                              'ตอบกลับ @${replied.authorName}: ${replied.content}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        Row(
                                          children: [
                                            Flexible(
                                              child: InkWell(
                                                onTap: () => context.push(
                                                  '/user/${c.authorId}',
                                                ),
                                                child: Text(
                                                  c.authorName,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 13.5,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              '- ${_formatClockTime(c.createdAt)}',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        SelectableText(
                                          c.content,
                                          style: const TextStyle(fontSize: 14),
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              onTap: () {
                                                setState(() => _replyingTo = c);
                                                _commentFocus.requestFocus();
                                              },
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                      vertical: 2,
                                                    ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.reply_rounded,
                                                      size: 14,
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                                    const SizedBox(width: 3),
                                                    Text(
                                                      'ตอบกลับ',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: colors
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            if (canDeleteComment)
                                              InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                onTap: () => _deleteComment(c),
                                                child: const Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal: 4,
                                                    vertical: 2,
                                                  ),
                                                  child: Text(
                                                    'ลบ',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: Colors.redAccent,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ReactionBar(
                                              targetType: 'comment',
                                              targetId: c.id,
                                              reactions: cReactions,
                                              onChanged: () => ref.invalidate(
                                                commentReactionsMapProvider(
                                                  widget.postId,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
