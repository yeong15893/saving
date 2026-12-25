import 'dart:math';

const List<String> kDefaultCats = ['食物', '交通', '娱乐', '购物', '学习', '医疗', '其他', '转账'];
const List<String> kBasicAccts = ['cash', 'bank'];
const List<int> kCategoryPalette = [
  0xFFFF9F43,
  0xFF54A0FF,
  0xFFA78BFA,
  0xFF34D399,
  0xFFFBBF24,
  0xFFF472B6,
  0xFF22D3EE,
  0xFF2DD4BF,
  0xFFFB7185,
  0xFF94A3B8,
];

const Map<String, List<dynamic>> kDefaultCatStyles = {
  '借还款': ['🤝', 0xFFA78BFA],
  '食物': ['🍜', 0xFFFF9F43],
  '交通': ['🚌', 0xFF54A0FF],
  '娱乐': ['🎬', 0xFFA78BFA],
  '运动': ['🏸', 0xFF34D399],
  '学校/宿舍': ['🏫', 0xFFFBBF24],
  '网购': ['🛍️', 0xFFF472B6],
  '电脑': ['💻', 0xFF22D3EE],
  '零用': ['👛', 0xFF2DD4BF],
  '赞助': ['🎁', 0xFFFB7185],
  '其他': ['📦', 0xFF94A3B8],
  '转账': ['🔁', 0xFF64748B],
  '错误': ['❓', 0xFF9CA3AF],
  '购物': ['🛍️', 0xFFF472B6],
  '学习': ['📚', 0xFFFBBF24],
  '医疗': ['💊', 0xFFFB7185],
};

const List<String> kCurrencies = ['RM', '¥', r'$', r'S$', r'HK$', r'NT$', '€', '£'];
const List<String> kWeekNames = ['日', '一', '二', '三', '四', '五', '六'];

bool isSysCat(String c) => c == '转账' || c == '借还款';

final _rng = Random.secure();
String genUid() {
  final ts = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final r = List.generate(4, (_) => _rng.nextInt(36).toRadixString(36)).join();
  return '$ts$r';
}

String pad2(int n) => n.toString().padLeft(2, '0');
String ymd(DateTime d) => '${d.year}-${pad2(d.month)}-${pad2(d.day)}';

String fmtMoney(num n) {
  final rounded = (n * 100).round() / 100.0;
  final neg = rounded < 0;
  final absVal = rounded.abs();
  final fixed = absVal.toStringAsFixed(2);
  final parts = fixed.split('.');
  final intPart = parts[0];
  final buf = StringBuffer();
  for (int i = 0; i < intPart.length; i++) {
    final fromRight = intPart.length - i;
    if (i > 0 && fromRight % 3 == 0) buf.write(',');
    buf.write(intPart[i]);
  }
  return '${neg ? '-' : ''}$buf.${parts[1]}';
}

String fmtAmt(num n) {
  final r = (n * 100).round() / 100.0;
  return r == r.roundToDouble() ? r.toInt().toString() : r.toStringAsFixed(2);
}

String fmtCompact(num n) {
  if (n >= 1000) {
    final s = (n / 1000.0).toStringAsFixed(1);
    return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}k';
  }
  return n.round().toString();
}

String fmtTimeShort(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.month}月${d.day}日 ${pad2(d.hour)}:${pad2(d.minute)}';
}

/// Safe recursive-descent arithmetic expression calculator (supports + - * / × ÷ ( )).
double? evalExpression(String raw) {
  var t = raw
      .replaceAll(',', '')
      .replaceAll('×', '*')
      .replaceAll('x', '*')
      .replaceAll('X', '*')
      .replaceAll('÷', '/')
      .replaceAll(RegExp(r'\s+'), '');
  if (t.isEmpty || RegExp(r'[^0-9.+\-*/()]').hasMatch(t)) return null;

  int p = 0;
  double? parseNumber() {
    final m = RegExp(r'^(\d+\.?\d*|\.\d+)').firstMatch(t.substring(p));
    if (m == null) return null;
    p += m.group(0)!.length;
    return double.tryParse(m.group(0)!);
  }

  late double? Function() parseExpr;

  double? parseFactor() {
    if (p < t.length && t[p] == '-') {
      p++;
      final v = parseFactor();
      return v == null ? null : -v;
    }
    if (p < t.length && t[p] == '(') {
      p++;
      final v = parseExpr();
      if (v == null || p >= t.length || t[p] != ')') return null;
      p++;
      return v;
    }
    return parseNumber();
  }

  double? parseTerm() {
    var v = parseFactor();
    if (v == null) return null;
    while (p < t.length && (t[p] == '*' || t[p] == '/')) {
      final op = t[p++];
      final r = parseFactor();
      if (r == null) return null;
      v = op == '*' ? v! * r : v! / r;
    }
    return v;
  }

  parseExpr = () {
    var v = parseTerm();
    if (v == null) return null;
    while (p < t.length && (t[p] == '+' || t[p] == '-')) {
      final op = t[p++];
      final r = parseTerm();
      if (r == null) return null;
      v = op == '+' ? v! + r : v! - r;
    }
    return v;
  };

  final res = parseExpr();
  if (res == null || p != t.length || res.isNaN || res.isInfinite) return null;
  return (res * 100).round() / 100.0;
}

