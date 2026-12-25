import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/ledger_models.dart';
import 'crypto_service.dart';
import 'webdav_service.dart';

class AccountInfo {
  final String id;
  final String username;
  String displayName;
  String salt;
  String verifier;
  final int createdAt;
  int lastLoginAt;

  AccountInfo({
    required this.id,
    required this.username,
    required this.displayName,
    required this.salt,
    required this.verifier,
    required this.createdAt,
    required this.lastLoginAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'displayName': displayName,
        'salt': salt,
        'verifier': verifier,
        'createdAt': createdAt,
        'lastLoginAt': lastLoginAt,
      };

  factory AccountInfo.fromJson(Map<String, dynamic> j) => AccountInfo(
        id: j['id'].toString(),
        username: j['username'].toString(),
        displayName: (j['displayName'] ?? j['username']).toString(),
        salt: j['salt'].toString(),
        verifier: j['verifier'].toString(),
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
        lastLoginAt: (j['lastLoginAt'] as num?)?.toInt() ?? 0,
      );
}

class AuthResult {
  final AccountInfo account;
  final String password;
  final Map<String, dynamic>? restoredPayload;
  AuthResult(this.account, this.password, {this.restoredPayload});
}

class AuthStorage {
  static const String _regKey = 'ledger_accounts_v1';
  static const String _lastKey = 'ledger_last_user_v1';

  static Future<Directory> _baseDir() async {
    final doc = await getApplicationDocumentsDirectory();
    final dir = Directory('${doc.path}${Platform.pathSeparator}smart_ledger_data');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<File> _dataFile(String accountId) async {
    final dir = await _baseDir();
    return File('${dir.path}${Platform.pathSeparator}ledger_$accountId.json');
  }

  static Future<File> _wdFile(String accountId) async {
    final dir = await _baseDir();
    return File('${dir.path}${Platform.pathSeparator}webdav_$accountId.json');
  }

  static Future<List<AccountInfo>> loadAccounts() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_regKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => AccountInfo.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveAccounts(List<AccountInfo> list) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_regKey, jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  static Future<String> getLastUsername() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getString(_lastKey) ?? '';
  }

