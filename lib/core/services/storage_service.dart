import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/task_model.dart';
import 'supabase_service.dart';

class StorageUploadResult {
  final bool success;
  final TaskAttachmentModel? attachment;
  final bool wasDuplicate;
  final String? errorMessage;

  const StorageUploadResult({
    required this.success,
    this.attachment,
    this.wasDuplicate = false,
    this.errorMessage,
  });
}

class StorageService {
  static StorageService? _instance;
  static StorageService get instance => _instance ??= StorageService._();
  StorageService._();

  static const String bucketName = 'task-media';
  static const int maxImageBytes = 15 * 1024 * 1024; // 15 MB
  static const int maxVideoBytes = 50 * 1024 * 1024; // 50 MB

  static const Set<String> _imageExts = {'jpg', 'jpeg', 'png', 'webp', 'gif'};
  static const Set<String> _videoExts = {'mp4', 'mov', 'webm'};

  SupabaseClient get _client => SupabaseService.instance.client;

  /// Uploads an image or video securely to private bucket `task-media/<taskId>/<userId>/...`
  /// Validates file type & size, deduplicates via SHA-256, and records metadata in `task_attachments`.
  Future<StorageUploadResult> uploadTaskAttachment({
    required String taskId,
    required File file,
    required String mediaType, // 'image' or 'video'
    required String uploaderRole, // 'leader' or 'member'
  }) async {
    final user = SupabaseService.instance.currentUser;
    if (user == null) {
      return const StorageUploadResult(success: false, errorMessage: 'Authentication required.');
    }

    if (!await file.exists()) {
      return const StorageUploadResult(success: false, errorMessage: 'தேர்ந்தெடுக்கப்பட்ட கோப்பு கிடைக்கவில்லை.');
    }

    final fileName = file.path.split(Platform.pathSeparator).last;
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';

    if (mediaType == 'image' && !_imageExts.contains(ext)) {
      return const StorageUploadResult(
        success: false,
        errorMessage: 'தவறான பட வடிவம் (JPG, PNG, WEBP, GIF மட்டுமே அனுமதிக்கப்படும்).',
      );
    }
    if (mediaType == 'video' && !_videoExts.contains(ext)) {
      return const StorageUploadResult(
        success: false,
        errorMessage: 'தவறான வீடியோ வடிவம் (MP4, MOV, WEBM மட்டுமே அனுமதிக்கப்படும்).',
      );
    }

    final bytes = await file.readAsBytes();
    final size = bytes.length;
    if (mediaType == 'image' && size > maxImageBytes) {
      return const StorageUploadResult(
        success: false,
        errorMessage: 'படத்தின் அளவு 15 MB-க்குள் இருக்க வேண்டும்.',
      );
    }
    if (mediaType == 'video' && size > maxVideoBytes) {
      return const StorageUploadResult(
        success: false,
        errorMessage: 'வீடியோ அளவு 50 MB-க்குள் இருக்க வேண்டும்.',
      );
    }

    final hash = sha256.convert(bytes).toString();
    final mimeType = mediaType == 'video'
        ? (ext == 'mov' ? 'video/quicktime' : 'video/$ext')
        : (ext == 'jpg' ? 'image/jpeg' : 'image/$ext');

    try {
      // Prevent duplicate upload for same task + user + SHA256
      final existing = await _client
          .from('task_attachments')
          .select()
          .eq('task_id', taskId)
          .eq('uploader_id', user.id)
          .eq('sha256_hash', hash)
          .maybeSingle();

      if (existing != null) {
        return StorageUploadResult(
          success: true,
          wasDuplicate: true,
          attachment: TaskAttachmentModel.fromJson(existing),
        );
      }

      final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final storagePath = '$taskId/${user.id}/${DateTime.now().millisecondsSinceEpoch}_$safeName';

      await _client.storage.from(bucketName).uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(contentType: mimeType, upsert: false),
          );

      final inserted = await _client
          .from('task_attachments')
          .insert({
            'task_id': taskId,
            'uploader_id': user.id,
            'uploader_role': uploaderRole,
            'file_path': storagePath,
            'file_name': safeName,
            'media_type': mediaType,
            'mime_type': mimeType,
            'file_size_bytes': size,
            'sha256_hash': hash,
          })
          .select()
          .single();

      return StorageUploadResult(
        success: true,
        attachment: TaskAttachmentModel.fromJson(inserted),
      );
    } catch (e) {
      return StorageUploadResult(
        success: false,
        errorMessage: 'கோப்பு பதிவேற்றத்தில் பிழை: $e',
      );
    }
  }

  /// Generates a short-lived private signed URL (5 minutes) for authorized team members only.
  Future<String?> getSignedUrl(String filePath) async {
    try {
      return await _client.storage.from(bucketName).createSignedUrl(filePath, 300);
    } catch (_) {
      return null;
    }
  }
}
