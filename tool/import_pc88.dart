// PC-88 ライブラリ一括生成スクリプト（一回限りのユーティリティ）。
// 五十音フォルダ（あ〜わ）配下の各ゲームを Bubilator88（URL 起動）向けに登録する。
// アプリ本体の readD88Banks / モデルをそのまま再利用し、実行時挙動とのドリフトを防ぐ。
//
// 使い方: fvm dart run tool/import_pc88.dart <出力library.jsonパス>
//   出力を検証してから本番の library.json へ差し替える運用。

import 'dart:convert';
import 'dart:io';

import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/library_data.dart';
import 'package:flipdisk/models/param_def.dart';
import 'package:flipdisk/services/d88.dart';
import 'package:uuid/uuid.dart';

const base = '/Volumes/CrucialX6/roms/PC8801 ROM 1240本/ＰＣ８８';
const kanaFolders = ['あ', 'か', 'さ', 'た', 'な', 'は', 'ま', 'ら', 'わ'];
const uuid = Uuid();

Future<void> main(List<String> args) async {
  final outPath = args.isNotEmpty ? args.first : '/tmp/pc88_library.json';

  final emulatorId = uuid.v4();
  final emulator = Emulator(
    id: emulatorId,
    name: 'Bubilator88',
    executable: '/Applications/Bubilator88.app',
    arguments:
        'bubilator88://boot?disk0={rom}&bank0={bank0}'
        '&disk1={disk1}&bank1={bank1}&system={system}&clock={clock}',
    launchMode: LaunchMode.url,
    paramDefs: [
      ParamDef(key: 'bank0', label: 'ドライブ1 バンク', type: ParamType.bank),
      ParamDef(key: 'disk1', label: 'ドライブ2 ディスク', type: ParamType.text),
      ParamDef(key: 'bank1', label: 'ドライブ2 バンク', type: ParamType.bank),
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

  final games = <Game>[];
  final anomalies = <String>[];
  var multiImageCount = 0;
  var v1Count = 0;
  var metaCount = 0;

  for (final kana in kanaFolders) {
    final dir = Directory('$base/$kana');
    if (!dir.existsSync()) {
      anomalies.add('五十音フォルダなし: $kana');
      continue;
    }
    final children = dir.listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    for (final child in children) {
      final folderName = _basename(child.path);

      // ROM 列挙: m3u があれば m3u を採用、無ければ d88（多枚組セットの二重登録防止）。
      final allFiles = child.listSync(recursive: true).whereType<File>();
      final m3us = <File>[];
      final d88s = <File>[];
      final txts = <File>[];
      for (final f in allFiles) {
        final lower = f.path.toLowerCase();
        if (lower.endsWith('.m3u')) m3us.add(f);
        if (lower.endsWith('.d88')) d88s.add(f);
        if (lower.endsWith('.txt')) txts.add(f);
      }
      final roms = m3us.isNotEmpty ? m3us : d88s;
      if (roms.isEmpty) {
        anomalies.add('ROM なし: $kana/$folderName');
        continue;
      }
      roms.sort((a, b) => a.path.compareTo(b.path));
      if (roms.length > 1) {
        anomalies.add('ROM 複数 (${roms.length}): $kana/$folderName');
      }

      final system = _detectSystem(txts);
      if (system == 'V1H') v1Count++;
      final meta = _parseMeta(txts);
      if (meta.publisher != null || meta.genre != null) metaCount++;

      for (final rom in roms) {
        final title = roms.length == 1 ? folderName : _basenameNoExt(rom.path);
        final params = <String, String>{'system': system, 'clock': '4'};

        // マルチイメージ（≥2 バンクの単一 D88）: drive1=bank0, drive2=bank1。
        // 同一ファイルを disk0/disk1 両方に指定（XM8/Bubilator semantics）。
        if (rom.path.toLowerCase().endsWith('.d88')) {
          final banks = await readD88Banks(rom.path);
          if (banks != null && banks.length >= 2) {
            params['bank0'] = '0';
            params['disk1'] = rom.absolute.path;
            params['bank1'] = '1';
            multiImageCount++;
          }
        }

        games.add(
          Game(
            id: uuid.v4(),
            title: title,
            romPath: rom.absolute.path,
            emulatorId: emulatorId,
            params: params,
            publisher: meta.publisher,
            genre: meta.genre,
            releaseYear: meta.year,
            overview: meta.overview,
          ),
        );
      }
    }
  }

  final data = LibraryData(
    emulators: [emulator],
    games: games,
    sortOrder: SortOrder.title,
  );
  await File(outPath).writeAsString(jsonEncode(data.toJson()));

  stderr.writeln('=== import_pc88 結果 ===');
  stderr.writeln('登録ゲーム数     : ${games.length}');
  stderr.writeln('マルチイメージ   : $multiImageCount');
  stderr.writeln('V1H(=-v1) 設定   : $v1Count');
  stderr.writeln('メタ情報あり     : $metaCount');
  stderr.writeln('出力             : $outPath');
  stderr.writeln('--- 異常 (${anomalies.length}) ---');
  for (final a in anomalies) {
    stderr.writeln('  $a');
  }
}

/// txt 群からシステムモードを判定する。Option/機種 相当の行に -v1 があれば V1H、
/// それ以外（標準・-v2・記載なし）は既定 V2。散文の "v1" は拾わない。
String _detectSystem(List<File> txts) {
  for (final txt in txts) {
    final content = _readSjis(txt);
    if (content == null) continue;
    for (final rawLine in content.split('\n')) {
      final line = rawLine.toLowerCase();
      if (!line.contains('ption') &&
          !line.contains('ｵﾌﾟｼｮﾝ') &&
          !line.contains('機種')) {
        continue;
      }
      if (RegExp(r'-?v1').hasMatch(line)) return 'V1H';
    }
  }
  return 'V2';
}

class _Meta {
  _Meta({this.publisher, this.genre, this.year, this.overview});
  final String? publisher;
  final String? genre;
  final int? year;
  final String? overview;
}

/// 構造化された txt（タイトル：/メーカー：/ジャンル：/備考：）からメタ情報を拾う。
/// 最初に メーカー か ジャンル を持つ txt を採用する。
_Meta _parseMeta(List<File> txts) {
  for (final txt in txts) {
    final content = _readSjis(txt);
    if (content == null) continue;
    String? publisher;
    String? genre;
    String? overview;
    int? year;
    for (final rawLine in content.split('\n')) {
      final line = rawLine.trim();
      final v = _fieldValue(line);
      if (v == null) continue;
      if (line.contains('メーカー') || line.contains('ﾒｰｶｰ')) {
        publisher = _nz(v);
      } else if (line.contains('ジャンル') || line.contains('ｼﾞｬﾝﾙ')) {
        genre = _nz(v);
      } else if (line.contains('備考') || line.contains('ﾋﾞｺｳ')) {
        overview = _nz(v);
      }
      // 発売年（「発売」「(C)19xx」等を含む行の 4 桁年）
      if (year == null && (line.contains('発売') || line.contains('(C)'))) {
        final m = RegExp(r'(19[7-9]\d|20[0-2]\d)').firstMatch(line);
        if (m != null) year = int.tryParse(m.group(0)!);
      }
    }
    if (publisher != null || genre != null) {
      return _Meta(
        publisher: publisher,
        genre: genre,
        year: year,
        overview: overview,
      );
    }
  }
  return _Meta();
}

/// 「キー：値」形式の値部分を返す（全角／半角コロン両対応）。コロンが無ければ null。
String? _fieldValue(String line) {
  final full = line.indexOf('：');
  final idx = full >= 0 ? full : line.indexOf(':');
  if (idx < 0) return null;
  return line.substring(idx + 1).trim();
}

String? _nz(String s) => s.trim().isEmpty ? null : s.trim();

/// Shift_JIS を UTF-8 化して読む（iconv に委譲。不正バイトは捨てる）。
String? _readSjis(File file) {
  try {
    final result = Process.runSync('iconv', [
      '-f',
      'SHIFT_JIS',
      '-t',
      'UTF-8',
      '-c',
      file.path,
    ], stdoutEncoding: utf8);
    if (result.exitCode == 0) return result.stdout as String;
  } catch (_) {}
  return null;
}

String _basename(String path) => path.split('/').last;

String _basenameNoExt(String path) {
  final base = _basename(path);
  final dot = base.lastIndexOf('.');
  return dot <= 0 ? base : base.substring(0, dot);
}
