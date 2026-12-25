import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ModernEmojiPicker extends StatefulWidget {
  final Set<String> reactedEmojis;
  final bool isSheet;

  const ModernEmojiPicker({
    super.key,
    required this.reactedEmojis,
    required this.isSheet,
  });

  static Future<String?> show(
    BuildContext context, {
    required Set<String> reactedEmojis,
  }) {
    final isMobile = MediaQuery.sizeOf(context).width < 700;

    if (isMobile) {
      return showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) =>
            ModernEmojiPicker(reactedEmojis: reactedEmojis, isSheet: true),
      );
    }

    return showDialog<String>(
      context: context,
      barrierColor: Colors.black26,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(24),
        child: ModernEmojiPicker(reactedEmojis: reactedEmojis, isSheet: false),
      ),
    );
  }

  @override
  State<ModernEmojiPicker> createState() => _ModernEmojiPickerState();
}

class _ModernEmojiPickerState extends State<ModernEmojiPicker> {
  static const _recentKey = 'oursharecenter_recent_emojis';
  static const _quickDefaults = [
    '👍',
    '❤️',
    '😂',
    '🔥',
    '😮',
    '🎉',
    '👏',
    '😢',
  ];

  final _searchController = TextEditingController();
  final _prefs = SharedPreferencesAsync();
  final List<CategoryEmoji> _categories = defaultEmojiSet;

  List<String> _recentEmojis = [];
  Category _selectedCategory = Category.SMILEYS;
  String _searchQuery = '';
  Emoji? _hoveredEmoji;

