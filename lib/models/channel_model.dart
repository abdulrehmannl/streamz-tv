
class ChannelModel {
  final String name;
  final String logoUrl;
  final String category;
  final String epgChannelId;
  final bool isAdult;
  final String streamId;
  final String serverUrl;
  final String username;

  static String _globalPassword = '';
  static void setSessionPassword(String pw) => _globalPassword = pw;

  const ChannelModel({
    required this.name,
    required this.logoUrl,
    required this.category,
    required this.epgChannelId,
    required this.isAdult,
    required this.streamId,
    required this.serverUrl,
    required this.username,
  });

  String get streamUrl {
    // Standard playback URL for Xtream Codes IPTV live streams
    return '$serverUrl/$username/$_globalPassword/$streamId';
  }
}

