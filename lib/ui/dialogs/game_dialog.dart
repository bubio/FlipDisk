import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../library_model.dart';
import '../../models/emulator.dart';
import '../../models/game.dart';
import '../../models/param_def.dart';
import '../../services/d88.dart';

/// ゲームの登録・編集ダイアログ（仕様書 §6.2）。
/// [existingGame] を渡すと編集モードになる。[initialRomPath] / [initialTitle] は
/// D&D 登録時の初期値として使う。
Future<void> showGameDialog({
  required BuildContext context,
  required LibraryModel model,
  Game? existingGame,
  String? initialRomPath,
  String? initialTitle,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _GameDialog(
      model: model,
      existingGame: existingGame,
      initialRomPath: initialRomPath,
      initialTitle: initialTitle,
    ),
  );
}

/// 確認ダイアログを表示したうえで [game] を削除する。棚 UI の右クリック
/// メニューと編集ダイアログの「削除」ボタンの両方から使う。
Future<bool> confirmAndDeleteGame(
  BuildContext context,
  LibraryModel model,
  Game game,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('ゲームを削除'),
      content: Text('「${game.title}」を削除しますか？'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('キャンセル'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('削除'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await model.deleteGame(game.id);
    return true;
  }
  return false;
}

class _GameDialog extends StatefulWidget {
  const _GameDialog({
    required this.model,
    this.existingGame,
    this.initialRomPath,
    this.initialTitle,
  });

  final LibraryModel model;
  final Game? existingGame;
  final String? initialRomPath;
  final String? initialTitle;

  @override
  State<_GameDialog> createState() => _GameDialogState();
}

class _GameDialogState extends State<_GameDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _romPathController;
  late final TextEditingController _publisherController;
  late final TextEditingController _genreController;
  late final TextEditingController _releaseYearController;
  late final TextEditingController _releaseMonthController;
  late final TextEditingController _overviewController;
  String? _emulatorId;
  String? _pendingCoverPath;

  late final Map<String, String> _workingParams;
  late final Set<String> _userEditedParamKeys;
  List<D88Bank>? _d88Banks;
  bool _d88Pending = false;
  int _d88BanksVersion = 0;
  int _romAnalysisToken = 0;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingGame;
    _titleController = TextEditingController(
      text: existing?.title ?? widget.initialTitle ?? '',
    );
    final initialRomPath = existing?.romPath ?? widget.initialRomPath ?? '';
    _romPathController = TextEditingController(text: initialRomPath);
    _publisherController = TextEditingController(
      text: existing?.publisher ?? '',
    );
    _genreController = TextEditingController(text: existing?.genre ?? '');
    _releaseYearController = TextEditingController(
      text: existing?.releaseYear?.toString() ?? '',
    );
    _releaseMonthController = TextEditingController(
      text: existing?.releaseMonth?.toString() ?? '',
    );
    _overviewController = TextEditingController(text: existing?.overview ?? '');

    final emulators = widget.model.emulators;
    final existingEmulatorId = existing?.emulatorId;
    final hasExistingEmulator =
        existingEmulatorId != null &&
        emulators.any((e) => e.id == existingEmulatorId);
    _emulatorId = hasExistingEmulator
        ? existingEmulatorId
        : (emulators.isNotEmpty ? emulators.first.id : null);

    _workingParams = Map<String, String>.from(existing?.params ?? const {});
    // 編集時に既に保存されている値はユーザーの意思による確定値として扱い、
    // D88 自動判定で上書きしない（新規登録時は空集合 = 自動判定が常に効く）。
    _userEditedParamKeys = _workingParams.keys.toSet();
    _d88Pending = _isD88Path(initialRomPath);
    _ensureParamValuesForEmulator(_currentEmulator());
    if (initialRomPath.isNotEmpty) {
      _refreshD88Banks(initialRomPath);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _romPathController.dispose();
    _publisherController.dispose();
    _genreController.dispose();
    _releaseYearController.dispose();
    _releaseMonthController.dispose();
    _overviewController.dispose();
    super.dispose();
  }

  Emulator? _currentEmulator() {
    final id = _emulatorId;
    if (id == null) return null;
    return widget.model.emulatorById(id);
  }

  bool _isD88Path(String path) => path.toLowerCase().endsWith('.d88');

  /// paramDefs の値を [_workingParams] へ補う。ユーザーが編集した値
  /// （編集時の既存値・ユーザーが変更した値）は上書きしない
  /// （仕様書 §5.5: 保持したまま表示しない）。
  /// bank 型はユーザー未編集である限り、D88 解析結果（[_d88Banks]）の
  /// 変化に追随して常に再計算する（仕様書 §4.7 の自動判定）。
  /// 解析中（[_d88Pending]）は確定するまで補完を保留する。
  void _ensureParamValuesForEmulator(Emulator? emulator) {
    if (emulator == null) return;
    var bankIndex = 0;
    for (final def in emulator.paramDefs) {
      if (def.type == ParamType.bank) {
        if (!_userEditedParamKeys.contains(def.key) && !_d88Pending) {
          final banks = _d88Banks;
          _workingParams[def.key] = (banks != null && bankIndex < banks.length)
              ? banks[bankIndex].number.toString()
              : '';
        }
        bankIndex++;
      } else {
        _workingParams.putIfAbsent(def.key, () => def.defaultValue);
      }
    }
  }

  Future<void> _refreshD88Banks(String romPath) async {
    final token = ++_romAnalysisToken;
    if (!_isD88Path(romPath)) {
      setState(() {
        _d88Banks = null;
        _d88Pending = false;
        _d88BanksVersion++;
        _ensureParamValuesForEmulator(_currentEmulator());
      });
      return;
    }
    setState(() => _d88Pending = true);
    final banks = await readD88Banks(romPath);
    if (!mounted || token != _romAnalysisToken) return;
    setState(() {
      _d88Banks = banks;
      _d88Pending = false;
      _d88BanksVersion++;
      _ensureParamValuesForEmulator(_currentEmulator());
    });
  }

  Future<void> _pickRomPath() async {
    final file = await openFile();
    if (file != null) {
      setState(() => _romPathController.text = file.path);
      unawaited(_refreshD88Banks(file.path));
    }
  }

  Future<void> _pickCoverImage() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: '画像', extensions: ['png', 'jpg', 'jpeg', 'webp']),
      ],
    );
    if (file != null) {
      setState(() => _pendingCoverPath = file.path);
    }
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final romPath = _romPathController.text.trim();
    final emulatorId = _emulatorId;
    if (title.isEmpty || romPath.isEmpty || emulatorId == null) {
      return;
    }

    // メタデータ（すべて任意）。空欄は null として保存する。
    String? textOrNull(String v) => v.trim().isEmpty ? null : v.trim();
    final publisher = textOrNull(_publisherController.text);
    final genre = textOrNull(_genreController.text);
    final overview = textOrNull(_overviewController.text);
    final releaseYear = int.tryParse(_releaseYearController.text.trim());
    final releaseMonth = int.tryParse(_releaseMonthController.text.trim());

    final existing = widget.existingGame;
    Game game;
    if (existing == null) {
      game = await widget.model.addGame(
        title: title,
        romPath: romPath,
        emulatorId: emulatorId,
        params: _workingParams,
        publisher: publisher,
        genre: genre,
        releaseYear: releaseYear,
        releaseMonth: releaseMonth,
        overview: overview,
      );
    } else {
      existing.title = title;
      existing.romPath = romPath;
      existing.emulatorId = emulatorId;
      existing.params = _workingParams;
      existing.publisher = publisher;
      existing.genre = genre;
      existing.releaseYear = releaseYear;
      existing.releaseMonth = releaseMonth;
      existing.overview = overview;
      await widget.model.updateGame(existing);
      game = existing;
    }

    final pendingCover = _pendingCoverPath;
    if (pendingCover != null) {
      await widget.model.setCoverImage(game.id, pendingCover);
    }

    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final existing = widget.existingGame;
    if (existing == null) return;
    final deleted = await confirmAndDeleteGame(context, widget.model, existing);
    if (deleted && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final emulators = widget.model.emulators;
    final existingCover = widget.existingGame?.coverImage;
    final currentEmulator = _currentEmulator();
    return AlertDialog(
      title: Text(widget.existingGame == null ? 'ゲームを追加' : 'ゲームを編集'),
      content: SizedBox(
        width: 400,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  key: const Key('gameTitleField'),
                  controller: _titleController,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('gameRomPathField'),
                        controller: _romPathController,
                        decoration: const InputDecoration(
                          labelText: 'ROM Path',
                        ),
                        onChanged: (value) => _refreshD88Banks(value.trim()),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.folder_open),
                      onPressed: _pickRomPath,
                    ),
                  ],
                ),
                DropdownButtonFormField<String>(
                  key: const Key('gameEmulatorDropdown'),
                  initialValue: _emulatorId,
                  decoration: const InputDecoration(labelText: 'Emulator'),
                  items: [
                    for (final emulator in emulators)
                      DropdownMenuItem(
                        value: emulator.id,
                        child: Text(emulator.name),
                      ),
                  ],
                  onChanged: (value) => setState(() {
                    _emulatorId = value;
                    _ensureParamValuesForEmulator(_currentEmulator());
                  }),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('gamePublisherField'),
                  controller: _publisherController,
                  decoration: const InputDecoration(labelText: '発売元'),
                ),
                TextField(
                  key: const Key('gameGenreField'),
                  controller: _genreController,
                  decoration: const InputDecoration(labelText: 'ジャンル'),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('gameReleaseYearField'),
                        controller: _releaseYearController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: '発売年'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('gameReleaseMonthField'),
                        controller: _releaseMonthController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: '発売月'),
                      ),
                    ),
                  ],
                ),
                TextField(
                  key: const Key('gameOverviewField'),
                  controller: _overviewController,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: '概要'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (_pendingCoverPath != null)
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: Image.file(
                          File(_pendingCoverPath!),
                          fit: BoxFit.cover,
                        ),
                      )
                    else if (existingCover != null)
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: Image.file(
                          File(
                            '${widget.model.paths.coversDir.path}/$existingCover',
                          ),
                          fit: BoxFit.cover,
                        ),
                      ),
                    TextButton(
                      onPressed: _pickCoverImage,
                      child: const Text('カバー画像を選択'),
                    ),
                  ],
                ),
                if (currentEmulator != null &&
                    currentEmulator.paramDefs.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    '起動パラメータ',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  for (final def in currentEmulator.paramDefs)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: _buildParamField(currentEmulator.id, def),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (widget.existingGame != null)
          TextButton(onPressed: _delete, child: const Text('削除')),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('キャンセル'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }

  Widget _buildParamField(String emulatorId, ParamDef def) {
    switch (def.type) {
      case ParamType.choice:
        return DropdownButtonFormField<String>(
          key: ValueKey('param_${emulatorId}_${def.key}'),
          initialValue: _workingParams[def.key] ?? def.defaultValue,
          decoration: InputDecoration(labelText: def.label),
          items: [
            for (final choice in def.choices)
              DropdownMenuItem(value: choice, child: Text(choice)),
          ],
          onChanged: (value) => setState(() {
            _userEditedParamKeys.add(def.key);
            _workingParams[def.key] = value ?? def.defaultValue;
          }),
        );
      case ParamType.bank:
        final banks = _d88Banks;
        if (banks != null && banks.isNotEmpty) {
          final currentValue = _workingParams[def.key] ?? '';
          final validValues = {'', for (final bank in banks) '${bank.number}'};
          return DropdownButtonFormField<String>(
            key: ValueKey('param_${emulatorId}_${def.key}_v$_d88BanksVersion'),
            initialValue: validValues.contains(currentValue)
                ? currentValue
                : '',
            decoration: InputDecoration(labelText: def.label),
            items: [
              const DropdownMenuItem(value: '', child: Text('なし（空）')),
              for (final bank in banks)
                DropdownMenuItem(
                  value: '${bank.number}',
                  child: Text('${bank.number}: ${bank.name}'),
                ),
            ],
            onChanged: (value) => setState(() {
              _userEditedParamKeys.add(def.key);
              _workingParams[def.key] = value ?? '';
            }),
          );
        }
        return TextFormField(
          key: ValueKey('param_${emulatorId}_${def.key}_v$_d88BanksVersion'),
          initialValue: _workingParams[def.key] ?? '',
          decoration: InputDecoration(labelText: def.label),
          onChanged: (value) {
            _userEditedParamKeys.add(def.key);
            _workingParams[def.key] = value;
          },
        );
      case ParamType.text:
        return TextFormField(
          key: ValueKey('param_${emulatorId}_${def.key}'),
          initialValue: _workingParams[def.key] ?? def.defaultValue,
          decoration: InputDecoration(labelText: def.label),
          onChanged: (value) {
            _userEditedParamKeys.add(def.key);
            _workingParams[def.key] = value;
          },
        );
    }
  }
}
