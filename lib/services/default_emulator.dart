import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/emulator.dart';
import '../models/param_def.dart';

/// 初回起動時に登録しておくエミュレータ（仕様書 §8.3）。
///
/// macOS は Bubilator88（URL スキーム起動）、Windows / Linux は XM8M
/// （コマンドライン起動）を返す。それ以外のプラットフォームでは null。
Emulator? buildDefaultEmulator(TargetPlatform platform, {String? id}) {
  final emulatorId = id ?? const Uuid().v4();
  switch (platform) {
    case TargetPlatform.macOS:
      return Emulator(
        id: emulatorId,
        name: 'Bubilator88',
        executable: '/Applications/Bubilator88.app',
        arguments: 'bubilator88://boot?arg=-{system}&arg=-{clock}mhz&arg={rom}',
        launchMode: LaunchMode.url,
        paramDefs: [
          ParamDef(
            key: 'system',
            label: 'BASICモード',
            type: ParamType.choice,
            choices: ['V1S', 'V1H', 'V2', 'N'],
            defaultValue: 'V2',
          ),
          ParamDef(
            key: 'clock',
            label: 'CPUクロック',
            type: ParamType.choice,
            choices: ['4', '8'],
            defaultValue: '4',
          ),
        ],
      );
    case TargetPlatform.windows:
      return _xm8m(emulatorId, r'C:\Program Files\XM8M\XM8.exe');
    case TargetPlatform.linux:
      return _xm8m(emulatorId, '/usr/bin/xm8');
    default:
      return null;
  }
}

Emulator _xm8m(String id, String executable) {
  return Emulator(
    id: id,
    name: 'XM8M',
    executable: executable,
    arguments: '--system {system} --clock {clock} {rom}#{bank1} {rom}#{bank2}',
    paramDefs: [
      ParamDef(
        key: 'system',
        label: 'BASICモード',
        type: ParamType.choice,
        choices: ['V1S', 'V1H', 'V2', 'N'],
        defaultValue: 'V2',
      ),
      ParamDef(
        key: 'clock',
        label: 'CPUクロック',
        type: ParamType.choice,
        choices: ['4', '8', '8H'],
        defaultValue: '4',
      ),
      ParamDef(
        key: 'bank1',
        label: 'ドライブ1バンク',
        type: ParamType.bank,
        defaultValue: '0',
      ),
      ParamDef(key: 'bank2', label: 'ドライブ2バンク', type: ParamType.bank),
    ],
  );
}
