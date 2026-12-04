import 'package:material_ui/material_ui.dart';
import 'package:poker_companion/core/payout_data.dart';
import 'package:poker_companion/core/utility.dart';
import 'package:poker_companion/l10n/app_localizations.dart';
import 'package:poker_companion/screens/base_screen.dart';
import 'package:poker_companion/widgets/history_item.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<StatefulWidget> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<HistoryData> _sessions = [];

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    final data = await HistoryUtility.load();
    setState(() => _sessions = data);
  }

  Future<void> _deleteSession(String id) async {
    final sessions = await HistoryUtility.load();
    sessions.removeWhere((s) => s.id == id);
    await HistoryUtility.save(sessions);
    setState(() => _sessions = sessions);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ThemeController.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return BaseScreen(
      title: l10n.history,
      child: _sessions.isEmpty
          ? Center(
              child: Text(l10n.noSessionsSavedYet, style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.45))),
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 12),
              itemCount: _sessions.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final session = _sessions[_sessions.length - 1 - i];
                return StatisticItem(info: session, onDelete: () => _deleteSession(session.id));
              },
            ),
    );
  }
}

class HistoryData {
  HistoryData({String? id, required this.date, required this.table})
    : id = id ?? DateTime.now().microsecondsSinceEpoch.toString();
  final String id;
  final String date;
  List<PlayerEntry> table;
  double get pot => table.fold<double>(0, (sum, p) => sum + p.moneyIn);

  Map<String, dynamic> toJSON() => {'id': id, 'date': date, 'pot': pot, 'table': table.map((p) => p.toJSON()).toList()};

  HistoryData.fromJSON(Map<String, dynamic> j)
    : id = j['id'] ?? DateTime.now().microsecondsSinceEpoch.toString(),
      date = j['date'] ?? '',
      table = (j['table'] as List).map((e) => PlayerEntry.fromJSON(e)).toList();
}
