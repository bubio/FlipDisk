// 指定フォルダ以下の D88 を Bubilator88（URL 起動）として library.json に登録する
// 一回限りのユーティリティ。アプリ本体のモデル / タイトル規則 / URL 展開を
// そのまま再利用し、実行時挙動とのドリフトを防ぐ。
//
// 使い方: fvm dart run tool/register_bubilator88_roms.dart <ROMフォルダ> <出力library.json>

import 'dart:convert';
import 'dart:io';

import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/library_data.dart';
import 'package:flipdisk/models/param_def.dart';
import 'package:flipdisk/services/bulk_import.dart';
import 'package:uuid/uuid.dart';

const _arguments = 'bubilator88://boot?arg=-{system}&arg=-{clock}mhz&arg={rom}';

Future<void> main(List<String> args) async {
  if (args.length < 2) {
    stderr.writeln(
      'usage: fvm dart run tool/register_bubilator88_roms.dart <ROMフォルダ> <出力library.json>',
    );
    exit(64);
  }
  final romRoot = args[0];
  final outPath = args[1];

  final emulatorId = const Uuid().v4();
  final emulator = Emulator(
    id: emulatorId,
    name: 'Bubilator88',
    executable: '/Applications/Bubilator88.app',
    // Bubilator88 docs/develop/URL_SCHEME.md の FlipDisk 登録例。
    // 面番号は省略し、複数面 D88 の drive 1:/2: 割り当ては本体に任せる。
    arguments: _arguments,
    launchMode: LaunchMode.url,
    paramDefs: [
      ParamDef(
        key: 'system',
        label: 'BASIC モード',
        type: ParamType.choice,
        choices: ['V1S', 'V1H', 'V2', 'N'],
        defaultValue: 'V2',
      ),
      ParamDef(
        key: 'clock',
        label: 'CPU クロック',
        type: ParamType.choice,
        choices: ['4', '8'],
        defaultValue: '4',
      ),
    ],
  );

  final romPaths = await _findD88Files(romRoot);
  final candidates = decideTitles(romPaths);
  final games = [
    for (final candidate in candidates)
      Game(
        id: const Uuid().v4(),
        title: candidate.title,
        romPath: candidate.romPath,
        emulatorId: emulatorId,
      ),
  ];

  final data = LibraryData(
    emulators: [emulator],
    games: games,
    sortKey: GameSortKey.title,
    sortAscending: true,
  );

  final outFile = File(outPath);
  await outFile.parent.create(recursive: true);
  final tmpFile = File('${outFile.path}.tmp');
  await tmpFile.writeAsString(jsonEncode(data.toJson()));
  await tmpFile.rename(outFile.path);

  stderr.writeln('=== register_bubilator88_roms ===');
  stderr.writeln('ROM フォルダ : $romRoot');
  stderr.writeln('登録ゲーム数 : ${games.length}');
  stderr.writeln('出力         : ${outFile.absolute.path}');
}

/// [root] 以下を再帰走査し、実体の D88（拡張子大小無視、AppleDouble `._*` を除く）
/// を絶対パスの辞書順で返す。
Future<List<String>> _findD88Files(String root) async {
  final dir = Directory(root);
  if (!await dir.exists()) {
    throw FileSystemException('ROM フォルダがありません', root);
  }
  final paths = <String>[];
  await for (final entity in dir.list(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final name = entity.path.replaceAll('\\', '/').split('/').last;
    if (name.startsWith('._')) continue;
    if (name.toLowerCase().endsWith('.d88')) paths.add(entity.absolute.path);
  }
  paths.sort();
  return paths;
}
