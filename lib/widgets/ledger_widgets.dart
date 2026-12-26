import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart' hide Text;
import '../ui/i18n.dart';
import '../models/ledger_models.dart';
import '../ui/theme.dart';
import '../ui/background.dart';

/// Accounting-style double-underlined hero number.
class DoubleUnderlineText extends StatelessWidget {
  final String text;
  final double fontSize;
  const DoubleUnderlineText(this.text, {super.key, this.fontSize = 36});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(bottom: 7),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: themeAcc(context), width: 2),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.only(bottom: 3),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: themeAcc(context), width: 1.5),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: AppColors.fg,
            height: 1.15,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String text;
  const SectionHeader(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        text,
        style: const TextStyle(color: AppColors.mut, fontSize: 13, letterSpacing: 0.4),
      ),
    );
  }
}

class BarChartCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<double> values;
  final List<String> labels;
  final double height;

  const BarChartCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.values,
    required this.labels,
    this.height = 170,
  });

  @override
  Widget build(BuildContext context) {
    final mx = values.fold<double>(1, (a, b) => b > a ? b : a);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                Text(subtitle, style: const TextStyle(color: AppColors.mut, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List.generate(values.length, (i) {
                  final v = values[i];
                  final barH = v > 0 ? (v / mx * (height - 54)).clamp(8.0, height - 54) : 6.0;
                  return Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          v > 0 ? fmtCompact(v) : '0',
                          style: const TextStyle(color: AppColors.mut, fontSize: 10),
                          maxLines: 1,
                        ),
                        const SizedBox(height: 4),
                        Container(
                          width: 28,
                          height: barH,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            gradient: v > 0
                                ? const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [AppColors.barTop, AppColors.barBot],
                                  )
                                : null,
                            color: v > 0 ? null : AppColors.barBot.withOpacity(0.45),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          labels[i],
                          style: const TextStyle(color: AppColors.mut, fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Uint8List? decodeDataUrl(String raw) {
  if (raw.isEmpty) return null;
  final idx = raw.indexOf(',');
  final b64 = idx >= 0 ? raw.substring(idx + 1) : raw;
  try {
    return base64Decode(b64);
  } catch (_) {
    return null;
  }
}

Future<void> showQrViewerDialog(
  BuildContext context, {
  required String accountName,
  required String qrData,
  bool manage = false,
  VoidCallback? onChange,
  VoidCallback? onDelete,
}) async {
  final bytes = decodeDataUrl(qrData);
  if (bytes == null) return;
  await showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$accountName 收款码',
                style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 12),
            if (manage)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF256F52),
                        side: const BorderSide(color: Color(0x80256F52)),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        onChange?.call();
                      },
                      child: const Text('更换图片'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFC0392B),
                        side: const BorderSide(color: Color(0x80C0392B)),
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        onDelete?.call();
                      },
                      child: const Text('删除'),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('关闭'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<bool> confirmDialog(BuildContext context, String text, {String okText = '确定'}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(text, style: const TextStyle(height: 1.5)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(okText)),
      ],
    ),
  );
  return res == true;
}

Future<void> alertDialog(BuildContext context, String text, {String title = ''}) async {
  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: title.isEmpty ? null : Text(title),
      content: Text(text, style: const TextStyle(height: 1.5)),
      actions: [
        ElevatedButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了')),
      ],
    ),
  );
}

void showUndoSnack(BuildContext context, String msg, {VoidCallback? onUndo}) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Text(msg),
        action: onUndo == null ? null : SnackBarAction(label: '撤销', textColor: AppColors.acc, onPressed: onUndo),
      ),
    );
}
