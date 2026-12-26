import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import '../models/ledger_models.dart';
import '../state/ledger_controller.dart';
import '../widgets/ledger_widgets.dart';
import 'theme.dart';

class LoansTab extends StatefulWidget {
  final LedgerController ctrl;
  const LoansTab({super.key, required this.ctrl});

  @override
  State<LoansTab> createState() => _LoansTabState();
}

class _LoansTabState extends State<LoansTab> {
  final Set<String> _expanded = {};

  double _loanTotal(LoanItem l, String kind) {
    double sum = 0;
    for (final e in widget.ctrl.state.entries) {
      if (e.l == l.id && e.lk == kind) sum += e.m;
    }
    return sum;
  }

  int _lastTs(LoanItem l) {
    var t = l.u;
    for (final e in widget.ctrl.state.entries) {
      if (e.l == l.id && e.ts > t) t = e.ts;
    }
    return t;
  }

  Future<void> _addLoanEntry(LoanItem l, String kind, double amt, String acct, String date) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final t = (l.dir == 'out') == (kind == 'p') ? 'out' : 'in';
    final n = kind == 'p'
        ? (l.dir == 'out' ? '借给 ${l.who}' : '向 ${l.who} 借入')
        : (l.dir == 'out' ? '${l.who} 还款' : '还款给 ${l.who}');
    widget.ctrl.state.entries.add(LedgerEntry(
      id: genUid(),
      ts: now,
      u: now,
      d: normDate(date),
      c: '借还款',
      n: n,
      t: t,
      a: acct,
      m: (amt * 100).round() / 100.0,
      l: l.id,
      lk: kind,
    ));
    l.u = now;
    await widget.ctrl.commit();
  }

  Future<void> _newLoan() async {
    final c = widget.ctrl;
    final accts = c.state.allAccts;
    final whoC = TextEditingController();
    final amtC = TextEditingController();
    final dateC = TextEditingController(text: ymd(DateTime.now()));
    var dir = 'out';
    var acct = accts.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('新增借款'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: whoC, decoration: InputDecoration(labelText: tr('对方名字'))),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: dir,
                  decoration: InputDecoration(labelText: tr('类型')),
                  items: const [
                    DropdownMenuItem(value: 'out', child: Text('我借出（别人欠我）')),
                    DropdownMenuItem(value: 'in', child: Text('我借入（我欠别人）')),
                  ],
                  onChanged: (v) => setS(() => dir = v ?? 'out'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: amtC,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: tr('金额（${c.cur}）')),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: acct,
                  decoration: InputDecoration(labelText: tr('账户')),
                  items: accts.map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
                  onChanged: (v) => setS(() => acct = v ?? acct),
                ),
                const SizedBox(height: 8),
                TextField(controller: dateC, decoration: InputDecoration(labelText: tr('日期 (YYYY-MM-DD)'))),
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
      final who = whoC.text.trim();
      final m = evalExpression(amtC.text);
      if (who.isEmpty || m == null || m <= 0) return;
      final loan = LoanItem(id: 'l${genUid()}', who: who, dir: dir, u: DateTime.now().millisecondsSinceEpoch);
      c.state.loans.add(loan);
      await _addLoanEntry(loan, 'p', m, acct, dateC.text.trim().isEmpty ? ymd(DateTime.now()) : dateC.text.trim());
    }
  }

  Future<void> _moveLoan(LoanItem l, String kind, double left) async {
    final c = widget.ctrl;
    final accts = c.state.allAccts;
    final amtC = TextEditingController(text: kind == 'r' ? fmtAmt(left) : '');
    final dateC = TextEditingController(text: ymd(DateTime.now()));
    // 默认用当初借出/借入的那个账户
    var acct = accts.first;
    for (final e in c.state.entries) {
      if (e.l == l.id && e.lk == 'p' && accts.contains(e.a)) acct = e.a;
    }
    final title = kind == 'r'
        ? '${l.dir == 'out' ? '收到还款：' : '我还款给：'}${l.who}'
        : '${l.dir == 'out' ? '再借出给：' : '再向他借入：'}${l.who}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (kind == 'r')
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('目前还欠 ${c.cur} ${fmtMoney(left)}', style: const TextStyle(color: AppColors.mut, fontSize: 13)),
                ),
              TextField(
                controller: amtC,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: tr('金额（${c.cur}）')),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: acct,
                decoration: InputDecoration(labelText: tr('账户')),
                items: accts.map((a) => DropdownMenuItem(value: a, child: Text(a))).toList(),
                onChanged: (v) => setS(() => acct = v ?? acct),
              ),
              const SizedBox(height: 8),
              TextField(controller: dateC, decoration: InputDecoration(labelText: tr('日期 (YYYY-MM-DD)'))),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确定')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final m = evalExpression(amtC.text);
      if (m == null || m <= 0) return;
      if (kind == 'r' && m > left + 0.005) {
        await alertDialog(context, '还款金额不能超过目前欠的 ${c.cur} ${fmtMoney(left)}');
        return;
      }
      await _addLoanEntry(l, kind, m, acct, dateC.text.trim().isEmpty ? ymd(DateTime.now()) : dateC.text.trim());
    }
  }

  Future<void> _delLoan(LoanItem l) async {
    final c = widget.ctrl;
    final ok = await confirmDialog(context, '确定删除和「${l.who}」的这笔借还款？相关记录会移入最近删除，可随时恢复。');
    if (!ok) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final items = c.state.entries.where((e) => e.l == l.id).toList();
    for (final e in items) {
      c.state.del[e.id] = now;
    }
    c.state.entries.removeWhere((e) => e.l == l.id);
    c.state.loans.removeWhere((x) => x.id == l.id);
    c.state.loanDel[l.id] = now;
    final tid = c.pushTrash(items, loan: l);
    await c.commit();
    showUndoSnack(context, '已删除借还款：${l.who}', onUndo: () => c.restoreTrash(tid));
  }

  Widget _loanCard(LoanItem l, double p, double r, double left, bool isDone) {
    final c = widget.ctrl;
    final isOut = l.dir == 'out';
    final expanded = _expanded.contains(l.id);
    final ev = expanded
        ? (c.state.entries.where((e) => e.l == l.id).toList()
          ..sort((a, b) {
            final dc = a.d.compareTo(b.d);
            return dc != 0 ? dc : a.ts.compareTo(b.ts);
          }))
        : <LedgerEntry>[];

    return Opacity(
      opacity: isDone ? 0.72 : 1.0,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(l.who, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Text(isOut ? '借出' : '借入', style: const TextStyle(color: AppColors.mut, fontSize: 11)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  isDone ? '已还清' : '${isOut ? '对方还欠你' : '你还欠对方'} ${c.cur} ${fmtMoney(left)}',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: isDone ? AppColors.mut : isOut ? AppColors.income : AppColors.expense,
                  ),
                ),
                const SizedBox(height: 2),
                Text('共 ${c.cur} ${fmtMoney(p)} · 已还 ${c.cur} ${fmtMoney(r)}',
                    style: const TextStyle(color: AppColors.mut, fontSize: 13)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (!isDone)
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7)),
                        onPressed: () => _moveLoan(l, 'r', left),
                        child: Text(isOut ? '收到还款' : '我还款', style: const TextStyle(fontSize: 13)),
                      ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7)),
                      onPressed: () => _moveLoan(l, 'p', left),
                      child: Text(isOut ? '再借出' : '再借入', style: const TextStyle(fontSize: 13)),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7)),
                      onPressed: () => setState(() => expanded ? _expanded.remove(l.id) : _expanded.add(l.id)),
                      child: Text(expanded ? '收起记录' : '记录', style: const TextStyle(fontSize: 13)),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.expense,
                        side: BorderSide(color: AppColors.expense.withOpacity(0.45)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      ),
                      onPressed: () => _delLoan(l),
                      child: const Text('删除', style: TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
                if (expanded) ...[
                  const SizedBox(height: 10),
                  const Divider(),
                  const SizedBox(height: 6),
                  ...ev.map((e) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(child: Text('${e.d.length >= 5 ? e.d.substring(5) : e.d} · ${e.n} · ${e.a}', style: const TextStyle(fontSize: 13))),
                            Text(
                              '${e.t == 'in' ? '+' : '−'}${fmtAmt(e.m)}',
                              style: TextStyle(
                                fontSize: 13,
                                color: e.t == 'in' ? AppColors.income : AppColors.expense,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      )),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final list = List<LoanItem>.from(c.state.loans)..sort((a, b) => _lastTs(b).compareTo(_lastTs(a)));
    double owedMe = 0, iOwe = 0;
    final open = <Widget>[];
    final done = <Widget>[];

    for (final l in list) {
      final p = _loanTotal(l, 'p');
      final r = _loanTotal(l, 'r');
      final left = ((p - r) * 100).round() / 100.0;
      if (left > 0.004) {
        if (l.dir == 'out') {
          owedMe += left;
        } else {
          iOwe += left;
        }
        open.add(_loanCard(l, p, r, left, false));
      } else {
        done.add(_loanCard(l, p, r, left, true));
      }
    }

    return ListView(
      padding: pagePadding(context, 28),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('当前未还', style: TextStyle(color: AppColors.mut, fontSize: 13)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: Colors.white.withOpacity(0.04), borderRadius: BorderRadius.circular(14)),
                        child: Column(
                          children: [
                            const Text('别人欠我', style: TextStyle(color: AppColors.mut, fontSize: 12)),
                            const SizedBox(height: 4),
                            Text('${c.cur} ${fmtMoney(owedMe)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: Colors.white.withOpacity(0.04), borderRadius: BorderRadius.circular(14)),
                        child: Column(
                          children: [
                            const Text('我欠别人', style: TextStyle(color: AppColors.mut, fontSize: 12)),
                            const SizedBox(height: 4),
                            Text('${c.cur} ${fmtMoney(iOwe)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ElevatedButton(onPressed: _newLoan, child: const Text('＋ 新增借款')),
        const SizedBox(height: 12),
        if (open.isEmpty && done.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text('还没有借还款记录。点上面的“新增借款”开始。', style: TextStyle(color: AppColors.mut))),
          ),
        ...open,
        if (done.isNotEmpty) ...[
          const SectionHeader('已还清'),
          ...done,
        ],
      ],
    );
  }
}
