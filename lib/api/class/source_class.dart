class SourceClass {
  String quality;
  String url;
  final Map<String, String>? requestHeaders;
  SourceClass({
    required this.quality,
    required this.url,
    this.requestHeaders,
  });
}
