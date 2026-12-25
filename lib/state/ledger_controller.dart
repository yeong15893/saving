import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/ledger_models.dart';
import '../services/auth_storage.dart';
import '../services/crypto_service.dart';
import '../services/webdav_service.dart';

class LedgerController extends ChangeNotifier {
  AccountInfo? account;
  String password = '';
  LedgerState state = LedgerState();
  WebDavConfig wd = WebDavConfig();

  bool hideBalance = true;
  bool wdSyncing = false;
  String wdStatus = ''; // '', 'ok', 'err'
  String wdMessage = '';

  Timer? _syncTimer;

  bool get isLoggedIn => account != null;
  String get cur => state.currency.isEmpty ? 'RM' : state.currency;

  Future<void> enterAccount(AuthResult res) async {
    account = res.account;
    password = res.password;
    hideBalance = true;
    wdStatus = '';
    wdMessage = '';
    state = await AuthStorage.loadLedger(res.account.id);
    wd = await AuthStorage.loadWdConfig(res.account.id);
    if (res.restoredPayload != null) {
      state.mergeFrom(res.restoredPayload!);
      await AuthStorage.saveLedger(res.account.id, state);
    }
    notifyListeners();
    if (wd.isConfigured && wd.auto) {
      unawaited(syncNow(manual: false));
    }
  }

  void logout() {
    unawaited(AuthStorage.forget()); // 手动退出后不再自动登录
    _syncTimer?.cancel();
    account = null;
    password = '';
    state = LedgerState();
    wd = WebDavConfig();
    wdSyncing = false;
    wdStatus = '';
    wdMessage = '';
    notifyListeners();
  }

  void toggleHide() {
    hideBalance = !hideBalance;
    notifyListeners();
  }

  Future<void> commit({bool triggerSync = true}) async {
    if (account == null) return;
    await AuthStorage.saveLedger(account!.id, state);
    if (triggerSync) {
      wd.dirty = true;
      wd.ver++;
      await AuthStorage.saveWdConfig(account!.id, wd);
      _scheduleSync();
    }
    notifyListeners();
  }