  static Future<void> setLastUsername(String u) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_lastKey, u.trim().toLowerCase());
  }

  static const String _rememberKey = 'ledger_remember_v1';

  /// 记住密码：只在用户勾选时保存在本机。
  static Future<void> remember(String username, String password) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setStringList(_rememberKey, [username, password]);
  }

  static Future<void> forget() async {
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_rememberKey);
  }

  static Future<List<String>?> remembered() async {
    final sp = await SharedPreferences.getInstance();
    final v = sp.getStringList(_rememberKey);
    return v != null && v.length == 2 ? v : null;
  }

  static Future<LedgerState> loadLedger(String accountId) async {
    final f = await _dataFile(accountId);
    if (!await f.exists()) return LedgerState();
    try {
      final raw = await f.readAsString();
      return LedgerState.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return LedgerState();
    }
  }

  static Future<void> saveLedger(String accountId, LedgerState state) async {
    final f = await _dataFile(accountId);
    await f.writeAsString(jsonEncode(state.toPayload(includeTrash: true)), flush: true);
  }

  static Future<WebDavConfig> loadWdConfig(String accountId) async {
    final f = await _wdFile(accountId);
    if (!await f.exists()) return WebDavConfig();
    try {
      final raw = await f.readAsString();
      return WebDavConfig.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return WebDavConfig();
    }
  }

  static Future<void> saveWdConfig(String accountId, WebDavConfig cfg) async {
    final f = await _wdFile(accountId);
    await f.writeAsString(jsonEncode(cfg.toJson()), flush: true);
  }

  static Future<AuthResult> register({
    required String username,
    required String password,
    String displayName = '',
    WebDavConfig? wdConfig,
  }) async {
    final u = username.trim().toLowerCase();
    if (u.length < 2) throw Exception('用户名至少需要 2 个字符');
    if (!RegExp(r'^[a-zA-Z0-9._\-@]+$').hasMatch(u)) {
      throw Exception('用户名仅支持字母、数字、点、下划线、短横线或 @');
    }
    if (password.length < 6) throw Exception('密码至少需要 6 位');

    final list = await loadAccounts();
    final id = CryptoService.accountIdFor(u);
    if (list.any((a) => a.id == id)) {
      throw Exception('本机已存在该账号，请直接切换到“登录”');
    }

    final salt = base64Encode(CryptoService.randomBytes(16));
    final verifier = await CryptoService.hashVerifier(password, salt);
    final now = DateTime.now().millisecondsSinceEpoch;
    final acct = AccountInfo(
      id: id,
      username: u,
      displayName: displayName.trim().isNotEmpty ? displayName.trim() : username.trim(),
      salt: salt,
      verifier: verifier,
      createdAt: now,
      lastLoginAt: now,
    );

    Map<String, dynamic>? restored;
    if (wdConfig != null && wdConfig.isConfigured) {
      wdConfig.url = WebDavService.normalizeDirUrl(wdConfig.url);
      await saveWdConfig(id, wdConfig);
      try {
        final remote = await WebDavService.download(wdConfig, id);
        if (remote != null) {
          restored = remote['format'] == CryptoService.kEnvelopeFormat
              ? await CryptoService.decryptEnvelope(remote, password)
              : remote;
        }
      } catch (_) {}
    }

    list.add(acct);
    await saveAccounts(list);
    await setLastUsername(u);
    return AuthResult(acct, password, restoredPayload: restored);
  }

  static Future<AuthResult> login({
    required String username,
    required String password,
    WebDavConfig? wdConfig,
  }) async {
    final u = username.trim().toLowerCase();
    if (u.isEmpty) throw Exception('请输入用户名');
    if (password.isEmpty) throw Exception('请输入密码');

    final list = await loadAccounts();
    final id = CryptoService.accountIdFor(u);
    final idx = list.indexWhere((a) => a.id == id);

    if (idx >= 0) {
      final acct = list[idx];
      final check = await CryptoService.hashVerifier(password, acct.salt);
      if (check != acct.verifier) throw Exception('密码错误，请重试');
      acct.lastLoginAt = DateTime.now().millisecondsSinceEpoch;
      await saveAccounts(list);
      await setLastUsername(u);
      if (wdConfig != null && wdConfig.isConfigured) {
        final cur = await loadWdConfig(id);
        cur
          ..url = WebDavService.normalizeDirUrl(wdConfig.url)
          ..user = wdConfig.user
          ..pass = wdConfig.pass;
        await saveWdConfig(id, cur);
      }
      return AuthResult(acct, password);
    }

    // Try recovering from WebDAV on a fresh device
    if (wdConfig != null && wdConfig.isConfigured) {
      wdConfig.url = WebDavService.normalizeDirUrl(wdConfig.url);
      Map<String, dynamic>? remote;
      try {
        remote = await WebDavService.download(wdConfig, id);
      } catch (e) {
        throw Exception(WebDavService.diagnoseError(e));
      }
      if (remote == null) {
        throw Exception('云端未找到账号「$u」的备份文件。如果是新账号，请切换到“注册新账号”。');
      }
      Map<String, dynamic> restored;
      try {
        restored = remote['format'] == CryptoService.kEnvelopeFormat
            ? await CryptoService.decryptEnvelope(remote, password)
            : remote;
      } catch (e) {
        throw Exception(WebDavService.diagnoseError(e));
      }

      final salt = base64Encode(CryptoService.randomBytes(16));
      final verifier = await CryptoService.hashVerifier(password, salt);
      final now = DateTime.now().millisecondsSinceEpoch;
      final newAcct = AccountInfo(
        id: id,
        username: u,
        displayName: (restored['wm'] ?? '').toString().isNotEmpty ? restored['wm'].toString() : u,
        salt: salt,
        verifier: verifier,
        createdAt: now,
        lastLoginAt: now,
      );
      list.add(newAcct);
      await saveAccounts(list);
      wdConfig
        ..last = now
        ..dirty = false;
      await saveWdConfig(id, wdConfig);
      await setLastUsername(u);
      return AuthResult(newAcct, password, restoredPayload: restored);
    }

    throw Exception('本机未找到账号「$u」。若在新设备首次登录，请展开下方“连接 WebDAV 恢复云端账本”；否则请切换到“注册新账号”。');
  }

  static Future<AccountInfo> changePassword(String id, String oldPw, String newPw) async {
    if (newPw.length < 6) throw Exception('新密码至少需要 6 位');
    final list = await loadAccounts();
    final acct = list.firstWhere((a) => a.id == id);
    final check = await CryptoService.hashVerifier(oldPw, acct.salt);
    if (check != acct.verifier) throw Exception('当前密码错误');
    acct.salt = base64Encode(CryptoService.randomBytes(16));
    acct.verifier = await CryptoService.hashVerifier(newPw, acct.salt);
    await saveAccounts(list);
    return acct;
  }

  static Future<AccountInfo> renameAccount(String id, String newName) async {
    final list = await loadAccounts();
    final acct = list.firstWhere((a) => a.id == id);
    acct.displayName = newName.trim().isNotEmpty ? newName.trim() : acct.username;
    await saveAccounts(list);
    return acct;
  }

  static Future<void> deleteLocalAccount(String id) async {
    final list = (await loadAccounts()).where((a) => a.id != id).toList();
    await saveAccounts(list);
    final df = await _dataFile(id);
    if (await df.exists()) await df.delete();
    final wf = await _wdFile(id);
    if (await wf.exists()) await wf.delete();
  }
}
