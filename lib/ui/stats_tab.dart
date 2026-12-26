import 'dart:math';
import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import '../models/ledger_models.dart';
import '../state/ledger_controller.dart';
import '../widgets/ledger_widgets.dart';
import 'icons.dart';
import 'theme.dart';

class StatsTab extends StatefulWidget {
  final LedgerController ctrl;
  final void Function({String? from, String? to, String? cat, String? type}) onOpenFilter;

  const StatsTab({super.key, required this.ctrl, required this.onOpenFilter});

  @override
  State<StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends State<StatsTab> {
  bool _isMonth = true;
  int _year = DateTime.now().year;
  int _month = DateTime.now().month;

  void _shift(int delta) {
    setState(() {
      if (_isMonth) {
        _month += delta;
        if (_month > 12) {
          _month = 1;
          _year++;
        }
        if (_month < 1) {
          _month = 12;
          _year--;
        }
      } else {
        _year += delta;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ctrl;
    final s = c.state;
    final pre = _isMonth ? '$_year-${pad2(_month)}' : '$_year';
    final py = _month == 1 ? _year - 1 : _year;
    final pm = _month == 1 ? 12 : _month - 1;
    final ppre = _isMonth ? '$py-${pad2(pm)}' : '${_year - 1}';

    final daysInMonth = DateTime(_year, _month + 1, 0).day;
    final nBars = _isMonth ? (daysInMonth / 7).ceil() : 12;
    final bars = List<double>.filled(nBars, 0);
    final barLabels = List<String>.generate(nBars, (i) => _isMonth ? '第${i + 1}周' : '${i + 1}月');

    double out = 0, inc = 0, pout = 0;
    final byCat = <String, double>{};
    final byDay = <String, double>{};
    final wk = List<double>.filled(7, 0);
    final exps = <LedgerEntry>[];

    for (final e in s.entries) {
      if (isSysCat(e.c)) continue;
      if (e.d.startsWith(pre)) {
        if (e.t == 'out') {
          exps.add(e);
          out += e.m;
          byCat[e.c] = (byCat[e.c] ?? 0) + e.m;
          byDay[e.d] = (byDay[e.d] ?? 0) + e.m;
          final parts = e.d.split('-');
          if (parts.length == 3) {
            final dt = DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
            wk[dt.weekday % 7] += e.m;
            final bi = _isMonth ? ((dt.day - 1) ~/ 7) : (dt.month - 1);
            if (bi >= 0 && bi < bars.length) bars[bi] += e.m;
          }
        } else {
          inc += e.m;
        }
      } else if (e.t == 'out' && e.d.startsWith(ppre)) {
        pout += e.m;
      }
    }

    final pill = pout > 0
        ? '${out >= pout ? '↗' : '↘'} ${(((out - pout) / pout).abs() * 100).round()}% 较${_isMonth ? '上月' : '去年'}'
        : '上期无支出';

    final now = DateTime.now();
    final t0 = DateTime(now.year, now.month, now.day);
    int dayCount;
    if (_isMonth) {
      final isCur = _year == now.year && _month == now.month;
      dayCount = isCur ? now.day : (DateTime(_year, _month, 1).isAfter(t0) ? 0 : daysInMonth);
    } else {
      final ys = DateTime(_year, 1, 1);
      final ye = DateTime(_year, 12, 31);
      dayCount = _year == now.year ? t0.difference(ys).inDays + 1 : (ys.isAfter(t0) ? 0 : ye.difference(ys).inDays + 1);
    }

    String? bestDay;
    byDay.forEach((k, v) {
      if (bestDay == null || v > (byDay[bestDay!] ?? 0)) bestDay = k;
    });
    exps.sort((a, b) => b.m.compareTo(a.m));
    final catList = byCat.keys.toList()..sort((a, b) => byCat[b]!.compareTo(byCat[a]!));

    return ListView(
      padding: pagePadding(context, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: ChoiceChip(
                label: const Center(child: Text('月')),
                selected: _isMonth,
                onSelected: (_) => setState(() => _isMonth = true),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ChoiceChip(
                label: const Center(child: Text('年')),
                selected: !_isMonth,
                onSelected: (_) => setState(() => _isMonth = false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left_rounded)),
            Text(_isMonth ? '$_year年$_month月' : '$_year年', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            IconButton(onPressed: () => _shift(1), icon: const Icon(Icons.chevron_right_rounded)),
          ],
        ),
        const SizedBox(height: 6),

        // Hero spending summary
        Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: AppColors.acc.withOpacity(0.28)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${_isMonth ? '$_month月' : '$_year年'}总支出', style: const TextStyle(color: AppColors.mut, fontSize: 13)),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(color: AppColors.accSoft, borderRadius: BorderRadius.circular(999)),
                      child: Text(pill, style: const TextStyle(color: Color(0xFF8FDCB3), fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DoubleUnderlineText('${c.cur} ${fmtMoney(out)}'),
                const SizedBox(height: 10),
                Text(
                  '收入 +${c.cur} ${fmtMoney(inc)} · 结余 ${inc - out < 0 ? '−' : ''}${c.cur} ${fmtMoney((inc - out).abs())}',
                  style: const TextStyle(color: AppColors.mut, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Trend chart
        BarChartCard(
          title: '趋势图',
          subtitle: '${_isMonth ? '按周汇总' : '按月汇总'}（${c.cur}）',
          values: bars,
          labels: barLabels,
        ),
        const SizedBox(height: 12),

        // KPI grid
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('小统计', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    Text(_isMonth ? '这个月' : '这一年', style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _KpiTile(
                        '日均支出',
                        '${c.cur} ${dayCount > 0 ? fmtMoney(out / dayCount) : '0.00'}',
                        '按 $dayCount 天算',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _KpiTile(
                        '花得最多的一天',
                        bestDay != null ? '${c.cur} ${fmtMoney(byDay[bestDay!]!)}' : '—',
                        bestDay != null ? '${int.parse(bestDay!.split('-')[1])}月${int.parse(bestDay!.split('-')[2])}日' : '还没有支出',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _KpiTile(
                        '支出笔数',
                        '${exps.length} 笔',
                        exps.isNotEmpty ? '平均每笔 ${c.cur} ${fmtMoney(out / exps.length)}' : '',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _KpiTile(
                        '最大的一笔',
                        exps.isNotEmpty ? '${c.cur} ${fmtMoney(exps.first.m)}' : '—',
                        exps.isNotEmpty ? (exps.first.n.isEmpty ? exps.first.c : exps.first.n) : '',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Calendar heatmap (monthly mode)
        if (_isMonth) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('月历', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      Text('点击有支出的日期看明细', style: TextStyle(color: AppColors.mut, fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  GridView.count(
                    crossAxisCount: 7,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                    childAspectRatio: 0.95,
                    children: [
                      ...kWeekNames.map((w) => Center(child: Text(w, style: const TextStyle(color: AppColors.mut, fontSize: 11)))),
                      ...List.generate(DateTime(_year, _month, 1).weekday % 7, (_) => const SizedBox()),
                      ...List.generate(daysInMonth, (i) {
                        final day = i + 1;
                        final ds = '$_year-${pad2(_month)}-${pad2(day)}';
                        final v = byDay[ds] ?? 0;
                        final dmx = byDay.values.fold<double>(1, max);
                        final isToday = ds == ymd(now);
                        final bg = v > 0
                            ? Color.fromRGBO(255, 159, 67, (0.16 + 0.56 * v / dmx).clamp(0.16, 0.72))
                            : Colors.white.withOpacity(0.035);
                        return InkWell(
                          onTap: v > 0 ? () => widget.onOpenFilter(from: ds, to: ds) : null,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(8),
                              border: isToday ? Border.all(color: AppColors.acc) : null,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('$day', style: const TextStyle(fontSize: 11)),
                                Text(
                                  v > 0 ? (v >= 100 ? v.round().toString() : v.toStringAsFixed(0)) : '',
                                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Category breakdown
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('分布图', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    Text('点分类查看明细', style: TextStyle(color: AppColors.mut, fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 10),
                if (catList.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: Text('这段时间还没有支出记录', style: TextStyle(color: AppColors.mut))),
                  )
                else
                  ...catList.map((cat) {
                    final amt = byCat[cat]!;
                    final col = Color(s.catColorValue(cat));
                    final pct = out > 0 ? (amt / out * 100).round() : 0;
                    final frac = amt / byCat[catList.first]!;
                    return InkWell(
                      onTap: () => widget.onOpenFilter(
                        from: _isMonth ? '$_year-${pad2(_month)}-01' : '$_year-01-01',
                        to: _isMonth ? ymd(DateTime(_year, _month + 1, 0)) : '$_year-12-31',
                        cat: cat,
                        type: 'out',
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(color: col.withOpacity(0.18), shape: BoxShape.circle),
                                  alignment: Alignment.center,
                                  child: CatIcon(s.catEmoji(cat), size: 14),
                                ),
                                const SizedBox(width: 10),
                                Expanded(child: Text(cat)),
                                Text('$pct%', style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                                const SizedBox(width: 10),
                                Text('${c.cur} ${fmtMoney(amt)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: frac.clamp(0.02, 1.0),
                                minHeight: 6,
                                backgroundColor: Colors.white.withOpacity(0.07),
                                color: col,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Day of week bar chart
        BarChartCard(
          title: '星期几花得多',
          subtitle: '合计（${c.cur}）',
          values: [wk[1], wk[2], wk[3], wk[4], wk[5], wk[6], wk[0]],
          labels: const ['周一', '周二', '周三', '周四', '周五', '周六', '周日'],
          height: 150,
        ),
        if (exps.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('最大的几笔', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 8),
                  ...exps.take(5).map((e) => InkWell(
                        onTap: () => widget.onOpenFilter(from: e.d, to: e.d),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(e.n.isEmpty ? e.c : e.n, style: const TextStyle(fontWeight: FontWeight.w600)),
                                    Text('${int.parse(e.d.split('-')[1])}月${int.parse(e.d.split('-')[2])}日 · ${e.c} · ${e.a}',
                                        style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                                  ],
                                ),
                              ),
                              Text('−${c.cur} ${fmtMoney(e.m)}',
                                  style: const TextStyle(color: AppColors.expense, fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      )),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _KpiTile extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  const _KpiTile(this.label, this.value, this.sub);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: AppColors.mut, fontSize: 12)),
          const SizedBox(height: 3),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(color: AppColors.mut, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ],
      ),
    );
  }
}
