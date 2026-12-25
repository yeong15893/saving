import 'package:flutter/material.dart';
import '../state/ledger_controller.dart';
import 'add_tab.dart';
import 'list_tab.dart';
import 'loans_tab.dart';
import 'settings_tab.dart';
import 'stats_tab.dart';
import 'theme.dart';

class HomeShell extends StatefulWidget {
  final LedgerController ctrl;
  const HomeShell({super.key, required this.ctrl});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  // Filter jump state passed to ListTab when user taps calendar day / category bar
  String? _jumpFrom;
  String? _jumpTo;
  String? _jumpCat;
  String? _jumpType;
  int _jumpSeq = 0;

  static const _titles = ['记账', '明细', '统计', '借还款', '设置'];

  void _openFilteredList({String? from, String? to, String? cat, String? type}) {
    setState(() {
      _jumpFrom = from;
      _jumpTo = to;
      _jumpCat = cat;
      _jumpType = type;
      _jumpSeq++;
      _tab = 1;
    });
  }

  String _syncLabel() {
    final c = widget.ctrl;
    if (!c.wd.isConfigured) return '☁️ 未连接';
    if (c.wdSyncing) return '⟳ 同步中';
    if (c.wdStatus == 'err') return '⚠️ 同步失败';
    if (c.wd.dirty) return '☁️ 待同步';
    return '☁️ 已同步';
  }

  Color _syncBorderColor() {
    final c = widget.ctrl;
    if (c.wdStatus == 'err') return AppColors.expense.withOpacity(0.5);
    if (c.wd.isConfigured && !c.wd.dirty && !c.wdSyncing) return AppColors.acc.withOpacity(0.45);
    return AppColors.line;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 820;
    final c = widget.ctrl;
    final wm = c.state.wm.isNotEmpty ? c.state.wm : (c.account?.displayName ?? '');

    final pages = [
      AddTab(ctrl: c, onGoSettings: () => setState(() => _tab = 4)),
      ListTab(
        ctrl: c,
        jumpSeq: _jumpSeq,
        jumpFrom: _jumpFrom,
        jumpTo: _jumpTo,
        jumpCat: _jumpCat,
        jumpType: _jumpType,
      ),
      StatsTab(ctrl: c, onOpenFilter: _openFilteredList),
      LoansTab(ctrl: c),
      SettingsTab(ctrl: c),
    ];

    final appBar = AppBar(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      title: Text(_titles[_tab], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 22)),
      actions: [
        if (wm.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Center(
              child: Text(wm, style: TextStyle(color: AppColors.fg.withOpacity(0.4), fontSize: 12)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () {
                if (c.wd.isConfigured) {
                  c.syncNow(manual: true);
                } else {
                  setState(() => _tab = 4);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: _syncBorderColor()),
                ),
                child: Text(
                  _syncLabel(),
                  style: const TextStyle(fontSize: 12, color: AppColors.fg),
                ),
              ),
            ),
          ),
        ),
      ],
    );

    final bodyContent = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: IndexedStack(index: _tab, children: pages),
      ),
    );

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              backgroundColor: const Color(0xFF0E1320),
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              labelType: NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset('assets/icon.png', width: 40, height: 40),
                ),
              ),
              indicatorColor: AppColors.accSoft,
              selectedIconTheme: const IconThemeData(color: AppColors.acc),
              selectedLabelTextStyle: const TextStyle(color: AppColors.acc, fontSize: 12, fontWeight: FontWeight.w600),
              unselectedLabelTextStyle: const TextStyle(color: AppColors.mut, fontSize: 12),
              destinations: const [
                NavigationRailDestination(icon: Icon(Icons.edit_note_rounded), label: Text('记账')),
                NavigationRailDestination(icon: Icon(Icons.receipt_long_rounded), label: Text('明细')),
                NavigationRailDestination(icon: Icon(Icons.bar_chart_rounded), label: Text('统计')),
                NavigationRailDestination(icon: Icon(Icons.swap_horiz_rounded), label: Text('借还款')),
                NavigationRailDestination(icon: Icon(Icons.settings_rounded), label: Text('设置')),
              ],
            ),
            const VerticalDivider(width: 1, color: AppColors.line),
            Expanded(
              child: Scaffold(
                appBar: appBar,
                body: bodyContent,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: bodyContent,
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xF0121726),
        indicatorColor: AppColors.accSoft,
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.edit_note_rounded), label: '记账'),
          NavigationDestination(icon: Icon(Icons.receipt_long_rounded), label: '明细'),
          NavigationDestination(icon: Icon(Icons.bar_chart_rounded), label: '统计'),
          NavigationDestination(icon: Icon(Icons.swap_horiz_rounded), label: '借还款'),
          NavigationDestination(icon: Icon(Icons.settings_rounded), label: '设置'),
        ],
      ),
    );
  }
}
