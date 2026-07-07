/// エミュレータが宣言するゲーム別起動パラメータの定義（仕様書 §6.3）。
enum ParamType { choice, text, bank }

class ParamDef {
  ParamDef({
    required this.key,
    required this.label,
    required this.type,
    this.choices = const [],
    this.defaultValue = '',
  });

  String key;
  String label;
  ParamType type;
  List<String> choices;
  String defaultValue;

  factory ParamDef.fromJson(Map<String, dynamic> json) {
    return ParamDef(
      key: json['key'] as String,
      label: json['label'] as String,
      type: ParamType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => ParamType.text,
      ),
      choices: (json['choices'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList(),
      defaultValue: json['defaultValue'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'key': key,
      'label': label,
      'type': type.name,
      'choices': choices,
      'defaultValue': defaultValue,
    };
  }
}
