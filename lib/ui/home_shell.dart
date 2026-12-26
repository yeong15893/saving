import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import '../state/ledger_controller.dart';
import 'add_tab.dart';
import 'list_tab.dart';
import 'background.dart';
import 'icons.dart';
import 'loans_tab.dart';
import 'nav_bar.dart';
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
  int _accountSeq = 0;
  int _homeSeq = 0; // 在设置页再点一次“设置”时加 1
  // Filter jump state passed to ListTab when user taps calendar day / category bar
  String? _jumpFrom;
  String? _jumpTo;
  String? _jumpCat;
  String? _jumpType;
  int _jumpSeq = 0;
  // 换导航栏位置时保留各页面的状态
  final _bodyKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    NavPrefs.instance.load();
    BgPrefs.instance.load();
  }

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
    return AnimatedBuilder(animation: NavPrefs.instance, builder: (context, _) => BackgroundLayer(child: Builder(builder: _buildShell)));
  }

  Widget _buildShell(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 820;
    final c = widget.ctrl;
    const wm = '杨yeong';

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
      SettingsTab(ctrl: c, active: _tab == 4, accountSeq: _accountSeq, homeSeq: _homeSeq),
    ];

    // 水印在左下角，同步按钮在右下角
    final corner = Padding(
      padding: const EdgeInsets.only(left: 16, right: 4),
      child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Center(
              heightFactor: 1, // 只占自己的高度，才会贴在左下角
              child: Text(wm, style: TextStyle(color: AppColors.fg.withOpacity(0.4), fontSize: 12)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Center(
              heightFactor: 1, // 只占自己的高度，才会贴在左下角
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
    ),
    );

    final appBar = AppBar(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      title: Text(_titles[_tab], style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 22)),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Center(
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => setState(() {
                _tab = 4;
                _accountSeq++;
              }),
              child: userAvatar(c.state.cs['avatar']?[0]?.toString(), c.account?.displayName ?? '', radius: 17),
            ),
          ),
        ),
      ],
    );

    final bodyContent = Center(
      key: _bodyKey,
      child: IndexedStack(index: _tab, children: pages),
    );

    var pos = NavPrefs.instance.position;
    if (pos == 'auto') pos = wide ? 'left' : 'bottom';
    final side = pos == 'left' || pos == 'right';
    final nav = DraggableNav(vertical: side, selected: _tab, onSelect: (i) => setState(() {
          if (i == 4 && _tab == 4) _homeSeq++;
          _tab = i;
        }));

    if (side) {
      final main = Expanded(child: Scaffold(floatingActionButton: corner, floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat, appBar: appBar, body: bodyContent));
      const line = VerticalDivider(width: 1, color: AppColors.line);
      final rail = SafeArea(left: pos == 'left', right: pos == 'right', child: nav);
      return Scaffold(body: Row(children: pos == 'left' ? [rail, line, main] : [main, line, rail]));
    }

    return Scaffold(
      floatingActionButton: corner,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      appBar: appBar,
      body: pos == 'top' ? Column(children: [nav, Expanded(child: bodyContent)]) : bodyContent,
      bottomNavigationBar: pos == 'bottom' ? SafeArea(top: false, child: nav) : null,
    );
  }
}
