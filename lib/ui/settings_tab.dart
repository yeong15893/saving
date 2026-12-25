import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/ledger_models.dart';
import '../services/crypto_service.dart';
import '../services/webdav_service.dart';
import '../state/ledger_controller.dart';
import '../widgets/ledger_widgets.dart';
import 'nav_bar.dart';
import 'icons.dart';
import 'theme.dart';

class SettingsTab extends StatefulWidget {
  final LedgerController ctrl;
  final bool active;
  const SettingsTab({super.key, required this.ctrl, this.active = true});

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  final _wdUrlCtrl = TextEditingController();
  final _wdUserCtrl = TextEditingController();
  final _wdPassCtrl = TextEditingController();
  final _newAccNameCtrl = TextEditingController();
  final _newAccOpenCtrl = TextEditingController();
  final _newCatIconCtrl = TextEditingController();
  final _newCatNameCtrl = TextEditingController();
  String _loadedAcctId = '';

  @override
  void initState() {
    super.initState();
    _syncFields();
  }

  void _syncFields() {
    final c = widget.ctrl;
    final id = c.account?.id ?? '';
    if (_loadedAcctId == id) return;
    _loadedAcctId = id;
    _wdUrlCtrl.text = c.wd.url;
    _wdUserCtrl.text = c.wd.user;
    _wdPassCtrl.text = c.wd.pass;
  }

