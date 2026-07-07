import 'param_def.dart';

/// エミュレータの起動設定（仕様書 §6.1）。
class Emulator {
  Emulator({
    required this.id,
    required this.name,
    required this.executable,
    required this.arguments,
    this.paramDefs = const [],
  });

  String id;
  String name;
  String executable;
  String arguments;
  List<ParamDef> paramDefs;

  factory Emulator.fromJson(Map<String, dynamic> json) {
    return Emulator(
      id: json['id'] as String,
      name: json['name'] as String,
      executable: json['executable'] as String,
      arguments: json['arguments'] as String,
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
      'paramDefs': paramDefs.map((p) => p.toJson()).toList(),
    };
  }
}
