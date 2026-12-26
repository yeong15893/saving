import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import '../models/ledger_models.dart';
import '../state/ledger_controller.dart';
import '../widgets/ledger_widgets.dart';
import 'icons.dart';
import 'theme.dart';

class ListTab extends StatefulWidget {
  final LedgerController ctrl;
  final int jumpSeq;
  final String? jumpFrom;
  final String? jumpTo;
  final String? jumpCat;
  final String? jumpType;

  const ListTab({
    super.key,
    required this.ctrl,
    this.jumpSeq = 0,
    this.jumpFrom,
    this.jumpTo,
    this.jumpCat,
    this.jumpType,
  });

  @override
  State<ListTab> createState() => _ListTabState();
}

class _ListTabState extends State<ListTab> {
  String _from = '';
  String _to = '';
  String _cat = '';
  String _acct = '';
  String _type = '';
  String _expandedId = '';
  final _searchCtrl = TextEditingController();

  @override
  void didUpdateWidget(covariant ListTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.jumpSeq != oldWidget.jumpSeq) {
      setState(() {
        _from = widget.jumpFrom ?? '';
        _to = widget.jumpTo ?? '';
        _cat = widget.jumpCat ?? '';
        _acct = '';
        _type = widget.jumpType ?? '';
        _searchCtrl.clear();
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _dayLabel(String d) {
    final p = d.split('-');
    if (p.length != 3) return d;
    final dt = DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
    final now = DateTime.now();
    final t0 = DateTime(now.year, now.month, now.day);
    final diff = t0.difference(dt).inDays;
    final base = '${dt.year != now.year ? '${dt.year}年' : ''}${dt.month}月${dt.day}日';
    if (diff == 0) return '今天 · $base';
    if (diff == 1) return '昨天 · $base';
    if (diff == 2) return '前天 · $base';
    return '$base 周${kWeekNames[dt.weekday % 7]}';
  }

  Future<void> _editEntry(LedgerEntry e) async {
    final c = widget.ctrl;
    final s = c.state;
    final accts = s.allAccts;
    if ((e.g ?? '').isNotEmpty) {
      final pair = s.entries.where((x) => x.g == e.g).toList();
      final outE = pair.firstWhere((x) => x.t == 'out', orElse: () => e);
      final inE = pair.firstWhere((x) => x.t == 'in', orElse: () => e);
      final dC = TextEditingController(text: e.d);
      final nC = TextEditingController(text: e.n);
      final mC = TextEditingController(text: fmtAmt(e.m));
      var aFrom = outE.a;
      var aTo = inE.a;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            title: const Text('修改转账'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: dC, decoration: InputDecoration(labelText: tr('日期 (YYYY-MM-DD)'))),
                  const SizedBox(height: 8),
                  TextField(controller: nC, decoration: InputDecoration(labelText: tr('详细'))),
                  const SizedBox(height: 8),
                  TextField(controller: mC, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr('金额（${c.cur}）'))),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: aFrom,
                    decoration: InputDecoration(labelText: tr('转出账户')),
                    items: accts.map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
                    onChanged: (v) => setS(() => aFrom = v ?? aFrom),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: aTo,
                    decoration: InputDecoration(labelText: tr('转入账户')),
                    items: accts.map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
                    onChanged: (v) => setS(() => aTo = v ?? aTo),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确定')),
            ],
          ),
        ),
      );
      if (ok == true) {
        final m = evalExpression(mC.text);
        if (m == null || m <= 0 || aFrom == aTo) return;
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final x in pair) {
          x
            ..d = dC.text.trim()
            ..n = nC.text.trim()
            ..m = (m * 100).round() / 100.0
            ..u = now;
        }
        outE.a = aFrom;
        inE.a = aTo;
        await c.commit();
      }
      return;
    }

    final cats = s.allCats.where((x) => !isSysCat(x) || x == e.c).toList();
    final dC = TextEditingController(text: e.d);
    final nC = TextEditingController(text: e.displayTitle);
    final mC = TextEditingController(text: fmtAmt(e.m));
    var selCat = e.c;
    var selType = e.t;
    var selAcct = e.a;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text((e.l ?? '').isNotEmpty ? '修改借还款记录' : '修改这一笔'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: dC, decoration: InputDecoration(labelText: tr('日期 (YYYY-MM-DD)'))),
                const SizedBox(height: 8),
                TextField(controller: nC, decoration: InputDecoration(labelText: tr('详细'))),
                if ((e.l ?? '').isEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: selCat,
                    decoration: InputDecoration(labelText: tr('分类')),
                    items: cats.map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(),
                    onChanged: (v) => setS(() => selCat = v ?? selCat),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: selType,
                    decoration: InputDecoration(labelText: tr('收入还是支出')),
                    items: const [
                      DropdownMenuItem(value: 'out', child: Text('支出')),
                      DropdownMenuItem(value: 'in', child: Text('收入')),
                    ],
                    onChanged: (v) => setS(() => selType = v ?? selType),
                  ),
                ],
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: selAcct,
                  decoration: InputDecoration(labelText: tr('账户')),
                  items: accts.map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
                  onChanged: (v) => setS(() => selAcct = v ?? selAcct),
                ),
                const SizedBox(height: 8),
                TextField(controller: mC, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr('金额（${c.cur}）'))),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确定')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final m = evalExpression(mC.text);
      if (m == null || m <= 0) return;
      e
        ..d = dC.text.trim()
        ..n = nC.text.trim()
        ..c = selCat
        ..t = selType
        ..a = selAcct
        ..m = (m * 100).round() / 100.0
        ..u = DateTime.now().millisecondsSinceEpoch;
      await c.commit();
    }
  }

  Future<void> _deleteEntry(LedgerEntry e) async {
    final c = widget.ctrl;
    final targets = (e.g ?? '').isNotEmpty
        ? c.state.entries.where((x) => x.g == e.g).toList()
        : [e];
    final tid = c.pushTrash(targets);
    await c.deleteEntries(targets);
    showUndoSnack(
      context,
      '已删除：${e.n.isEmpty ? e.c : e.n}${targets.length > 1 ? '（转账，共 2 笔）' : ''} ${c.cur} ${e.m.toStringAsFixed(2)}',
      onUndo: () => c.restoreTrash(tid),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final s = c.state;
    final q = _searchCtrl.text.trim().toLowerCase();

    final rows = s.entries.where((e) {
      if (_from.isNotEmpty && e.d.compareTo(_from) < 0) return false;
      if (_to.isNotEmpty && e.d.compareTo(_to) > 0) return false;
      if (_cat.isNotEmpty && e.c != _cat) return false;
      if (_acct.isNotEmpty && e.a != _acct) return false;
      if (_type.isNotEmpty && e.t != _type) return false;
      if (q.isNotEmpty) {
        final txt = '${e.n} ${e.k} ${e.c} ${e.m} ${e.a}'.toLowerCase();
        if (!txt.contains(q)) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        final dc = b.d.compareTo(a.d);
        return dc != 0 ? dc : b.ts.compareTo(a.ts);
      });

    double sumIn = 0, sumOut = 0;
    int tc = 0;
    final showSys = isSysCat(_cat);
    for (final e in rows) {
      if (isSysCat(e.c)) {
        tc++;
        if (!showSys) continue;
      }
      if (e.t == 'in') {
        sumIn += e.m;
      } else {
        sumOut += e.m;
      }
    }

    // Group by date
    final grouped = <String, List<LedgerEntry>>{};
    for (final e in rows) {
      grouped.putIfAbsent(e.d, () => []).add(e);
    }
    final days = grouped.keys.toList();

    return ListView(
      padding: pagePadding(context, 28),
      children: [
        TextField(
          controller: _searchCtrl,
          decoration: InputDecoration(
            prefixIcon: Icon(Icons.search_rounded, color: AppColors.mut),
            hintText: tr('搜索标题、分类、金额'),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: const Text('全部'),
                  selected: _cat.isEmpty,
                  onSelected: (_) => setState(() => _cat = ''),
                ),
              ),
              ...s.allCats.map((cat) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Row(mainAxisSize: MainAxisSize.min, children: [CatIcon(s.catEmoji(cat), size: 13), const SizedBox(width: 4), Text(cat)]),
                      selected: _cat == cat,
                      onSelected: (_) => setState(() => _cat = cat),
                    ),
                  )),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: const Text('全部账户'),
                  selected: _acct.isEmpty,
                  onSelected: (_) => setState(() => _acct = ''),
                ),
              ),
              ...s.allAccts.map((a) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('💳 $a'),
                      selected: _acct == a,
                      onSelected: (_) => setState(() => _acct = a),
                    ),
                  )),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ActionChip(
              label: const Text('本月', style: TextStyle(fontSize: 12)),
              onPressed: () {
                final n = DateTime.now();
                setState(() {
                  _from = ymd(DateTime(n.year, n.month, 1));
                  _to = ymd(DateTime(n.year, n.month + 1, 0));
                });
              },
            ),
            ActionChip(
              label: const Text('上月', style: TextStyle(fontSize: 12)),
              onPressed: () {
                final n = DateTime.now();
                setState(() {
                  _from = ymd(DateTime(n.year, n.month - 1, 1));
                  _to = ymd(DateTime(n.year, n.month, 0));
                });
              },
            ),
            if (_from.isNotEmpty || _to.isNotEmpty || _cat.isNotEmpty || _acct.isNotEmpty || _type.isNotEmpty || q.isNotEmpty)
              ActionChip(
                label: const Text('清除筛选', style: TextStyle(fontSize: 12, color: AppColors.acc)),
                onPressed: () => setState(() {
                  _from = '';
                  _to = '';
                  _cat = '';
                  _acct = '';
                  _type = '';
                  _searchCtrl.clear();
                }),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Text(
            '共 ${rows.length} 笔${tc > 0 && !showSys ? '（含 $tc 笔转账/借还款不计入）' : ''} · 收入 +${c.cur} ${fmtMoney(sumIn)} · 支出 −${c.cur} ${fmtMoney(sumOut)}',
            style: const TextStyle(color: AppColors.mut, fontSize: 13),
          ),
        ),
        if (days.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: Text('没有符合条件的记录', style: TextStyle(color: AppColors.mut))),
          )
        else
          for (final day in days) ...[
            Builder(builder: (_) {
              final items = grouped[day]!;
              double di = 0, dout = 0;
              for (final e in items) {
                if (isSysCat(e.c) && !showSys) continue;
                if (e.t == 'in') {
                  di += e.m;
                } else {
                  dout += e.m;
                }
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(width: 3, height: 14, decoration: BoxDecoration(color: AppColors.acc, borderRadius: BorderRadius.circular(2))),
                            const SizedBox(width: 8),
                            Text(_dayLabel(day), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                          ],
                        ),
                        Row(
                          children: [
                            if (di > 0)
                              Text('+${c.cur} ${fmtMoney(di)}  ', style: const TextStyle(color: AppColors.income, fontSize: 12, fontWeight: FontWeight.w700)),
                            if (dout > 0)
                              Text('−${c.cur} ${fmtMoney(dout)}', style: const TextStyle(color: AppColors.expense, fontSize: 12, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: List.generate(items.length, (idx) {
                        final e = items[idx];
                        final open = _expandedId == e.id;
                        final col = Color(s.catColorValue(e.c));
                        final isTr = isSysCat(e.c) && !showSys;
                        return InkWell(
                          onTap: () => setState(() => _expandedId = open ? '' : e.id),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: idx == 0
                                ? null
                                : BoxDecoration(border: Border(top: BorderSide(color: Colors.white.withOpacity(0.06)))),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 46,
                                      height: 46,
                                      decoration: BoxDecoration(color: col.withOpacity(0.22), borderRadius: BorderRadius.circular(16)),
                                      alignment: Alignment.center,
                                      child: CatIcon(s.catEmoji(e.c), size: 22),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(e.displayTitle.isEmpty ? e.c : e.displayTitle,
                                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis),
                                          Text('${e.c} · ${e.a}', style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '${e.t == 'in' ? '+' : '−'}${fmtAmt(e.m)}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                        color: isTr
                                            ? AppColors.mut
                                            : e.t == 'in'
                                                ? AppColors.income
                                                : AppColors.expense,
                                      ),
                                    ),
                                  ],
                                ),
                                if (open) ...[
                                  const SizedBox(height: 10),
                                  Padding(
                                    padding: const EdgeInsets.only(left: 47),
                                    child: Row(
                                      children: [
                                        OutlinedButton(
                                          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
                                          onPressed: () => _editEntry(e),
                                          child: const Text('修改', style: TextStyle(fontSize: 13)),
                                        ),
                                        const SizedBox(width: 8),
                                        OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: AppColors.expense,
                                            side: BorderSide(color: AppColors.expense.withOpacity(0.45)),
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                          ),
                                          onPressed: () => _deleteEntry(e),
                                          child: const Text('删除', style: TextStyle(fontSize: 13)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              );
            }),
          ],
      ],
    );
  }
}
