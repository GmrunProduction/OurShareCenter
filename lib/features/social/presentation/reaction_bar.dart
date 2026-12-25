import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_provider.dart';
import '../data/reaction_repository.dart';
import '../domain/reaction_model.dart';
import 'modern_emoji_picker.dart';

class ReactionBar extends ConsumerWidget {
  final String targetType; // 'post' หรือ 'comment'
  final String targetId;
  final List<ReactionModel> reactions;
  final VoidCallback? onChanged;

  const ReactionBar({
    super.key,
    required this.targetType,
    required this.targetId,
    required this.reactions,
    this.onChanged,
  });

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    String emoji,
    bool currentlyReacted,
  ) async {
    try {
      await ref
          .read(reactionRepositoryProvider)
          .toggleReaction(
            targetType: targetType,
            targetId: targetId,
            emoji: emoji,
            currentlyReacted: currentlyReacted,
          );
      onChanged?.call();
      if (targetType == 'post') {
        ref.invalidate(postReactionsMapProvider);
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('กด Emoji ไม่สำเร็จ: $e')));
    }
  }

  Future<void> _openEmojiPicker(
    BuildContext context,
    WidgetRef ref,
    List<ReactionSummary> summaries,
  ) async {
    final reactedEmojis = summaries
        .where((s) => s.reactedByMe)
        .map((s) => s.emoji)
        .toSet();

    final picked = await ModernEmojiPicker.show(
      context,
      reactedEmojis: reactedEmojis,
    );
    if (picked == null || !context.mounted) return;

    await _toggle(context, ref, picked, reactedEmojis.contains(picked));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUserId = ref
        .watch(supabaseClientProvider)
        .auth
        .currentUser
        ?.id;
    final summaries = ReactionSummary.group(reactions, currentUserId);
    final colors = Theme.of(context).colorScheme;

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // ปุ่ม + Emoji ด้านหน้า (หรือหลังชิปก็ได้)
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _openEmojiPicker(context, ref, summaries),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: 0.55),
              ),
            ),
            child: Icon(
              Icons.add_reaction_outlined,
              size: 17,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        ...summaries.map((s) {
          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => _toggle(context, ref, s.emoji, s.reactedByMe),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: s.reactedByMe
                    ? colors.primaryContainer
                    : colors.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: s.reactedByMe
                      ? colors.primary
                      : colors.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(s.emoji, style: const TextStyle(fontSize: 15)),
                  const SizedBox(width: 5),
                  Text(
                    '${s.count}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: s.reactedByMe
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}
