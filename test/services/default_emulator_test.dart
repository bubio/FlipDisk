import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/services/default_emulator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('macOS は Bubilator88 を URL スキーム起動で返す', () {
    final emulator = buildDefaultEmulator(TargetPlatform.macOS, id: 'e1')!;
    expect(emulator.id, 'e1');
    expect(emulator.name, 'Bubilator88');
    expect(emulator.executable, '/Applications/Bubilator88.app');
    expect(emulator.launchMode, LaunchMode.url);
    expect(
      emulator.arguments,
      'bubilator88://boot?arg=-{system}&arg=-{clock}mhz&arg={rom}',
    );
    expect(emulator.paramDefs.map((p) => p.key), ['system', 'clock']);
  });

  test('Windows は XM8M を Program Files から起動する', () {
    final emulator = buildDefaultEmulator(TargetPlatform.windows, id: 'e2')!;
    expect(emulator.name, 'XM8M');
    expect(emulator.executable, r'C:\Program Files\XM8M\XM8.exe');
    expect(emulator.launchMode, LaunchMode.commandLine);
    expect(emulator.paramDefs.map((p) => p.key), [
      'system',
      'clock',
      'bank1',
      'bank2',
    ]);
  });

  test('Linux は XM8M を /usr/bin/xm8 で起動する', () {
    final emulator = buildDefaultEmulator(TargetPlatform.linux, id: 'e3')!;
    expect(emulator.name, 'XM8M');
    expect(emulator.executable, '/usr/bin/xm8');
    expect(emulator.arguments, contains('{rom}#{bank1}'));
  });

  test('対象外のプラットフォームでは登録しない', () {
    expect(buildDefaultEmulator(TargetPlatform.iOS), isNull);
    expect(buildDefaultEmulator(TargetPlatform.android), isNull);
  });
}
