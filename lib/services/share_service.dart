import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:moviedex/api/class/content_class.dart';
import 'package:share_plus/share_plus.dart';

class ShareService {
  static const String domain = 'https://moviedex.aviralsharma.tech';
  static const _coverAsset = 'assets/images/moviedex-cover.webp';

  static Future<void> shareContent(
      BuildContext context, Contentclass content) async {
    final url = Uri.parse(domain).replace(pathSegments: [
      content.type,
      content.title.replaceAll(' ', '-'),
      content.id.toString(),
    ]);
    final text = 'Check out ${content.title} on MovieDex\n$url';
    if (kIsWeb) {
      await _fallbackToClipboard(text);
      return;
    }

    final supportsAttachments = switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.macOS =>
        true,
      _ => false,
    };
    final image =
        supportsAttachments ? await _shareImage(content.poster) : null;
    if (!context.mounted) return;
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    if (image != null) {
      try {
        await Share.shareXFiles([image],
            text: text, subject: content.title, sharePositionOrigin: origin);
        return;
      } catch (e) {
        debugPrint('Image share error: $e');
      }
    }

    try {
      await Share.share(text,
          subject: content.title, sharePositionOrigin: origin);
    } catch (e) {
      debugPrint('Share error: $e');
      await _fallbackToClipboard(text);
    }
  }

  static Future<XFile?> _shareImage(String posterUrl) async {
    final uri = Uri.tryParse(posterUrl);
    if (uri != null &&
        (uri.isScheme('https') || uri.isScheme('http')) &&
        uri.host.isNotEmpty) {
      try {
        final poster =
            await _loadPoster(posterUrl).timeout(const Duration(seconds: 4));
        return await _toShareImage(poster);
      } catch (_) {
        // The bundled cover is also available when the poster cannot load.
      }
    }
    try {
      final cover = await rootBundle.load(_coverAsset);
      return await _toShareImage(Uint8List.sublistView(cover));
    } catch (e) {
      debugPrint('Share cover error: $e');
      return null;
    }
  }

  static Future<Uint8List> _loadPoster(String url) async {
    final cache = DefaultCacheManager();
    final cached = await cache.getFileFromCache(url);
    final file = cached?.file ?? await cache.getSingleFile(url);
    return file.readAsBytes();
  }

  // Some share sheets only recognize PNG and JPEG as images.
  static Future<XFile> _toShareImage(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes,
        targetWidth: 800, allowUpscaling: false);
    try {
      final frame = await codec.getNextFrame();
      try {
        final png =
            await frame.image.toByteData(format: ui.ImageByteFormat.png);
        if (png == null) throw const FormatException('Invalid share image');
        return XFile.fromData(Uint8List.sublistView(png), mimeType: 'image/png');
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  static Future<void> _fallbackToClipboard(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      debugPrint('Content copied to clipboard');
    } catch (e) {
      debugPrint('Clipboard error: $e');
    }
  }

  static Future<bool> handleDeepLink(String link) async {
    try {
      final uri = Uri.parse(link);
      if (uri.host == 'moviedex.aviralsharma.tech') {
        final pathSegments = uri.pathSegments;
        if (pathSegments.length >= 2) {
          final id = int.tryParse(pathSegments[1]);
          if (id != null) {
            return true;
          }
        }
      }
    } catch (e) {
      debugPrint('Error parsing deep link: $e');
    }
    return false;
  }
}
