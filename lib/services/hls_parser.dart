// MovieDex - HLS playlist parsing and AES-128 decryption.
//
// Pure functions (no I/O) so they can be unit tested.
//
// Part of MovieDex - MIT Licensed

import 'dart:typed_data';

import 'package:pointycastle/export.dart' as pc;

/// Encryption info from #EXT-X-KEY.
class HlsKey {
  final String method;
  final String? uri;
  final Uint8List? iv;
  const HlsKey(this.method, this.uri, this.iv);
}

class HlsSegment {
  final String url;
  final int sequence;
  final HlsKey? key;
  const HlsSegment(this.url, this.sequence, this.key);
}

class HlsPlaylist {
  final List<HlsSegment> segments;
  final String? initSegmentUrl;
  const HlsPlaylist(this.segments, this.initSegmentUrl);
}

class HlsVariant {
  final String url;
  final int height;
  final int bandwidth;
  const HlsVariant(this.url, this.height, this.bandwidth);
}

/// Parses HLS master and media playlists.
class HlsParser {
  HlsParser._();

  static List<HlsVariant> parseVariants(String text, String baseUrl) {
    final lines = text.split(RegExp(r'\r?\n'));
    final variants = <HlsVariant>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
      final height = int.tryParse(
              RegExp(r'RESOLUTION=\d+x(\d+)').firstMatch(line)?.group(1) ??
                  '') ??
          0;
      final bandwidth = int.tryParse(
              RegExp(r'BANDWIDTH=(\d+)').firstMatch(line)?.group(1) ?? '') ??
          0;
      for (var j = i + 1; j < lines.length; j++) {
        final next = lines[j].trim();
        if (next.isEmpty || next.startsWith('#')) continue;
        variants.add(HlsVariant(resolve(baseUrl, next), height, bandwidth));
        break;
      }
    }
    return variants;
  }

  static HlsVariant pickVariant(List<HlsVariant> variants, String quality,
      {bool preferLowest = false}) {
    final sorted = [...variants]..sort((a, b) {
        final h = b.height.compareTo(a.height);
        return h != 0 ? h : b.bandwidth.compareTo(a.bandwidth);
      });
    final wanted = int.tryParse(quality.replaceAll(RegExp(r'[^0-9]'), ''));
    if (wanted != null) {
      // Highest variant not above the requested height, else the lowest.
      return sorted.firstWhere((v) => v.height <= wanted,
          orElse: () => sorted.last);
    }
    return preferLowest ? sorted.last : sorted.first;
  }

  static HlsPlaylist parseMediaPlaylist(String text, String baseUrl) {
    final lines = text.split(RegExp(r'\r?\n'));
    final segments = <HlsSegment>[];
    HlsKey? currentKey;
    String? initUrl;
    var sequence = 0;

    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#EXT-X-MEDIA-SEQUENCE:')) {
        sequence = int.tryParse(line.split(':').last.trim()) ?? 0;
      } else if (line.startsWith('#EXT-X-KEY:')) {
        final attrs = parseAttributes(line.substring('#EXT-X-KEY:'.length));
        final method = attrs['METHOD'] ?? 'NONE';
        if (method == 'NONE') {
          currentKey = null;
        } else if (method == 'AES-128') {
          final ivHex = attrs['IV'];
          currentKey = HlsKey(
            method,
            attrs['URI'] != null ? resolve(baseUrl, attrs['URI']!) : null,
            ivHex != null ? hexToBytes(ivHex) : null,
          );
        } else {
          throw 'This stream uses $method encryption (DRM) and cannot be downloaded';
        }
      } else if (line.startsWith('#EXT-X-MAP:')) {
        final attrs = parseAttributes(line.substring('#EXT-X-MAP:'.length));
        if (attrs['URI'] != null) initUrl = resolve(baseUrl, attrs['URI']!);
      } else if (!line.startsWith('#')) {
        segments.add(HlsSegment(resolve(baseUrl, line), sequence, currentKey));
        sequence++;
      }
    }
    return HlsPlaylist(segments, initUrl);
  }

  static Map<String, String> parseAttributes(String input) {
    final result = <String, String>{};
    final regex = RegExp(r'([A-Z0-9-]+)=("[^"]*"|[^,]*)');
    for (final m in regex.allMatches(input)) {
      var value = m.group(2)!;
      if (value.startsWith('"') && value.endsWith('"')) {
        value = value.substring(1, value.length - 1);
      }
      result[m.group(1)!] = value;
    }
    return result;
  }

  /// Resolves [ref] against [base], keeping query strings (tokens).
  static String resolve(String base, String ref) {
    if (ref.startsWith('http://') || ref.startsWith('https://')) return ref;
    try {
      return Uri.parse(base).resolve(ref).toString();
    } catch (_) {
      return ref;
    }
  }

  /// Parses an HLS IV ("0x" + up to 32 hex digits) into 16 bytes.
  static Uint8List hexToBytes(String hex) {
    var clean = hex.toLowerCase().replaceFirst('0x', '').padLeft(32, '0');
    clean = clean.substring(clean.length - 32);
    final out = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  static Uint8List ivFromSequence(int sequence) {
    final iv = Uint8List(16);
    var value = sequence;
    for (var i = 15; i >= 0 && value > 0; i--) {
      iv[i] = value & 0xff;
      value >>= 8;
    }
    return iv;
  }

  static Uint8List decryptAes128(Uint8List data, Uint8List key, Uint8List iv) {
    final cipher = pc.PaddedBlockCipherImpl(
      pc.PKCS7Padding(),
      pc.CBCBlockCipher(pc.AESEngine()),
    )..init(
        false,
        pc.PaddedBlockCipherParameters<pc.CipherParameters,
            pc.CipherParameters>(
          pc.ParametersWithIV<pc.KeyParameter>(pc.KeyParameter(key), iv),
          null,
        ),
      );
    return cipher.process(data);
  }
}
