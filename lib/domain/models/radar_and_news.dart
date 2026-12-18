/// A single past precipitation radar frame from RainViewer.
class RadarFrame {
  const RadarFrame({
    required this.timeEpochSec,
    required this.path,
  });

  final int timeEpochSec;
  final String path;

  DateTime get timestamp =>
      DateTime.fromMillisecondsSinceEpoch(timeEpochSec * 1000, isUtc: true)
          .toLocal();

  /// Universal Blue (colour scheme 2) tile template required by RainViewer's 2026 API.
  String tileUrlTemplate(String host) =>
      '$host$path/256/{z}/{x}/{y}/2/1_1.png';
}

/// News, conditions update, or club alert item for a ski venue.
class NewsItem {
  const NewsItem({
    required this.id,
    required this.hillId,
    required this.hillName,
    required this.category,
    required this.title,
    required this.summary,
    required this.publishedAt,
    required this.sourceLabel,
    required this.sourceUrl,
  });

  final String id;
  final String hillId;
  final String hillName;
  final String category;
  final String title;
  final String summary;
  final DateTime publishedAt;
  final String sourceLabel;
  final String sourceUrl;
}
