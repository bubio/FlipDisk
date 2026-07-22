/// ライブラリに登録されたゲーム（仕様書 §6.2）。
class Game {
  Game({
    required this.id,
    required this.title,
    required this.romPath,
    this.coverImage,
    required this.emulatorId,
    this.lastPlayedAt,
    this.publisher,
    this.genre,
    this.releaseYear,
    this.releaseMonth,
    this.overview,
    Map<String, String>? params,
  }) : params = params ?? {};

  String id;
  String title;
  String romPath;
  String? coverImage;
  String emulatorId;
  DateTime? lastPlayedAt;

  /// メタデータ（すべて任意。仕様書 §6.2）。`coverImage` が「画像」に相当する。
  String? publisher;
  String? genre;
  int? releaseYear;
  int? releaseMonth;
  String? overview;

  Map<String, String> params;

  factory Game.fromJson(Map<String, dynamic> json) {
    return Game(
      id: json['id'] as String,
      title: json['title'] as String,
      romPath: json['romPath'] as String,
      coverImage: json['coverImage'] as String?,
      emulatorId: json['emulatorId'] as String,
      lastPlayedAt: json['lastPlayedAt'] == null
          ? null
          : DateTime.parse(json['lastPlayedAt'] as String),
      // 後方互換: 旧形式にはメタデータが無いので null で読む。
      publisher: json['publisher'] as String?,
      genre: json['genre'] as String?,
      releaseYear: json['releaseYear'] as int?,
      releaseMonth: json['releaseMonth'] as int?,
      overview: json['overview'] as String?,
      params: (json['params'] as Map<String, dynamic>? ?? const {}).map(
        (k, v) => MapEntry(k, v as String),
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'romPath': romPath,
      'coverImage': coverImage,
      'emulatorId': emulatorId,
      'lastPlayedAt': lastPlayedAt?.toIso8601String(),
      'publisher': publisher,
      'genre': genre,
      'releaseYear': releaseYear,
      'releaseMonth': releaseMonth,
      'overview': overview,
      'params': params,
    };
  }
}
