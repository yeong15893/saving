import 'package:flutter_test/flutter_test.dart';
import 'package:smart_ledger/models/ledger_models.dart';
import 'package:smart_ledger/services/crypto_service.dart';
import 'package:smart_ledger/services/webdav_service.dart';

void main() {
  test('evalExpression handles basic arithmetic and unicode operators', () {
    expect(evalExpression('10+5.5'), 15.5);
    expect(evalExpression('7/3'), 2.33);
    expect(evalExpression('2×(3+4)'), 14.0);
    expect(evalExpression('15÷2'), 7.5);
    expect(evalExpression('invalid'), isNull);
    expect(evalExpression(''), isNull);
  });

  test('LedgerState merge respects timestamps and tombstones', () {
    final a = LedgerState(entries: [
      LedgerEntry(id: 'e1', ts: 100, u: 100, d: '2026-12-01', c: '食物', n: '旧午饭', t: 'out', a: 'cash', m: 10),
      LedgerEntry(id: 'e2', ts: 100, u: 100, d: '2026-12-01', c: '交通', n: '巴士', t: 'out', a: 'cash', m: 3),
    ]);
    final remote = {
      'entries': [
        {'id': 'e1', 'ts': 100, 'u': 200, 'd': '2026-12-01', 'c': '食物', 'n': '新午饭', 't': 'out', 'a': 'cash', 'm': 12.5},
        {'id': 'e3', 'ts': 150, 'u': 150, 'd': '2026-12-02', 'c': '娱乐', 'n': '电影', 't': 'out', 'a': 'bank', 'm': 20},
      ],
      'del': {'e2': 250},
    };
    a.mergeFrom(remote);
    expect(a.entries.map((e) => e.id).toSet(), {'e1', 'e3'});
    expect(a.entries.firstWhere((e) => e.id == 'e1').n, '新午饭');
    expect(a.entries.firstWhere((e) => e.id == 'e1').m, 12.5);
  });

  test('CSV export and parse roundtrip', () {
    final s = LedgerState(entries: [
      LedgerEntry(id: 'e1', ts: 1, u: 1, d: '2026-12-25', c: '食物', n: '饭, 蛋', t: 'out', a: 'cash', m: 8.5, k: '加辣'),
    ]);
    final rows = LedgerState.parseCsv(s.toCsv());
    expect(rows.length, 2);
    expect(rows[0][0], '日期');
    expect(rows[1][5], '饭, 蛋');
    expect(rows[1][6], '加辣');
  });

  test('WebDavConfig SLCFG1 encode/decode', () {
    final cfg = WebDavConfig(url: 'https://dav.jianguoyun.com/dav/smart-ledger', user: 'a@b.com', pass: 'secret');
    final noPw = WebDavConfig.decodeConfigString(cfg.encodeConfigString(includePass: false));
    expect(noPw['url'], 'https://dav.jianguoyun.com/dav/smart-ledger/');
    expect(noPw.containsKey('pass'), isFalse);
    final withPw = WebDavConfig.decodeConfigString(cfg.encodeConfigString(includePass: true));
    expect(withPw['pass'], 'secret');
  });

  test('CryptoService encrypt/decrypt roundtrip and wrong password failure', () async {
    final payload = {
      'v': 2,
      'entries': [
        {'id': 'e1', 'n': '椰浆饭', 'm': 12.5},
      ],
    };
    final env = await CryptoService.encryptPayload(payload, 'Pass!1234');
    expect(env['format'], CryptoService.kEnvelopeFormat);
    final dec = await CryptoService.decryptEnvelope(env, 'Pass!1234');
    expect(dec['entries'][0]['n'], '椰浆饭');
    expect(
      () => CryptoService.decryptEnvelope(env, 'Wrong!999'),
      throwsA(isA<Exception>()),
    );
  });
}
