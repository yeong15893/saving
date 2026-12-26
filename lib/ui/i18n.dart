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

String tr(String s) => appLang.value == 'en' ? (_en[s] ?? s) : s;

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
};
