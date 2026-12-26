import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import '../models/ledger_models.dart';
import '../state/ledger_controller.dart';
import '../widgets/ledger_widgets.dart';
import 'background.dart';
import 'icons.dart';
import 'theme.dart';

class AddTab extends StatefulWidget {
  final LedgerController ctrl;
  final VoidCallback onGoSettings;
  const AddTab({super.key, required this.ctrl, required this.onGoSettings});

  @override
  State<AddTab> createState() => _AddTabState();
}

class _AddTabState extends State<AddTab> {
  String _date = ymd(DateTime.now());
  String _type = 'out'; // 'out' | 'in' | 'tr'
  String? _cat;
  String? _acct;
  String? _acct2;
  String _msg = '';

  final _noteCtrl = TextEditingController();
  final _amtCtrl = TextEditingController();
  List<LedgerEntry> _sugs = [];

  @override
  void dispose() {
    _noteCtrl.dispose();
    _amtCtrl.dispose();
    super.dispose();
  }

  void _ensureSelections() {
    final s = widget.ctrl.state;
    final cats = s.allCats.where((c) => !isSysCat(c)).toList();
    if (cats.isNotEmpty && (_cat == null || !cats.contains(_cat))) {
      _cat = cats.contains('食物') ? '食物' : cats.first;
    }
    final accts = s.allAccts;
    if (accts.isNotEmpty && (_acct == null || !accts.contains(_acct))) {
      _acct = accts.contains('tng') ? 'tng' : accts.first;
    }
    if (accts.isNotEmpty && (_acct2 == null || !accts.contains(_acct2))) {
      _acct2 = accts.firstWhere((a) => a != _acct, orElse: () => accts.first);
    }
  }

