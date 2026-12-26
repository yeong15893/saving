import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'background.dart';
import 'theme.dart';

const kTabLabels = ['记账', '明细', '统计', '借还款', '设置'];
const kTabIcons = [
  Icons.edit_note_rounded,
  Icons.receipt_long_rounded,
  Icons.bar_chart_rounded,
  Icons.swap_horiz_rounded,
  Icons.settings_rounded,
];
const kNavPositions = {'auto': '自动（宽屏在左，窄屏在下）', 'top': '上面', 'bottom': '下面', 'left': '左边', 'right': '右边'};

/// 导航栏位置和顺序，每台设备分开保存。
class NavPrefs extends ChangeNotifier {
  static final NavPrefs instance = NavPrefs();

  String position = 'auto';
  List<int> order = [0, 1, 2, 3, 4];
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final sp = await SharedPreferences.getInstance();
    final p = sp.getString('nav_position');
    if (p != null && kNavPositions.containsKey(p)) position = p;
    final o = (sp.getStringList('nav_order') ?? []).map(int.tryParse).whereType<int>().toList();
    if (o.length == kTabLabels.length && o.toSet().length == o.length && o.every((i) => i >= 0 && i < kTabLabels.length)) {
      order = o;
    }
    notifyListeners();
  }

  Future<void> _save() async {
    notifyListeners();
    final sp = await SharedPreferences.getInstance();
    await sp.setString('nav_position', position);
    await sp.setStringList('nav_order', order.map((i) => '$i').toList());
  }

  Future<void> setPosition(String p) {
    position = p;
    return _save();
  }

  Future<void> move(int from, int to) {
    final next = List<int>.from(order);
    if (to > from) to--;
    next.insert(to, next.removeAt(from));
    order = next;
    return _save();
  }

  Future<void> resetOrder() {
    order = [0, 1, 2, 3, 4];
    return _save();
  }
}

/// 长按（电脑上按住鼠标不动一下）即可拖动排序的导航栏。
class DraggableNav extends StatelessWidget {
  final bool vertical;
  final int selected;
  final ValueChanged<int> onSelect;
  const DraggableNav({super.key, required this.vertical, required this.selected, required this.onSelect});

  Widget _item(int tab, Color accent) {
    final on = tab == selected;
    final color = on ? accent : AppColors.mut;
    return InkWell(
      onTap: () => onSelect(tab),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: on ? accent.withOpacity(0.18) : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Icon(kTabIcons[tab], color: color),
          ),
          const SizedBox(height: 4),
          Text(kTabLabels[tab], style: TextStyle(color: color, fontSize: 12, fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = NavPrefs.instance;
    final primary = Theme.of(context).colorScheme.primary;
    final accent = BgPrefs.instance.accent != null ? primary : AppColors.acc;
    return Material(
      color: const Color(0xFF0E1320),
      child: SizedBox(
        width: vertical ? 80 : double.infinity,
        height: vertical ? double.infinity : 68,
        child: LayoutBuilder(
          builder: (context, box) => ReorderableListView.builder(
            scrollDirection: vertical ? Axis.vertical : Axis.horizontal,
            buildDefaultDragHandles: false,
            padding: EdgeInsets.only(top: vertical ? 12 : 0),
            itemCount: prefs.order.length,
            onReorder: prefs.move,
            proxyDecorator: (child, _, __) => Material(color: AppColors.card, borderRadius: BorderRadius.circular(14), child: child),
            itemBuilder: (context, i) {
              final tab = prefs.order[i];
              return ReorderableDelayedDragStartListener(
                key: ValueKey(tab),
                index: i,
                child: SizedBox(
                  width: vertical ? 80 : box.maxWidth / prefs.order.length,
                  height: 68,
                  child: _item(tab, accent),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
