import 'package:flutter_test/flutter_test.dart';
import 'package:moviedex/api/class/trailer.dart';

Map<String, dynamic> _video(String key,
        {String type = 'Trailer',
        String site = 'YouTube',
        String language = 'en',
        bool official = true,
        String published = '2020-01-01T00:00:00.000Z'}) =>
    {
      'key': key.padRight(11, '_'),
      'name': key,
      'type': type,
      'site': site,
      'iso_639_1': language,
      'official': official,
      'published_at': published,
    };

void main() {
  List<String> names(List<dynamic> results) =>
      [for (final t in Trailer.fromResults(results)) t.name];

  test('keeps only YouTube trailers and teasers', () {
    expect(
      names([
        _video('clip', type: 'Clip'),
        _video('vimeo', site: 'Vimeo'),
        {..._video('bad'), 'key': '"><script>'},
        _video('teaser', type: 'Teaser'),
        _video('trailer'),
      ]),
      ['trailer', 'teaser'],
    );
  });

  test('puts English, official and new trailers first', () {
    expect(
      names([
        _video('teaser', type: 'Teaser'),
        _video('japanese', language: 'ja'),
        _video('fan', official: false),
        _video('old', published: '2010-01-01T00:00:00.000Z'),
        _video('new'),
      ]),
      ['new', 'old', 'fan', 'japanese', 'teaser'],
    );
  });

  test('reads untyped maps from the cache', () {
    final cached = <dynamic>[Map<dynamic, dynamic>.from(_video('a'))];
    expect(Trailer.fromResults(cached).single.watchUrl,
        'https://www.youtube.com/watch?v=a__________');
  });
}
