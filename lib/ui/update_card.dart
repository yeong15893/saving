import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

const kBuild = int.fromEnvironment('BUILD_NUMBER');
const _api = 'https://api.github.com/repos/yeong15893/saving/releases/latest';

class UpdateCard extends StatefulWidget {
  const UpdateCard({super.key});
  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  bool _busy = false;
  String _msg = '当前版本：$kBuild';

  Future<void> _update() async {
    setState(() {
      _busy = true;
      _msg = '正在检查…';
    });
    try {
      final r = await http.get(Uri.parse(_api));
      if (r.statusCode != 200) throw Exception('查不到新版本（${r.statusCode}）');
      final j = jsonDecode(r.body) as Map;
      final latest = int.tryParse(j['tag_name'].toString().replaceFirst('build-', '')) ?? 0;
      if (latest <= kBuild) {
        setState(() => _msg = '已经是最新版（$kBuild）');
        return;
      }
      final ext = Platform.isAndroid ? '.apk' : '.zip';
      final asset = (j['assets'] as List).firstWhere((a) => a['name'].toString().endsWith(ext));
      setState(() => _msg = '正在下载版本 $latest…');
      final file = await http.get(Uri.parse(asset['browser_download_url'].toString()));
      if (file.statusCode != 200) throw Exception('下载失败（${file.statusCode}）');
      final tmp = await getTemporaryDirectory();
      final path = '${tmp.path}${Platform.pathSeparator}ledger_update$ext';
      await File(path).writeAsBytes(file.bodyBytes, flush: true);
      if (Platform.isAndroid) {
        final res = await OpenFilex.open(path);
        setState(() => _msg = res.type == ResultType.done ? '请在弹出的界面点“安装”' : '打不开安装包：${res.message}');
      } else {
        await _installWindows(path, tmp.path);
      }
    } catch (e) {
      if (mounted) setState(() => _msg = '更新失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // 等本程序关闭后解压覆盖，再重新打开
  Future<void> _installWindows(String zip, String tmp) async {
    String q(String v) => "'${v.replaceAll("'", "''")}'";
    final exe = Platform.resolvedExecutable;
    final script = File('$tmp\\ledger_update.ps1');
    await script.writeAsString('\uFEFF'
        'Wait-Process -Id $pid -ErrorAction SilentlyContinue\n'
        r'Get-Process smart_ledger -ErrorAction SilentlyContinue | Stop-Process -Force' '\n'
        r"$ErrorActionPreference = 'Stop'" '\n'
        'Start-Transcript -Path ${q('$tmp\\ledger_update.log')} -Force\n'
        r'$ok = $false' '\n'
        r'foreach ($i in 1..10) {' '\n'
        r'  Start-Sleep -Seconds 1' '\n'
        '  try { Expand-Archive -LiteralPath ${q(zip)} -DestinationPath ${q(File(exe).parent.path)} -Force; '
        r'$ok = $true; break } catch { $err = $_ | Out-String }' '\n'
        '}\n'
        r'if (-not $ok) { Add-Type -AssemblyName PresentationFramework; [System.Windows.MessageBox]::Show("更新失败：$err") }' '\n'
        'Start-Process -FilePath ${q(exe)}\n');
    // 直接 detached 启动 PowerShell 可能不会执行，改用 cmd 的 start 开新窗口
    await Process.start('cmd', ['/c', 'start', '', '/min', 'powershell', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script.path],
        mode: ProcessStartMode.detached);
    exit(0);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.system_update_alt),
        title: Text(_msg),
        trailing: ElevatedButton(onPressed: _busy ? null : _update, child: const Text('检查更新')),
      ),
    );
  }
}