  void _scheduleSync() {
    if (!wd.isConfigured || !wd.auto) return;
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(seconds: 2), () {
      if (account != null) unawaited(syncNow(manual: false));
    });
  }

  Future<void> saveWebDavConfig(WebDavConfig next, {bool testFirst = true}) async {
    wd = next;
    wd.url = WebDavService.normalizeDirUrl(wd.url);
    if (account != null) await AuthStorage.saveWdConfig(account!.id, wd);
    if (!testFirst) {
      notifyListeners();
      return;
    }
    wdStatus = '';
    wdMessage = '正在测试 WebDAV 连接…';
    notifyListeners();
    final res = await WebDavService.testConnection(wd);
    wdStatus = res.ok ? 'ok' : 'err';
    wdMessage = res.message;
    notifyListeners();
    if (res.ok) {
      await syncNow(manual: false);
    }
  }

  Future<void> disconnectWebDav() async {
    _syncTimer?.cancel();
    wd = WebDavConfig();
    if (account != null) await AuthStorage.saveWdConfig(account!.id, wd);
    wdStatus = '';
    wdMessage = '已断开 WebDAV 同步（网盘里的文件不会被删除）。';
    notifyListeners();
  }

  Future<bool> syncNow({required bool manual}) async {
    if (account == null || wdSyncing) return false;
    if (!wd.isConfigured) {
      wdStatus = '';
      wdMessage = '请先填写 WebDAV 地址、账号和应用密码。';
      notifyListeners();
      return false;
    }
    wdSyncing = true;
    wdStatus = '';
    wdMessage = '正在直连 WebDAV 同步…';
    notifyListeners();
    var ver0 = wd.ver;
    try {
      final remoteRaw = await WebDavService.download(wd, account!.id);
      if (remoteRaw == null) {
        await WebDavService.upload(wd, account!.id, state.toPayload(), password);
        wdMessage = '已创建云端加密备份，共 ${state.entries.length} 笔记录。';
      } else {
        final wasEnc = remoteRaw['format'] == CryptoService.kEnvelopeFormat;
        final remotePayload = wasEnc
            ? await CryptoService.decryptEnvelope(remoteRaw, password)
            : remoteRaw;
        final n0 = state.entries.length;
        state.mergeFrom(remotePayload);
        await AuthStorage.saveLedger(account!.id, state);
        ver0 = wd.ver;
        if (wd.dirty || state.isAheadOf(remotePayload) || wd.enc != wasEnc) {
          await WebDavService.upload(wd, account!.id, state.toPayload(), password);
        }
        final diff = state.entries.length - n0;
        wdMessage = '同步成功${diff > 0 ? '（合并新增 $diff 笔）' : ''}${wd.enc ? ' · 已端到端加密' : ''}';
      }
      wd.last = DateTime.now().millisecondsSinceEpoch;
      if (wd.ver == ver0) wd.dirty = false;
      await AuthStorage.saveWdConfig(account!.id, wd);
      wdStatus = 'ok';
      return true;
    } catch (e) {
      wdStatus = 'err';
      wdMessage = WebDavService.diagnoseError(e);
      return false;
    } finally {
      wdSyncing = false;
      notifyListeners();
    }
  }

  // Trash helper
  String pushTrash(List<LedgerEntry> items, {LoanItem? loan}) {
    final tid = 't${genUid()}';
    state.trash = [
      TrashItem(id: tid, at: DateTime.now().millisecondsSinceEpoch, items: items, loan: loan),
      ...state.validTrash,
    ].take(100).toList();
    return tid;
  }

  Future<void> restoreTrash(String tid) async {
    final matches = state.validTrash.where((x) => x.id == tid).toList();
    if (matches.isEmpty) return;
    final t = matches.first;
    final now = DateTime.now().millisecondsSinceEpoch;
    final loanMap = <String, String>{};
    if (t.loan != null) {
      final nid = 'l${genUid()}';
      state.loans.add(LoanItem(id: nid, who: t.loan!.who, dir: t.loan!.dir, u: now));
      loanMap[t.loan!.id] = nid;
    }
    final ng = (t.items.length == 2 && (t.items.first.g ?? '').isNotEmpty) ? genUid() : null;
    for (var i = 0; i < t.items.length; i++) {
      final e = t.items[i];
      state.entries.add(e.copyWith(
        id: genUid(),
        ts: now + i,
        u: now,
        g: e.g != null ? ng : null,
        l: e.l != null ? (loanMap[e.l!] ?? e.l) : null,
      ));
    }
    state.trash = state.validTrash.where((x) => x.id != tid).toList();
    await commit();
  }

  Future<void> deleteEntries(List<LedgerEntry> targets) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final ids = targets.map((e) => e.id).toSet();
    for (final e in targets) {
      state.del[e.id] = now;
    }
    state.entries.removeWhere((e) => ids.contains(e.id));
    await commit();
  }

  Future<void> changePassword(String oldPw, String newPw) async {
    if (account == null) return;
    final upd = await AuthStorage.changePassword(account!.id, oldPw, newPw);
    account = upd;
    password = newPw;
    if (await AuthStorage.remembered() != null) await AuthStorage.remember(upd.username, newPw);
    if (wd.isConfigured) {
      wd.dirty = true;
      wd.ver++;
      await AuthStorage.saveWdConfig(account!.id, wd);
      unawaited(syncNow(manual: false));
    }
    notifyListeners();
  }

  Future<void> renameAccount(String newName) async {
    if (account == null) return;
    account = await AuthStorage.renameAccount(account!.id, newName);
    notifyListeners();
  }

  Future<void> deleteCurrentLocalAccount() async {
    if (account == null) return;
    final id = account!.id;
    logout();
    await AuthStorage.deleteLocalAccount(id);
  }
}
