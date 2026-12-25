import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';

import '../../feed/data/post_repository.dart';

enum _MediaCategory { all, image, video }

class CustomPhotoPicker extends StatefulWidget {
  final bool singleSelect;
  final bool imagesOnly;

  const CustomPhotoPicker({
    super.key,
    this.singleSelect = false,
    this.imagesOnly = false,
  });

  static Future<List<PickedUploadFile>?> show(
    BuildContext context, {
    bool singleSelect = false,
    bool imagesOnly = false,
  }) {
    return Navigator.of(context).push<List<PickedUploadFile>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => CustomPhotoPicker(
          singleSelect: singleSelect,
          imagesOnly: imagesOnly,
        ),
      ),
    );
  }

  @override
  State<CustomPhotoPicker> createState() => _CustomPhotoPickerState();
}

class _CustomPhotoPickerState extends State<CustomPhotoPicker> {
  static const int _pageSize = 60;

  final _scrollController = ScrollController();

  late _MediaCategory _category;
  PermissionState? _permissionState;
  List<({AssetPathEntity album, int count})> _albums = [];
  AssetPathEntity? _selectedAlbum;
  int _selectedAlbumCount = 0;

  final List<AssetEntity> _assets = [];
  final List<AssetEntity> _selected = [];

  bool _isLoadingAlbums = true;
  bool _isLoadingAssets = false;
  bool _isLoadingMore = false;
  bool _isSubmitting = false;
  bool _hasMore = true;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _category = widget.imagesOnly ? _MediaCategory.image : _MediaCategory.all;
    _scrollController.addListener(_onScroll);
    _initAndLoad();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  RequestType get _requestType => switch (_category) {
    _MediaCategory.all => RequestType.common,
    _MediaCategory.image => RequestType.image,
    _MediaCategory.video => RequestType.video,
  };

