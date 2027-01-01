import 'dart:collection';

import 'package:moviedex/api/class/content_class.dart';

typedef TmdbItem = Map<String, dynamic>;

/// One page of TMDB results. Items carry their `media_type`.
typedef TmdbPage = ({List<TmdbItem> items, int totalPages});
typedef TmdbPageFetcher = Future<TmdbPage> Function(int page);

/// An endless list of titles merged from several paged, equally sorted TMDB
/// queries, without duplicates.
class TitleFeed {
  final List<_Source> _sources;
  final int Function(TmdbItem a, TmdbItem b) _compare;
  final Contentclass Function(TmdbItem item) _convert;
  final Set<String> _seen = {};

  /// Taken from the sources but not returned yet; survives a failed request.
  final List<TmdbItem> _pending = [];

  TitleFeed({
    required List<TmdbPageFetcher> sources,
    required int Function(TmdbItem a, TmdbItem b) compare,
    required Contentclass Function(TmdbItem item) convert,
  })  : _sources = [for (final fetch in sources) _Source(fetch)],
        _compare = compare,
        _convert = convert;

  bool get hasMore => _pending.isNotEmpty || _sources.any((s) => !s.finished);

  /// Enough to show while the rest is still being fetched.
  static const _enough = 6;

  /// The next titles, at most [count]; none only at the end. Returns early
  /// rather than wait for another request. After an error it can be called
  /// again and continues where it stopped.
  Future<List<Contentclass>> next({int count = 20}) async {
    while (_pending.length < count) {
      if (_pending.length >= _enough && _sources.any((s) => s.needsFetch)) {
        break;
      }
      // Every source must show its next item before the best can be picked.
      await Future.wait([for (final s in _sources) s.fill()]);
      _Source? best;
      for (final s in _sources) {
        if (s.buffer.isEmpty) continue;
        if (best == null || _compare(s.buffer.first, best.buffer.first) < 0) {
          best = s;
        }
      }
      if (best == null) break;
      final item = best.buffer.removeFirst();
      if (_seen.add('${item['media_type']}:${item['id']}')) _pending.add(item);
    }
    final result = [for (final item in _pending.take(count)) _convert(item)];
    _pending.clear();
    return result;
  }
}

class _Source {
  /// TMDB refuses pages above this.
  static const _maxPage = 500;

  final TmdbPageFetcher fetch;
  final Queue<TmdbItem> buffer = Queue();
  int _page = 0;
  int _totalPages = 1;
  _Source(this.fetch);

  bool get _exhausted => _page >= _totalPages || _page >= _maxPage;
  bool get finished => buffer.isEmpty && _exhausted;
  bool get needsFetch => buffer.isEmpty && !_exhausted;

  Future<void> fill() async {
    while (needsFetch) {
      final page = await fetch(_page + 1);
      _page++;
      _totalPages = page.totalPages;
      buffer.addAll(page.items);
    }
  }
}
