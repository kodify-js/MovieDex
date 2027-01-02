/// A movie or show link made by ShareService, such as
/// `https://<domain>/movie/Some-Title/123`.
class TitleLink {
  final String type;
  final String title;
  final int id;

  const TitleLink({required this.type, required this.title, required this.id});

  /// Reads a full link or only its path: Android passes the full link when it
  /// starts the app, and Flutter passes the decoded path when the app is
  /// already running. Returns null for anything else.
  static TitleLink? parse(String? link) {
    if (link == null) return null;
    final path = link
        .replaceFirst(RegExp(r'^https?://[^/]+'), '')
        .replaceFirst(RegExp(r'[?#][^/]*$'), '');
    // The title may itself contain a slash once decoded.
    final match = RegExp(r'^/(movie|tv)/(.+)/(\d+)/?$').firstMatch(path);
    final id = int.tryParse(match?.group(3) ?? '');
    if (match == null || id == null) return null;

    var title = match.group(2)!;
    try {
      title = Uri.decodeComponent(title);
    } on ArgumentError {
      // Already decoded, with a literal percent sign in the title.
    }
    return TitleLink(
        type: match.group(1)!, title: title.replaceAll('-', ' '), id: id);
  }
}
