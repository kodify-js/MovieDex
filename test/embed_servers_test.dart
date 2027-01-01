import 'package:flutter_test/flutter_test.dart';
import 'package:moviedex/api/embed/embed_bridge.dart';
import 'package:moviedex/api/embed/embed_servers.dart';
import 'package:moviedex/utils/responsive.dart';

void main() {
  test('embed urls fill all placeholders', () {
    for (final server in EmbedServers.builtIn) {
      final movie = server.buildUrl(tmdbId: 550, type: 'movie');
      final tv = server.buildUrl(tmdbId: 1399, type: 'tv', season: 2, episode: 5);
      expect(movie, contains('550'), reason: server.name);
      expect(movie.contains('{'), isFalse, reason: server.name);
      expect(tv, contains('1399'), reason: server.name);
      expect(tv.contains('{'), isFalse, reason: server.name);
      expect(Uri.parse(movie).host, isNotEmpty);
      expect(server.host, isNotEmpty);
    }
  });

  test('server ids are unique', () {
    final ids = EmbedServers.builtIn.map((s) => s.id).toList();
    expect(ids.toSet().length, ids.length);
  });

  test('unknown id falls back to first server', () {
    expect(EmbedServers.byId('nope').id, EmbedServers.all.first.id);
  });

  EmbedServer server(String id) => EmbedServers.byId(id);

  test('each player gets its own options', () {
    final vidrift = Uri.parse(server('vidrift').buildUrl(
        tmdbId: 1399,
        type: 'tv',
        season: 2,
        episode: 5,
        accent: 'FF6A4D',
        startAt: const Duration(minutes: 10),
        autoNext: false));
    expect(vidrift.path, '/embed/tv/1399/2/5');
    expect(vidrift.queryParameters['brandColor'], 'FF6A4D');
    expect(vidrift.queryParameters['autonext'], '0');

    final vidy = Uri.parse(server('vidy').buildUrl(
        tmdbId: 550,
        type: 'movie',
        accent: 'FF6A4D',
        startAt: const Duration(minutes: 10)));
    expect(vidy.toString(), startsWith('https://www.vidy.st/movie/550?'));
    expect(vidy.queryParameters,
        {'autoplay': 'true', 'color': 'FF6A4D', 'progress': '600'});

    expect(
        server('vidzee').buildUrl(
            tmdbId: 550, type: 'movie', accent: 'FF6A4D'),
        'https://player.vidzee.wtf/embed/movie/550');
  });

  test('bridge resumes each player its own way', () {
    String script(String id) => EmbedBridge.script(server(id),
        load: 3, startAt: const Duration(seconds: 90), accent: 'FF6A4D');
    expect(script('vidrift'), contains("'vidrift:resume', currentTime: 90"));
    expect(script('vidzee'), contains('var target = 90'));
    expect(script('vidzee'), contains("'--primary', '#FF6A4D'"));
    expect(script('vidy'), isNot(contains('90')));
    expect(EmbedBridge.script(server('vidzee'), load: 1),
        isNot(contains('var target')));
  });

  test('reads messages of every player', () {
    final vidzee = EmbedEvent.parse('{"load":2,"message":{"type":"PLAYER_EVENT",'
        '"data":{"event":"timeupdate","currentTime":12.5,"duration":3250.2,'
        '"tmdbId":1399,"mediaType":"tv","season":2,"episode":5}}}')!;
    expect(vidzee.kind, EmbedEventKind.progress);
    expect(vidzee.load, 2);
    expect(vidzee.tmdbId, 1399);
    expect((vidzee.season, vidzee.episode), (2, 5));
    expect(vidzee.position, const Duration(milliseconds: 12500));
    expect(vidzee.tracksEpisode, isTrue);

    final vidy = EmbedEvent.parse('{"load":1,"message":{"type":"PLAYER_EVENT",'
        '"data":{"event":"pause","timestamp":13,"duration":3248,"id":"1399",'
        '"season":2,"episode":5}}}')!;
    expect(vidy.kind, EmbedEventKind.paused);
    expect(vidy.tmdbId, 1399);
    expect(vidy.position, const Duration(seconds: 13));

    final vidrift = EmbedEvent.parse('{"load":1,"message":{'
        '"type":"vidrift:progress","tmdbId":"550","season":null,'
        '"episode":null,"currentTime":5.2,"duration":8348.7}}')!;
    expect(vidrift.tmdbId, 550);
    expect(vidrift.season, isNull);
    expect(vidrift.tracksEpisode, isFalse);
    expect(
        EmbedEvent.parse('{"load":1,"message":{"type":"vidrift:episode",'
                '"tmdbId":"1399","season":2,"episode":6}}')!
            .tracksEpisode,
        isTrue);
  });

  test('ignores malformed messages', () {
    for (final raw in [
      '',
      '[]',
      '{"load":1}',
      '{"load":1,"message":{"type":"MEDIA_DATA","data":{}}}',
      '{"load":1,"message":{"type":"PLAYER_EVENT","data":"x"}}',
      '{"message":{"type":"vidrift:ended"}}',
    ]) {
      expect(EmbedEvent.parse(raw), isNull, reason: raw);
    }
  });

  test('responsive size classes', () {
    expect(Responsive.sizeForWidth(320), ScreenSize.compact);
    expect(Responsive.sizeForWidth(700), ScreenSize.medium);
    expect(Responsive.sizeForWidth(1000), ScreenSize.expanded);
    expect(Responsive.sizeForWidth(1600), ScreenSize.large);
  });
}
