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

int _presetTaps = 0;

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
                        _presetTaps++;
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
              _Picker(key: ValueKey(_presetTaps)),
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

/// 跟着背景走的强调色。
Color themeAcc(BuildContext context) {
  final primary = Theme.of(context).colorScheme.primary; // 先读主题，换色时才会刷新
  return BgPrefs.instance.accent != null ? primary : AppColors.acc;
}

class FontCard extends StatelessWidget {
  const FontCard({super.key});

  @override
  Widget build(BuildContext context) {
    final b = BgPrefs.instance;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: AnimatedBuilder(
          animation: Listenable.merge([b, appLang]),
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
            ],
          ),
        ),
      ),
    );
  }
}

class LangCard extends StatelessWidget {
  const LangCard({super.key});

  @override
  Widget build(BuildContext context) {
    final b = BgPrefs.instance;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: AnimatedBuilder(
          animation: Listenable.merge([b, appLang]),
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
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
            ],
          ),
        ),
      ),
    );
  }
}

/// CS 准心式调色盘：一个方块选深浅，下面两条选色相和亮度。
class _Picker extends StatefulWidget {
  const _Picker({super.key});
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  HSVColor _hsv = HSVColor.fromColor(Color(BgPrefs.instance.color ?? _colors.first));
  final _text = TextEditingController();

  String get _hex => _hsv.toColor().value.toRadixString(16).substring(2).toUpperCase();

  @override
  void initState() {
    super.initState();
    _text.text = _hex;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _set(HSVColor c, {bool typing = false}) {
    setState(() => _hsv = c);
    if (!typing) _text.text = _hex;
    final b = BgPrefs.instance;
    b.color = c.toColor().value;
    b.image = null;
    b.save();
  }

  // 可拖动的长方形；pick 收到 0~1 的位置
  Widget _area(double height, List<Widget> layers, Offset knob, void Function(double x, double y) pick) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      void at(Offset p) => pick((p.dx / w).clamp(0.0, 1.0), (p.dy / height).clamp(0.0, 1.0));
      return GestureDetector(
        onTapDown: (d) => at(d.localPosition),
        onHorizontalDragUpdate: (d) => at(d.localPosition),
        onVerticalDragUpdate: (d) => at(d.localPosition),
        child: SizedBox(
          height: height,
          child: Stack(
            children: [
              ...layers,
              Positioned(
                left: (knob.dx * w - 8).clamp(0.0, w - 16),
                top: (knob.dy * height - 8).clamp(0.0, height - 16),
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _fill(List<Color> colors, {bool down = false}) => Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: down ? Alignment.topCenter : Alignment.centerLeft,
              end: down ? Alignment.bottomCenter : Alignment.centerRight,
              colors: colors,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pure = HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor();
    return Center(
      child: SizedBox(
        width: 260,
        child: Column(
          children: [
            _area(200, [_fill([Colors.white, pure]), _fill([Colors.transparent, Colors.black], down: true)],
                Offset(_hsv.saturation, 1 - _hsv.value), (x, y) => _set(_hsv.withSaturation(x).withValue(1 - y))),
            const SizedBox(height: 10),
            _area(
                22,
                [_fill([for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h % 360.0, 1, 1).toColor()])],
                Offset(_hsv.hue / 360, 0.5),
                (x, _) => _set(_hsv.withHue(x * 359.9))),
            const SizedBox(height: 10),
            _area(22, [_fill([Colors.black, _hsv.withValue(1).toColor()])], Offset(_hsv.value, 0.5),
                (x, _) => _set(_hsv.withValue(x))),
            const SizedBox(height: 10),
            TextField(
              controller: _text,
              maxLength: 7,
              decoration: const InputDecoration(prefixText: '# ', counterText: ''),
              onChanged: (v) {
                final h = v.replaceAll('#', '').trim();
                if (RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(h)) {
                  _set(HSVColor.fromColor(Color(0xFF000000 | int.parse(h, radix: 16))), typing: true);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