/// 把 2026-12-6 这类日期补成 2026-12-06，否则排序会乱。
String normDate(String s) {
  final m = RegExp(r'^\s*(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})\s*$').firstMatch(s);
  if (m == null) return s;
  return '${m[1]}-${m[2]!.padLeft(2, '0')}-${m[3]!.padLeft(2, '0')}';
}

class LedgerEntry {
  String id;
  int ts;
  int u;
  String d; // yyyy-MM-dd
  String c; // category
  String n; // note/title
  String t; // 'in' | 'out'
  String a; // account
  double m; // amount
  String k; // extra remark
  String? g; // transfer pair group id
  String? l; // loan id
  String? lk; // loan kind: 'p' | 'r'

  LedgerEntry({
    required this.id,
    required this.ts,
    required this.u,
    required this.d,
    required this.c,
    required this.n,
    required this.t,
    required this.a,
    required this.m,
    this.k = '',
    this.g,
    this.l,
    this.lk,
  });

  String get displayTitle {
    if (k.isNotEmpty && n.endsWith('明细')) return k;
    return k.isEmpty ? n : '$n ($k)';
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'id': id,
      'ts': ts,
      'u': u,
      'd': d,
      'c': c,
      'n': n,
      't': t,
      'a': a,
      'm': m,
      'k': k,
    };
    if (g != null && g!.isNotEmpty) map['g'] = g;
    if (l != null && l!.isNotEmpty) map['l'] = l;
    if (lk != null && lk!.isNotEmpty) map['lk'] = lk;
    return map;
  }

  factory LedgerEntry.fromJson(Map<String, dynamic> j) {
    final cat = (j['c'] ?? '其他').toString();
    final tsVal = (j['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
    return LedgerEntry(
      id: (j['id'] ?? genUid()).toString(),
      ts: tsVal,
      u: (j['u'] as num?)?.toInt() ?? tsVal,
      d: normDate((j['d'] ?? ymd(DateTime.now())).toString()),
      c: cat == '未知' ? '错误' : cat,
      n: (j['n'] ?? '').toString(),
      t: (j['t'] == 'in') ? 'in' : 'out',
      a: (j['a'] ?? 'cash').toString(),
      m: ((j['m'] as num?)?.toDouble() ?? 0.0),
      k: (j['k'] ?? '').toString(),
      g: j['g']?.toString(),
      l: j['l']?.toString(),
      lk: j['lk']?.toString(),
    );
  }

  LedgerEntry copyWith({String? id, int? ts, int? u, String? g, String? l}) => LedgerEntry(
        id: id ?? this.id,
        ts: ts ?? this.ts,
        u: u ?? this.u,
        d: d,
        c: c,
        n: n,
        t: t,
        a: a,
        m: m,
        k: k,
        g: g ?? this.g,
        l: l ?? this.l,
        lk: lk,
      );
}

class QuickItem {
  String id;
  String n;
  String c;
  String a;
  String t; // 'in' | 'out'
  double m;

  QuickItem({
    required this.id,
    required this.n,
    required this.c,
    required this.a,
    required this.t,
    required this.m,
  });

  Map<String, dynamic> toJson() => {'id': id, 'n': n, 'c': c, 'a': a, 't': t, 'm': m};

  factory QuickItem.fromJson(Map<String, dynamic> j) => QuickItem(
        id: (j['id'] ?? 'q${genUid()}').toString(),
        n: (j['n'] ?? '').toString(),
        c: (j['c'] ?? '其他').toString(),
        a: (j['a'] ?? 'cash').toString(),
        t: (j['t'] == 'in') ? 'in' : 'out',
        m: (j['m'] as num?)?.toDouble() ?? 0.0,
      );
}

class LoanItem {
  String id;
  String who;
  String dir; // 'out' (owed to me) | 'in' (I owe)
  int u;

  LoanItem({required this.id, required this.who, required this.dir, required this.u});

  Map<String, dynamic> toJson() => {'id': id, 'who': who, 'dir': dir, 'u': u};

  factory LoanItem.fromJson(Map<String, dynamic> j) => LoanItem(
        id: (j['id'] ?? 'l${genUid()}').toString(),
        who: (j['who'] ?? '').toString(),
        dir: (j['dir'] == 'in') ? 'in' : 'out',
        u: (j['u'] as num?)?.toInt() ?? 0,
      );
}

class ReminderItem {
  String id;
  String n;
  String t; // 'in' | 'out'
  String c;
  String a;
  String f; // 'm' | 'w' | 'y'
  int k; // day of month (1-31) or weekday (0-6, 0=Sun)
  int mm; // month (1-12) for yearly
  int dd; // day (1-31) for yearly
  String from; // yyyy-MM-dd
  double m; // optional preset amount
  int u;

  ReminderItem({
    required this.id,
    required this.n,
    required this.t,
    required this.c,
    required this.a,
    required this.f,
    this.k = 1,
    this.mm = 1,
    this.dd = 1,
    required this.from,
    this.m = 0,
    required this.u,
  });

  String get whenLabel {
    if (f == 'm') return k == 31 ? '每月最后一天' : '每月 $k 号';
    if (f == 'w') return '每周${kWeekNames[k % 7]}';
    return '每年 $mm 月 $dd 日';
  }

  DateTime lastDue(DateTime today) {
    final y = today.year;
    final mo = today.month;
    if (f == 'm') {
      final dm = DateTime(y, mo + 1, 0).day;
      var cand = DateTime(y, mo, min(k, dm));
      if (cand.isAfter(today)) {
        final pm = mo == 1 ? 12 : mo - 1;
        final py = mo == 1 ? y - 1 : y;
        final pdm = DateTime(py, pm + 1, 0).day;
        cand = DateTime(py, pm, min(k, pdm));
      }
      return cand;
    }
    if (f == 'w') {
      final jsWeekday = today.weekday % 7; // 0=Sun..6=Sat
      final diff = (jsWeekday - (k % 7) + 7) % 7;
      return DateTime(y, mo, today.day - diff);
    }
    final ym = DateTime(y, mm + 1, 0).day;
    var cand = DateTime(y, mm, min(dd, ym));
    if (cand.isAfter(today)) {
      final pym = DateTime(y - 1, mm + 1, 0).day;
      cand = DateTime(y - 1, mm, min(dd, pym));
    }
    return cand;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'n': n,
        't': t,
        'c': c,
        'a': a,
        'f': f,
        'k': k,
        'mm': mm,
        'dd': dd,
        'from': from,
        'm': m,
        'u': u,
      };

  factory ReminderItem.fromJson(Map<String, dynamic> j) => ReminderItem(
        id: (j['id'] ?? 'r${genUid()}').toString(),
        n: (j['n'] ?? '').toString(),
        t: (j['t'] == 'in') ? 'in' : 'out',
        c: (j['c'] ?? '其他').toString(),
        a: (j['a'] ?? 'cash').toString(),
        f: (j['f'] ?? 'm').toString(),
        k: (j['k'] as num?)?.toInt() ?? 1,
        mm: (j['mm'] as num?)?.toInt() ?? 1,
        dd: (j['dd'] as num?)?.toInt() ?? 1,
        from: (j['from'] ?? '2000-01-01').toString(),
        m: (j['m'] as num?)?.toDouble() ?? 0.0,
        u: (j['u'] as num?)?.toInt() ?? 0,
      );
}

class TrashItem {
  String id;
  int at;
  List<LedgerEntry> items;
  LoanItem? loan;

  TrashItem({required this.id, required this.at, required this.items, this.loan});

  Map<String, dynamic> toJson() => {
        'id': id,
        'at': at,
        'items': items.map((e) => e.toJson()).toList(),
        'loan': loan?.toJson(),
      };

  factory TrashItem.fromJson(Map<String, dynamic> j) => TrashItem(
        id: (j['id'] ?? 't${genUid()}').toString(),
        at: (j['at'] as num?)?.toInt() ?? 0,
        items: ((j['items'] as List?) ?? [])
            .map((e) => LedgerEntry.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        loan: j['loan'] is Map ? LoanItem.fromJson(Map<String, dynamic>.from(j['loan'] as Map)) : null,
      );
}

class QrData {
  String d; // data URL or base64
  int u;
  QrData({required this.d, required this.u});
  Map<String, dynamic> toJson() => {'d': d, 'u': u};
  factory QrData.fromJson(Map<String, dynamic> j) => QrData(
        d: (j['d'] ?? '').toString(),
        u: (j['u'] as num?)?.toInt() ?? 0,
      );
}

class PendingReminder {
  final ReminderItem rem;
  final String key;
  final String ds;
  final DateTime due;
  PendingReminder(this.rem, this.key, this.ds, this.due);
}

class LedgerState {
  List<String> cats;
  Map<String, List<dynamic>> cs; // name -> [emoji, hexString or int]
  int catsU;
  List<String> accts;
  Map<String, double> open;
  int accU;
  String currency;
  int currencyU;
  String wm;
  int wmU;
  Map<String, QrData> qr;
  List<QuickItem> quick;
  int quickU;
  double budgetTotal;
  Map<String, double> budgetCats;
  int budgetU;
  List<LoanItem> loans;
  Map<String, int> loanDel;
  List<ReminderItem> rem;
  Map<String, int> remDel;
  Map<String, int> remDone;
  List<TrashItem> trash;
  List<LedgerEntry> entries;
  Map<String, int> del;

  LedgerState({
    List<String>? cats,
    Map<String, List<dynamic>>? cs,
    this.catsU = 0,
    List<String>? accts,
    Map<String, double>? open,
    this.accU = 0,
    this.currency = 'RM',
    this.currencyU = 0,
    this.wm = '',
    this.wmU = 0,
    Map<String, QrData>? qr,
    List<QuickItem>? quick,
    this.quickU = 0,
    this.budgetTotal = 0,
    Map<String, double>? budgetCats,
    this.budgetU = 0,
    List<LoanItem>? loans,
    Map<String, int>? loanDel,
    List<ReminderItem>? rem,
    Map<String, int>? remDel,
    Map<String, int>? remDone,
    List<TrashItem>? trash,
    List<LedgerEntry>? entries,
    Map<String, int>? del,
  })  : cats = cats ?? List<String>.from(kDefaultCats),
        cs = cs ?? {},
        accts = accts ?? List<String>.from(kBasicAccts),
        open = open ?? {'cash': 0.0, 'bank': 0.0},
        qr = qr ?? {},
        quick = quick ?? [],
        budgetCats = budgetCats ?? {},
        loans = loans ?? [],
        loanDel = loanDel ?? {},
        rem = rem ?? [],
        remDel = remDel ?? {},
        remDone = remDone ?? {},
        trash = trash ?? [],
        entries = entries ?? [],
        del = del ?? {};

  List<String> get allCats {
    final s = List<String>.from(cats);
    for (final e in entries) {
      if (e.c.isNotEmpty && !s.contains(e.c)) s.add(e.c);
    }
    return s;
  }

  List<String> get allAccts {
    final a = List<String>.from(accts.isEmpty ? kBasicAccts : accts);
    for (final e in entries) {
      if (e.a.isNotEmpty && !a.contains(e.a)) a.add(e.a);
    }
    return a;
  }

  String catEmoji(String c) {
    final v = cs[c] ?? kDefaultCatStyles[c];
    if (v != null && v.isNotEmpty) return v[0].toString();
    return '🏷️';
  }

  int catColorValue(String c) {
    final v = cs[c] ?? kDefaultCatStyles[c];
    if (v != null && v.length > 1) {
      final raw = v[1];
      if (raw is int) return raw;
      if (raw is String) {
        final h = raw.replaceAll('#', '');
        if (h.length == 6) return int.tryParse('FF$h', radix: 16) ?? 0xFF94A3B8;
        if (h.length == 8) return int.tryParse(h, radix: 16) ?? 0xFF94A3B8;
      }
    }
    return 0xFF94A3B8;
  }

  double accountBalance(String a) {
    var v = open[a] ?? 0.0;
    for (final e in entries) {
      if (e.a == a) v += e.t == 'in' ? e.m : -e.m;
    }
    return (v * 100).round() / 100.0;
  }

  double get totalBalance {
    double sum = 0;
    for (final a in allAccts) {
      sum += accountBalance(a);
    }
    return (sum * 100).round() / 100.0;
  }

  int countByCat(String c) => entries.where((e) => e.c == c).length;
  int countByAcct(String a) => entries.where((e) => e.a == a).length;

  String qrOf(String a) => qr[a]?.d ?? '';

  List<TrashItem> get validTrash {
    final cut = DateTime.now().millisecondsSinceEpoch - 30 * 86400000;
    return trash.where((t) => t.at > cut).toList();
  }

  List<PendingReminder> get pendingReminders {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final out = <PendingReminder>[];
    for (final r in rem) {
      final due = r.lastDue(today);
      final ds = ymd(due);
      final key = '${r.id}|$ds';
      if (ds.compareTo(r.from) >= 0 && !((remDone[key] ?? 0) > 0)) {
        out.add(PendingReminder(r, key, ds, due));
      }
    }
    return out;
  }

  Map<String, dynamic> toPayload({bool includeTrash = false}) {
    final map = <String, dynamic>{
      'v': 2,
      'saved': DateTime.now().millisecondsSinceEpoch,
      'cats': cats,
      'cs': cs,
      'catsU': catsU,
      'accts': allAccts,
      'open': open,
      'accU': accU,
      'currency': currency,
      'currencyU': currencyU,
      'wm': wm,
      'wmU': wmU,
      'qr': qr.map((k, v) => MapEntry(k, v.toJson())),
      'quick': quick.map((e) => e.toJson()).toList(),
      'quickU': quickU,
      'budget': {'total': budgetTotal, 'cats': budgetCats},
      'budgetU': budgetU,
      'loans': loans.map((e) => e.toJson()).toList(),
      'loanDel': loanDel,
      'rem': rem.map((e) => e.toJson()).toList(),
      'remDel': remDel,
      'remDone': remDone,
      'entries': entries.map((e) => e.toJson()).toList(),
      'del': del,
    };
    if (includeTrash) {
      map['trash'] = validTrash.map((e) => e.toJson()).toList();
    }
    return map;
  }

  factory LedgerState.fromJson(Map<String, dynamic> j) {
    final bud = j['budget'] is Map ? Map<String, dynamic>.from(j['budget'] as Map) : <String, dynamic>{};
    final openMap = <String, double>{};
    if (j['open'] is Map) {
      (j['open'] as Map).forEach((k, v) {
        openMap[k.toString()] = (v as num?)?.toDouble() ?? 0.0;
      });
    }
    final csMap = <String, List<dynamic>>{};
    if (j['cs'] is Map) {
      (j['cs'] as Map).forEach((k, v) {
        final key = k.toString() == '未知' ? '错误' : k.toString();
        if (v is List && v.length >= 2) csMap[key] = [v[0], v[1]];
      });
    }
    final qrMap = <String, QrData>{};
    if (j['qr'] is Map) {
      (j['qr'] as Map).forEach((k, v) {
        if (v is Map) qrMap[k.toString()] = QrData.fromJson(Map<String, dynamic>.from(v));
      });
    }
    final bcMap = <String, double>{};
    if (bud['cats'] is Map) {
      (bud['cats'] as Map).forEach((k, v) {
        bcMap[k.toString()] = (v as num?)?.toDouble() ?? 0.0;
      });
    }
    Map<String, int> intMap(dynamic raw) {
      final out = <String, int>{};
      if (raw is Map) {
        raw.forEach((k, v) => out[k.toString()] = (v as num?)?.toInt() ?? 0);
      }
      return out;
    }

    final rawCats = ((j['cats'] as List?) ?? kDefaultCats)
        .map((e) => e.toString() == '未知' ? '错误' : e.toString())
        .toList();
    final rawAccts = ((j['accts'] as List?) ?? kBasicAccts).map((e) => e.toString()).toList();

    return LedgerState(
      cats: rawCats.isEmpty ? List<String>.from(kDefaultCats) : rawCats,
      cs: csMap,
      catsU: (j['catsU'] as num?)?.toInt() ?? 0,
      accts: rawAccts.isEmpty ? List<String>.from(kBasicAccts) : rawAccts,
      open: openMap,
      accU: (j['accU'] as num?)?.toInt() ?? 0,
      currency: (j['currency'] ?? 'RM').toString(),
      currencyU: (j['currencyU'] as num?)?.toInt() ?? 0,
      wm: (j['wm'] ?? '').toString(),
      wmU: (j['wmU'] as num?)?.toInt() ?? 0,
      qr: qrMap,
      quick: ((j['quick'] as List?) ?? [])
          .map((e) => QuickItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      quickU: (j['quickU'] as num?)?.toInt() ?? 0,
      budgetTotal: (bud['total'] as num?)?.toDouble() ?? 0.0,
      budgetCats: bcMap,
      budgetU: (j['budgetU'] as num?)?.toInt() ?? 0,
      loans: ((j['loans'] as List?) ?? [])
          .map((e) => LoanItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      loanDel: intMap(j['loanDel']),
      rem: ((j['rem'] as List?) ?? [])
          .map((e) => ReminderItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      remDel: intMap(j['remDel']),
      remDone: intMap(j['remDone']),
      trash: ((j['trash'] as List?) ?? [])
          .map((e) => TrashItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      entries: ((j['entries'] as List?) ?? [])
          .map((e) => LedgerEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      del: intMap(j['del']),
    );
  }

  /// Timestamp + tombstone merge (compatible with the web/PWA JSON backup format).
  void mergeFrom(Map<String, dynamic> rawP) {
    final p = LedgerState.fromJson(rawP);

    final mergedDel = Map<String, int>.from(del);
    p.del.forEach((k, v) {
      mergedDel[k] = max(mergedDel[k] ?? 0, v);
    });
    final eMap = <String, LedgerEntry>{};
    final eOrder = <String>[];
    for (final e in entries) {
      eMap[e.id] = e;
      eOrder.add(e.id);
    }
    for (final e in p.entries) {
      final loc = eMap[e.id];
      if (loc == null) {
        eMap[e.id] = e;
        eOrder.add(e.id);
      } else if (e.u > loc.u) {
        eMap[e.id] = e;
      }
    }
    entries = eOrder.where((id) => (mergedDel[id] ?? 0) == 0).map((id) => eMap[id]!).toList();
    del = mergedDel;

    if (rawP['cats'] != null && (p.catsU > catsU || catsU == 0)) {
      cats = p.cats;
      cs = p.cs;
      catsU = p.catsU;
    }
    if (rawP['accts'] != null && (p.accU > accU || accU == 0)) {
      accts = p.accts;
      if (p.open.isNotEmpty) open = p.open;
      accU = p.accU;
    }
    if (rawP['currency'] != null && p.currencyU > currencyU) {
      currency = p.currency;
      currencyU = p.currencyU;
    }
    if (p.wmU > wmU) {
      wm = p.wm;
      wmU = p.wmU;
    }
    if (rawP['quick'] != null && p.quickU > quickU) {
      quick = p.quick;
      quickU = p.quickU;
    }
    if (rawP['budget'] != null && p.budgetU > budgetU) {
      budgetTotal = p.budgetTotal;
      budgetCats = p.budgetCats;
      budgetU = p.budgetU;
    }
    p.qr.forEach((k, v) {
      final loc = qr[k];
      if (loc == null || v.u > loc.u) qr[k] = v;
    });

    final mergedLd = Map<String, int>.from(loanDel);
    p.loanDel.forEach((k, v) => mergedLd[k] = max(mergedLd[k] ?? 0, v));
    final lMap = <String, LoanItem>{};
    final lOrder = <String>[];
    for (final l in loans) {
      lMap[l.id] = l;
      lOrder.add(l.id);
    }
    for (final l in p.loans) {
      final loc = lMap[l.id];
      if (loc == null) {
        lMap[l.id] = l;
        lOrder.add(l.id);
      } else if (l.u > loc.u) {
        lMap[l.id] = l;
      }
    }
    loans = lOrder.where((id) => (mergedLd[id] ?? 0) == 0).map((id) => lMap[id]!).toList();
    loanDel = mergedLd;

    final mergedRd = Map<String, int>.from(remDel);
    p.remDel.forEach((k, v) => mergedRd[k] = max(mergedRd[k] ?? 0, v));
    final mergedDone = Map<String, int>.from(remDone);
    p.remDone.forEach((k, v) {
      final loc = mergedDone[k] ?? 0;
      mergedDone[k] = v.abs() > loc.abs() ? v : loc;
    });
    final rMap = <String, ReminderItem>{};
    final rOrder = <String>[];
    for (final r in rem) {
      rMap[r.id] = r;
      rOrder.add(r.id);
    }
    for (final r in p.rem) {
      final loc = rMap[r.id];
      if (loc == null) {
        rMap[r.id] = r;
        rOrder.add(r.id);
      } else if (r.u > loc.u) {
        rMap[r.id] = r;
      }
    }
    rem = rOrder.where((id) => (mergedRd[id] ?? 0) == 0).map((id) => rMap[id]!).toList();
    remDel = mergedRd;
    remDone = mergedDone;
  }

  bool isAheadOf(Map<String, dynamic> rawP) {
    final p = LedgerState.fromJson(rawP);
    final pe = {for (final e in p.entries) e.id: e};
    for (final e in entries) {
      final r = pe[e.id];
      if (r == null || e.u > r.u) return true;
    }
    for (final k in del.keys) {
      if (!p.del.containsKey(k)) return true;
    }
    if (catsU > p.catsU || accU > p.accU || currencyU > p.currencyU || wmU > p.wmU || quickU > p.quickU || budgetU > p.budgetU) {
      return true;
    }
    for (final e in qr.entries) {
      final r = p.qr[e.key];
      if (r == null || e.value.u > r.u) return true;
    }
    final pl = {for (final l in p.loans) l.id: l};
    for (final l in loans) {
      final r = pl[l.id];
      if (r == null || l.u > r.u) return true;
    }
    for (final k in loanDel.keys) {
      if (!p.loanDel.containsKey(k)) return true;
    }
    final pr = {for (final r in p.rem) r.id: r};
    for (final r in rem) {
      final rr = pr[r.id];
      if (rr == null || r.u > rr.u) return true;
    }
    for (final k in remDel.keys) {
      if (!p.remDel.containsKey(k)) return true;
    }
    for (final e in remDone.entries) {
      final rv = p.remDone[e.key];
      if (rv == null || e.value.abs() > rv.abs()) return true;
    }
    return false;
  }

  String toCsv() {
    String cell(String v) => RegExp(r'[",\n\r]').hasMatch(v) ? '"${v.replaceAll('"', '""')}"' : v;
    final sorted = List<LedgerEntry>.from(entries)
      ..sort((a, b) {
        final dc = a.d.compareTo(b.d);
        return dc != 0 ? dc : a.ts.compareTo(b.ts);
      });
    final lines = <String>['日期,分类,收支,账户,金额,详细,备注'];
    for (final e in sorted) {
      lines.add([e.d, e.c, e.t == 'in' ? '收入' : '支出', e.a, e.m.toString(), e.n, e.k].map(cell).join(','));
    }
    return '\uFEFF${lines.join('\r\n')}';
  }

  static List<List<String>> parseCsv(String raw) {
    var t = raw;
    if (t.isNotEmpty && t.codeUnitAt(0) == 0xFEFF) t = t.substring(1);
    final rows = <List<String>>[];
    var row = <String>[];
    final buf = StringBuffer();
    var q = false;
    for (var i = 0; i < t.length; i++) {
      final c = t[i];
      if (q) {
        if (c == '"') {
          if (i + 1 < t.length && t[i + 1] == '"') {
            buf.write('"');
            i++;
          } else {
            q = false;
          }
        } else {
          buf.write(c);
        }
      } else if (c == '"') {
        q = true;
      } else if (c == ',') {
        row.add(buf.toString());
        buf.clear();
      } else if (c == '\n' || c == '\r') {
        if (c == '\r' && i + 1 < t.length && t[i + 1] == '\n') i++;
        row.add(buf.toString());
        buf.clear();
        rows.add(row);
        row = [];
      } else {
        buf.write(c);
      }
    }
    if (buf.isNotEmpty || row.isNotEmpty) {
      row.add(buf.toString());
      rows.add(row);
    }
    return rows.where((r) => r.any((x) => x.isNotEmpty)).toList();
  }
}
