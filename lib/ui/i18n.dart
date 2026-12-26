import 'package:flutter/material.dart' as m;
import 'package:shared_preferences/shared_preferences.dart';

final appLang = m.ValueNotifier<String>('zh');

Future<void> loadLang() async {
  appLang.value = (await SharedPreferences.getInstance()).getString('lang') ?? 'zh';
}

Future<void> setLang(String v) async {
  appLang.value = v;
  await (await SharedPreferences.getInstance()).setString('lang', v);
}

String tr(String s) {
  if (appLang.value != 'en') return s;
  final hit = _en[s];
  if (hit != null) return hit;
  if (s.startsWith('☁️ ')) return '☁️ ${tr(s.substring(3))}';
  const sync = {'⟳ 同步中': '⟳ Syncing', '⚠️ 同步失败': '⚠️ Sync failed', '☁️ 未连接': '☁️ Offline'};
  if (sync[s] != null) return sync[s]!;
  for (final p in _patterns) {
    final m = p.$1.firstMatch(s);
    if (m != null) return p.$2(m);
  }
  return s;
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _mon(String n) => _months[(int.parse(n) - 1) % 12];

/// 带数字的句子。整句匹配，才不会改到你自己写的内容。
final List<(RegExp, String Function(Match))> _patterns = [
  (RegExp(r'^平均每笔 (.*)$'), (m) => 'Average ${m[1]}'),
  (RegExp(r'^共 (.*) · 已还 (.*)$'), (m) => 'Total ${m[1]} · Repaid ${m[2]}'),
  (RegExp(r'^第(\d+)周$'), (m) => 'W${m[1]}'),
  (RegExp(r'^(\d+)月$'), (m) => _mon(m[1]!)),
  (RegExp(r'^(\d{4})年(\d+)月$'), (m) => '${_mon(m[2]!)} ${m[1]}'),
  (RegExp(r'^(\d{4})年$'), (m) => m[1]!),
  (RegExp(r'^(\d+)月总支出$'), (m) => '${_mon(m[1]!)} spending'),
  (RegExp(r'^(\d{4})年总支出$'), (m) => '${m[1]} spending'),
  (RegExp(r'^(.*%) 较上月$'), (m) => '${m[1]} vs last month'),
  (RegExp(r'^(.*%) 较去年$'), (m) => '${m[1]} vs last year'),
  (RegExp(r'^收入 (.*) · 结余 (.*)$'), (m) => 'Income ${m[1]} · Net ${m[2]}'),
  (RegExp(r'^按 (\d+) 天算$'), (m) => 'over ${m[1]} days'),
  (RegExp(r'^(\d+) 笔$'), (m) => '${m[1]} records'),
  (RegExp(r'^(\d+)月(\d+)日$'), (m) => '${_mon(m[1]!)} ${m[2]}'),
  (RegExp(r'^合计（(.*)）$'), (m) => 'Total (${m[1]})'),
  (RegExp(r'^按周汇总（(.*)）$'), (m) => 'By week (${m[1]})'),
  (RegExp(r'^按月汇总（(.*)）$'), (m) => 'By month (${m[1]})'),
  (RegExp(r'^(今天|昨天|前天) · (.*)$'), (m) => '${const {'今天': 'Today', '昨天': 'Yesterday', '前天': '2 days ago'}[m[1]]} · ${tr(m[2]!)}'),
  (RegExp(r'^(\d+)月(\d+)日 周([一二三四五六日])$'), (m) => '${_mon(m[1]!)} ${m[2]}, ${tr('周${m[3]}')}'),
  (RegExp(r'^共 (\d+) 笔（含 (\d+) 笔转账/借还款不计入）(.*)$'),
      (m) => '${m[1]} records (${m[2]} transfers/loans excluded)${m[3]!.replaceAll('收入', 'Income').replaceAll('支出', 'Expense')}'),
];

/// 代替 Flutter 的 Text：英文模式下自动翻译。
class Text extends m.StatelessWidget {
  final String data;
  final m.TextStyle? style;
  final m.TextAlign? textAlign;
  final m.TextOverflow? overflow;
  final int? maxLines;
  final bool? softWrap;
  const Text(this.data, {super.key, this.style, this.textAlign, this.overflow, this.maxLines, this.softWrap});

  @override
  m.Widget build(m.BuildContext context) => m.ValueListenableBuilder<String>(
        valueListenable: appLang,
        builder: (_, __, ___) => m.Text(tr(data),
            style: style, textAlign: textAlign, overflow: overflow, maxLines: maxLines, softWrap: softWrap),
      );
}

const _en = <String, String>{
  '记账': 'Record',
  '明细': 'History',
  '统计': 'Stats',
  '借还款': 'Loans',
  '设置': 'Settings',
  '取消': 'Cancel',
  '确定': 'OK',
  '保存': 'Save',
  '删除': 'Delete',
  '修改': 'Edit',
  '添加': 'Add',
  '恢复': 'Restore',
  '导出': 'Export',
  '导入': 'Import',
  '断开': 'Disconnect',
  '默认': 'Default',
  '填入': 'Apply',
  '跳过': 'Skip',
  '记一笔': 'Record it',
  '每月总预算': 'Monthly budget',
  '当前总资产余额': 'Total balance',
  '日期': 'Date',
  '分类': 'Category',
  '详细': 'Details',
  '例如：羽毛球、午饭': 'e.g. badminton, lunch',
  '收支类型': 'Type',
  '支出': 'Expense',
  '收入': 'Income',
  '转账': 'Transfer',
  '金额（支持算式）': 'Amount (sums OK)',
  '转入账户（钱转到哪里）': 'To account',
  '⭐ 存为快捷项目': '⭐ Save as quick item',
  '本月预算': "This month's budget",
  '未设置': 'Not set',
  '修改转账': 'Edit transfer',
  '日期 (YYYY-MM-DD)': 'Date (YYYY-MM-DD)',
  '转出账户': 'From account',
  '转入账户': 'To account',
  '收入还是支出': 'Income or expense',
  '账户': 'Account',
  '搜索标题、分类、金额': 'Search title, category, amount',
  '全部': 'All',
  '全部账户': 'All accounts',
  '本月': 'This month',
  '上月': 'Last month',
  '清除筛选': 'Clear filters',
  '没有符合条件的记录': 'No matching records',
  '修改昵称': 'Change nickname',
  '显示名称': 'Display name',
  '修改密码': 'Change password',
  '当前密码': 'Current password',
  '新密码（至少 6 位）': 'New password (min 6)',
  '确认新密码': 'Confirm new password',
  '当前账号': 'Current account',
  '更换头像': 'Change photo',
  '昵称': 'Nickname',
  '账号': 'Account',
  '切换/退出账号': 'Switch / log out',
  '背景': 'Background',
  '软件更新': 'App update',
  '隐私': 'Privacy',
  '删除账号': 'Delete account',
  '同步': 'Sync',
  '快捷': 'Quick items',
  '周期': 'Recurring',
  '预算': 'Budget',
  '外观': 'Appearance',
  '数据': 'Data',
  '更新': 'Update',
  '记账后自动同步': 'Auto sync',
  '保存并测试连接': 'Save and test',
  '立即同步': 'Sync now',
  '复制配置串': 'Copy config',
  '导入配置串': 'Import config',
  '快捷项目': 'Quick items',
  '还没有快捷项目': 'No quick items yet',
  '账户管理': 'Accounts',
  '新账户名称': 'New account name',
  '期初余额（选填）': 'Opening balance (optional)',
  '添加账户': 'Add account',
  '分类管理': 'Categories',
  '系统分类': 'System',
  '图标': 'Icon',
  '新分类名称': 'New category name',
  '添加分类': 'Add category',
  '导航栏': 'Navigation bar',
  '导航栏位置': 'Position',
  '恢复默认顺序': 'Reset order',
  '货币': 'Currency',
  '货币符号': 'Currency symbol',
  '周期提醒': 'Reminders',
  '还没有提醒': 'No reminders yet',
  '＋ 新增提醒': '＋ New reminder',
  '最近删除（保留 30 天）': 'Recently deleted (30 days)',
  '最近 30 天没有删除过的记录': 'Nothing deleted in 30 days',
  '清空最近删除': 'Empty trash',
  '数据管理': 'Data',
  '备份 / 恢复 JSON': 'Backup / restore JSON',
  '自定颜色 / 输入代码': 'Custom colour / hex code',
  '选照片做背景': 'Use a photo',
  '照片变暗程度': 'Photo dimming',
  '字体': 'Font',
  '导入的字体': 'Imported font',
  '恢复默认背景': 'Reset background',
  '自定颜色': 'Custom colour',
  '检查更新': 'Check for updates',
  '语言': 'Language',
  '导入字体文件（ttf / otf）': 'Import font (ttf / otf)',
  '月': 'Month',
  '年': 'Year',
  '去年': 'last year',
  '上期无支出': 'No spending last period',
  '趋势图': 'Trend',
  '按周汇总': 'By week',
  '按月汇总': 'By month',
  '小统计': 'Summary',
  '这个月': 'This month',
  '这一年': 'This year',
  '日均支出': 'Daily average',
  '花得最多的一天': 'Biggest day',
  '还没有支出': 'No spending yet',
  '支出笔数': 'Expenses',
  '最大的一笔': 'Largest',
  '月历': 'Calendar',
  '点击有支出的日期看明细': 'Tap a day for details',
  '分布图': 'Breakdown',
  '点分类查看明细': 'Tap a category',
  '这段时间还没有支出记录': 'No spending in this period',
  '星期几花得多': 'Spending by weekday',
  '最大的几笔': 'Top expenses',
  '周一': 'Mon',
  '周二': 'Tue',
  '周三': 'Wed',
  '周四': 'Thu',
  '周五': 'Fri',
  '周六': 'Sat',
  '周日': 'Sun',
  '新增借款': 'New loan',
  '＋ 新增借款': '＋ New loan',
  '对方名字': 'Name',
  '类型': 'Type',
  '我借出（别人欠我）': 'I lent',
  '我借入（我欠别人）': 'I borrowed',
  '借出': 'Lent',
  '借入': 'Borrowed',
  '已还清': 'Paid off',
  '对方还欠你': 'They owe you',
  '你还欠对方': 'You owe',
  '收到还款': 'Got repaid',
  '我还款': 'Repay',
  '再借出': 'Lend more',
  '再借入': 'Borrow more',
  '收起记录': 'Hide',
  '记录': 'Records',
  '当前未还': 'Outstanding',
  '别人欠我': 'Owed to me',
  '我欠别人': 'I owe',
  '还没有借还款记录。点上面的“新增借款”开始。': 'No loans yet. Tap "New loan" to start.',
  '更换图片': 'Change image',
  '关闭': 'Close',
  '知道了': 'Got it',
  '撤销': 'Undo',
  '修改这一笔': 'Edit record',
  '修改借还款记录': 'Edit loan record',
  '已同步': 'Synced',
  '同步中…': 'Syncing…',
  '未同步': 'Not synced',
  '待同步': 'Pending',
  '同步失败': 'Sync failed',
  '日': 'Sun',
  '一': 'Mon',
  '二': 'Tue',
  '三': 'Wed',
  '四': 'Thu',
  '五': 'Fri',
  '六': 'Sat',
  '我的智能记账本': 'Ledger',
  '记住密码，下次自动登录': 'Remember me',
};
