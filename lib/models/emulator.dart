import 'param_def.dart';

/// エミュレータの起動方式。
/// - [commandLine]: `executable` を外部プロセスとして起動し、`arguments` を
///   プレースホルダー展開して引数列として渡す（従来の方式）。
/// - [url]: `arguments` を URL テンプレート（例: `bubilator88://boot?disk0={rom}`）
///   として展開し、OS の URL ハンドラ経由で起動する（カスタム URL スキーム対応。
///   仕様書 §8.2）。FlipDisk 本体は特定スキームを一切知らず、ユーザーが
///   エミュレータ登録時にテンプレートを書く。
enum LaunchMode { commandLine, url }

/// エミュレータの起動設定（仕様書 §6.1）。
class Emulator {
  Emulator({
    required this.id,
    required this.name,
    required this.executable,
    required this.arguments,
    this.launchMode = LaunchMode.commandLine,
    this.paramDefs = const [],
  });

  String id;
  String name;
  String executable;
  String arguments;
  LaunchMode launchMode;
  List<ParamDef> paramDefs;

  factory Emulator.fromJson(Map<String, dynamic> json) {
    return Emulator(
      id: json['id'] as String,
      name: json['name'] as String,
      executable: json['executable'] as String,
      arguments: json['arguments'] as String,
      // 後方互換: 未設定（v2/v3 旧形式）は commandLine として読む。
      launchMode: json['launchMode'] == 'url'
          ? LaunchMode.url
          : LaunchMode.commandLine,
      paramDefs: (json['paramDefs'] as List<dynamic>? ?? const [])
          .map((e) => ParamDef.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'executable': executable,
      'arguments': arguments,
      'launchMode': launchMode == LaunchMode.url ? 'url' : 'commandLine',
      'paramDefs': paramDefs.map((p) => p.toJson()).toList(),
    };
  }
}
