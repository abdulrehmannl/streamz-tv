class VodModel {
  final String streamId;
  final String name;
  final String coverUrl;
  final String categoryId;
  final String category;
  final String containerExtension;
  final double rating;
  final String plot;
  final String cast;
  final String director;
  final String genre;
  final String releaseDate;
  final int    duration; // seconds
  final String serverUrl;
  final String username;

  const VodModel({
    required this.streamId,
    required this.name,
    required this.coverUrl,
    required this.categoryId,
    required this.category,
    required this.containerExtension,
    required this.rating,
    required this.plot,
    required this.cast,
    required this.director,
    required this.genre,
    required this.releaseDate,
    required this.duration,
    required this.serverUrl,
    required this.username,
  });

  /// Build the playback URL at runtime — password never stored in model
  String buildStreamUrl(String password) =>
      '$serverUrl/movie/$username/$password/$streamId.$containerExtension';

  static String _cachedPassword = '';
  static void setSessionPassword(String p) => _cachedPassword = p;
  String get streamUrl => buildStreamUrl(_cachedPassword);

  factory VodModel.fromJson(
      Map<String, dynamic> json, {
        required String serverUrl,
        required String username,
        required String categoryName,
      }) {
    return VodModel(
      streamId:           (json['stream_id']            ?? '').toString(),
      name:               (json['name']                 ?? '').toString().trim(),
      coverUrl:           (json['stream_icon']          ?? '').toString(),
      categoryId:         (json['category_id']          ?? '').toString(),
      category:           categoryName,
      containerExtension: (json['container_extension']  ?? 'mp4').toString(),
      rating:             double.tryParse(
          (json['rating']             ?? '0').toString()) ?? 0,
      plot:               (json['plot']                 ?? '').toString(),
      cast:               (json['cast']                 ?? '').toString(),
      director:           (json['director']             ?? '').toString(),
      genre:              (json['genre']                ?? '').toString(),
      releaseDate:        (json['release_date']         ?? '').toString(),
      duration:           int.tryParse(
          (json['duration_secs']      ?? '0').toString()) ?? 0,
      serverUrl:          serverUrl,
      username:           username,
    );
  }

  Map<String, dynamic> toJson() => {
    'streamId':           streamId,
    'name':               name,
    'coverUrl':           coverUrl,
    'categoryId':         categoryId,
    'category':           category,
    'containerExtension': containerExtension,
    'rating':             rating,
    'plot':               plot,
    'cast':               cast,
    'director':           director,
    'genre':              genre,
    'releaseDate':        releaseDate,
    'duration':           duration,
    'serverUrl':          serverUrl,
    'username':           username,
  };

  factory VodModel.fromCache(Map<String, dynamic> j) => VodModel(
    streamId:           j['streamId']           ?? '',
    name:               j['name']               ?? '',
    coverUrl:           j['coverUrl']            ?? '',
    categoryId:         j['categoryId']          ?? '',
    category:           j['category']            ?? '',
    containerExtension: j['containerExtension']  ?? 'mp4',
    rating:             (j['rating'] as num?)?.toDouble() ?? 0,
    plot:               j['plot']               ?? '',
    cast:               j['cast']               ?? '',
    director:           j['director']           ?? '',
    genre:              j['genre']              ?? '',
    releaseDate:        j['releaseDate']         ?? '',
    duration:           j['duration']           ?? 0,
    serverUrl:          j['serverUrl']          ?? '',
    username:           j['username']           ?? '',
  );

  /// Parse a row returned from DataEngine via MethodChannel
  factory VodModel.fromNative(Map<String, dynamic> j) => VodModel(
    streamId:           (j['streamId']           ?? '').toString(),
    name:               (j['name']               ?? '').toString(),
    coverUrl:           (j['coverUrl']            ?? '').toString(),
    categoryId:         '',
    category:           (j['category']            ?? '').toString(),
    containerExtension: (j['containerExtension']  ?? 'mp4').toString(),
    rating:             (j['rating'] as num?)?.toDouble() ?? 0,
    plot:               (j['plot']               ?? '').toString(),
    cast:               (j['cast']               ?? '').toString(),
    director:           (j['director']           ?? '').toString(),
    genre:              (j['genre']              ?? '').toString(),
    releaseDate:        (j['releaseDate']         ?? '').toString(),
    duration:           (j['duration'] as num?)?.toInt() ?? 0,
    serverUrl:          (j['serverUrl']           ?? '').toString(),
    username:           (j['username']            ?? '').toString(),
  );

  String get durationText {
    if (duration <= 0) return '';
    final h = duration ~/ 3600;
    final m = (duration % 3600) ~/ 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }
}