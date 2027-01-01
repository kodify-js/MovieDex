import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:moviedex/services/hls_parser.dart';
import 'package:pointycastle/export.dart' as pc;

void main() {
  const base = 'https://cdn.example.com/hls/movie/index.m3u8?token=abc';

  test('relative segment urls keep their own query string', () {
    const playlist = '''#EXTM3U
#EXT-X-MEDIA-SEQUENCE:5
#EXTINF:4.0,
seg-1.ts?sig=111
#EXTINF:4.0,
/abs/seg-2.ts
#EXTINF:4.0,
https://other.example.com/seg-3.ts
#EXT-X-ENDLIST''';
    final parsed = HlsParser.parseMediaPlaylist(playlist, base);
    expect(parsed.segments.map((s) => s.url), [
      'https://cdn.example.com/hls/movie/seg-1.ts?sig=111',
      'https://cdn.example.com/abs/seg-2.ts',
      'https://other.example.com/seg-3.ts',
    ]);
    expect(parsed.segments.map((s) => s.sequence), [5, 6, 7]);
  });

  test('segments without a file extension are not dropped', () {
    const playlist = '#EXTM3U\n#EXTINF:4,\nchunk/abc123\n#EXTINF:4,\nchunk/def456\n';
    expect(HlsParser.parseMediaPlaylist(playlist, base).segments.length, 2);
  });

  test('parses keys, IVs and init segments', () {
    const playlist = '''#EXTM3U
#EXT-X-MAP:URI="init.mp4"
#EXT-X-KEY:METHOD=AES-128,URI="key.bin",IV=0x0000000000000000000000000000000A
#EXTINF:4,
a.ts
#EXT-X-KEY:METHOD=NONE
#EXTINF:4,
b.ts''';
    final parsed = HlsParser.parseMediaPlaylist(playlist, base);
    expect(parsed.initSegmentUrl, 'https://cdn.example.com/hls/movie/init.mp4');
    final key = parsed.segments.first.key!;
    expect(key.uri, 'https://cdn.example.com/hls/movie/key.bin');
    expect(key.iv!.last, 10);
    expect(parsed.segments.last.key, isNull);
  });

  test('DRM streams are rejected with a clear error', () {
    const playlist = '#EXTM3U\n#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://x"\n#EXTINF:4,\na.ts';
    expect(() => HlsParser.parseMediaPlaylist(playlist, base), throwsA(isA<String>()));
  });

  test('master playlist variant selection', () {
    const master = '''#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=640x360
360/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=2800000,RESOLUTION=1280x720
720/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1920x1080
1080/index.m3u8''';
    final variants = HlsParser.parseVariants(master, base);
    expect(variants.length, 3);
    expect(HlsParser.pickVariant(variants, 'Auto').height, 1080);
    expect(HlsParser.pickVariant(variants, 'Auto', preferLowest: true).height, 360);
    expect(HlsParser.pickVariant(variants, '720').height, 720);
    expect(HlsParser.pickVariant(variants, '900p').height, 720);
    expect(HlsParser.pickVariant(variants, '144').height, 360);
    expect(HlsParser.pickVariant(variants, '720').url,
        'https://cdn.example.com/hls/movie/720/index.m3u8');
  });

  test('AES-128 decryption round trip and sequence IVs', () {
    final key = Uint8List.fromList(List.generate(16, (i) => i));
    final iv = HlsParser.ivFromSequence(258);
    expect(iv.sublist(14), [1, 2]);

    final plain = Uint8List.fromList(List.generate(100, (i) => i * 3 % 256));
    final enc = pc.PaddedBlockCipherImpl(
        pc.PKCS7Padding(), pc.CBCBlockCipher(pc.AESEngine()))
      ..init(
          true,
          pc.PaddedBlockCipherParameters(
              pc.ParametersWithIV(pc.KeyParameter(key), iv), null));
    final cipherText = enc.process(plain);
    expect(HlsParser.decryptAes128(cipherText, key, iv), plain);
  });
}
