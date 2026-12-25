import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/storage/b2_storage_service.dart';
import '../../../core/supabase/supabase_provider.dart';
import '../domain/profile_model.dart';

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return ProfileRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(b2StorageServiceProvider),
  );
});

final myProfileProvider = FutureProvider<ProfileModel?>((ref) async {
  ref.watch(authStateProvider);
  return ref.watch(profileRepositoryProvider).fetchMyProfile();
});

final userProfileByIdProvider = FutureProvider.autoDispose
    .family<ProfileModel?, String>((ref, userId) async {
      return ref.watch(profileRepositoryProvider).fetchProfileById(userId);
    });

Uint8List _resizeAvatarJpeg(Uint8List input) {
  final decoded = img.decodeImage(input);
  if (decoded == null) return input;
  final resized = (decoded.width > 512 || decoded.height > 512)
      ? img.copyResize(
          decoded,
          width: decoded.width >= decoded.height ? 512 : null,
          height: decoded.height > decoded.width ? 512 : null,
        )
      : decoded;
  return Uint8List.fromList(img.encodeJpg(resized, quality: 85));
}

class ProfileRepository {
  final SupabaseClient _client;
  final B2StorageService _b2;

  ProfileRepository(this._client, this._b2);

  Future<ProfileModel?> fetchMyProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    return fetchProfileById(user.id);
  }

  Future<ProfileModel?> fetchProfileById(String userId) async {
    final data = await _client
        .from('profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();

    if (data == null) return null;

    final mutable = Map<String, dynamic>.from(data);
    final rawAvatar = mutable['avatar_url'] as String?;
    if (B2StorageService.isB2Ref(rawAvatar)) {
      mutable['avatar_url'] = await _b2.resolveSingle(rawAvatar);
    }

    return ProfileModel.fromMap(mutable);
  }

  Future<void> updateProfile({required String displayName, String? bio}) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('ยังไม่ได้เข้าสู่ระบบ');

    final trimmedBio = bio?.trim();
    await _client
        .from('profiles')
        .update({
          'display_name': displayName.trim(),
          'bio': (trimmedBio != null && trimmedBio.isNotEmpty)
              ? trimmedBio
              : null,
        })
        .eq('id', user.id);
  }

  Future<void> updateDisplayName(String displayName) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('ยังไม่ได้เข้าสู่ระบบ');

    await _client
        .from('profiles')
        .update({'display_name': displayName.trim()})
        .eq('id', user.id);
  }

  Future<String> uploadAvatarBytes(Uint8List rawBytes) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('ยังไม่ได้เข้าสู่ระบบ');

    Uint8List finalBytes = rawBytes;
    try {
      finalBytes = await compute(_resizeAvatarJpeg, rawBytes);
    } catch (_) {}

    final uploaded = await _b2.uploadFile(
      bytes: finalBytes,
      ext: 'jpg',
      mimeType: 'image/jpeg',
      isAvatar: true,
    );

    await _client
        .from('profiles')
        .update({'avatar_url': uploaded.fileUrl})
        .eq('id', user.id);

    final signedUrl = await _b2.resolveSingle(uploaded.fileUrl);
    return signedUrl ?? uploaded.fileUrl;
  }

  Future<String> uploadAvatar(XFile imageFile) async {
    final rawBytes = await imageFile.readAsBytes();
    return uploadAvatarBytes(rawBytes);
  }
}
