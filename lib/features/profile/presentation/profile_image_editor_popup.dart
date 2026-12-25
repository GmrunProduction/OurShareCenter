import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

Uint8List _rotate90Clockwise(Uint8List input) {
  final decoded = img.decodeImage(input);
  if (decoded == null) return input;
  var work = img.bakeOrientation(decoded);
  if (work.width > 1024 || work.height > 1024) {
    work = img.copyResize(
      work,
      width: work.width >= work.height ? 1024 : null,
      height: work.height > work.width ? 1024 : null,
    );
  }
  final rotated = img.copyRotate(work, angle: 90);
  return Uint8List.fromList(img.encodeJpg(rotated, quality: 88));
}

class ProfileImageEditorPopup extends StatefulWidget {
  final Uint8List imageBytes;
  final bool isFullPage;

  const ProfileImageEditorPopup({
    super.key,
    required this.imageBytes,
    this.isFullPage = false,
  });

  static Future<Uint8List?> show(BuildContext context, Uint8List imageBytes) {
    final isMobile = MediaQuery.sizeOf(context).width < 700;
    if (isMobile) {
      return Navigator.of(context).push<Uint8List>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) =>
              ProfileImageEditorPopup(imageBytes: imageBytes, isFullPage: true),
        ),
      );
    }

    return showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          ProfileImageEditorPopup(imageBytes: imageBytes, isFullPage: false),
    );
  }

  @override
  State<ProfileImageEditorPopup> createState() =>
      _ProfileImageEditorPopupState();
}

class _ProfileImageEditorPopupState extends State<ProfileImageEditorPopup> {
  final _cropController = CropController();
  late Uint8List _currentBytes;
  img.Image? _cachedDecoded;
  int _rotationVersion = 0;
  bool _isBusy = false;
  bool _closeAfterCrop = false;
  bool _hasAppliedCrop = false;

  @override
  void initState() {
    super.initState();
    _currentBytes = widget.imageBytes;
  }

  Future<void> _rotate() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    if (!mounted) return;

    try {
      Uint8List rotatedBytes;
      if (kIsWeb && _cachedDecoded != null) {
        final rotated = img.copyRotate(_cachedDecoded!, angle: 90);
        _cachedDecoded = rotated;
        rotatedBytes = Uint8List.fromList(img.encodeJpg(rotated, quality: 88));
      } else if (kIsWeb) {
        final decoded = img.decodeImage(_currentBytes);
        if (decoded == null) throw Exception('อ่านไฟล์รูปไม่สำเร็จ');
        var work = img.bakeOrientation(decoded);
        if (work.width > 1024 || work.height > 1024) {
          work = img.copyResize(
            work,
            width: work.width >= work.height ? 1024 : null,
            height: work.height > work.width ? 1024 : null,
          );
        }
        final rotated = img.copyRotate(work, angle: 90);
        _cachedDecoded = rotated;
        rotatedBytes = Uint8List.fromList(img.encodeJpg(rotated, quality: 88));
      } else {
        rotatedBytes = await compute(_rotate90Clockwise, _currentBytes);
      }

      if (!mounted) return;
      setState(() {
        _currentBytes = rotatedBytes;
        _rotationVersion++;
        _hasAppliedCrop = false;
        _isBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('หมุนรูปไม่สำเร็จ: $e')));
    }
  }

  void _applyCropPreview() {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _closeAfterCrop = false;
    });
    _cropController.crop();
  }

  void _confirmAndClose() {
    if (_isBusy) return;
    if (_hasAppliedCrop) {
      Navigator.of(context).pop(_currentBytes);
      return;
    }
    setState(() {
      _isBusy = true;
      _closeAfterCrop = true;
    });
    _cropController.crop();
  }

  Widget _buildCropCanvas() {
    return Container(
      color: Colors.black,
      width: double.infinity,
      child: Stack(
        children: [
          Crop(
            key: ValueKey(_rotationVersion),
            controller: _cropController,
            image: _currentBytes,
            aspectRatio: 1,
            initialRectBuilder: InitialRectBuilder.withSizeAndRatio(
              size: 0.84,
              aspectRatio: 1,
            ),
            baseColor: Colors.black,
            maskColor: Colors.black.withValues(alpha: 0.55),
            onCropped: (result) {
              if (!mounted) return;
              switch (result) {
                case CropSuccess(:final croppedImage):
                  if (_closeAfterCrop) {
                    Navigator.of(context).pop(croppedImage);
                  } else {
                    _cachedDecoded = null;
                    setState(() {
                      _currentBytes = croppedImage;
                      _rotationVersion++;
                      _hasAppliedCrop = true;
                      _isBusy = false;
                    });
                  }
                case CropFailure(:final cause):
                  setState(() => _isBusy = false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('ตัดรูปไม่สำเร็จ: $cause')),
                  );
              }
            },
          ),
          if (_isBusy)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.45),
                child: const Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildControlsRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconButton.filled(
            tooltip: 'ยืนยันใช้รูปนี้',
            onPressed: _isBusy ? null : _confirmAndClose,
            icon: const Icon(Icons.check_rounded, size: 24),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'หมุน 90°',
            onPressed: _isBusy ? null : _rotate,
            icon: const Icon(Icons.rotate_right_rounded, size: 28),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: _isBusy ? null : _applyCropPreview,
            icon: const Icon(Icons.crop_rounded, size: 18),
            label: const Text('Crop'),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'ยกเลิก',
            onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, size: 26),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dividerColor = Theme.of(context).dividerColor.withValues(alpha: 0.25);

    // ====================================================================
    // MOBILE FULL-PAGE IMAGE EDITOR (ตามแบบร่างมือถือรูปที่ 5)
    // ====================================================================
    if (widget.isFullPage) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          automaticallyImplyLeading: false,
          actions: [
            IconButton(
              tooltip: 'ปิด',
              onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded, size: 30),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(child: _buildCropCanvas()),
              Container(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Divider(height: 1, color: dividerColor),
                    _buildControlsRow(),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    // ====================================================================
    // DESKTOP POPUP DIALOG (คงเดิม 100% ตามแบบร่าง Desktop รูปที่ 7)
    // ====================================================================
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 580),
        child: Column(
          children: [
            Expanded(child: _buildCropCanvas()),
            Divider(height: 1, color: dividerColor),
            _buildControlsRow(),
          ],
        ),
      ),
    );
  }
}
