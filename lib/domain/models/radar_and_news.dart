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
