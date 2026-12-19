import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../i18n/app_strings.dart';
import '../../library_model.dart';
import '../../models/emulator.dart';
import '../../models/game.dart';
import '../../models/param_def.dart';
import '../../services/d88.dart';
import '../common/mac_controls.dart';
import '../common/mac_dialog.dart';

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
  return showMacDialog<void>(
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
  final strings = AppStrings.of(context);
  final confirmed = await showCupertinoDialog<bool>(
    context: context,
    builder: (context) => CupertinoAlertDialog(
      title: Text(strings.deleteGameTitle),
      content: Text(strings.deleteGameMessage(game.title)),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(strings.cancel),
        ),
        CupertinoDialogAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(strings.delete),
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

/// 一覧で選択中の [games] を、確認ダイアログのあとでまとめて削除する
/// （Delete キー用）。1 件のときは [confirmAndDeleteGame] と同じ文言を使う。
Future<bool> confirmAndDeleteGames(
  BuildContext context,
  LibraryModel model,
  List<Game> games,
) async {
  if (games.isEmpty) return false;
  if (games.length == 1) return confirmAndDeleteGame(context, model, games[0]);
  final strings = AppStrings.of(context);
  final confirmed = await showCupertinoDialog<bool>(
    context: context,
    builder: (context) => CupertinoAlertDialog(
      title: Text(strings.deleteGameTitle),
      content: Text(strings.deleteGamesMessage(games.length)),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(strings.cancel),
        ),
        CupertinoDialogAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(strings.delete),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  await showMacDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) =>
        _DeleteProgressDialog(model: model, games: List<Game>.of(games)),
  );
  return true;
}

/// 複数削除の進捗ダイアログ。1 件ずつ削除し、キャンセルされたら
/// 次の 1 件に取りかかる前に止める（削除済みのものは戻らない）。
class _DeleteProgressDialog extends StatefulWidget {
  const _DeleteProgressDialog({required this.model, required this.games});

  final LibraryModel model;
  final List<Game> games;

  @override
  State<_DeleteProgressDialog> createState() => _DeleteProgressDialogState();
}

class _DeleteProgressDialogState extends State<_DeleteProgressDialog> {
  int _done = 0;
  bool _cancelled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_run());
    });
  }

  Future<void> _run() async {
    for (final game in widget.games) {
      if (_cancelled) break;
      await widget.model.deleteGame(game.id);
      if (!mounted) return;
      setState(() => _done++);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final total = widget.games.length;
    return MacDialog(
      title: strings.deletingGames,
      width: 420,
      actions: [
        const Spacer(),
        MacButton(
          label: strings.cancel,
          onPressed: _cancelled
              ? null
              : () => setState(() => _cancelled = true),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MacProgressBar(value: total == 0 ? null : _done / total),
          const SizedBox(height: 6),
          Text(
            strings.exportProgress(_done, total),
            style: macCaptionStyle(context),
          ),
        ],
      ),
    );
  }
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

  /// 同じ ROM Path が既に登録されているときの、その既存ゲームのタイトル。
  String? _duplicateGameTitle;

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
      setState(() {
        _romPathController.text = file.path;
        _duplicateGameTitle = null;
      });
      unawaited(_refreshD88Banks(file.path));
    }
  }

  Future<void> _pickCoverImage() async {
    final strings = AppStrings.of(context);
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: strings.imageFileType,
          extensions: const ['png', 'jpg', 'jpeg', 'webp'],
        ),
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
    final duplicate = widget.model.findGameByRomPath(
      romPath,
      excludingGameId: existing?.id,
    );
    if (duplicate != null) {
      setState(() => _duplicateGameTitle = duplicate.title);
      return;
    }
    Game game;
    try {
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
    } on DuplicateRomPathException catch (error) {
      if (mounted) {
        setState(() => _duplicateGameTitle = error.existing.title);
      }
      return;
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
    final strings = AppStrings.of(context);
    final emulators = widget.model.emulators;
    final existingCover = widget.existingGame?.coverImage;
    final currentEmulator = _currentEmulator();
    final coverPath = _pendingCoverPath;
    final coverFile = coverPath != null
        ? File(coverPath)
        : existingCover != null
        ? File('${widget.model.paths.coversDir.path}/$existingCover')
        : null;

    final content = SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MacTextField(
            key: const Key('gameTitleField'),
            label: strings.titleField,
            controller: _titleController,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: MacTextField(
                  key: const Key('gameRomPathField'),
                  label: strings.romPathField,
                  controller: _romPathController,
                  onChanged: (value) {
                    if (_duplicateGameTitle != null) {
                      setState(() => _duplicateGameTitle = null);
                    }
                    _refreshD88Banks(value.trim());
                  },
                ),
              ),
              const SizedBox(width: 6),
              MacIconButton(
                icon: CupertinoIcons.folder,
                semanticLabel: strings.chooseRom,
                onPressed: _pickRomPath,
              ),
            ],
          ),
          if (_duplicateGameTitle case final title?) ...[
            const SizedBox(height: 4),
            Text(
              strings.duplicateRomPathError(title),
              key: const Key('gameDuplicateRomPathError'),
              style: macCaptionStyle(context).copyWith(
                color: CupertinoDynamicColor.resolve(
                  CupertinoColors.systemRed,
                  context,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          MacPopupButton<String>(
            key: const Key('gameEmulatorDropdown'),
            label: strings.emulatorField,
            value: _emulatorId ?? '',
            enabled: emulators.isNotEmpty,
            items: [
              for (final emulator in emulators)
                MacPopupOption(emulator.id, emulator.name),
            ],
            onChanged: (value) => setState(() {
              _emulatorId = value;
              _ensureParamValuesForEmulator(_currentEmulator());
            }),
          ),
          const SizedBox(height: 10),
          MacTextField(
            key: const Key('gamePublisherField'),
            label: strings.publisherField,
            controller: _publisherController,
          ),
          const SizedBox(height: 10),
          MacTextField(
            key: const Key('gameGenreField'),
            label: strings.genreField,
            controller: _genreController,
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: MacTextField(
                  key: const Key('gameReleaseYearField'),
                  label: strings.releaseYearField,
                  controller: _releaseYearController,
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MacTextField(
                  key: const Key('gameReleaseMonthField'),
                  label: strings.releaseMonthField,
                  controller: _releaseMonthController,
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          MacTextField(
            key: const Key('gameOverviewField'),
            label: strings.overviewField,
            controller: _overviewController,
            minLines: 2,
            maxLines: 4,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (coverFile != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Image.file(
                    coverFile,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              MacButton(
                label: strings.chooseCoverImage,
                onPressed: _pickCoverImage,
              ),
            ],
          ),
          if (currentEmulator != null &&
              currentEmulator.paramDefs.isNotEmpty) ...[
            const SizedBox(height: 14),
            MacSectionLabel(strings.launchParamsSection),
            for (final def in currentEmulator.paramDefs)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildParamField(currentEmulator.id, def, strings),
              ),
          ],
        ],
      ),
    );
    return MacDialog(
      title: widget.existingGame == null
          ? strings.addGameTitle
          : strings.editGameTitle,
      width: 420,
      actions: [
        if (widget.existingGame != null)
          MacButton(
            label: strings.delete,
            style: MacButtonStyle.destructive,
            onPressed: _delete,
          ),
        const Spacer(),
        MacButton(
          label: strings.cancel,
          onPressed: () => Navigator.of(context).pop(),
        ),
        const SizedBox(width: 4),
        MacButton(
          label: strings.save,
          style: MacButtonStyle.primary,
          onPressed: _save,
        ),
      ],
      child: content,
    );
  }

  Widget _buildParamField(String emulatorId, ParamDef def, AppStrings strings) {
    switch (def.type) {
      case ParamType.choice:
        return MacPopupButton<String>(
          key: ValueKey('param_${emulatorId}_${def.key}'),
          label: def.label,
          value: _workingParams[def.key] ?? def.defaultValue,
          items: [
            for (final choice in def.choices) MacPopupOption(choice, choice),
          ],
          onChanged: (value) => setState(() {
            _userEditedParamKeys.add(def.key);
            _workingParams[def.key] = value;
          }),
        );
      case ParamType.bank:
        final banks = _d88Banks;
        if (banks != null && banks.isNotEmpty) {
          final currentValue = _workingParams[def.key] ?? '';
          final validValues = {'', for (final bank in banks) '${bank.number}'};
          return MacPopupButton<String>(
            key: ValueKey('param_${emulatorId}_${def.key}_v$_d88BanksVersion'),
            label: def.label,
            value: validValues.contains(currentValue) ? currentValue : '',
            items: [
              MacPopupOption('', strings.bankNone),
              for (final bank in banks)
                MacPopupOption(
                  '${bank.number}',
                  '${bank.number}: ${bank.name}',
                ),
            ],
            onChanged: (value) => setState(() {
              _userEditedParamKeys.add(def.key);
              _workingParams[def.key] = value;
            }),
          );
        }
        return MacTextField(
          key: ValueKey('param_${emulatorId}_${def.key}_v$_d88BanksVersion'),
          label: def.label,
          initialValue: _workingParams[def.key] ?? '',
          onChanged: (value) {
            _userEditedParamKeys.add(def.key);
            _workingParams[def.key] = value;
          },
        );
      case ParamType.text:
        return MacTextField(
          key: ValueKey('param_${emulatorId}_${def.key}'),
          label: def.label,
          initialValue: _workingParams[def.key] ?? def.defaultValue,
          onChanged: (value) {
            _userEditedParamKeys.add(def.key);
            _workingParams[def.key] = value;
          },
        );
    }
  }
}
