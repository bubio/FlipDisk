/// エミュレータの起動設定（仕様書 §6.1）。
class Emulator {
  Emulator({
    required this.id,
    required this.name,
    required this.executable,
    required this.arguments,
  });

  String id;
  String name;
  String executable;
  String arguments;

  factory Emulator.fromJson(Map<String, dynamic> json) {
    return Emulator(
      id: json['id'] as String,
      name: json['name'] as String,
      executable: json['executable'] as String,
      arguments: json['arguments'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'executable': executable,
      'arguments': arguments,
    };
  }
}
