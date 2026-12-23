/// Formats concise, non-truncating native Android alert notification titles
/// and centralises notification icon/accent constants.
class AlertNotificationFormatter {
  const AlertNotificationFormatter._();

  static const String androidSmallIcon = 'ic_stat_scotsnow';
  static const int androidAccentColorValue = 0xFF00D4FF;

  static const Map<String, String> _shortNames = {
    'Cairngorm Mountain': 'Cairngorm',
    'Glenshee Ski Centre': 'Glenshee',
    'Glencoe Mountain Resort': 'Glencoe',
    'Nevis Range': 'Nevis Range',
    'The Lecht 2090': 'The Lecht',
    'Lowther Hills Ski Club': 'Lowther Hills',
    'Weardale Ski Club': 'Weardale',
    'Yad Moss': 'Yad Moss',
    'Ski-Allenheads': 'Allenheads',
    'Lake District Ski Club (Raise)': 'Raise',
    'Midlothian (Hillend)': 'Hillend',
    'Midlothian Snowsports Centre': 'Hillend',
    'Aberdeen Snowsports': 'Aberdeen',
    'Bearsden Ski Club': 'Bearsden',
    'Silksworth Ski Slope': 'Silksworth',
  };

  static const List<String> _suffixes = [
    ' Mountain Resort',
    ' Ski Centre',
    ' Ski Club',
    ' Snowsports Centre',
    ' Snowsports',
    ' Ski Slope',
    ' Mountain',
    ' 2090',
  ];

  static String shortResortName(String fullName) {
    final trimmed = fullName.trim();
    final mapped = _shortNames[trimmed];
    if (mapped != null) return mapped;

    var out = trimmed;
    for (final suffix in _suffixes) {
      if (out.endsWith(suffix)) {
        out = out.substring(0, out.length - suffix.length).trim();
      }
    }
    return out.isEmpty ? trimmed : out;
  }

  static String formatTitle({
    required String resortName,
    required String status,
  }) {
    return '${shortResortName(resortName)}: $status';
  }
}
