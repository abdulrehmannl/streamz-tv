// ─────────────────────────────────────────────────────────────
// SERIES — top-level show
// ─────────────────────────────────────────────────────────────
class SeriesModel {
  final String seriesId;
  final String name;
  final String coverUrl;
  final String categoryId;
  final String category;
  final double rating;
  final String plot;
  final String cast;
  final String director;
  final String genre;
  final String releaseDate;
  final String lastModified;
  final String serverUrl;
  final String username;

  const SeriesModel({
    required this.seriesId,
    required this.name,
    required this.coverUrl,
    required this.categoryId,
    required this.category,
    required this.rating,
    required this.plot,
    required this.cast,
    required this.director,
    required this.genre,
    required this.releaseDate,
    required this.lastModified,
    required this.serverUrl,
    required this.username,
  });

  factory SeriesModel.fromJson(
      Map<String, dynamic> json, {
        required String serverUrl,
        required String username,
        required String categoryName,
      }) {
    return SeriesModel(
      seriesId:     (json['series_id']   ?? json['id'] ?? '').toString(),
      name:         (json['name']         ?? '').toString().trim(),
      coverUrl:     (json['cover']        ?? '').toString(),
      categoryId:   (json['category_id']  ?? '').toString(),
      category:     categoryName,
      rating:       double.tryParse(
          (json['rating']     ?? '0').toString()) ?? 0,
      plot:         (json['plot']         ?? '').toString(),
      cast:         (json['cast']         ?? '').toString(),
      director:     (json['director']     ?? '').toString(),
      genre:        (json['genre']        ?? '').toString(),
      releaseDate:  (json['release_date'] ?? '').toString(),
      lastModified: (json['last_modified']?? '').toString(),
      serverUrl:    serverUrl,
      username:     username,
    );
  }

  Map<String, dynamic> toJson() => {
    'seriesId':     seriesId,
    'name':         name,
    'coverUrl':     coverUrl,
    'categoryId':   categoryId,
    'category':     category,
    'rating':       rating,
    'plot':         plot,
    'cast':         cast,
    'director':     director,
    'genre':        genre,
    'releaseDate':  releaseDate,
    'lastModified': lastModified,
    'serverUrl':    serverUrl,
    'username':     username,
  };

  factory SeriesModel.fromCache(Map<String, dynamic> j) => SeriesModel(
    seriesId:     j['seriesId']     ?? '',
    name:         j['name']         ?? '',
    coverUrl:     j['coverUrl']     ?? '',
    categoryId:   j['categoryId']   ?? '',
    category:     j['category']     ?? '',
    rating:       (j['rating'] as num?)?.toDouble() ?? 0,
    plot:         j['plot']         ?? '',
    cast:         j['cast']         ?? '',
    director:     j['director']     ?? '',
    genre:        j['genre']        ?? '',
    releaseDate:  j['releaseDate']  ?? '',
    lastModified: j['lastModified'] ?? '',
    serverUrl:    j['serverUrl']    ?? '',
    username:     j['username']     ?? '',
  );

  /// Parse a row returned from DataEngine via MethodChannel
  factory SeriesModel.fromNative(Map<String, dynamic> j) => SeriesModel(
    seriesId:     (j['seriesId']     ?? '').toString(),
    name:         (j['name']         ?? '').toString(),
    coverUrl:     (j['coverUrl']     ?? '').toString(),
    categoryId:   '',
    category:     (j['category']     ?? '').toString(),
    rating:       (j['rating'] as num?)?.toDouble() ?? 0,
    plot:         (j['plot']         ?? '').toString(),
    cast:         (j['cast']         ?? '').toString(),
    director:     (j['director']     ?? '').toString(),
    genre:        (j['genre']        ?? '').toString(),
    releaseDate:  (j['releaseDate']  ?? '').toString(),
    lastModified: (j['lastModified'] ?? '').toString(),
    serverUrl:    (j['serverUrl']    ?? '').toString(),
    username:     (j['username']     ?? '').toString(),
  );
}

// ─────────────────────────────────────────────────────────────
// EPISODE
// ─────────────────────────────────────────────────────────────
class EpisodeModel {
  final String episodeId;
  final String title;
  final int    episodeNum;
  final int    season;
  final String coverUrl;
  final String plot;
  final double rating;
  final String containerExtension;
  final int    duration;
  final String serverUrl;
  final String username;

  const EpisodeModel({
    required this.episodeId,
    required this.title,
    required this.episodeNum,
    required this.season,
    required this.coverUrl,
    required this.plot,
    required this.rating,
    required this.containerExtension,
    required this.duration,
    required this.serverUrl,
    required this.username,
  });

  static String _cachedPassword = '';
  static void setSessionPassword(String p) => _cachedPassword = p;

  String buildStreamUrl(String password) =>
      '$serverUrl/series/$username/$password/$episodeId.$containerExtension';

  String get streamUrl => buildStreamUrl(_cachedPassword);

  factory EpisodeModel.fromJson(
      Map<String, dynamic> json, {
        required String serverUrl,
        required String username,
        required int season,
      }) {
    final info = json['info'] as Map<String, dynamic>? ?? {};
    return EpisodeModel(
      episodeId:          (json['id']              ?? '').toString(),
      title:              (json['title']            ?? '').toString().trim(),
      episodeNum:         int.tryParse(
          (json['episode_num']    ?? '0').toString()) ?? 0,
      season:             season,
      coverUrl:           (info['movie_image']      ?? '').toString(),
      plot:               (info['plot']             ?? '').toString(),
      rating:             double.tryParse(
          (info['rating']         ?? '0').toString()) ?? 0,
      containerExtension: (json['container_extension'] ?? 'mp4').toString(),
      duration:           int.tryParse(
          (info['duration_secs']  ?? '0').toString()) ?? 0,
      serverUrl:          serverUrl,
      username:           username,
    );
  }

  String get durationText {
    if (duration <= 0) return '';
    final h = duration ~/ 3600;
    final m = (duration % 3600) ~/ 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }
}