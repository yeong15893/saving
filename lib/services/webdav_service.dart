import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'crypto_service.dart';

class WebDavConfig {
  String url;
  String user;
  String pass;
  bool enc;
  bool auto;
  int last;
  bool dirty;
  int ver;

  WebDavConfig({
    this.url = '',
    this.user = '',
    this.pass = '',
    this.enc = true,
    this.auto = true,
    this.last = 0,
    this.dirty = false,
    this.ver = 0,
  });

  bool get isConfigured => url.trim().isNotEmpty && user.trim().isNotEmpty && pass.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'url': url,
        'user': user,
        'pass': pass,
        'enc': enc,
        'auto': auto,
        'last': last,
        'dirty': dirty,
        'ver': ver,
      };

  factory WebDavConfig.fromJson(Map<String, dynamic> j) => WebDavConfig(
        url: (j['url'] ?? '').toString(),
        user: (j['user'] ?? '').toString(),
        pass: (j['pass'] ?? '').toString(),
        enc: j['enc'] != false,
        auto: j['auto'] != false,
        last: (j['last'] as num?)?.toInt() ?? 0,
        dirty: j['dirty'] == true,
        ver: (j['ver'] as num?)?.toInt() ?? 0,
      );

  String encodeConfigString({required bool includePass}) {
    final map = <String, dynamic>{
      'v': 1,
      'type': 'smart-ledger-webdav',
      'url': WebDavService.normalizeDirUrl(url),
      'user': user.trim(),
      'enc': enc,
      'auto': auto,
    };
    if (includePass && pass.isNotEmpty) map['pass'] = pass;
    return 'SLCFG1:${base64Encode(utf8.encode(jsonEncode(map)))}';
  }

  static Map<String, dynamic> decodeConfigString(String raw) {
    final s = raw.trim();
    if (!s.startsWith('SLCFG1:')) {
      throw Exception('配置串格式不正确（应以 SLCFG1: 开头）');
    }
    final jsonStr = utf8.decode(base64Decode(s.substring(7)));
    final obj = Map<String, dynamic>.from(jsonDecode(jsonStr) as Map);
    if (obj['type'] != 'smart-ledger-webdav' || (obj['url'] ?? '').toString().isEmpty) {
      throw Exception('配置串内容无效');
    }
    return obj;
  }
}

class WebDavTestResult {
  final bool ok;
  final String message;
  WebDavTestResult(this.ok, this.message);
}

/// Native HTTP WebDAV client (works directly with Nutstore/坚果云, Alist, Nextcloud — ZERO CORS limits!).
class WebDavService {
  static const Map<String, String> presets = {
    '坚果云': 'https://dav.jianguoyun.com/dav/smart-ledger/',
    'Alist / OpenList': 'https://your-alist.example.com/dav/smart-ledger/',
    'Nextcloud': 'https://your-nextcloud.example.com/remote.php/dav/files/USER/smart-ledger/',
    '自定义': '',
  };

  static String normalizeDirUrl(String raw) {
    var u = raw.trim();
    if (u.isEmpty) return '';
    if (!u.startsWith('http://') && !u.startsWith('https://')) u = 'https://$u';
    if (!u.endsWith('/')) u = '$u/';
    return u;
  }

  static Map<String, String> _authHeaders(WebDavConfig cfg, [Map<String, String>? extra]) {
    final token = base64Encode(utf8.encode('${cfg.user}:${cfg.pass}'));
    final h = <String, String>{'Authorization': 'Basic $token'};
    if (extra != null) h.addAll(extra);
    return h;
  }

  static String diagnoseError(Object err) {
    final msg = err.toString().replaceFirst('Exception: ', '');
    if (msg == 'DECRYPT_FAIL') {
      return '云端文件解密失败：登录密码与创建该云端备份时的密码不一致。';
    }
    if (msg == 'HTTP_401') {
      return '认证失败（401）：账号或应用密码不正确（坚果云请使用“应用专用密码”，不是登录密码）。';
    }
    if (msg == 'HTTP_403') {
      return '没有权限访问该目录（403）：请检查目录路径或读写权限。';
    }
    if (msg == 'HTTP_404') {
      return '云端目录不存在（404）：请检查 WebDAV 地址是否正确。';
    }
    if (msg == 'HTTP_409' || msg == 'HTTP_405') {
      return '目录路径异常（$msg）：请确认父级目录已存在。';
    }
    if (msg.startsWith('HTTP_')) {
      return '服务器返回错误：HTTP ${msg.substring(5)}';
    }
    if (msg == 'NO_CFG') {
      return '请先填写 WebDAV 地址、账号和应用密码。';
    }
    if (err is SocketException) {
      return '网络连接失败：请检查网络或服务器地址。';
    }
    return '同步失败：$msg';
  }