  void _onScroll() {
    if (_isLoadingMore || !_hasMore || _isLoadingAssets) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 400) {
      _loadMoreAssets();
    }
  }

  Future<void> _initAndLoad() async {
    setState(() => _isLoadingAlbums = true);

    final ps = await PhotoManager.requestPermissionExtend(
      requestOption: PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: widget.imagesOnly ? RequestType.image : RequestType.common,
          mediaLocation: false,
        ),
      ),
    );

    if (!mounted) return;
    setState(() => _permissionState = ps);

    if (!ps.hasAccess) {
      setState(() => _isLoadingAlbums = false);
      return;
    }

    await _loadAlbums();
  }

  Future<void> _loadAlbums() async {
    setState(() {
      _isLoadingAlbums = true;
      _assets.clear();
    });

    final filter = FilterOptionGroup(
      imageOption: const FilterOption(
        sizeConstraint: SizeConstraint(ignoreSize: true),
      ),
    );

    final paths = await PhotoManager.getAssetPathList(
      type: _requestType,
      filterOption: filter,
    );

    final entries = <({AssetPathEntity album, int count})>[];
    for (final path in paths) {
      final count = await path.assetCountAsync;
      if (count > 0 || path.isAll) {
        entries.add((album: path, count: count));
      }
    }

    if (!mounted) return;

    if (entries.isEmpty) {
      setState(() {
        _albums = [];
        _selectedAlbum = null;
        _selectedAlbumCount = 0;
        _isLoadingAlbums = false;
        _hasMore = false;
      });
      return;
    }

    // พยายามคงชื่ออัลบั้มเดิมไว้ตอนสลับหมวดหมู่
    final prevName = _selectedAlbum?.name;
    final matched = prevName == null
        ? entries.first
        : entries.firstWhere(
            (e) => e.album.name == prevName,
            orElse: () => entries.first,
          );

    setState(() {
      _albums = entries;
      _selectedAlbum = matched.album;
      _selectedAlbumCount = matched.count;
      _isLoadingAlbums = false;
    });

    await _loadFirstPage();
  }

  Future<void> _loadFirstPage() async {
    final album = _selectedAlbum;
    if (album == null) return;

    setState(() {
      _isLoadingAssets = true;
      _currentPage = 0;
      _assets.clear();
      _hasMore = true;
    });

    final items = await album.getAssetListPaged(page: 0, size: _pageSize);
    if (!mounted) return;

    setState(() {
      _assets.addAll(items);
      _isLoadingAssets = false;
      _hasMore = _assets.length < _selectedAlbumCount && items.isNotEmpty;
    });
  }

  Future<void> _loadMoreAssets() async {
    final album = _selectedAlbum;
    if (album == null) return;

    setState(() => _isLoadingMore = true);
    final nextPage = _currentPage + 1;
    final items = await album.getAssetListPaged(
      page: nextPage,
      size: _pageSize,
    );
    if (!mounted) return;

    setState(() {
      _currentPage = nextPage;
      _assets.addAll(items);
      _isLoadingMore = false;
      _hasMore = _assets.length < _selectedAlbumCount && items.isNotEmpty;
    });
  }

  void _changeCategory(_MediaCategory next) {
    if (_category == next) return;
    setState(() => _category = next);
    _loadAlbums();
  }

  void _openAlbumSheet() {
    if (_albums.isEmpty) return;

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final colors = Theme.of(ctx).colorScheme;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: colors.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'เลือกอัลบั้ม',
                  style: Theme.of(ctx).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _albums.length,
                itemBuilder: (_, i) {
                  final entry = _albums[i];
                  final isCurrent = entry.album.id == _selectedAlbum?.id;
                  final displayName = entry.album.isAll
                      ? 'Recent (ทั้งหมด)'
                      : entry.album.name;

                  return ListTile(
                    leading: Icon(
                      entry.album.name == 'OurImages'
                          ? Icons.folder_special_outlined
                          : entry.album.isAll
                          ? Icons.photo_library_outlined
                          : Icons.folder_outlined,
                      color: isCurrent ? colors.primary : null,
                    ),
                    title: Text(
                      displayName,
                      style: TextStyle(
                        fontWeight: isCurrent
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: isCurrent ? colors.primary : null,
                      ),
                    ),
                    trailing: Text(
                      '${entry.count}',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      if (!isCurrent) {
                        setState(() {
                          _selectedAlbum = entry.album;
                          _selectedAlbumCount = entry.count;
                        });
                        _loadFirstPage();
                      }
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        );
      },
    );
  }

  Future<void> _toggleSelect(AssetEntity entity) async {
    if (_isSubmitting) return;

    if (widget.singleSelect) {
      final converted = await _convertEntities([entity]);
      if (mounted) Navigator.of(context).pop(converted);
      return;
    }

    setState(() {
      final idx = _selected.indexWhere((e) => e.id == entity.id);
      if (idx >= 0) {
        _selected.removeAt(idx);
      } else {
        _selected.add(entity);
      }
    });
  }

  Future<List<PickedUploadFile>> _convertEntities(
    List<AssetEntity> entities,
  ) async {
    final result = <PickedUploadFile>[];
    for (final e in entities) {
      final rawTitle = (await e.titleAsync).trim();
      final fallbackExt = e.type == AssetType.video ? '.mp4' : '.jpg';
      final fileName = rawTitle.isNotEmpty
          ? (p.extension(rawTitle).isNotEmpty
                ? rawTitle
                : '$rawTitle$fallbackExt')
          : 'media_${e.id}$fallbackExt';

      int size = 0;
      try {
        final f = await e.file;
        if (f != null) size = await f.length();
      } catch (_) {}

      result.add(
        PickedUploadFile(
          name: fileName,
          size: size,
          readBytes: () async {
            final f = await e.file;
            if (f != null) return await f.readAsBytes();
            final bytes = await e.originBytes;
            if (bytes != null && bytes.isNotEmpty) return bytes;
            throw Exception('ไม่สามารถอ่านไฟล์ "$fileName" ได้');
          },
        ),
      );
    }
    return result;
  }

  Future<void> _confirmSelection() async {
    if (_selected.isEmpty || _isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final files = await _convertEntities(_selected);
      if (!mounted) return;
      Navigator.of(context).pop(files);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('เตรียมไฟล์ไม่สำเร็จ: $e')));
    }
  }

  /// ปุ่มลัดเปิด Google Photos / แอปรูปภาพบนคลาวด์
  Future<void> _openGooglePhotosFallback() async {
    if (_isSubmitting) return;
    final picked = await FilePicker.pickFiles(type: FileType.image);
    if (picked.isEmpty) return;

    final result = <PickedUploadFile>[];
    for (final f in picked) {
      final size = f.lengthSync() ?? (await f.length()) ?? 0;
      result.add(
        PickedUploadFile(name: f.name, size: size, readBytes: f.readAsBytes),
      );
    }

    if (mounted) Navigator.of(context).pop(result);
  }

  void _showPreview(AssetEntity entity) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AssetEntityImage(
                  entity,
                  isOriginal: entity.type == AssetType.image,
                  thumbnailSize: const ThumbnailSize.square(800),
                  fit: BoxFit.contain,
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(int totalSeconds) {
    final d = Duration(seconds: totalSeconds);
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$s';
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dividerColor = Theme.of(context).dividerColor.withValues(alpha: 0.22);
    final hasAccess = _permissionState?.hasAccess ?? false;
    final isLimited = _permissionState == PermissionState.limited;
    final albumTitle = _selectedAlbum == null
        ? 'Gallery'
        : (_selectedAlbum!.isAll ? 'Recent' : _selectedAlbum!.name);

    return Scaffold(
      body: Column(
        children: [
          // Header 54px: X ซ้าย | Dropdown อัลบั้มกลาง | ปุ่มลัด Google Photos ขวา
          Container(
            color: colors.surfaceContainerLow,
            child: SafeArea(
              bottom: false,
              child: Container(
                height: 54,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: dividerColor)),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'ปิด',
                      onPressed: _isSubmitting
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 26),
                    ),
                    Expanded(
                      child: Center(
                        child: hasAccess
                            ? InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: _openAlbumSheet,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceContainerHighest
                                        .withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          albumTitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        size: 20,
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : const Text(
                                'Gallery',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'เลือกจาก Google Photos (Cloud)',
                      onPressed: _openGooglePhotosFallback,
                      icon: const Icon(Icons.collections_outlined, size: 23),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // แถบแยกหมวดหมู่: ทั้งหมด | รูปภาพ | วิดีโอ
          if (hasAccess && !widget.imagesOnly)
            Container(
              width: double.infinity,
              color: colors.surfaceContainerLow,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      avatar: const Icon(Icons.all_inclusive, size: 16),
                      label: const Text('ทั้งหมด'),
                      selected: _category == _MediaCategory.all,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => _changeCategory(_MediaCategory.all),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      avatar: const Icon(Icons.image_outlined, size: 16),
                      label: const Text('รูปภาพ'),
                      selected: _category == _MediaCategory.image,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => _changeCategory(_MediaCategory.image),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      avatar: const Icon(Icons.videocam_outlined, size: 16),
                      label: const Text('วิดีโอ'),
                      selected: _category == _MediaCategory.video,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => _changeCategory(_MediaCategory.video),
                    ),
                  ],
                ),
              ),
            ),

          // แถบแจ้งเตือนสิทธิ์แบบจำกัด (Android 14+ Selected Photos)
          if (isLimited)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: colors.primaryContainer.withValues(alpha: 0.4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'อนุญาตเข้าถึงเฉพาะบางรูป',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await PhotoManager.presentLimited(type: _requestType);
                      await _loadAlbums();
                    },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('เลือกเพิ่ม'),
                  ),
                ],
              ),
            ),

          // พื้นที่ Grid แสดงรูปและวิดีโอ
          Expanded(
            child: _isLoadingAlbums
                ? const Center(child: CircularProgressIndicator())
                : !hasAccess
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.photo_library_outlined,
                            size: 60,
                            color: colors.outline,
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'ต้องการสิทธิ์เข้าถึงรูปภาพและวิดีโอในเครื่อง',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () => PhotoManager.openSetting(),
                            child: const Text('เปิดการตั้งค่าสิทธิ์แอป'),
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: _openGooglePhotosFallback,
                            icon: const Icon(Icons.collections_outlined),
                            label: const Text('เลือกจาก Google Photos แทน'),
                          ),
                        ],
                      ),
                    ),
                  )
                : _isLoadingAssets
                ? const Center(child: CircularProgressIndicator())
                : _assets.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.hide_image_outlined,
                          size: 52,
                          color: colors.outline,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'ไม่พบไฟล์ในหมวดนี้',
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                        const SizedBox(height: 10),
                        TextButton.icon(
                          onPressed: _openGooglePhotosFallback,
                          icon: const Icon(Icons.collections_outlined),
                          label: const Text('เลือกจาก Google Photos'),
                        ),
                      ],
                    ),
                  )
                : GridView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(4),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 4,
                          mainAxisSpacing: 4,
                        ),
                    itemCount: _assets.length + (_isLoadingMore ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index >= _assets.length) {
                        return const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        );
                      }

                      final entity = _assets[index];
                      final selectedIdx = _selected.indexWhere(
                        (e) => e.id == entity.id,
                      );
                      final isSelected = selectedIdx >= 0;

                      return GestureDetector(
                        onTap: () => _toggleSelect(entity),
                        onLongPress: () => _showPreview(entity),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AssetEntityImage(
                              entity,
                              isOriginal: false,
                              thumbnailSize: const ThumbnailSize.square(260),
                              thumbnailFormat: ThumbnailFormat.jpeg,
                              fit: BoxFit.cover,
                            ),
                            if (isSelected)
                              Container(
                                decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: 0.25),
                                  border: Border.all(
                                    color: colors.primary,
                                    width: 3,
                                  ),
                                ),
                              ),
                            if (entity.type == AssetType.video)
                              Positioned(
                                right: 5,
                                bottom: 5,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.7),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.play_arrow_rounded,
                                        color: Colors.white,
                                        size: 13,
                                      ),
                                      Text(
                                        _formatDuration(entity.duration),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            if (!widget.singleSelect)
                              Positioned(
                                top: 6,
                                right: 6,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 140),
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isSelected
                                        ? colors.primary
                                        : Colors.black.withValues(alpha: 0.35),
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 1.6,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: isSelected
                                      ? Text(
                                          '${selectedIdx + 1}',
                                          style: TextStyle(
                                            color: colors.onPrimary,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),

          // Footer Bar (โหมดเลือกหลายไฟล์)
          if (hasAccess && !widget.singleSelect)
            Container(
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                border: Border(top: BorderSide(color: dividerColor)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _selected.isEmpty
                              ? 'แตะเลือกไฟล์ (กดค้างเพื่อดูพรีวิว)'
                              : 'เลือกแล้ว ${_selected.length} ไฟล์',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: _selected.isNotEmpty
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: _selected.isNotEmpty
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      FilledButton(
                        onPressed: (_selected.isEmpty || _isSubmitting)
                            ? null
                            : _confirmSelection,
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text('ยืนยัน (${_selected.length})'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
