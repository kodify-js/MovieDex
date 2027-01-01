// MovieDex - Android helpers for local videos (see MainActivity.kt).
//
// Part of MovieDex - MIT Licensed

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:moviedex/services/media_library.dart';
import 'package:path_provider/path_provider.dart';

abstract final class MediaPlatform {
  static const _channel = MethodChannel('moviedex/media');

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// True while the app is shown as a picture-in-picture window.
  static final ValueNotifier<bool> inPictureInPicture = ValueNotifier(false);

  static final Map<String, Future<File?>> _thumbnails = {};

  /// A frame of a local video as a small JPEG, kept in the cache folder. Null
  /// for links, unreadable files and other platforms.
  static Future<File?> thumbnail(MediaItem item) {
    if (!_android || item.isNetwork) return Future.value();
    return _thumbnails[item.uri] ??= _createThumbnail(item);
  }

  static Future<File?> _createThumbnail(MediaItem item) async {
    try {
      final dir =
          Directory('${(await getTemporaryDirectory()).path}/video_thumbs');
      final name = MediaLibrary.hash(item.uri);
      final file = File('${dir.path}/$name.jpg');
      if (await file.exists()) return file;
      await dir.create(recursive: true);
      final ok = await _channel.invokeMethod<bool>(
          'thumbnail', {'path': item.uri, 'out': file.path});
      return ok == true ? file : null;
    } catch (e) {
      debugPrint('No thumbnail: $e');
      return null;
    }
  }

  /// Skips Android's rotation animation while [on].
  static Future<void> setInstantTurn(bool on) async {
    if (!_android) return;
    try {
      await _channel.invokeMethod<void>('instantTurn', on);
    } catch (e) {
      debugPrint('Could not change the rotation animation: $e');
    }
  }

  static Future<bool> get pictureInPictureAvailable async {
    if (!_android) return false;
    try {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'pictureInPicture') {
          inPictureInPicture.value = call.arguments == true;
        }
      });
      return await _channel.invokeMethod<bool>('pipAvailable') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> enterPictureInPicture(Size video) async {
    try {
      return await _channel.invokeMethod<bool>('enterPip', {
            'width': video.width.round(),
            'height': video.height.round(),
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }
}