  @override
  void initState() {
    super.initState();
    _loadRecents();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRecents() async {
    try {
      final saved = await _prefs.getStringList(_recentKey);
      if (saved != null && saved.isNotEmpty && mounted) {
        setState(() {
          _recentEmojis = saved;
          _selectedCategory = Category.RECENT;
        });
      }
    } catch (_) {}
  }

  Future<void> _selectEmoji(String glyph) async {
    final updated = [
      glyph,
      ..._recentEmojis.where((e) => e != glyph),
    ].take(24).toList();
    try {
      await _prefs.setStringList(_recentKey, updated);
    } catch (_) {}

    if (mounted) Navigator.of(context).pop(glyph);
  }

  IconData _iconForCategory(Category category) {
    return switch (category) {
      Category.RECENT => Icons.schedule_rounded,
      Category.SMILEYS => Icons.sentiment_satisfied_alt_rounded,
      Category.ANIMALS => Icons.pets_rounded,
      Category.FOODS => Icons.restaurant_rounded,
      Category.ACTIVITIES => Icons.sports_soccer_rounded,
      Category.TRAVEL => Icons.flight_rounded,
      Category.OBJECTS => Icons.lightbulb_outline_rounded,
      Category.SYMBOLS => Icons.tag_rounded,
      Category.FLAGS => Icons.flag_outlined,
    };
  }

  String _labelForCategory(Category category) {
    return switch (category) {
      Category.RECENT => 'Recently Used',
      Category.SMILEYS => 'Smileys & People',
      Category.ANIMALS => 'Animals & Nature',
      Category.FOODS => 'Food & Drink',
      Category.ACTIVITIES => 'Activities',
      Category.TRAVEL => 'Travel & Places',
      Category.OBJECTS => 'Objects',
      Category.SYMBOLS => 'Symbols',
      Category.FLAGS => 'Flags',
    };
  }

  List<Emoji> _currentEmojis() {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      final matches = <Emoji>[];
      for (final cat in _categories) {
        for (final e in cat.emoji) {
          if (e.name.toLowerCase().contains(q)) {
            matches.add(e);
          }
        }
      }
      return matches;
    }

    if (_selectedCategory == Category.RECENT) {
      final nameMap = <String, String>{};
      for (final cat in _categories) {
        for (final e in cat.emoji) {
          nameMap[e.emoji] = e.name;
        }
      }
      return _recentEmojis
          .map((g) => Emoji(g, nameMap[g] ?? 'Recent'))
          .toList();
    }

    return _categories
        .firstWhere(
          (c) => c.category == _selectedCategory,
          orElse: () => _categories.first,
        )
        .emoji;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dividerColor = theme.dividerColor.withValues(alpha: 0.22);
    final emojis = _currentEmojis();
    final isSearching = _searchQuery.trim().isNotEmpty;
    final bottomInset = widget.isSheet
        ? MediaQuery.viewInsetsOf(context).bottom
        : 0.0;

    final allTabs = <Category>[
      if (_recentEmojis.isNotEmpty) Category.RECENT,
      ..._categories.map((c) => c.category),
    ];

    final content = Container(
      width: widget.isSheet ? double.infinity : 396,
      height: widget.isSheet ? MediaQuery.sizeOf(context).height * 0.58 : 472,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: widget.isSheet
            ? const BorderRadius.vertical(top: Radius.circular(24))
            : BorderRadius.circular(20),
        border: Border.all(color: dividerColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (widget.isSheet)
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 2),
              decoration: BoxDecoration(
                color: colors.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),

          Padding(
            padding: EdgeInsets.fromLTRB(14, widget.isSheet ? 10 : 14, 14, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _quickDefaults.map((glyph) {
                  final isMine = widget.reactedEmojis.contains(glyph);
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _EmojiTile(
                      emoji: Emoji(glyph, 'Quick React'),
                      isSelected: isMine,
                      size: 40,
                      fontSize: 22,
                      onTap: () => _selectEmoji(glyph),
                      onHoverChanged: (hovering) {
                        if (widget.isSheet) return;
                        setState(() {
                          _hoveredEmoji = hovering
                              ? Emoji(glyph, 'Quick React')
                              : null;
                        });
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v),
              decoration: InputDecoration(
                hintText: 'Search emoji (เช่น fire, heart, cat)...',
                hintStyle: TextStyle(
                  fontSize: 13.5,
                  color: colors.onSurfaceVariant.withValues(alpha: 0.75),
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: colors.onSurfaceVariant,
                ),
                suffixIcon: isSearching
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: colors.surfaceContainerLow,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          if (!isSearching)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: allTabs.map((cat) {
                    final selected = cat == _selectedCategory;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Tooltip(
                        message: _labelForCategory(cat),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() => _selectedCategory = cat),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? colors.primaryContainer
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              _iconForCategory(cat),
                              size: 20,
                              color: selected
                                  ? colors.onPrimaryContainer
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),

          Divider(height: 1, color: dividerColor),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              isSearching
                  ? 'ผลการค้นหา (${emojis.length})'
                  : _labelForCategory(_selectedCategory),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),

          Expanded(
            child: emojis.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.sentiment_dissatisfied_outlined,
                          size: 38,
                          color: colors.outline,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'ไม่พบ Emoji ที่ตรงกับ "$_searchQuery"',
                          style: TextStyle(
                            fontSize: 13,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 8,
                          mainAxisSpacing: 4,
                          crossAxisSpacing: 4,
                        ),
                    itemCount: emojis.length,
                    itemBuilder: (context, index) {
                      final emoji = emojis[index];
                      final isMine = widget.reactedEmojis.contains(emoji.emoji);

                      return _EmojiTile(
                        emoji: emoji,
                        isSelected: isMine,
                        fontSize: 23,
                        onTap: () => _selectEmoji(emoji.emoji),
                        onHoverChanged: (hovering) {
                          if (widget.isSheet) return;
                          setState(() {
                            _hoveredEmoji = hovering ? emoji : null;
                          });
                        },
                      );
                    },
                  ),
          ),

          if (!widget.isSheet) ...[
            Divider(height: 1, color: dividerColor),
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              color: colors.surfaceContainerLow,
              child: Row(
                children: [
                  if (_hoveredEmoji != null) ...[
                    Text(
                      _hoveredEmoji!.emoji,
                      style: DefaultEmojiTextStyle.copyWith(fontSize: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _hoveredEmoji!.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ] else
                    Text(
                      'ชี้หรือกดเลือก Emoji ที่ต้องการ',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    if (widget.isSheet) {
      return Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: content,
      );
    }

    return content;
  }
}

class _EmojiTile extends StatefulWidget {
  final Emoji emoji;
  final bool isSelected;
  final double? size;
  final double fontSize;
  final VoidCallback onTap;
  final ValueChanged<bool> onHoverChanged;

  const _EmojiTile({
    required this.emoji,
    required this.isSelected,
    this.size,
    required this.fontSize,
    required this.onTap,
    required this.onHoverChanged,
  });

  @override
  State<_EmojiTile> createState() => _EmojiTileState();
}

class _EmojiTileState extends State<_EmojiTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hovered = true);
        widget.onHoverChanged(true);
      },
      onExit: (_) {
        setState(() => _hovered = false);
        widget.onHoverChanged(false);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.isSelected
                ? colors.primaryContainer
                : _hovered
                ? colors.onSurface.withValues(alpha: 0.1)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: widget.isSelected
                ? Border.all(color: colors.primary, width: 1.3)
                : null,
          ),
          alignment: Alignment.center,
          child: AnimatedScale(
            duration: const Duration(milliseconds: 110),
            scale: _hovered ? 1.2 : 1.0,
            child: Text(
              widget.emoji.emoji,
              style: DefaultEmojiTextStyle.copyWith(fontSize: widget.fontSize),
            ),
          ),
        ),
      ),
    );
  }
}