  static Future<http.Response> _send(
    String method,
    Uri uri,
    Map<String, String> headers, {
    String? body,
  }) async {
    final req = http.Request(method, uri);
    req.headers.addAll(headers);
    if (body != null) req.body = body;
    final streamed = await req.send().timeout(const Duration(seconds: 20));
    return http.Response.fromStream(streamed);
  }

  static Future<int> ensureDir(WebDavConfig cfg) async {
    final dirUrl = normalizeDirUrl(cfg.url);
    if (dirUrl.isEmpty) throw Exception('NO_CFG');
    final resp = await _send('MKCOL', Uri.parse(dirUrl), _authHeaders(cfg));
    return resp.statusCode;
  }

  static Future<WebDavTestResult> testConnection(WebDavConfig cfg) async {
    final dirUrl = normalizeDirUrl(cfg.url);
    if (dirUrl.isEmpty || cfg.user.trim().isEmpty || cfg.pass.isEmpty) {
      return WebDavTestResult(false, diagnoseError(Exception('NO_CFG')));
    }
    try {
      final resp = await _send(
        'PROPFIND',
        Uri.parse(dirUrl),
        _authHeaders(cfg, {'Depth': '0'}),
      );
      if (resp.statusCode == 401) throw Exception('HTTP_401');
      if (resp.statusCode == 403) throw Exception('HTTP_403');
      if (resp.statusCode == 404) {
        final mk = await ensureDir(cfg);
        if (mk == 200 || mk == 201 || mk == 204 || mk == 405) {
          return WebDavTestResult(true, '连接成功！已自动创建同步目录（原生直连，无跨域限制）。');
        }
        throw Exception('HTTP_$mk');
      }
      if (resp.statusCode == 405) {
        final gr = await _send('GET', Uri.parse(dirUrl), _authHeaders(cfg));
        if (gr.statusCode == 401) throw Exception('HTTP_401');
        if (gr.statusCode == 403) throw Exception('HTTP_403');
        return WebDavTestResult(true, '连接成功！WebDAV 目录可正常访问。');
      }
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        return WebDavTestResult(true, '连接成功！原生直连 WebDAV 读写通道正常。');
      }
      throw Exception('HTTP_${resp.statusCode}');
    } catch (e) {
      return WebDavTestResult(false, diagnoseError(e));
    }
  }

  // 坚果云偶尔会中途断开连接，自动再试两次
  static Future<http.Response> _sendRetry(String method, Uri uri, Map<String, String> headers, {String? body}) async {
    for (var i = 0;; i++) {
      try {
        return await _send(method, uri, headers, body: body);
      } catch (_) {
        if (i >= 2) rethrow;
        await Future<void>.delayed(Duration(seconds: 2 * (i + 1)));
      }
    }
  }

  static Future<Map<String, dynamic>?> download(WebDavConfig cfg, String accountId) async {
    final dirUrl = normalizeDirUrl(cfg.url);
    if (dirUrl.isEmpty || cfg.user.trim().isEmpty || cfg.pass.isEmpty) throw Exception('NO_CFG');
    final fileUrl = '$dirUrl${CryptoService.cloudFileNameFor(accountId)}';
    final resp = await _sendRetry('GET', Uri.parse(fileUrl), _authHeaders(cfg));
    if (resp.statusCode == 404) return null;
    if (resp.statusCode == 401) throw Exception('HTTP_401');
    if (resp.statusCode == 403) throw Exception('HTTP_403');
    if (resp.statusCode < 200 || resp.statusCode >= 300) throw Exception('HTTP_${resp.statusCode}');
    final text = utf8.decode(resp.bodyBytes).trim();
    if (text.isEmpty) return null;
    return Map<String, dynamic>.from(jsonDecode(text) as Map);
  }

  static Future<void> upload(
    WebDavConfig cfg,
    String accountId,
    Map<String, dynamic> payloadObj,
    String password,
  ) async {
    final dirUrl = normalizeDirUrl(cfg.url);
    if (dirUrl.isEmpty || cfg.user.trim().isEmpty || cfg.pass.isEmpty) throw Exception('NO_CFG');
    final data = cfg.enc ? await CryptoService.encryptPayload(payloadObj, password) : payloadObj;
    final body = jsonEncode(data);
    final fileUrl = '$dirUrl${CryptoService.cloudFileNameFor(accountId)}';
    final headers = _authHeaders(cfg, {'Content-Type': 'application/json; charset=UTF-8'});
    var resp = await _sendRetry('PUT', Uri.parse(fileUrl), headers, body: body);
    if (resp.statusCode == 404 || resp.statusCode == 409) {
      await ensureDir(cfg);
      resp = await _sendRetry('PUT', Uri.parse(fileUrl), headers, body: body);
    }
    if (resp.statusCode == 401) throw Exception('HTTP_401');
    if (resp.statusCode == 403) throw Exception('HTTP_403');
    if (resp.statusCode < 200 || resp.statusCode >= 300) throw Exception('HTTP_${resp.statusCode}');
  }
}
