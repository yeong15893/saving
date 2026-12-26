import 'dart:io';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _colors = [0xFF121826, 0xFF000000, 0xFF10231D, 0xFF1E1530, 0xFF2A1520, 0xFF0D2137];

/// 自定背景，每台设备分开保存。
class BgPrefs extends ChangeNotifier {
  static final BgPrefs instance = BgPrefs();
  int? color;
  String? image;
  double dim = 0.5; // 照片上盖的暗色，避免看不清字
  bool _loaded = false;
  Color? accent; // 按背景算出来的按钮颜色

  // 取背景的平均色调，调亮成适合按钮的颜色；接近黑白灰时用默认绿色
  String? _accentKey;

  Future<void> _updateAccent() async {
    final key = '$color|$image';
    if (key == _accentKey) return notifyListeners(); // 拉滑杆时不用重新算
    _accentKey = key;
    Color? base = color == null ? null : Color(color!);
    final path = image;
    if (path != null) {
      try {
        final codec = await ui.instantiateImageCodec(await File(path).readAsBytes(), targetWidth: 16);
        final data = await (await codec.getNextFrame()).image.toByteData();
        if (data != null) {
          var r = 0, g = 0, b = 0;
          final n = data.lengthInBytes ~/ 4;
          for (var i = 0; i < n; i++) {
            r += data.getUint8(i * 4);
            g += data.getUint8(i * 4 + 1);
            b += data.getUint8(i * 4 + 2);
          }
          base = Color.fromARGB(255, r ~/ n, g ~/ n, b ~/ n);
        }
      } catch (_) {}
    }
    final hsl = base == null ? null : HSLColor.fromColor(base);
    accent = hsl == null || hsl.saturation < 0.12 ? null : HSLColor.fromAHSL(1, hsl.hue, 0.6, 0.68).toColor();
    notifyListeners();
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final sp = await SharedPreferences.getInstance();
    color = sp.getInt('bg_color');
    final p = sp.getString('bg_image');
    if (p != null && File(p).existsSync()) image = p;
    dim = sp.getDouble('bg_dim') ?? 0.5;
    await _updateAccent();
  }

  Future<void> save() async {
    notifyListeners();
    final sp = await SharedPreferences.getInstance();
    color == null ? await sp.remove('bg_color') : await sp.setInt('bg_color', color!);
    image == null ? await sp.remove('bg_image') : await sp.setString('bg_image', image!);
    await sp.setDouble('bg_dim', dim);
    await _updateAccent();
  }

  Future<void> pickImage() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    final src = res?.files.first.path;
    if (src == null) return;
    final dir = await getApplicationDocumentsDirectory();
    // 每次用新文件名，画面才会刷新
    final dst = '${dir.path}${Platform.pathSeparator}ledger_bg_${DateTime.now().millisecondsSinceEpoch}';
    await File(src).copy(dst);
    final old = image;
    image = dst;
    await save();
    if (old != null && File(old).existsSync()) await File(old).delete();
  }
}

class BackgroundLayer extends StatelessWidget {
  final Widget child;
  const BackgroundLayer({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = BgPrefs.instance;
    return AnimatedBuilder(
      animation: b,
      builder: (context, _) {
        final custom = b.color != null || b.image != null;
        final acc = b.accent ?? theme.colorScheme.primary;
        final btn = ElevatedButton.styleFrom(backgroundColor: acc, foregroundColor: Colors.black);
        return Container(
          decoration: BoxDecoration(
            color: b.color != null ? Color(b.color!) : theme.scaffoldBackgroundColor,
            image: b.image == null
                ? null
                : DecorationImage(
                    image: FileImage(File(b.image!)),
                    fit: BoxFit.cover,
                    colorFilter: ColorFilter.mode(Colors.black.withOpacity(b.dim), BlendMode.darken),
                  ),
          ),
          child: Theme(
            data: custom
                ? theme.copyWith(
                    scaffoldBackgroundColor: Colors.transparent,
                    appBarTheme: theme.appBarTheme.copyWith(backgroundColor: Colors.transparent, scrolledUnderElevation: 0),
                    colorScheme: theme.colorScheme.copyWith(primary: acc, secondary: acc),
                    elevatedButtonTheme: ElevatedButtonThemeData(style: btn),
                    outlinedButtonTheme: OutlinedButtonThemeData(
                        style: OutlinedButton.styleFrom(foregroundColor: acc, side: BorderSide(color: acc.withOpacity(0.6)))),
                    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: acc)),
                    chipTheme: theme.chipTheme.copyWith(selectedColor: acc),
                    cardTheme: theme.cardTheme.copyWith(color: (theme.cardTheme.color ?? theme.cardColor).withOpacity(0.82)),
                  )
                : theme,
            child: child,
          ),
        );
      },
    );
  }
}

class BackgroundCard extends StatelessWidget {
  const BackgroundCard({super.key});

  @override
  Widget build(BuildContext context) {
    final b = BgPrefs.instance;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: AnimatedBuilder(
          animation: b,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final c in _colors)
                    GestureDetector(
                      onTap: () {
                        b.color = c;
                        b.image = null;
                        b.save();
                      },
                      child: CircleAvatar(
                        radius: 18,
                        backgroundColor: b.color == c && b.image == null ? Colors.white : Colors.white24,
                        child: CircleAvatar(radius: 15, backgroundColor: Color(c)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              ElevatedButton(onPressed: b.pickImage, child: const Text('选照片做背景')),
              if (b.image != null) ...[
                const SizedBox(height: 10),
                const Text('照片变暗程度'),
                Slider(
                  value: b.dim,
                  min: 0,
                  max: 0.85,
                  onChanged: (v) {
                    b.dim = v;
                    b.save();
                  },
                ),
              ],
              TextButton(
                onPressed: () {
                  b.color = null;
                  b.image = null;
                  b.save();
                },
                child: const Text('恢复默认背景'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
