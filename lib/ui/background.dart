import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme.dart';

const _colors = [0xFF121826, 0xFF000000, 0xFF10231D, 0xFF1E1530, 0xFF2A1520, 0xFF0D2137];

/// 自定背景，每台设备分开保存。
class BgPrefs extends ChangeNotifier {
  static final BgPrefs instance = BgPrefs();
  int? color;
  String? image;
  double dim = 0.5; // 照片上盖的暗色，避免看不清字
  bool _loaded = false;
  String? font; // 系统字体名，或 'custom'（导入的字体文件）
  double _lum = 0;

  /// 背景太亮时至少要压暗这么多，白色文字才看得清。
  double get minDim => _lum > 0.12 ? 1 - math.pow(0.12 / _lum, 1 / 2.2).toDouble() : 0.0;

  Future<String> _fontPath() async => '${(await getApplicationDocumentsDirectory()).path}${Platform.pathSeparator}ledger_font';

  // 每次导入用新的字体族名，不然换字体不会生效
  String? _customFamily;
  String? get fontFamily => font == 'custom' ? _customFamily : font;

  Future<void> _loadFont() async {
    final f = File(await _fontPath());
    if (!await f.exists()) return;
    final name = 'user_${DateTime.now().millisecondsSinceEpoch}';
    final bytes = await f.readAsBytes();
    await (FontLoader(name)..addFont(Future.value(ByteData.view(bytes.buffer)))).load();
    _customFamily = name;
  }

  Future<void> setFont(String? f) async {
    font = f;
    notifyListeners();
    final sp = await SharedPreferences.getInstance();
    f == null ? await sp.remove('font') : await sp.setString('font', f);
  }

  Future<void> importFont() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.any);
    final src = res?.files.first.path;
    if (src == null || !RegExp(r'\.(ttf|otf)$', caseSensitive: false).hasMatch(res!.files.first.name)) return;
    await File(src).copy(await _fontPath());
    await _loadFont();
    await setFont('custom');
  }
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
    _lum = base?.computeLuminance() ?? 0;
    final hsl = base == null ? null : HSLColor.fromColor(base);
    accent = hsl == null || hsl.saturation < 0.12 ? null : HSLColor.fromAHSL(1, hsl.hue, 0.6, 0.68).toColor();
    notifyListeners();
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final sp = await SharedPreferences.getInstance();
    await loadLang();
    color = sp.getInt('bg_color');
    font = sp.getString('font');
    if (font == 'custom') await _loadFont();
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
        // 按钮文字自动用黑或白
        final btn = ElevatedButton.styleFrom(
            backgroundColor: acc, foregroundColor: acc.computeLuminance() > 0.2 ? Colors.black : Colors.white);
        final family = b.fontFamily;
        return Container(
          decoration: BoxDecoration(
            color: b.color != null ? Color.lerp(Color(b.color!), Colors.black, b.minDim) : theme.scaffoldBackgroundColor,
            image: b.image == null
                ? null
                : DecorationImage(
                    image: FileImage(File(b.image!)),
                    fit: BoxFit.cover,
                    colorFilter: ColorFilter.mode(Colors.black.withOpacity(math.max(b.dim, b.minDim)), BlendMode.darken),
                  ),
          ),
          child: Theme(
            data: _withFont(
                custom
                ? theme.copyWith(
                    scaffoldBackgroundColor: Colors.transparent,
                    appBarTheme: theme.appBarTheme.copyWith(backgroundColor: Colors.transparent, scrolledUnderElevation: 0),
                    colorScheme: theme.colorScheme.copyWith(primary: acc, secondary: acc),
                    elevatedButtonTheme: ElevatedButtonThemeData(style: btn),
                    outlinedButtonTheme: OutlinedButtonThemeData(
                        style: OutlinedButton.styleFrom(foregroundColor: acc, side: BorderSide(color: acc.withOpacity(0.6)))),
                    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: acc)),
                    chipTheme: theme.chipTheme.copyWith(selectedColor: acc),
                    cardTheme: theme.cardTheme.copyWith(
                        color: Color.alphaBlend(acc.withOpacity(0.12), theme.cardTheme.color ?? theme.cardColor).withOpacity(0.82)),
                  )
                : theme,
                family),
            child: child,
          ),
        );
      },
    );
  }
}

