import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import '../services/auth_storage.dart';
import '../services/webdav_service.dart';
import '../state/ledger_controller.dart';
import '../ui/theme.dart';

class AuthScreen extends StatefulWidget {
  final LedgerController ctrl;
  const AuthScreen({super.key, required this.ctrl});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isReg = false;
  bool _busy = false;
  bool _remember = false;
  String _msg = '';
  bool _msgErr = false;
  List<AccountInfo> _localAccounts = [];

  final _userCtrl = TextEditingController();
  final _nickCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _pass2Ctrl = TextEditingController();
  final _cfgCtrl = TextEditingController();
  final _wdUrlCtrl = TextEditingController();
  final _wdUserCtrl = TextEditingController();
  final _wdPassCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadLocal();
  }

  Future<void> _loadLocal() async {
    final accts = await AuthStorage.loadAccounts();
    final last = await AuthStorage.getLastUsername();
    if (!mounted) return;
    setState(() {
      _localAccounts = accts;
      if (accts.isNotEmpty) {
        _isReg = false;
        _userCtrl.text = last.isNotEmpty ? last : accts.first.username;
      } else {
        _isReg = true;
      }
    });
    final saved = await AuthStorage.remembered();
    if (saved == null || !mounted || !accts.any((a) => a.username == saved[0])) return;
    _userCtrl.text = saved[0];
    _passCtrl.text = saved[1];
    setState(() => _remember = true);
    await _submit();
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _nickCtrl.dispose();
    _passCtrl.dispose();
    _pass2Ctrl.dispose();
    _cfgCtrl.dispose();
    _wdUrlCtrl.dispose();
    _wdUserCtrl.dispose();
    _wdPassCtrl.dispose();
    super.dispose();
  }

  void _parseConfig() {
    try {
      final obj = WebDavConfig.decodeConfigString(_cfgCtrl.text);
      _wdUrlCtrl.text = (obj['url'] ?? '').toString();
      _wdUserCtrl.text = (obj['user'] ?? '').toString();
      if ((obj['pass'] ?? '').toString().isNotEmpty) {
        _wdPassCtrl.text = obj['pass'].toString();
      }
      setState(() {
        _msgErr = false;
        _msg = (obj['pass'] ?? '').toString().isNotEmpty
            ? '配置串解析成功！请填写用户名和登录密码后点登录。'
            : '配置串解析成功！请再补全 WebDAV 应用密码。';
      });
    } catch (e) {
      setState(() {
        _msgErr = true;
        _msg = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _submit() async {
    final u = _userCtrl.text.trim();
    final p = _passCtrl.text;
    WebDavConfig? wdCfg;
    if (_wdUrlCtrl.text.trim().isNotEmpty &&
        _wdUserCtrl.text.trim().isNotEmpty &&
        _wdPassCtrl.text.isNotEmpty) {
      wdCfg = WebDavConfig(
        url: _wdUrlCtrl.text.trim(),
        user: _wdUserCtrl.text.trim(),
        pass: _wdPassCtrl.text,
        enc: true,
        auto: true,
      );
    }

    setState(() {
      _busy = true;
      _msgErr = false;
      _msg = '正在验证…';
    });
    try {
      AuthResult res;
      if (_isReg) {
        if (p != _pass2Ctrl.text) throw Exception('两次输入的密码不一致');
        res = await AuthStorage.register(
          username: u,
          password: p,
          displayName: _nickCtrl.text.trim(),
          wdConfig: wdCfg,
        );
      } else {
        res = await AuthStorage.login(
          username: u,
          password: p,
          wdConfig: wdCfg,
        );
      }
      if (_remember) {
        await AuthStorage.remember(res.account.username, p);
      } else {
        await AuthStorage.forget();
      }
      await widget.ctrl.enterAccount(res);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _msgErr = true;
        _msg = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.6, -0.7),
            radius: 1.2,
            colors: [Color(0x2858B98C), AppColors.bg],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.asset('assets/icon.png', width: 54, height: 54),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('我的智能记账本',
                                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.fg)),
                              SizedBox(height: 3),
                              Text('原生多端 · 多账号隔离 · 端到端加密',
                                  style: TextStyle(fontSize: 12, color: AppColors.mut)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                        side: BorderSide(color: AppColors.acc.withOpacity(0.28)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: _ModeTab(
                                    label: '登录',
                                    active: !_isReg,
                                    onTap: () => setState(() {
                                      _isReg = false;
                                      _msg = '';
                                    }),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _ModeTab(
                                    label: '注册新账号',
                                    active: _isReg,
                                    onTap: () => setState(() {
                                      _isReg = true;
                                      _msg = '';
                                    }),
                                  ),
                                ),
                              ],
                            ),
                            if (_localAccounts.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              const Text('本机已有账号', style: TextStyle(fontSize: 12, color: AppColors.mut)),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: _localAccounts.map((a) {
                                  final selected = _userCtrl.text.trim().toLowerCase() == a.username;
                                  return ChoiceChip(
                                    label: Text('👤 ${a.displayName}'),
                                    selected: selected,
                                    onSelected: (_) => setState(() {
                                      _userCtrl.text = a.username;
                                      _isReg = false;
                                      _msg = '';
                                    }),
                                  );
                                }).toList(),
                              ),
                            ],
                            const SizedBox(height: 14),
                            TextField(
                              controller: _userCtrl,
                              decoration: InputDecoration(
                                labelText: tr('账号（用户名）'),
                                hintText: tr('例如：alice 或 my_ledger'),
                              ),
                            ),
                            if (_isReg) ...[
                              const SizedBox(height: 10),
                              TextField(
                                controller: _nickCtrl,
                                decoration: InputDecoration(
                                  labelText: tr('昵称 / 显示名（选填）'),
                                  hintText: tr('例如：我的账本'),
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            TextField(
                              controller: _passCtrl,
                              obscureText: true,
                              decoration: InputDecoration(
                                labelText: tr('密码（同时作为云端加密密钥）'),
                                hintText: tr('至少 6 位'),
                              ),
                              onSubmitted: (_) {
                                if (!_isReg && !_busy) _submit();
                              },
                            ),
                            if (_isReg) ...[
                              const SizedBox(height: 10),
                              TextField(
                                controller: _pass2Ctrl,
                                obscureText: true,
                                decoration: InputDecoration(
                                  labelText: tr('确认密码'),
                                  hintText: tr('再输入一次密码'),
                                ),
                                onSubmitted: (_) {
                                  if (!_busy) _submit();
                                },
                              ),
                            ],
                            const SizedBox(height: 10),
                            Theme(
                              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                              child: ExpansionTile(
                                tilePadding: EdgeInsets.zero,
                                title: const Text(
                                  '☁️ 在新设备上？连接 WebDAV 恢复云端账本',
                                  style: TextStyle(color: AppColors.acc, fontSize: 13),
                                ),
                                children: [
                                  const Text(
                                    '原生软件直连 WebDAV（无跨域限制）。填写与另一台设备相同的网盘参数后直接登录，即可拉取并解密你的账本。',
                                    style: TextStyle(color: AppColors.mut, fontSize: 12, height: 1.5),
                                  ),
                                  const SizedBox(height: 8),
                                  TextField(
                                    controller: _cfgCtrl,
                                    decoration: InputDecoration(
                                      labelText: tr('同步配置串（选填，SLCFG1: 开头）'),
                                    ),
                                  ),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton(
                                      onPressed: _parseConfig,
                                      child: const Text('解析配置串'),
                                    ),
                                  ),
                                  TextField(
                                    controller: _wdUrlCtrl,
                                    decoration: InputDecoration(
                                      labelText: tr('WebDAV 目录地址'),
                                      hintText: 'https://dav.jianguoyun.com/dav/smart-ledger/',
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _wdUserCtrl,
                                          decoration: InputDecoration(labelText: tr('WebDAV 账号')),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: TextField(
                                          controller: _wdPassCtrl,
                                          obscureText: true,
                                          decoration: InputDecoration(labelText: tr('应用密码')),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                ],
                              ),
                            ),
                            if (_msg.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                _msg,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _msgErr ? AppColors.expense : AppColors.income,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            CheckboxListTile(
                              value: _remember,
                              onChanged: (v) => setState(() => _remember = v ?? false),
                              title: const Text('记住密码，下次自动登录', style: TextStyle(fontSize: 13)),
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                            ),
                            ElevatedButton(
                              onPressed: _busy ? null : _submit,
                              child: Text(_busy ? '处理中…' : (_isReg ? '注册并开始记账' : '登录并打开账本')),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      '🔒 PBKDF2-SHA256 + AES-256-GCM 端到端加密\n请牢记密码——忘记密码将无法解密云端备份文件。',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.mut, fontSize: 12, height: 1.6),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _ModeTab({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: active ? AppColors.accSoft : Colors.transparent,
          border: Border.all(color: active ? AppColors.acc : AppColors.line),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: active ? const Color(0xFF8FDCB3) : AppColors.mut,
          ),
        ),
      ),
    );
  }
}
