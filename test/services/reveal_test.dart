import 'dart:io';

import 'package:flipdisk/services/reveal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('buildRevealCommand', () {
    test('macOS は open -R で Finder に選択表示させる', () {
      final command = buildRevealCommand(
        '/games/Ys.d88',
        isMacOS: true,
        isWindows: false,
      );

      expect(command.executable, 'open');
      expect(command.arguments, ['-R', '/games/Ys.d88']);
    });

    test('Windows は explorer /select, で選択状態にして開く', () {
      final command = buildRevealCommand(
        '/games/Ys.d88',
        isMacOS: false,
        isWindows: true,
      );

      expect(command.executable, 'explorer');
      expect(command.arguments, ['/select,/games/Ys.d88']);
    });

    test('Linux は親ディレクトリを xdg-open で開く', () {
      final command = buildRevealCommand(
        '/games/ys/Ys.d88',
        isMacOS: false,
        isWindows: false,
      );

      expect(command.executable, 'xdg-open');
      expect(command.arguments, ['/games/ys']);
    });
  });

  group('revealInFileManager', () {
    test('組み立てたコマンドでプロセスを起動し true を返す', () async {
      String? executable;
      List<String>? arguments;

      final result = await revealInFileManager(
        '/games/Ys.d88',
        start: (exe, args) async {
          executable = exe;
          arguments = args;
        },
      );

      expect(result, isTrue);
      final expected = buildRevealCommand(
        '/games/Ys.d88',
        isMacOS: Platform.isMacOS,
        isWindows: Platform.isWindows,
      );
      expect(executable, expected.executable);
      expect(arguments, expected.arguments);
    });

    test('プロセス起動に失敗したら false を返す', () async {
      final result = await revealInFileManager(
        '/games/Ys.d88',
        start: (_, _) async => throw const ProcessException('noopener', []),
      );

      expect(result, isFalse);
    });
  });
}
