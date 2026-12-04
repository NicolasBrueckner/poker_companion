import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:poker_companion/core/payout_data.dart';
import 'package:poker_companion/core/utility.dart';
import 'package:poker_companion/l10n/app_localizations.dart';
import 'package:poker_companion/screens/base_screen.dart';
import 'package:poker_companion/screens/history_screen.dart';
import 'package:poker_companion/widgets/buttons.dart';
import 'package:poker_companion/widgets/preset_sheet.dart';
import 'package:poker_companion/widgets/screenshot.dart';
import 'package:poker_companion/widgets/session_rows.dart';
import 'package:poker_companion/widgets/tutorial_overlay.dart';

class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key});

  @override
  State<StatefulWidget> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  final _repaintKey = GlobalKey();
  final _presetKey = GlobalKey();
  final _resetKey = GlobalKey();
  final _shareKey = GlobalKey();
  final _firstRowKey = GlobalKey();
  final _calculateKey = GlobalKey();
  final List<PlayerEntry> _players = List.generate(PrefValues.savedPlayerCount, (i) => PlayerEntry());
  final List<Transaction> _transactions = [];
  HistoryData _currentSession = HistoryData(
    date: '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
    table: [],
  );
  Preset _currentPreset = Preset(names: [], moneyIns: []);
  bool _isCalculated = false;

  @override
  void initState() {
    super.initState();
    if (!PrefValues.hasSeenSessionTutorial) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showTutorial());
    }
  }

  void _showTutorial() {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    showSpotlightTutorial(context, [
      TutorialStep(targetKey: _presetKey, title: l10n.tutorialPresetTitle, description: l10n.tutorialPresetDescription),
      TutorialStep(targetKey: _resetKey, title: l10n.tutorialResetTitle, description: l10n.tutorialResetDescription),
      TutorialStep(targetKey: _shareKey, title: l10n.tutorialShareTitle, description: l10n.tutorialShareDescription),
      TutorialStep(targetKey: _firstRowKey, title: l10n.tutorialDeleteTitle, description: l10n.tutorialDeleteDescription),
      TutorialStep(
        targetKey: _calculateKey,
        title: l10n.tutorialCalculateTitle,
        description: l10n.tutorialCalculateDescription,
      ),
    ]);
    PrefValues.hasSeenSessionTutorial = true;
  }

  void _calculateTransactions() {
    final List<PlayerBalance> balances = _players.map((p) => PlayerBalance(name: p.name, balance: p.net)).toList();
    PlayerBalance? debtor;
    PlayerBalance? creditor;

    _transactions.clear();

    while (balances.isNotEmpty) {
      debtor = balances.where((b) => b.balance < 0).firstOrNull;
      creditor = balances.where((b) => b.balance > 0).firstOrNull;

      if (debtor == null || creditor == null) break;

      double transferAmount = min(-debtor.balance, creditor.balance);

      debtor.balance += transferAmount;
      creditor.balance -= transferAmount;

      _transactions.add(Transaction(from: debtor.name, to: creditor.name, amount: transferAmount));

      if (debtor.balance.abs() < 0.001) {
        balances.remove(debtor);
      }
      if (creditor.balance.abs() < 0.001) {
        balances.remove(creditor);
      }
    }
  }

  void _onAddPressed() {
    setState(() {
      _players.add(PlayerEntry());
    });
  }

  void _onCalculatePressed() {
    final sumIn = _players.fold<double>(0, (sum, p) => sum + p.moneyIn);
    final sumOut = _players.fold<double>(0, (sum, p) => sum + p.moneyOut);

    FocusManager.instance.primaryFocus?.unfocus();

    if ((sumIn - sumOut).abs() > 0.001) {
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.totalsMismatch(sumIn.toStringAsFixed(2), sumOut.toStringAsFixed(2)))),
      );
      return;
    }

    setState(() {
      _isCalculated = true;
      _calculateTransactions();
    });
  }

  void _onEditPressed() {
    setState(() {
      _isCalculated = false;
    });
  }

  Future<void> _onSharePressed() async {
    final overlay = Overlay.of(context);
    final width = MediaQuery.sizeOf(context).width * 0.8;
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: -width - 100,
        width: width,
        child: Material(
          child: RepaintBoundary(
            key: _repaintKey,
            child: SessionResultScreenshot(date: _currentSession.date, players: _players, transactions: _transactions),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    await WidgetsBinding.instance.endOfFrame;
    await ScreenCapture.share(_repaintKey);
    entry.remove();
  }

  void _onSessionSavePressed() async {
    await _saveSession();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.sessionSaved)));
  }

  Future<void> _saveSession() async {
    final sessions = await HistoryUtility.load();
    _currentSession.table = _players.map((p) => p.copy()).toList();
    final i = sessions.indexWhere((s) => s.id == _currentSession.id);
    if (i >= 0) {
      sessions[i] = _currentSession;
    } else {
      sessions.add(_currentSession);
    }
    await HistoryUtility.save(sessions);
  }

  Future<void> _onPresetsPressed() async {
    final presets = await SessionUtility.load();
    if (!mounted) return;

    final selected = await showPresetPicker(
      context,
      presets: presets,
      onDelete: (preset) async {
        final current = await SessionUtility.load();
        current.removeWhere((p) => p.id == preset.id);
        await SessionUtility.save(current);
      },
      onSave: _savePresets,
      isPresetActive: _currentPreset.names.isNotEmpty,
    );
    if (selected == null) return;

    setState(() {
      _players
        ..clear()
        ..addAll(
          List.generate(
            selected.names.length,
            (i) => PlayerEntry(name: selected.names[i], moneyIn: selected.moneyIns[i]),
          ),
        );
      _currentPreset = selected;
      _transactions.clear();
      _isCalculated = false;
      _currentSession = HistoryData(
        date: '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
        table: [],
      );
    });
  }

  void _resetSession() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _players
        ..clear()
        ..addAll(List.generate(PrefValues.savedPlayerCount, (_) => PlayerEntry()));
      _transactions.clear();
      _currentPreset = Preset(names: [], moneyIns: []);
      _isCalculated = false;
      _currentSession = HistoryData(
        date: '${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}',
        table: [],
      );
    });
  }

  Future<Preset> _savePresets() async {
    final presets = await SessionUtility.load();
    _currentPreset.names = _players.map((p) => p.name).toList();
    _currentPreset.moneyIns = _players.map((p) => p.moneyIn).toList();
    final i = presets.indexWhere((s) => s.id == _currentPreset.id);
    if (i >= 0) {
      presets[i] = _currentPreset;
    } else {
      presets.add(_currentPreset);
    }
    await SessionUtility.save(presets);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.presetSaved)));
    }
    FocusManager.instance.primaryFocus?.unfocus();
    return _currentPreset;
  }

  @override
  Widget build(BuildContext context) {
    return BaseScreen(
      title: AppLocalizations.of(context)!.newSession,
      actions: [
        IconButton(key: _presetKey, onPressed: _onPresetsPressed, icon: Icon(Icons.bookmark_border)),
        IconButton(key: _resetKey, onPressed: _resetSession, icon: Icon(Icons.loop)),
        IconButton(key: _shareKey, onPressed: _isCalculated ? _onSharePressed : null, icon: Icon(Icons.share)),
      ],
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _ColumnHeaders(),
            ...(_players.asMap().entries.map((entry) {
              final p = entry.value;
              final row = PayoutInputRow(
                key: ObjectKey(p),
                entry: p,
                onChanged: (_) {},
                onDelete: (_) {
                  _players.remove(p);
                  setState(() {});
                },
                isInputLocked: _isCalculated,
              );
              return entry.key == 0 ? KeyedSubtree(key: _firstRowKey, child: row) : row;
            })),
            const SizedBox(height: 8),
            _ActionButtons(
              condition: _isCalculated,
              calculateKey: _calculateKey,
              onAddPressed: _onAddPressed,
              onCalculatePressed: _onCalculatePressed,
              onEditPressed: _onEditPressed,
              onSavePressed: _onSessionSavePressed,
            ),
            if (_isCalculated) ...[const SizedBox(height: 16), _SettlementsList(transactions: _transactions)],
          ],
        ),
      ),
    );
  }
}

