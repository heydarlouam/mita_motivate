import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Persistent, device-only cache for audio files.
/// Cached files are never uploaded or included in account synchronization.
class LocalAudioCacheService {
  LocalAudioCacheService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  final Map<String, Future<File>> _inFlight = <String, Future<File>>{};

  Future<String?> getCachedPath({
    required String bucketId,
    required String objectPath,
  }) async {
    final cacheKey = sha256.convert(utf8.encode('$bucketId/$objectPath')).toString();
    final extension = _safeExtension(objectPath);
    final directory = await getApplicationSupportDirectory();
    final file = File('${directory.path}/audio_cache/$cacheKey.$extension');
    if (await file.exists() && await file.length() > 0) {
      return file.path;
    }
    return null;
  }

  /// Starts a persistent download without making playback wait for it.
  Future<void> prefetchInBackground({
    required String bucketId,
    required String objectPath,
  }) async {
    try {
      await getOrDownload(bucketId: bucketId, objectPath: objectPath);
    } catch (error) {
      // Playback continues from the streaming URL if the cache download fails.
      // A later playback attempt can retry the cache.
    }
  }

  Future<String> getOrDownload({
    required String bucketId,
    required String objectPath,
  }) async {
    final cacheKey = sha256.convert(utf8.encode('$bucketId/$objectPath')).toString();
    final extension = _safeExtension(objectPath);
    final directory = await getApplicationSupportDirectory();
    final audioDirectory = Directory('${directory.path}/audio_cache');
    if (!await audioDirectory.exists()) {
      await audioDirectory.create(recursive: true);
    }

    final file = File('${audioDirectory.path}/$cacheKey.$extension');
    if (await file.exists() && await file.length() > 0) {
      return file.path;
    }

    final active = _inFlight[cacheKey];
    if (active != null) return (await active).path;

    final request = _download(file, bucketId, objectPath);
    _inFlight[cacheKey] = request;
    try {
      return (await request).path;
    } finally {
      if (identical(_inFlight[cacheKey], request)) {
        _inFlight.remove(cacheKey);
      }
    }
  }

  Future<File> _download(
    File destination,
    String bucketId,
    String objectPath,
  ) async {
    final temporary = File('${destination.path}.part');
    try {
      final bytes = await _client.storage.from(bucketId).download(objectPath);
      if (bytes.isEmpty) {
        throw StateError('Downloaded audio file is empty.');
      }
      await temporary.writeAsBytes(bytes, flush: true);
      if (await destination.exists()) {
        await destination.delete();
      }
      return await temporary.rename(destination.path);
    } catch (_) {
      if (await temporary.exists()) {
        await temporary.delete();
      }
      rethrow;
    }
  }

  String _safeExtension(String objectPath) {
    final name = objectPath.split('/').last;
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return 'audio';
    final extension = name.substring(dot + 1).toLowerCase();
    return RegExp(r'^[a-z0-9]{1,8}$').hasMatch(extension)
        ? extension
        : 'audio';
  }
}