  @override
  void dispose() {
    _wdUrlCtrl.dispose();
    _wdUserCtrl.dispose();
    _wdPassCtrl.dispose();
    _newAccNameCtrl.dispose();
    _newAccOpenCtrl.dispose();
    _newCatIconCtrl.dispose();
    _newCatNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveBytes(String fileName, List<int> bytes, String ext) async {
    final u8 = Uint8List.fromList(bytes);
    final path = await FilePicker.platform.saveFile(
      dialogTitle: '保存 $fileName',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: [ext],
      bytes: u8,
    );
    if (path != null && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      await File(path).writeAsBytes(u8, flush: true);
    }
    if (path != null) showUndoSnack(context, '已导出：$fileName');
  }

  Future<void> _exportJson() async {
    final c = widget.ctrl;
    final name = '记账本备份_${c.account?.username ?? 'user'}_${ymd(DateTime.now())}.json';
    await _saveBytes(name, utf8.encode(jsonEncode(c.state.toPayload())), 'json');
  }

  Future<List<String>?> _editDialog(String title, List<String> labels, List<String> values) async {
    final ctrls = values.map((v) => TextEditingController(text: v)).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < labels.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(controller: ctrls[i], decoration: InputDecoration(labelText: labels[i])),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('保存')),
        ],
      ),
    );
    return ok == true ? ctrls.map((x) => x.text.trim()).toList() : null;
  }

  Future<void> _editAccount(String old) async {
    final s = widget.ctrl.state;
    final cur = s.open[old] ?? 0.0;
    final v = await _editDialog('编辑账户', ['账户名称', '期初余额'], [old, fmtAmt(cur)]);
    if (v == null || v[0].isEmpty) return;
    final name = v[0];
    final op = double.tryParse(v[1].replaceAll(',', '')) ?? cur;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (name != old && s.allAccts.contains(name)) {
      await alertDialog(context, '已经有这个账户了');
      return;
    }
    s.accts = s.allAccts.map((x) => x == old ? name : x).toList();
    if (name != old) {
      for (final e in s.entries) {
        if (e.a == old) {
          e.a = name;
          e.u = now;
        }
      }
      for (final q in s.quick) {
        if (q.a == old) q.a = name;
      }
      s.quickU = now;
      for (final r in s.rem) {
        if (r.a == old) {
          r.a = name;
          r.u = now;
        }
      }
      s.open.remove(old);
      final icon = s.cs.remove('acct:$old');
      if (icon != null) {
        s.cs['acct:$name'] = icon;
        s.catsU = now;
      }
      final qr = s.qr[old];
      if (qr != null) {
        s.qr[name] = QrData(d: qr.d, u: now);
        s.qr[old] = QrData(d: '', u: now);
      }
    }
    s.open[name] = (op * 100).round() / 100.0;
    s.accU = now;
    await widget.ctrl.commit();
  }

  Future<void> _editCategory(String old) async {
    final s = widget.ctrl.state;
    final v = await _editDialog('编辑分类', ['分类名称', '图标（一个 emoji）'], [old, s.catEmoji(old).contains(':') ? '' : s.catEmoji(old)]);
    if (v == null || v[0].isEmpty) return;
    final name = v[0];
    final icon = v[1].isEmpty ? s.catEmoji(old) : v[1];
    final color = s.catColorValue(old);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (name != old) {
      if (s.allCats.contains(name)) {
        await alertDialog(context, '已经有这个分类了');
        return;
      }
      s.cats = s.cats.map((x) => x == old ? name : x).toList();
      if (!s.cats.contains(name)) s.cats.add(name);
      for (final e in s.entries) {
        if (e.c == old) {
          e.c = name;
          e.u = now;
        }
      }
      for (final q in s.quick) {
        if (q.c == old) q.c = name;
      }
      s.quickU = now;
      for (final r in s.rem) {
        if (r.c == old) {
          r.c = name;
          r.u = now;
        }
      }
      final budget = s.budgetCats.remove(old);
      if (budget != null) {
        s.budgetCats[name] = budget;
        s.budgetU = now;
      }
      s.cs.remove(old);
    }
    s.cs[name] = [icon, color];
    s.catsU = now;
    await widget.ctrl.commit();
  }

  Future<void> _editQuick(QuickItem q) async {
    final v = await _editDialog('编辑快捷项目', ['名称', '金额（0 表示不固定）'], [q.n, fmtAmt(q.m)]);
    if (v == null || v[0].isEmpty) return;
    final amount = evalExpression(v[1]) ?? q.m;
    q.n = v[0];
    q.m = amount > 0 ? amount : 0;
    widget.ctrl.state.quickU = DateTime.now().millisecondsSinceEpoch;
    await widget.ctrl.commit();
  }

  Future<void> _setIcon(String key, String label) async {
    final v = await pickIcon(context);
    if (v == null) return;
    final s = widget.ctrl.state;
    s.cs[key] = [v, s.catColorValue(label)];
    s.catsU = DateTime.now().millisecondsSinceEpoch;
    await widget.ctrl.commit();
  }

  static const _groups = <String, List<String>>{
    '账号': ['当前账号'],
    '同步': ['云端同步'],
    '账户': ['账户管理'],
    '分类': ['分类管理'],
    '快捷': ['快捷项目'],
    '周期': ['周期提醒'],
    '预算': ['预算'],
    '外观': ['导航栏', '货币'],
    '数据': ['数据管理', '最近删除'],
  };
  static const _groupIcons = <String, IconData>{
    '同步': Icons.cloud_sync_outlined,
    '账户': Icons.account_balance_wallet_outlined,
    '分类': Icons.category_outlined,
    '快捷': Icons.bolt_outlined,
    '周期': Icons.notifications_outlined,
    '预算': Icons.savings_outlined,
    '外观': Icons.palette_outlined,
    '数据': Icons.folder_outlined,
  };
  String? _page;

  @override
  void didUpdateWidget(covariant SettingsTab old) {
    super.didUpdateWidget(old);
    if (!widget.active) _page = null;
  }

  Widget _grouped(List<Widget> all) {
    if (_page == null) {
      return ListView(
        padding: pagePadding(context, 36),
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              leading: CircleAvatar(
                radius: 28,
                backgroundColor: AppColors.acc,
                child: Text(
                  (widget.ctrl.account?.displayName ?? '').isEmpty ? '?' : widget.ctrl.account!.displayName.characters.first,
                  style: const TextStyle(fontSize: 22, color: Colors.black),
                ),
              ),
              title: Text(widget.ctrl.account?.displayName ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              subtitle: const Text('账号详情'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => setState(() => _page = '账号'),
            ),
          ),
          const SizedBox(height: 12),
          for (final g in _groupIcons.keys)
            Card(
              child: ListTile(
                leading: Icon(_groupIcons[g], color: AppColors.acc),
                title: Text(g),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() => _page = g),
              ),
            ),
        ],
      );
    }
    var show = false;
    final items = <Widget>[];
    for (final w in all) {
      if (w is SectionHeader) show = _groups[_page]!.any((t) => w.text.startsWith(t));
      if (show) items.add(w);
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _page = null);
      },
      child: ListView(
        key: ValueKey(_page),
        padding: pagePadding(context, 36),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _page = null),
              icon: const Icon(Icons.arrow_back),
              label: Text(_page!),
            ),
          ),
          ...items,
        ],
      ),
    );
  }

  Future<void> _importJson() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
    if (res == null || res.files.isEmpty) return;
    try {
      final f = res.files.first;
      final content = f.bytes != null ? utf8.decode(f.bytes!) : await File(f.path!).readAsString();
      final obj = Map<String, dynamic>.from(jsonDecode(content) as Map);
      if (obj['entries'] == null) throw Exception('invalid');
      final n0 = widget.ctrl.state.entries.length;
      final st = widget.ctrl.state;
      st.mergeFrom(obj);
      // 手动导入备份时，把本机还是 0 的期初余额补上
      final open = obj['open'];
      if (open is Map) {
        open.forEach((k, v) {
          final name = k.toString();
          if (v is num && v != 0 && (st.open[name] ?? 0) == 0) {
            st.open[name] = v.toDouble();
            st.accU = DateTime.now().millisecondsSinceEpoch;
          }
        });
      }
      await widget.ctrl.commit();
      await alertDialog(context, '导入完成：现在共 ${widget.ctrl.state.entries.length} 笔（原来 $n0 笔）');
    } catch (_) {
      await alertDialog(context, '这个文件不是有效的 JSON 备份');
    }
  }

  Future<void> _exportCsv() async {
    final c = widget.ctrl;
    final name = '开销记录_${c.account?.username ?? 'user'}_${ymd(DateTime.now())}.csv';
    await _saveBytes(name, utf8.encode(c.state.toCsv()), 'csv');
  }

  Future<void> _importCsv() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv'], withData: true);
    if (res == null || res.files.isEmpty) return;
    try {
      final f = res.files.first;
      final content = f.bytes != null ? utf8.decode(f.bytes!) : await File(f.path!).readAsString();
      final rows = LedgerState.parseCsv(content);
      if (rows.isEmpty || rows.first[0] != '日期') throw Exception('bad header');
      final c = widget.ctrl;
      final have = <String, int>{};
      String ekey(String d, String cat, String t, String a, double m, String n) =>
          '$d|$cat|$t|$a|${m.toStringAsFixed(2)}|$n';
      for (final e in c.state.entries) {
        final k = ekey(e.d, e.c, e.t, e.a, e.m, e.n);
        have[k] = (have[k] ?? 0) + 1;
      }
      int add = 0, dup = 0, bad = 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      for (var i = 1; i < rows.length; i++) {
        final r = rows[i];
        if (r.length < 5) {
          bad++;
          continue;
        }
        final d = r[0];
        final cat = r[1] == '未知' ? '错误' : r[1];
        final t = r[2] == '收入' ? 'in' : r[2] == '支出' ? 'out' : '';
        final a = r[3];
        final m = double.tryParse(r[4]) ?? 0;
        final n = r.length > 5 ? r[5] : '';
        final kNote = r.length > 6 ? r[6] : '';
        if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d) || cat.isEmpty || t.isEmpty || a.isEmpty || m <= 0) {
          bad++;
          continue;
        }
        final key = ekey(d, cat, t, a, m, n);
        if ((have[key] ?? 0) > 0) {
          have[key] = have[key]! - 1;
          dup++;
          continue;
        }
        if (!c.state.allAccts.contains(a)) {
          c.state.accts.add(a);
          c.state.accU = now;
        }
        c.state.entries.add(LedgerEntry(
          id: 'imp${now}_$i', ts: now + i, u: now, d: d, c: cat, n: n, t: t, a: a, m: (m * 100).round() / 100.0, k: kNote,
        ));
        add++;
      }
      if (add > 0) await c.commit();
      await alertDialog(context, '导入完成：新增 $add 笔，跳过已有 $dup 笔${bad > 0 ? '，格式不对 $bad 行' : ''}');
    } catch (_) {
      await alertDialog(context, '这个文件不是记账本导出的 CSV（第一行应为“日期,分类,收支…”）');
    }
  }

  Future<void> _pickQr(String acct) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes ?? (f.path != null ? await File(f.path!).readAsBytes() : null);
    if (bytes == null) return;
    final ext = (f.extension ?? 'png').toLowerCase();
    final mime = ext == 'jpg' || ext == 'jpeg' ? 'image/jpeg' : 'image/png';
    widget.ctrl.state.qr[acct] = QrData(
      d: 'data:$mime;base64,${base64Encode(bytes)}',
      u: DateTime.now().millisecondsSinceEpoch,
    );
    await widget.ctrl.commit();
    showUndoSnack(context, '已保存 $acct 的收款码');
  }

  Future<void> _renameAccount() async {
    final c = widget.ctrl;
    final tc = TextEditingController(text: c.account?.displayName ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('修改昵称'),
        content: TextField(controller: tc, decoration: const InputDecoration(labelText: '显示名称')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确定')),
        ],
      ),
    );
    if (ok == true) await c.renameAccount(tc.text);
  }

  Future<void> _changePassword() async {
    final oldC = TextEditingController();
    final newC = TextEditingController();
    final new2C = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('修改密码'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('密码同时也是 WebDAV 云端加密密钥，修改后将自动用新密码重新加密同步。', style: TextStyle(fontSize: 12, color: AppColors.mut)),
            const SizedBox(height: 8),
            TextField(controller: oldC, obscureText: true, decoration: const InputDecoration(labelText: '当前密码')),
            const SizedBox(height: 8),
            TextField(controller: newC, obscureText: true, decoration: const InputDecoration(labelText: '新密码（至少 6 位）')),
            const SizedBox(height: 8),
            TextField(controller: new2C, obscureText: true, decoration: const InputDecoration(labelText: '确认新密码')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确定')),
        ],
      ),
    );
    if (ok != true) return;
    if (newC.text != new2C.text) {
      await alertDialog(context, '两次输入的新密码不一致');
      return;
    }
    try {
      await widget.ctrl.changePassword(oldC.text, newC.text);
      showUndoSnack(context, '密码已修改');
    } catch (e) {
      await alertDialog(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _exportCfgString() async {
    final cfg = WebDavConfig(
      url: _wdUrlCtrl.text.trim(),
      user: _wdUserCtrl.text.trim(),
      pass: _wdPassCtrl.text,
      enc: widget.ctrl.wd.enc,
      auto: widget.ctrl.wd.auto,
    );
    if (cfg.url.isEmpty) {
      await alertDialog(context, '请先填写 WebDAV 地址');
      return;
    }
    final incPw = await confirmDialog(
      context,
      '是否一并包含 WebDAV 应用密码？（仅在你自己的设备之间粘贴；不会包含记账本登录/加密密码）',
      okText: '包含密码并复制',
    );
    final code = cfg.encodeConfigString(includePass: incPw);
    await Clipboard.setData(ClipboardData(text: code));
    showUndoSnack(context, '配置串已复制到剪贴板');
  }

  Future<void> _importCfgString() async {
    final tc = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('导入同步配置串'),
        content: TextField(controller: tc, maxLines: 4, decoration: const InputDecoration(labelText: '粘贴 SLCFG1: 开头的配置串')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('填入')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final obj = WebDavConfig.decodeConfigString(tc.text);
      setState(() {
        _wdUrlCtrl.text = (obj['url'] ?? '').toString();
        _wdUserCtrl.text = (obj['user'] ?? '').toString();
        if ((obj['pass'] ?? '').toString().isNotEmpty) _wdPassCtrl.text = obj['pass'].toString();
      });
      showUndoSnack(context, '配置串已导入，点“保存并测试连接”即可');
    } catch (e) {
      await alertDialog(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _remDialog({ReminderItem? existing}) async {
    final c = widget.ctrl;
    final cats = c.state.allCats.where((x) => !isSysCat(x)).toList();
    final accts = c.state.allAccts;
    final nC = TextEditingController(text: existing?.n ?? '');
    final mC = TextEditingController(text: (existing?.m ?? 0) > 0 ? fmtAmt(existing!.m) : '');
    final fromC = TextEditingController(text: existing?.from ?? ymd(DateTime.now()));
    final dayC = TextEditingController(
      text: existing == null
          ? '1'
          : existing.f == 'm'
              ? '${existing.k}'
              : existing.f == 'w'
                  ? '${existing.k == 0 ? 7 : existing.k}'
                  : '${pad2(existing.mm)}-${pad2(existing.dd)}',
    );
    var t = existing?.t ?? 'out';
    var cat = existing?.c ?? (cats.isNotEmpty ? cats.first : '其他');
    var acct = existing?.a ?? accts.first;
    var f = existing?.f ?? 'm';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(existing == null ? '新增提醒' : '编辑提醒'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nC, decoration: const InputDecoration(labelText: '名称（如：房租、电话费）')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: t,
                  decoration: const InputDecoration(labelText: '收入 / 支出'),
                  items: const [
                    DropdownMenuItem(value: 'out', child: Text('支出')),
                    DropdownMenuItem(value: 'in', child: Text('收入')),
                  ],
                  onChanged: (v) => setS(() => t = v ?? 'out'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: cats.contains(cat) ? cat : cats.first,
                  decoration: const InputDecoration(labelText: '分类'),
                  items: cats.map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(),
                  onChanged: (v) => setS(() => cat = v ?? cat),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: accts.contains(acct) ? acct : accts.first,
                  decoration: const InputDecoration(labelText: '账户'),
                  items: accts.map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(),
                  onChanged: (v) => setS(() => acct = v ?? acct),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: f,
                  decoration: const InputDecoration(labelText: '周期'),
                  items: const [
                    DropdownMenuItem(value: 'm', child: Text('每月（填 1-31，31=月底）')),
                    DropdownMenuItem(value: 'w', child: Text('每周（填 1-7，7=周日）')),
                    DropdownMenuItem(value: 'y', child: Text('每年（填 MM-DD）')),
                  ],
                  onChanged: (v) => setS(() => f = v ?? 'm'),
                ),
                const SizedBox(height: 8),
                TextField(controller: dayC, decoration: const InputDecoration(labelText: '哪一天')),
                const SizedBox(height: 8),
                TextField(controller: fromC, decoration: const InputDecoration(labelText: '从哪天开始 (YYYY-MM-DD)')),
                const SizedBox(height: 8),
                TextField(
                  controller: mC,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: '预设金额（${c.cur}，可不填）'),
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
    if (ok != true) return;
    final name = nC.text.trim();
    if (name.isEmpty) return;
    final item = ReminderItem(
      id: existing?.id ?? 'r${genUid()}',
      n: name,
      t: t,
      c: cat,
      a: acct,
      f: f,
      from: fromC.text.trim().isEmpty ? ymd(DateTime.now()) : fromC.text.trim(),
      m: double.tryParse(mC.text.trim()) ?? 0.0,
      u: DateTime.now().millisecondsSinceEpoch,
    );
    if (f == 'm') {
      item.k = (int.tryParse(dayC.text.trim()) ?? 1).clamp(1, 31);
    } else if (f == 'w') {
      item.k = (int.tryParse(dayC.text.trim()) ?? 1) % 7;
    } else {
      final mt = RegExp(r'^(\d{1,2})[-/](\d{1,2})$').firstMatch(dayC.text.trim());
      if (mt == null) return;
      item.mm = int.parse(mt.group(1)!).clamp(1, 12);
      item.dd = int.parse(mt.group(2)!).clamp(1, 31);
    }
    if (existing == null) {
      c.state.rem.add(item);
    } else {
      final idx = c.state.rem.indexWhere((x) => x.id == existing.id);
      if (idx >= 0) c.state.rem[idx] = item;
    }
    await c.commit();
  }

  @override
  Widget build(BuildContext context) {
    _syncFields();
    final c = widget.ctrl;
    final s = c.state;
    final acct = c.account;
    final wdLine = !c.wd.isConfigured
        ? '还没配置 WebDAV 同步。原生软件直连网盘，没有浏览器跨域限制！'
        : '已配置 WebDAV${c.wd.last > 0 ? ' · 上次同步 ${fmtTimeShort(c.wd.last)}' : ' · 尚未同步'}${c.wd.dirty ? ' · 有本地改动待同步' : ''}';

    return _grouped([
        const SectionHeader('当前账号'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: AppColors.acc,
                      foregroundColor: AppColors.accFg,
                      child: Text((acct?.displayName.isNotEmpty == true ? acct!.displayName : 'A').substring(0, 1).toUpperCase(),
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(acct?.displayName ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          Text(
                            '账号：${acct?.username ?? ''} · 文件：${acct != null ? CryptoService.cloudFileNameFor(acct.id) : ''}',
                            style: const TextStyle(color: AppColors.mut, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton(onPressed: c.logout, child: const Text('切换/退出', style: TextStyle(fontSize: 12))),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: OutlinedButton(onPressed: _renameAccount, child: const Text('修改昵称', style: TextStyle(fontSize: 13)))),
                    const SizedBox(width: 8),
                    Expanded(child: OutlinedButton(onPressed: _changePassword, child: const Text('修改密码', style: TextStyle(fontSize: 13)))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.expense,
                          side: BorderSide(color: AppColors.expense.withOpacity(0.45)),
                        ),
                        onPressed: () async {
                          final ok = await confirmDialog(context, '确定删除本机账号「${acct?.username}」及其本机数据？（不会删除云端备份）', okText: '确认删除');
                          if (ok) await c.deleteCurrentLocalAccount();
                        },
                        child: const Text('删除账号', style: TextStyle(fontSize: 13)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SectionHeader('云端同步（WebDAV 原生直连 + 端到端加密）'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  c.wdMessage.isEmpty ? wdLine : '$wdLine\n${c.wdMessage}',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: c.wdStatus == 'ok'
                        ? AppColors.income
                        : c.wdStatus == 'err'
                            ? AppColors.expense
                            : AppColors.mut,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: WebDavService.presets.entries.map((e) {
                    return ActionChip(
                      label: Text(e.key, style: const TextStyle(fontSize: 12)),
                      onPressed: () => setState(() => _wdUrlCtrl.text = e.value),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _wdUrlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'WebDAV 目录地址',
                    hintText: 'https://dav.jianguoyun.com/dav/smart-ledger/',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextField(controller: _wdUserCtrl, decoration: const InputDecoration(labelText: 'WebDAV 用户名 / 邮箱'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: _wdPassCtrl, obscureText: true, decoration: const InputDecoration(labelText: '应用专用密码'))),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('端到端 AES-256-GCM 加密', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('网盘只能看到密文，多账号共用同一目录互不可见', style: TextStyle(fontSize: 12, color: AppColors.mut)),
                  value: c.wd.enc,
                  onChanged: (v) async {
                    c.wd.enc = v;
                    await c.saveWebDavConfig(c.wd, testFirst: false);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('记账后自动同步', style: TextStyle(fontSize: 14)),
                  subtitle: const Text('修改后 2 秒自动推送并合并多端数据', style: TextStyle(fontSize: 12, color: AppColors.mut)),
                  value: c.wd.auto,
                  onChanged: (v) async {
                    c.wd.auto = v;
                    await c.saveWebDavConfig(c.wd, testFirst: false);
                  },
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          final next = WebDavConfig(
                            url: _wdUrlCtrl.text.trim(),
                            user: _wdUserCtrl.text.trim(),
                            pass: _wdPassCtrl.text,
                            enc: c.wd.enc,
                            auto: c.wd.auto,
                            last: c.wd.last,
                            dirty: c.wd.dirty,
                            ver: c.wd.ver,
                          );
                          c.saveWebDavConfig(next, testFirst: true);
                        },
                        child: const Text('保存并测试连接'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => c.syncNow(manual: true),
                        child: const Text('立即同步'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: OutlinedButton(onPressed: _exportCfgString, child: const Text('复制配置串', style: TextStyle(fontSize: 12)))),
                    const SizedBox(width: 6),
                    Expanded(child: OutlinedButton(onPressed: _importCfgString, child: const Text('导入配置串', style: TextStyle(fontSize: 12)))),
                    const SizedBox(width: 6),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.expense,
                          side: BorderSide(color: AppColors.expense.withOpacity(0.45)),
                        ),
                        onPressed: () async {
                          final ok = await confirmDialog(context, '确定断开 WebDAV 同步？（不会删除网盘备份）');
                          if (ok) {
                            await c.disconnectWebDav();
                            setState(() {
                              _wdUrlCtrl.clear();
                              _wdUserCtrl.clear();
                              _wdPassCtrl.clear();
                            });
                          }
                        },
                        child: const Text('断开', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  '坚果云用户：在网页端“账户信息→安全选项→第三方应用管理”生成应用密码填入即可，原生 App 直接直连，无需代理！',
                  style: TextStyle(color: AppColors.mut, fontSize: 12, height: 1.5),
                ),
              ],
            ),
          ),
        ),

        const SectionHeader('快捷项目'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: s.quick.isEmpty
                ? const Center(child: Padding(padding: EdgeInsets.all(8), child: Text('还没有快捷项目', style: TextStyle(color: AppColors.mut))))
                : Column(
                    children: s.quick.map((q) {
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: Color(s.catColorValue(q.c)).withOpacity(0.2),
                          child: CatIcon(s.catEmoji(q.c)),
                        ),
                        title: Text(q.n),
                        subtitle: Text('${q.c} · ${q.a} · ${q.m > 0 ? '${q.t == 'in' ? '+' : '−'}${c.cur} ${fmtAmt(q.m)}' : '不固定金额'}',
                            style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                        onTap: () => _editQuick(q),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: AppColors.expense),
                          onPressed: () async {
                            s.quick.removeWhere((x) => x.id == q.id);
                            s.quickU = DateTime.now().millisecondsSinceEpoch;
                            await c.commit();
                          },
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ),

        const SectionHeader('账户管理'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                ...s.allAccts.map((a) {
                  final cnt = s.countByAcct(a);
                  final op = s.open[a] ?? 0;
                  final hasQr = s.qrOf(a).isNotEmpty;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: GestureDetector(
                      onTap: () => _setIcon('acct:$a', a),
                      child: CircleAvatar(backgroundColor: const Color(0x3054A0FF), child: CatIcon(s.cs['acct:$a']?[0]?.toString() ?? '💳')),
                    ),
                    title: Text(a),
                    subtitle: Text('$cnt 笔${op != 0 ? ' · 期初 ${c.cur} ${fmtMoney(op)}' : ''}',
                        style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          tooltip: '编辑',
                          onPressed: () => _editAccount(a),
                        ),
                        TextButton(
                          onPressed: () {
                            if (hasQr) {
                              showQrViewerDialog(
                                context,
                                accountName: a,
                                qrData: s.qrOf(a),
                                manage: true,
                                onChange: () => _pickQr(a),
                                onDelete: () async {
                                  s.qr[a] = QrData(d: '', u: DateTime.now().millisecondsSinceEpoch);
                                  await c.commit();
                                },
                              );
                            } else {
                              _pickQr(a);
                            }
                          },
                          child: Text(hasQr ? '收款码 ✓' : '收款码', style: const TextStyle(fontSize: 12)),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: AppColors.expense, size: 20),
                          onPressed: () async {
                            if (cnt > 0) {
                              await alertDialog(context, '「$a」还有 $cnt 笔记录在用，不能删除。');
                              return;
                            }
                            if (s.allAccts.length <= 1) {
                              await alertDialog(context, '至少要保留一个账户');
                              return;
                            }
                            s.accts.remove(a);
                            s.open.remove(a);
                            s.accU = DateTime.now().millisecondsSinceEpoch;
                            await c.commit();
                          },
                        ),
                      ],
                    ),
                  );
                }),
                const Divider(),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: _newAccNameCtrl, decoration: const InputDecoration(labelText: '新账户名称'))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _newAccOpenCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: '期初余额（选填）'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      final name = _newAccNameCtrl.text.trim();
                      if (name.isEmpty || s.allAccts.contains(name)) return;
                      s.accts = List<String>.from(s.allAccts)..add(name);
                      s.open[name] = double.tryParse(_newAccOpenCtrl.text.trim()) ?? 0.0;
                      s.accU = DateTime.now().millisecondsSinceEpoch;
                      _newAccNameCtrl.clear();
                      _newAccOpenCtrl.clear();
                      await c.commit();
                    },
                    child: const Text('添加账户'),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SectionHeader('分类管理'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                ...s.allCats.map((cat) {
                  final cnt = s.countByCat(cat);
                  final lock = isSysCat(cat);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: Color(s.catColorValue(cat)).withOpacity(0.2),
                      child: GestureDetector(onTap: () => _setIcon(cat, cat), child: CatIcon(s.catEmoji(cat))),
                    ),
                    title: Text(cat),
                    subtitle: Text('$cnt 笔', style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                    onTap: lock ? null : () => _editCategory(cat),
                    trailing: lock
                        ? const Text('系统分类', style: TextStyle(color: AppColors.mut, fontSize: 12))
                        : IconButton(
                            icon: const Icon(Icons.delete_outline, color: AppColors.expense, size: 20),
                            onPressed: () async {
                              if (cnt > 0) {
                                await alertDialog(context, '「$cat」还有 $cnt 笔记录在用，不能删除。');
                                return;
                              }
                              s.cats.remove(cat);
                              s.cs.remove(cat);
                              s.catsU = DateTime.now().millisecondsSinceEpoch;
                              await c.commit();
                            },
                          ),
                  );
                }),
                const Divider(),
                const SizedBox(height: 10),
                Row(
                  children: [
                    SizedBox(
                      width: 76,
                      child: TextField(controller: _newCatIconCtrl, decoration: const InputDecoration(labelText: '图标')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: _newCatNameCtrl, decoration: const InputDecoration(labelText: '新分类名称'))),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      final name = _newCatNameCtrl.text.trim();
                      if (name.isEmpty || s.allCats.contains(name)) return;
                      final icon = _newCatIconCtrl.text.trim().isEmpty ? '🏷️' : _newCatIconCtrl.text.trim();
                      s.cats.add(name);
                      s.cs[name] = [icon, kCategoryPalette[s.allCats.length % kCategoryPalette.length]];
                      s.catsU = DateTime.now().millisecondsSinceEpoch;
                      _newCatIconCtrl.clear();
                      _newCatNameCtrl.clear();
                      await c.commit();
                    },
                    child: const Text('添加分类'),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SectionHeader('导航栏'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: AnimatedBuilder(
              animation: NavPrefs.instance,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey(NavPrefs.instance.position),
                    value: NavPrefs.instance.position,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '导航栏位置'),
                    items: kNavPositions.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                    onChanged: (v) {
                      if (v != null) NavPrefs.instance.setPosition(v);
                    },
                  ),
                  const SizedBox(height: 10),
                  const Text('长按导航栏的图标再拖动，可以换顺序。', style: TextStyle(color: AppColors.mut, fontSize: 12)),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: NavPrefs.instance.resetOrder, child: const Text('恢复默认顺序')),
                ],
              ),
            ),
          ),
        ),

        const SectionHeader('货币'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  value: kCurrencies.contains(c.cur) ? c.cur : 'RM',
                  decoration: const InputDecoration(labelText: '货币符号'),
                  items: kCurrencies.map((x) => DropdownMenuItem(value: x, child: Text(x))).toList(),
                  onChanged: (v) async {
                    if (v == null) return;
                    s.currency = v;
                    s.currencyU = DateTime.now().millisecondsSinceEpoch;
                    await c.commit();
                  },
                ),
              ],
            ),
          ),
        ),
        const SectionHeader('预算'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton(
                  onPressed: () async {
                    final tc = TextEditingController(text: s.budgetTotal > 0 ? fmtAmt(s.budgetTotal) : '');
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('每月总预算'),
                        content: TextField(
                          controller: tc,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(labelText: '每月上限（${c.cur}，0 为不设）'),
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
                          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('确定')),
                        ],
                      ),
                    );
                    if (ok == true) {
                      final v = double.tryParse(tc.text.trim()) ?? 0;
                      s.budgetTotal = v > 0 ? (v * 100).round() / 100.0 : 0;
                      s.budgetU = DateTime.now().millisecondsSinceEpoch;
                      await c.commit();
                    }
                  },
                  child: Text('每月总预算：${s.budgetTotal > 0 ? '${c.cur} ${fmtMoney(s.budgetTotal)}' : '未设置'}'),
                ),
              ],
            ),
          ),
        ),

        const SectionHeader('周期提醒'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (s.rem.isEmpty)
                  const Padding(padding: EdgeInsets.all(8), child: Center(child: Text('还没有提醒', style: TextStyle(color: AppColors.mut))))
                else
                  ...s.rem.map((r) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(backgroundColor: Color(0x30FBBF24), child: Text('🔔')),
                        title: Text(r.n),
                        subtitle: Text('${r.whenLabel} · ${r.t == 'in' ? '收入' : '支出'} · ${r.c} · ${r.a}${r.m > 0 ? ' · ${c.cur} ${fmtMoney(r.m)}' : ''}',
                            style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                        trailing: Wrap(
                          children: [
                            IconButton(icon: const Icon(Icons.edit_outlined, size: 19), onPressed: () => _remDialog(existing: r)),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: AppColors.expense, size: 19),
                              onPressed: () async {
                                s.rem.removeWhere((x) => x.id == r.id);
                                s.remDel[r.id] = DateTime.now().millisecondsSinceEpoch;
                                await c.commit();
                              },
                            ),
                          ],
                        ),
                      )),
                OutlinedButton(onPressed: () => _remDialog(), child: const Text('＋ 新增提醒')),
              ],
            ),
          ),
        ),

        const SectionHeader('最近删除（保留 30 天）'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: s.validTrash.isEmpty
                ? const Center(child: Padding(padding: EdgeInsets.all(8), child: Text('最近 30 天没有删除过的记录', style: TextStyle(color: AppColors.mut))))
                : Column(
                    children: [
                      ...s.validTrash.map((t) {
                        final first = t.items.isNotEmpty ? t.items.first : null;
                        final name = t.loan != null
                            ? '借还款：${t.loan!.who}（${t.items.length} 笔）'
                            : (first?.n.isNotEmpty == true ? first!.n : (first?.c ?? ''));
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(name),
                          subtitle: Text('共 ${t.items.length} 笔', style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                          trailing: OutlinedButton(
                            onPressed: () => c.restoreTrash(t.id),
                            child: const Text('恢复', style: TextStyle(fontSize: 12)),
                          ),
                        );
                      }),
                      TextButton(
                        onPressed: () async {
                          s.trash.clear();
                          await c.commit(triggerSync: false);
                        },
                        child: const Text('清空最近删除', style: TextStyle(color: AppColors.expense)),
                      ),
                    ],
                  ),
          ),
        ),

        const SectionHeader('数据管理'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(backgroundColor: Color(0x30A78BFA), child: Text('💾')),
                  title: const Text('备份 / 恢复 JSON'),
                  subtitle: const Text('兼容网页版备份格式', style: TextStyle(color: AppColors.mut, fontSize: 12)),
                  trailing: Wrap(
                    spacing: 6,
                    children: [
                      OutlinedButton(onPressed: _exportJson, child: const Text('导出', style: TextStyle(fontSize: 12))),
                      OutlinedButton(onPressed: _importJson, child: const Text('导入', style: TextStyle(fontSize: 12))),
                    ],
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(backgroundColor: Color(0x30FBBF24), child: Text('📥')),
                  title: const Text('导入 CSV'),
                  trailing: OutlinedButton(onPressed: _importCsv, child: const Text('导入', style: TextStyle(fontSize: 12))),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(backgroundColor: Color(0x3058B98C), child: Text('📤')),
                  title: const Text('导出 CSV 数据'),
                  subtitle: Text('${s.entries.length} 笔', style: const TextStyle(color: AppColors.mut, fontSize: 12)),
                  trailing: OutlinedButton(onPressed: _exportCsv, child: const Text('导出', style: TextStyle(fontSize: 12))),
                ),
              ],
            ),
          ),
        ),
    ]);
  }
}
