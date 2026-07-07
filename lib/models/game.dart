/// ライブラリに登録されたゲーム（仕様書 §6.2）。
class Game {
  Game({
    required this.id,
    required this.title,
    required this.romPath,
    this.coverImage,
    required this.emulatorId,
    this.lastPlayedAt,
    Map<String, String>? params,
  }) : params = params ?? {};

  String id;
  String title;
  String romPath;
  String? coverImage;
  String emulatorId;
  DateTime? lastPlayedAt;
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
      'params': params,
    };
  }
}
