import 'package:flipdisk/models/emulator.dart';
import 'package:flipdisk/models/game.dart';
import 'package:flipdisk/models/param_def.dart';
import 'package:flipdisk/services/bulk_edit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Game game() => Game(
    id: 'g',
    title: 'T',
    romPath: '/roms/t.zip',
    emulatorId: 'a',
    publisher: 'old',
    genre: 'rpg',
    releaseYear: 1990,
    params: {'system': 'pc88'},
  );

  test('指定のない項目は変更しない', () async {
    final g = game();
    await applyBulkEdit(g, const GameBulkEdit(genre: (value: 'act')), null);
    expect(g.genre, 'act');
    expect(g.publisher, 'old');
    expect(g.releaseYear, 1990);
    expect(g.params, {'system': 'pc88'});
  });

  test('(value: null) は項目を空にする', () async {
    final g = game();
    await applyBulkEdit(
      g,
      const GameBulkEdit(publisher: (value: null), releaseYear: (value: null)),
      null,
    );
    expect(g.publisher, isNull);
    expect(g.releaseYear, isNull);
  });

  test('エミュレータ変更で未設定の choice/text に既定値を補い、既存値は保つ', () async {
    final g = game();
    final b = Emulator(
      id: 'b',
      name: 'B',
      executable: 'b',
      arguments: '',
      paramDefs: [
        ParamDef(
          key: 'system',
          label: 'System',
          type: ParamType.choice,
          choices: ['pc88', 'pc98'],
          defaultValue: 'pc98',
        ),
        ParamDef(
          key: 'clock',
          label: 'Clock',
          type: ParamType.text,
          defaultValue: '4',
        ),
        ParamDef(key: 'bank1', label: 'Bank1', type: ParamType.bank),
      ],
    );
    await applyBulkEdit(g, const GameBulkEdit(emulatorId: 'b'), b);
    expect(g.emulatorId, 'b');
    expect(g.params, {'system': 'pc88', 'clock': '4', 'bank1': ''});
  });

  test('params の上書きを適用する', () async {
    final g = game();
    await applyBulkEdit(
      g,
      const GameBulkEdit(params: {'system': 'pc98'}),
      null,
    );
    expect(g.params['system'], 'pc98');
  });
}