  void _updateSuggestions(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      setState(() => _sugs = []);
      return;
    }
    final map = <String, LedgerEntry>{};
    final cnt = <String, int>{};
    for (final e in widget.ctrl.state.entries) {
      if (isSysCat(e.c) || e.n.trim().isEmpty) continue;
      final key = e.n.trim();
      cnt[key] = (cnt[key] ?? 0) + 1;
      final prev = map[key];
      if (prev == null || e.ts > prev.ts) map[key] = e;
    }
    final list = map.values.where((e) => e.n.toLowerCase().contains(q)).toList()
      ..sort((a, b) {
        final aStarts = a.n.toLowerCase().startsWith(q) ? 0 : 1;
        final bStarts = b.n.toLowerCase().startsWith(q) ? 0 : 1;
        if (aStarts != bStarts) return aStarts - bStarts;
        final cDiff = (cnt[b.n.trim()] ?? 0) - (cnt[a.n.trim()] ?? 0);
        return cDiff != 0 ? cDiff : b.ts.compareTo(a.ts);
      });
    setState(() => _sugs = list.take(5).toList());
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final parts = _date.split('-');
    final init = parts.length == 3
        ? DateTime(int.tryParse(parts[0]) ?? now.year, int.tryParse(parts[1]) ?? now.month,
            int.tryParse(parts[2]) ?? now.day)
        : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: init,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = ymd(picked));
  }

  Future<void> _save() async {
    _ensureSelections();
    final m = evalExpression(_amtCtrl.text);
    if (m == null || m <= 0) {
      setState(() => _msg = '请填写大于 0 的金额（支持算式如 7/3 或 12+5.5）');
      return;
    }
    final c = widget.ctrl;
    final now = DateTime.now().millisecondsSinceEpoch;
    final mm = (m * 100).round() / 100.0;

    if (_type == 'tr') {
      if (_acct == _acct2) {
        setState(() => _msg = '转出和转入不能是同一个账户');
        return;
      }
      final g = genUid();
      final nn = _noteCtrl.text.trim().isEmpty ? '转账 $_acct→$_acct2' : _noteCtrl.text.trim();
      c.state.entries.add(LedgerEntry(
        id: '${g}o', ts: now, u: now, d: _date, c: '转账', n: nn, t: 'out', a: _acct!, m: mm, g: g,
      ));
      c.state.entries.add(LedgerEntry(
        id: '${g}i', ts: now + 1, u: now, d: _date, c: '转账', n: nn, t: 'in', a: _acct2!, m: mm, g: g,
      ));
      await c.commit();
      setState(() {
        _noteCtrl.clear();
        _amtCtrl.clear();
        _sugs = [];
        _msg = '已转账：$_acct → $_acct2 ${c.cur} ${mm.toStringAsFixed(2)}';
      });
      return;
    }

    final entry = LedgerEntry(
      id: genUid(),
      ts: now,
      u: now,
      d: _date,
      c: _cat ?? '其他',
      n: _noteCtrl.text.trim(),
      t: _type,
      a: _acct ?? 'cash',
      m: mm,
    );
    c.state.entries.add(entry);
    await c.commit();
    setState(() {
      _noteCtrl.clear();
      _amtCtrl.clear();
      _sugs = [];
      _msg = '已添加：${entry.c} ${entry.t == 'in' ? '+' : '−'}${c.cur} ${mm.toStringAsFixed(2)}';
    });
  }

  Future<void> _saveQuick() async {
    _ensureSelections();
    if (_type == 'tr') {
      setState(() => _msg = '转账暂时不能存成快捷项目');
      return;
    }
    final n = _noteCtrl.text.trim();
    if (n.isEmpty) {
      setState(() => _msg = '先在“详细”里写一个名字（比如：饭+蛋），再点“存为快捷项目”');
      return;
    }
    final m = evalExpression(_amtCtrl.text) ?? 0.0;
    widget.ctrl.state.quick.add(QuickItem(
      id: 'q${genUid()}',
      n: n,
      c: _cat ?? '其他',
      a: _acct ?? 'cash',
      t: _type,
      m: m > 0 ? (m * 100).round() / 100.0 : 0.0,
    ));
    widget.ctrl.state.quickU = DateTime.now().millisecondsSinceEpoch;
    await widget.ctrl.commit();
    showUndoSnack(context, '已存为快捷项目：$n');
  }

  Future<void> _useQuick(QuickItem p) async {
    if (p.m <= 0) {
      setState(() {
        _type = p.t;
        _cat = p.c;
        _acct = p.a;
        _noteCtrl.text = p.n;
        _amtCtrl.clear();
      });
      return;
    }
    final c = widget.ctrl;
    final now = DateTime.now().millisecondsSinceEpoch;
    final e = LedgerEntry(
      id: genUid(), ts: now, u: now, d: _date, c: p.c, n: p.n, t: p.t, a: p.a, m: p.m,
    );
    c.state.entries.add(e);
    await c.commit();
    showUndoSnack(
      context,
      '已记：${p.n} ${p.t == 'in' ? '+' : '−'}${c.cur} ${p.m.toStringAsFixed(2)}（${p.a}）',
      onUndo: () => c.deleteEntries([e]),
    );
  }

  Future<void> _recordReminder(PendingReminder pr, double amount) async {
    final c = widget.ctrl;
    final now = DateTime.now().millisecondsSinceEpoch;
    final e = LedgerEntry(
      id: genUid(),
      ts: now,
      u: now,
      d: pr.ds,
      c: pr.rem.c,
      n: pr.rem.n,
      t: pr.rem.t,
      a: pr.rem.a,
      m: (amount * 100).round() / 100.0,
    );
    c.state.entries.add(e);
    c.state.remDone[pr.key] = now;
    await c.commit();
    showUndoSnack(
      context,
      '已记：${pr.rem.n} ${pr.rem.t == 'in' ? '+' : '−'}${c.cur} ${amount.toStringAsFixed(2)}',
      onUndo: () async {
        c.state.remDone[pr.key] = -DateTime.now().millisecondsSinceEpoch;
        await c.deleteEntries([e]);
      },
    );
  }

  Future<void> _tapReminder(PendingReminder pr) async {
    if (pr.rem.m > 0) {
      await _recordReminder(pr, pr.rem.m);
      return;
    }
    final ac = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${pr.rem.n} · ${pr.due.month}月${pr.due.day}日'),
        content: TextField(
          controller: ac,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tr('金额（${widget.ctrl.cur}）')),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('记账')),
        ],
      ),
    );
    if (ok == true) {
      final m = evalExpression(ac.text);
      if (m != null && m > 0) await _recordReminder(pr, m);
    }
  }

  Future<void> _setTotalBudget() async {
    final c = widget.ctrl;
    final ctrl = TextEditingController(text: c.state.budgetTotal > 0 ? fmtAmt(c.state.budgetTotal) : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('每月总预算'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tr('每月上限（${c.cur}，填 0 表示不设）')),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确定')),
        ],
      ),
    );
    if (ok == true) {
      final v = double.tryParse(ctrl.text.trim()) ?? 0;
      c.state.budgetTotal = v > 0 ? (v * 100).round() / 100.0 : 0;
      c.state.budgetU = DateTime.now().millisecondsSinceEpoch;
      await c.commit();
    }
  }

  @override
  Widget build(BuildContext context) {
    _ensureSelections();
    final c = widget.ctrl;
    final s = c.state;
    final cats = s.allCats.where((x) => !isSysCat(x)).toList();
    final accts = s.allAccts;
    final pending = s.pendingReminders;

    // Monthly budget calc
    final now = DateTime.now();
    final pre = '${now.year}-${pad2(now.month)}';
    double spentThisMonth = 0;
    for (final e in s.entries) {
      if (e.t == 'out' && !isSysCat(e.c) && e.d.startsWith(pre)) spentThisMonth += e.m;
    }

    return ListView(
      padding: pagePadding(context, 28),
      children: [
        // Pending reminders
        for (final pr in pending)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: AppColors.warn.withOpacity(0.55)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('🔔 ${pr.rem.n}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            '${pr.due.month}月${pr.due.day}日到期 · ${pr.rem.t == 'in' ? '收入' : '支出'} · ${pr.rem.a}${pr.rem.m > 0 ? ' · ${c.cur} ${fmtMoney(pr.rem.m)}' : ''}',
                            style: const TextStyle(color: AppColors.mut, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                      onPressed: () => _tapReminder(pr),
                      child: const Text('记一笔', style: TextStyle(fontSize: 13)),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8)),
                      onPressed: () async {
                        s.remDone[pr.key] = DateTime.now().millisecondsSinceEpoch;
                        await c.commit();
                      },
                      child: const Text('跳过', style: TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // Hero total balance card
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          clipBehavior: Clip.antiAlias,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [themeAcc(context).withOpacity(0.55), themeAcc(context).withOpacity(0.08)],
              ),
            ),
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('当前总资产余额', style: TextStyle(color: AppColors.mut, fontSize: 13, letterSpacing: 0.8)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: DoubleUnderlineText(
                          c.hideBalance ? '${c.cur} ••••' : '${c.cur} ${fmtMoney(s.totalBalance)}',
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: c.toggleHide,
                      icon: Icon(
                        c.hideBalance ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        color: AppColors.mut,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 0,
                  runSpacing: 12,
                  children: List.generate(accts.length, (i) {
                    final a = accts[i];
                    final bal = s.accountBalance(a);
                    final hasQr = s.qrOf(a).isNotEmpty;
                    return InkWell(
                      onTap: hasQr
                          ? () => showQrViewerDialog(context, accountName: a, qrData: s.qrOf(a))
                          : null,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 96),
                        padding: EdgeInsets.only(left: i == 0 ? 0 : 12, right: 14),
                        decoration: i == 0
                            ? null
                            : const BoxDecoration(
                                border: Border(left: BorderSide(color: AppColors.line)),
                              ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(a, style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                                if (hasQr) ...[
                                  const SizedBox(width: 4),
                                  const Icon(Icons.qr_code_2, size: 13, color: AppColors.mut),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              c.hideBalance ? '••••' : bal.toStringAsFixed(2),
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: !c.hideBalance && bal < 0 ? AppColors.expense : AppColors.fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Quick items bar
        if (s.quick.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Text(
              '⭐ 还没有快捷项目。填好一笔后点下面的“存为快捷项目”，就会出现在这里一键记账。',
              style: TextStyle(color: AppColors.mut, fontSize: 12),
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: s.quick.map((p) {
              return ActionChip(
                backgroundColor: (p.t == 'in' ? AppColors.income : AppColors.expense).withOpacity(0.14),
                side: BorderSide.none,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                label: Text(
                  '${p.t == 'in' ? '＋ ' : '－ '}${p.n}${p.m > 0 ? '  ${fmtAmt(p.m)}' : ''}',
                  style: TextStyle(color: p.t == 'in' ? AppColors.income : AppColors.expense, fontSize: 13),
                ),
                onPressed: () => _useQuick(p),
              );
            }).toList(),
          ),
        const SizedBox(height: 12),

        // Add entry form card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: _pickDate,
                        borderRadius: BorderRadius.circular(12),
                        child: InputDecorator(
                          decoration: InputDecoration(labelText: tr('日期')),
                          child: Text(_date, style: const TextStyle(fontSize: 15)),
                        ),
                      ),
                    ),
                    if (_type != 'tr') ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _cat,
                          decoration: InputDecoration(labelText: tr('分类')),
                          dropdownColor: AppColors.card2,
                          items: cats
                              .map((x) => DropdownMenuItem(value: x, child: Row(mainAxisSize: MainAxisSize.min, children: [CatIcon(s.catEmoji(x), size: 14), const SizedBox(width: 6), Text(x)])))
                              .toList(),
                          onChanged: (v) => setState(() => _cat = v),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _noteCtrl,
                  decoration: InputDecoration(labelText: tr('详细'), hintText: tr('例如：羽毛球、午饭')),
                  onChanged: _updateSuggestions,
                ),
                if (_sugs.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _sugs.map((sg) {
                      return ActionChip(
                        label: Text('${sg.n}  ${sg.c} · ${sg.a} · ${fmtAmt(sg.m)}', style: const TextStyle(fontSize: 12)),
                        onPressed: () {
                          setState(() {
                            _type = sg.t;
                            _cat = sg.c;
                            _acct = sg.a;
                            _noteCtrl.text = sg.n;
                            if (_amtCtrl.text.isEmpty) _amtCtrl.text = fmtAmt(sg.m);
                            _sugs = [];
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _type,
                        decoration: InputDecoration(labelText: tr('收支类型')),
                        dropdownColor: AppColors.card2,
                        items: const [
                          DropdownMenuItem(value: 'out', child: Text('支出')),
                          DropdownMenuItem(value: 'in', child: Text('收入')),
                          DropdownMenuItem(value: 'tr', child: Text('转账')),
                        ],
                        onChanged: (v) => setState(() => _type = v ?? 'out'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _acct,
                        decoration: InputDecoration(labelText: _type == 'tr' ? '转出账户' : '账户'),
                        dropdownColor: AppColors.card2,
                        items: accts.map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
                        onChanged: (v) => setState(() => _acct = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _amtCtrl,
                        keyboardType: TextInputType.text,
                        decoration: InputDecoration(labelText: tr('金额（支持算式）'), hintText: '0.00'),
                        onSubmitted: (_) => _save(),
                      ),
                    ),
                  ],
                ),
                if (_type == 'tr') ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: _acct2,
                    decoration: InputDecoration(labelText: tr('转入账户（钱转到哪里）')),
                    dropdownColor: AppColors.card2,
                    items: accts.map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
                    onChanged: (v) => setState(() => _acct2 = v),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      '转账会自动生成一笔转出、一笔转入，不计入收入和支出。',
                      style: TextStyle(color: AppColors.mut, fontSize: 12),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ElevatedButton(onPressed: _save, child: const Text('添加')),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton(
                    onPressed: _saveQuick,
                    child: const Text('⭐ 存为快捷项目', style: TextStyle(fontSize: 13)),
                  ),
                ),
                if (_msg.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_msg, style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Monthly budget bar
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: s.budgetTotal <= 0
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('本月预算', style: TextStyle(fontWeight: FontWeight.w700)),
                      Row(
                        children: [
                          const Text('未设置', style: TextStyle(color: AppColors.mut, fontSize: 13)),
                          const SizedBox(width: 8),
                          OutlinedButton(onPressed: _setTotalBudget, child: const Text('设置', style: TextStyle(fontSize: 13))),
                        ],
                      ),
                    ],
                  )
                : Builder(builder: (_) {
                    final p = spentThisMonth / s.budgetTotal;
                    final left = s.budgetTotal - spentThisMonth;
                    final barCol = p > 1
                        ? AppColors.expense
                        : p >= 0.8
                            ? AppColors.warn
                            : AppColors.acc;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('本月预算', style: TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                              left >= 0
                                  ? '已用 ${(p * 100).round()}% · 还剩 ${c.cur} ${fmtMoney(left)}'
                                  : '已超出 ${c.cur} ${fmtMoney(-left)}',
                              style: TextStyle(color: barCol, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: p.clamp(0.0, 1.0),
                            minHeight: 7,
                            backgroundColor: Colors.white.withOpacity(0.08),
                            color: barCol,
                          ),
                        ),
                      ],
                    );
                  }),
          ),
        ),
      ],
    );
  }
}
