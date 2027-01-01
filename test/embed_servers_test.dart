import 'package:flutter_test/flutter_test.dart';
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

  test('responsive size classes', () {
    expect(Responsive.sizeForWidth(320), ScreenSize.compact);
    expect(Responsive.sizeForWidth(700), ScreenSize.medium);
    expect(Responsive.sizeForWidth(1000), ScreenSize.expanded);
    expect(Responsive.sizeForWidth(1600), ScreenSize.large);
  });
}
