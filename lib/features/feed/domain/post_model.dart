import '../../../core/utils/file_helper.dart';

class AttachmentModel {
  final String id;
  final String postId;
  final String fileName;
  final String storagePath;
  final String fileUrl;
  final String mimeType;
  final int fileSize;
  final String? thumbnailUrl;
  final DateTime createdAt;

  const AttachmentModel({
    required this.id,
    required this.postId,
    required this.fileName,
    required this.storagePath,
    required this.fileUrl,
    required this.mimeType,
    required this.fileSize,
    this.thumbnailUrl,
    required this.createdAt,
  });

  bool get isImage => mimeType.startsWith('image/');
  bool get isVideo => mimeType.startsWith('video/');
  bool get isAudio => mimeType.startsWith('audio/');
  bool get isPdf => mimeType == 'application/pdf';
  String get formattedSize => FileHelper.formatFileSize(fileSize);

  factory AttachmentModel.fromMap(Map<String, dynamic> map) {
    return AttachmentModel(
      id: map['id'] as String,
      postId: map['post_id'] as String,
      fileName: map['file_name'] as String,
      storagePath: map['storage_path'] as String,
      fileUrl: map['file_url'] as String,
      mimeType: map['mime_type'] as String,
      fileSize: (map['file_size'] as num).toInt(),
      thumbnailUrl: map['thumbnail_url'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class PostModel {
  final String id;
  final String? channelId;
  final String channelName;
  final String authorId;
  final String authorName;
  final String? authorAvatarUrl;
  final String? title;
  final String? caption;
  final DateTime createdAt;
  final List<AttachmentModel> attachments;

  const PostModel({
    required this.id,
    this.channelId,
    required this.channelName,
    required this.authorId,
    required this.authorName,
    this.authorAvatarUrl,
    this.title,
    this.caption,
    required this.createdAt,
    required this.attachments,
  });

  /// ชื่อที่จะแสดงบนการ์ด (ใช้ Name ที่ตั้งไว้ ถ้าไม่มีจะใช้ชื่อไฟล์แรกแทน)
  String get displayTitle {
    final cleanTitle = title?.trim();
    if (cleanTitle != null && cleanTitle.isNotEmpty) return cleanTitle;
    if (attachments.isNotEmpty) return attachments.first.fileName;
    final cleanCaption = caption?.trim();
    if (cleanCaption != null && cleanCaption.isNotEmpty) return cleanCaption;
    return 'Untitled';
  }

  factory PostModel.fromMap(Map<String, dynamic> map) {
    final profileMap = map['profiles'] as Map<String, dynamic>?;
    final channelMap = map['channels'] as Map<String, dynamic>?;
    final rawAttachments = (map['attachments'] as List?) ?? const [];

    final attachments =
        rawAttachments
            .map((e) => AttachmentModel.fromMap(e as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    return PostModel(
      id: map['id'] as String,
      channelId: map['channel_id'] as String?,
      channelName: (channelMap?['name'] as String?) ?? 'General',
      authorId: map['author_id'] as String,
      authorName: (profileMap?['display_name'] as String?) ?? 'สมาชิก',
      authorAvatarUrl: profileMap?['avatar_url'] as String?,
      title: map['title'] as String?,
      caption: map['caption'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      attachments: attachments,
    );
  }
}
