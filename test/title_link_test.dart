import 'package:flutter_test/flutter_test.dart';
import 'package:moviedex/utils/title_link.dart';

void main() {
  void expectLink(String link, String type, String title, int id) {
    final parsed = TitleLink.parse(link);
    expect(parsed, isNotNull, reason: link);
    expect((parsed!.type, parsed.title, parsed.id), (type, title, id));
  }

  test('reads the full link Android passes when it starts the app', () {
    expectLink('https://moviedex.aviralsharma.tech/movie/Moana-2/1241982',
        'movie', 'Moana 2', 1241982);
  });

  test('reads the path Flutter passes when the app is running', () {
    expectLink('/tv/Solo-Leveling/127532', 'tv', 'Solo Leveling', 127532);
  });

  test('handles encoded titles, slashes, percent signs and queries', () {
    expectLink('/movie/Am%C3%A9lie/194', 'movie', 'Amélie', 194);
    expectLink('/tv/Fate/stay-night/35843', 'tv', 'Fate/stay night', 35843);
    expectLink('/movie/100%-Wolf/597156', 'movie', '100% Wolf', 597156);
    expectLink('/movie/Moana-2/1241982?noapp', 'movie', 'Moana 2', 1241982);
    expectLink('/movie/What-If?/1', 'movie', 'What If?', 1);
  });

  test('ignores everything else', () {
    for (final link in [null, '', '/', '/home', '/movie', '/movie/Moana-2']) {
      expect(TitleLink.parse(link), isNull, reason: '$link');
    }
  });
}