class _ColumnHeaders extends StatelessWidget {
  const _ColumnHeaders();

  @override
  Widget build(BuildContext context) {
    final scheme = ThemeController.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final style = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: scheme.onSurface.withValues(alpha: 0.55),
      letterSpacing: 0.5,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(3, 0, 3, 2),
      child: Row(
        spacing: 5,
        children: [
          Expanded(
            flex: 4,
            child: Text(l10n.tableHeaderPlayer, style: style, textAlign: TextAlign.center),
          ),
          Expanded(
            flex: 3,
            child: Text(l10n.tableHeaderBuyIn, style: style, textAlign: TextAlign.center),
          ),
          Expanded(
            flex: 3,
            child: Text(l10n.tableHeaderCashOut, style: style, textAlign: TextAlign.center),
          ),
          Expanded(
            flex: 3,
            child: Text(l10n.tableHeaderNet, style: style, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({
    required this.condition,
    required this.calculateKey,
    required this.onAddPressed,
    required this.onCalculatePressed,
    required this.onEditPressed,
    required this.onSavePressed,
  });
  final bool condition;
  final Key calculateKey;
  final VoidCallback onAddPressed;
  final VoidCallback onCalculatePressed;
  final VoidCallback onEditPressed;
  final VoidCallback onSavePressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (!condition) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BaseTextButton(label: l10n.addPlayer, primary: false, onPressed: onAddPressed),
          const SizedBox(height: 8),
          BaseTextButton(key: calculateKey, label: l10n.calculate, onPressed: onCalculatePressed),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: BaseTextButton(label: l10n.edit, primary: false, onPressed: onEditPressed),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: BaseTextButton(label: l10n.save, onPressed: onSavePressed),
        ),
      ],
    );
  }
}

class _SettlementsList extends StatelessWidget {
  const _SettlementsList({required this.transactions});
  final List<Transaction> transactions;

  @override
  Widget build(BuildContext context) {
    final scheme = ThemeController.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    if (transactions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          l10n.noSettlementsNeeded,
          textAlign: TextAlign.center,
          style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.5)),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            l10n.settlements,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: scheme.onSurface, letterSpacing: 0.5),
          ),
        ),
        ...transactions.map((r) => PayoutOutputRow(transaction: r)),
      ],
    );
  }
}
