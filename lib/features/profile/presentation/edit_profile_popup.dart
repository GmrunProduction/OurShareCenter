import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../feed/data/post_repository.dart';
import '../data/profile_repository.dart';
import '../domain/profile_model.dart';
import 'profile_image_editor_popup.dart';

/// หน้า Edit Profile เต็มจอสำหรับมือถือ (อยู่ภายใต้ AppShell Header & Bottom Bar ตามรูปที่ 6)
class EditProfileScreen extends ConsumerWidget {
  final ProfileModel? initialProfile;

  const EditProfileScreen({super.key, this.initialProfile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = initialProfile ?? ref.watch(myProfileProvider).value;
    if (profile == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      body: _EditProfileBody(profile: profile, isMobilePage: true),
    );
  }
}

class EditProfilePopup extends StatelessWidget {
  final ProfileModel profile;

  const EditProfilePopup({super.key, required this.profile});

  static Future<void> show(BuildContext context, ProfileModel profile) {
    final isMobile = MediaQuery.sizeOf(context).width < 700;
    if (isMobile) {
      return context.push('/edit-profile', extra: profile);
    }

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EditProfilePopup(profile: profile),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 580),
        child: _EditProfileBody(profile: profile, isMobilePage: false),
      ),
    );
  }
}

class _EditProfileBody extends ConsumerStatefulWidget {
  final ProfileModel profile;
  final bool isMobilePage;

  const _EditProfileBody({required this.profile, required this.isMobilePage});

  @override
  ConsumerState<_EditProfileBody> createState() => _EditProfileBodyState();
}

class _EditProfileBodyState extends ConsumerState<_EditProfileBody> {
  late final TextEditingController _nameController;
  late final TextEditingController _bioController;
  final _nameFocus = FocusNode();
  bool _editingName = false;
  Uint8List? _croppedAvatarBytes;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.profile.displayName);
    _bioController = TextEditingController(text: widget.profile.bio ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _pickAndCropPhoto() async {
    if (_isSaving) return;
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 90,
    );
    if (picked == null) return;

    final rawBytes = await picked.readAsBytes();
    if (!mounted) return;

    final cropped = await ProfileImageEditorPopup.show(context, rawBytes);
    if (cropped != null && mounted) {
      setState(() => _croppedAvatarBytes = cropped);
    }
  }

  Future<void> _save() async {
    final newName = _nameController.text.trim();
    if (newName.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('กรุณากรอกชื่อที่แสดง')));
      return;
    }

    setState(() => _isSaving = true);
    try {
      final repo = ref.read(profileRepositoryProvider);
      if (_croppedAvatarBytes != null) {
        await repo.uploadAvatarBytes(_croppedAvatarBytes!);
      }
      await repo.updateProfile(displayName: newName, bio: _bioController.text);

      ref.invalidate(myProfileProvider);
      ref.invalidate(userProfileByIdProvider(widget.profile.id));
      ref.invalidate(feedPostsProvider);

      if (!mounted) return;
      if (widget.isMobilePage) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/user/${widget.profile.id}');
        }
      } else {
        Navigator.of(context).pop();
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('บันทึกโปรไฟล์เรียบร้อย!')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('บันทึกไม่สำเร็จ: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Widget _buildAvatarImage(double radius) {
    final size = radius * 2;
    return CircleAvatar(
      radius: radius,
      child: _croppedAvatarBytes != null
          ? ClipOval(
              child: Image.memory(
                _croppedAvatarBytes!,
                width: size,
                height: size,
                fit: BoxFit.cover,
              ),
            )
          : widget.profile.avatarUrl != null
          ? ClipOval(
              child: CachedNetworkImage(
                imageUrl: widget.profile.avatarUrl!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => Icon(Icons.person, size: radius),
              ),
            )
          : Icon(Icons.person, size: radius),
    );
  }

  Widget _buildNameEditor(BuildContext context, {double fontSize = 22}) {
    if (_editingName) {
      return Row(
        children: [
          Expanded(
            child: TextField(
              controller: _nameController,
              focusNode: _nameFocus,
              enabled: !_isSaving,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => setState(() => _editingName = false),
              style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.bold),
              decoration: const InputDecoration(
                isDense: true,
                border: UnderlineInputBorder(),
                hintText: 'ชื่อที่แสดง',
              ),
            ),
          ),
          IconButton(
            tooltip: 'ตกลง',
            onPressed: () => setState(() => _editingName = false),
            icon: const Icon(Icons.check_rounded),
          ),
        ],
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: _isSaving
          ? null
          : () {
              setState(() => _editingName = true);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _nameFocus.requestFocus();
              });
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: Theme.of(context).dividerColor,
                      width: 1.5,
                    ),
                  ),
                ),
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  _nameController.text.isEmpty
                      ? 'ชื่อที่แสดง'
                      : _nameController.text,
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.edit_outlined, size: 22),
          ],
        ),
      ),
    );
  }

  Widget _buildSaveButton() {
    return FilledButton(
      onPressed: _isSaving ? null : _save,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: _isSaving
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Text('Save', style: TextStyle(fontWeight: FontWeight.w600)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dividerColor = Theme.of(context).dividerColor.withValues(alpha: 0.25);

    // ====================================================================
    // MOBILE FULL-PAGE EDIT PROFILE (ตามแบบร่างมือถือรูปที่ 6)
    // ====================================================================
    if (widget.isMobilePage) {
      return Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Avatar + ปุ่มวงกลม + มุมขวาล่างตามรูปที่ 6
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          GestureDetector(
                            onTap: _isSaving ? null : _pickAndCropPhoto,
                            child: _buildAvatarImage(46),
                          ),
                          Positioned(
                            right: -2,
                            bottom: -2,
                            child: Material(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              shape: CircleBorder(
                                side: BorderSide(
                                  color: Theme.of(context).colorScheme.surface,
                                  width: 2,
                                ),
                              ),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _isSaving ? null : _pickAndCropPhoto,
                                child: SizedBox(
                                  width: 32,
                                  height: 32,
                                  child: Icon(
                                    Icons.add_rounded,
                                    size: 20,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 18),
                      Expanded(child: _buildNameEditor(context, fontSize: 20)),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Description',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _bioController,
                    enabled: !_isSaving,
                    minLines: 7,
                    maxLines: 10,
                    maxLength: 300,
                    decoration: InputDecoration(
                      hintText: 'เขียนแนะนำตัวสั้นๆ...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
            child: Align(
              alignment: Alignment.centerRight,
              child: _buildSaveButton(),
            ),
          ),
        ],
      );
    }

    // ====================================================================
    // DESKTOP POPUP DIALOG (คงเดิม 100% ตามแบบร่าง Desktop รูปที่ 9)
    // ====================================================================
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 12, 10),
          child: Row(
            children: [
              Text(
                'Edit profile',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'ปิด',
                onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, size: 26),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: dividerColor),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 190,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildAvatarImage(64),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        onPressed: _isSaving ? null : _pickAndCropPhoto,
                        icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                        label: const Text('Add photo'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 28),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildNameEditor(context, fontSize: 22),
                      const SizedBox(height: 18),
                      Text(
                        'Description',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _bioController,
                        enabled: !_isSaving,
                        minLines: 6,
                        maxLines: 8,
                        maxLength: 300,
                        decoration: InputDecoration(
                          hintText: 'เขียนแนะนำตัวสั้นๆ...',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: dividerColor),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [_buildSaveButton()],
          ),
        ),
      ],
    );
  }
}