ThemeData _withFont(ThemeData t, String? family) => family == null
    ? t
    : t.copyWith(
        textTheme: t.textTheme.apply(fontFamily: family),
        appBarTheme: t.appBarTheme.copyWith(titleTextStyle: t.appBarTheme.titleTextStyle?.copyWith(fontFamily: family)),
      );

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
              OutlinedButton(
                onPressed: () async {
                  final c = await pickColor(context, b.color ?? _colors.first);
                  if (c == null) return;
                  b.color = c;
                  b.image = null;
                  await b.save();
                },
                child: const Text('自定颜色 / 输入代码'),
              ),
              const SizedBox(height: 10),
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
              const Divider(height: 28),
              DropdownButtonFormField<String>(
                key: ValueKey(appLang.value),
                value: appLang.value,
                decoration: const InputDecoration(labelText: '语言 / Language'),
                items: const [
                  DropdownMenuItem(value: 'zh', child: Text('中文')),
                  DropdownMenuItem(value: 'en', child: Text('English')),
                ],
                onChanged: (v) => setLang(v ?? 'zh'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                key: ValueKey(b.font),
                value: b.font ?? '',
                decoration: InputDecoration(labelText: tr('字体')),
                items: [
                  const DropdownMenuItem(value: '', child: Text('默认')),
                  for (final f in Platform.isWindows
                      ? const {'Microsoft YaHei': '微软雅黑', 'DengXian': '等线', 'KaiTi': '楷体', 'SimSun': '宋体'}.entries
                      : const {'serif': '衬线体', 'monospace': '等宽体'}.entries)
                    DropdownMenuItem(value: f.key, child: Text(f.value, style: TextStyle(fontFamily: f.key))),
                  if (b.font == 'custom') const DropdownMenuItem(value: 'custom', child: Text('导入的字体')),
                ],
                onChanged: (v) => b.setFont(v == '' ? null : v),
              ),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: b.importFont, child: const Text('导入字体文件（ttf / otf）')),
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

/// 跟着背景走的强调色。
Color themeAcc(BuildContext context) {
  final primary = Theme.of(context).colorScheme.primary; // 先读主题，换色时才会刷新
  return BgPrefs.instance.accent != null ? primary : AppColors.acc;
}

/// 像 CS 准心那样调颜色：色相、饱和度、亮度，或直接输入代码。返回 ARGB 数值。
Future<int?> pickColor(BuildContext context, int start) {
  var hsv = HSVColor.fromColor(Color(start));
  String hex(HSVColor c) => c.toColor().value.toRadixString(16).substring(2).toUpperCase();
  final text = TextEditingController(text: hex(hsv));
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        void update(HSVColor c) => set(() {
              hsv = c;
              text.text = hex(c);
            });
        Widget bar(List<Color> colors, double value, ValueChanged<double> onChanged) => Container(
              margin: const EdgeInsets.only(top: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(colors: colors),
              ),
              child: SliderTheme(
                data: const SliderThemeData(
                    activeTrackColor: Colors.transparent, inactiveTrackColor: Colors.transparent, thumbColor: Colors.white),
                child: Slider(value: value, onChanged: onChanged),
              ),
            );
        return AlertDialog(
          title: const Text('自定颜色'),
          content: SizedBox(
            width: 300,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(height: 48, color: hsv.toColor()),
                  bar([for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h % 360.0, 1, 1).toColor()], hsv.hue / 360,
                      (v) => update(hsv.withHue(v * 359.9))),
                  bar([hsv.withSaturation(0).toColor(), hsv.withSaturation(1).toColor()], hsv.saturation,
                      (v) => update(hsv.withSaturation(v))),
                  bar([Colors.black, hsv.withValue(1).toColor()], hsv.value, (v) => update(hsv.withValue(v))),
                  const SizedBox(height: 12),
                  TextField(
                    controller: text,
                    maxLength: 7,
                    decoration: InputDecoration(labelText: tr('颜色代码，例如 1E3A5F'), prefixText: '# ', counterText: ''),
                    onChanged: (v) {
                      final h = v.replaceAll('#', '').trim();
                      if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(h)) return;
                      set(() => hsv = HSVColor.fromColor(Color(0xFF000000 | int.parse(h, radix: 16))));
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, hsv.toColor().value), child: const Text('确定')),
          ],
        );
      },
    ),
  );
}
