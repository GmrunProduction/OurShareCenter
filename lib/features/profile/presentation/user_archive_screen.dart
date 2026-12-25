import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:go_router/go_router.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../../feed/data/post_repository.dart';
import '../../feed/presentation/media_grid_card.dart';
import '../data/profile_repository.dart';
import 'edit_profile_popup.dart';

class UserArchiveScreen extends ConsumerStatefulWidget {
  final String userId;

  const UserArchiveScreen({super.key, required this.userId});

  @override
  ConsumerState<UserArchiveScreen> createState() => _UserArchiveScreenState();
}

class _UserArchiveScreenState extends ConsumerState<UserArchiveScreen> {
  bool _bioExpanded = false;

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(userProfileByIdProvider(widget.userId));
    final postsAsync = ref.watch(postsByAuthorProvider(widget.userId));
    final currentUserId = ref
        .watch(supabaseClientProvider)
        .auth
        .currentUser
        ?.id;
    final isMe = currentUserId == widget.userId;
    final isDesktop = MediaQuery.sizeOf(context).width >= 700;
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);

    final profile = profileAsync.value;
    final posts = postsAsync.value ?? const [];

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(userProfileByIdProvider(widget.userId));
            ref.invalidate(postsByAuthorProvider(widget.userId));
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    isDesktop ? 28 : 18,
                    isDesktop ? 28 : 18,
                    isDesktop ? 28 : 18,
                    12,
                  ),
                  child: profileAsync.when(
                    loading: () => const SizedBox(
                      height: 120,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (err, _) => Text('โหลดข้อมูลโปรไฟล์ไม่สำเร็จ: $err'),
                    data: (p) {
                      if (p == null) return const Text('ไม่พบข้อมูลผู้ใช้');

                      final bio = (p.bio ?? '').trim();
                      final isLongBio = bio.length > 75 || bio.contains('\n');

                      final infoWidget = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.displayName,
                            style:
                                (isDesktop
                                        ? theme.textTheme.headlineMedium
                                        : theme.textTheme.titleLarge)
                                    ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                p.isAdmin
                                    ? Icons.shield_outlined
                                    : Icons.person_outline,
                                size: 17,
                                color: p.isAdmin
                                    ? colors.primary
                                    : colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                p.isAdmin ? 'Admin' : 'Member',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: p.isAdmin
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Posted ${posts.length}',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          if (bio.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 520),
                              child: Wrap(
                                crossAxisAlignment: WrapCrossAlignment.end,
                                children: [
                                  Text(
                                    bio,
                                    maxLines: _bioExpanded ? null : 2,
                                    overflow: _bioExpanded
                                        ? TextOverflow.visible
                                        : TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: colors.onSurfaceVariant,
                                      height: 1.4,
                                    ),
                                  ),
                                  if (isLongBio)
                                    GestureDetector(
                                      onTap: () => setState(
                                        () => _bioExpanded = !_bioExpanded,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.only(left: 5),
                                        child: Text(
                                          _bioExpanded ? 'less' : 'more',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: colors.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      );

                      final avatarRadius = isDesktop ? 54.0 : 40.0;
                      final avatar = CircleAvatar(
                        radius: avatarRadius,
                        child: p.avatarUrl != null
                            ? ClipOval(
                                child: CachedNetworkImage(
                                  imageUrl: p.avatarUrl!,
                                  width: avatarRadius * 2,
                                  height: avatarRadius * 2,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) =>
                                      Icon(Icons.person, size: avatarRadius),
                                ),
                              )
                            : Icon(Icons.person, size: avatarRadius),
                      );

                      if (!isDesktop) {
                        // Mobile Layout (ตามรูปที่ 7): Avatar ซ้าย | ข้อมูลกลาง | ปุ่มสี่เหลี่ยม [✎] ขวา
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            avatar,
                            const SizedBox(width: 14),
                            Expanded(child: infoWidget),
                            if (isMe) ...[
                              const SizedBox(width: 6),
                              IconButton.outlined(
                                tooltip: 'Edit Profile',
                                onPressed: () =>
                                    EditProfilePopup.show(context, p),
                                style: IconButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(Icons.edit_outlined, size: 20),
                              ),
                            ],
                          ],
                        );
                      }

                      // Desktop Layout (คงเดิมตามรูปที่ 8)
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          avatar,
                          const SizedBox(width: 24),
                          Expanded(child: infoWidget),
                          if (isMe) ...[
                            const SizedBox(width: 16),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  EditProfilePopup.show(context, p),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Edit'),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ),

              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    isDesktop ? 28 : 18,
                    12,
                    isDesktop ? 28 : 18,
                    14,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.only(bottom: 4),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: colors.onSurface,
                              width: 2,
                            ),
                          ),
                        ),
                        child: Text(
                          'Post',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              postsAsync.when(
                loading: () => const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (err, _) => SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: Text('โหลดโพสต์ไม่สำเร็จ: $err')),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          profile != null
                              ? '${profile.displayName} ยังไม่ได้ลงโพสต์'
                              : 'ยังไม่มีโพสต์',
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ),
                    );
                  }

                  return SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      isDesktop ? 20 : 14,
                      0,
                      isDesktop ? 20 : 14,
                      48,
                    ),
                    sliver: SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.crossAxisExtent;
                        final cols = width >= 1200
                            ? 4
                            : width >= 760
                            ? 3
                            : 2;

                        return SliverMasonryGrid.count(
                          crossAxisCount: cols,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childCount: items.length,
                          itemBuilder: (context, i) {
                            final post = items[i];
                            return MediaGridCard(
                              post: post,
                              onTap: () => context.push('/post/${post.id}'),
                            );
                          },
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
