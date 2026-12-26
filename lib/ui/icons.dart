import 'dart:convert';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Text;
import 'i18n.dart';

const kIconChoices = <String, IconData>{
  'food': Icons.restaurant, 'drink': Icons.local_cafe, 'bus': Icons.directions_bus, 'car': Icons.directions_car,
  'movie': Icons.movie, 'game': Icons.sports_esports, 'sport': Icons.sports_tennis, 'school': Icons.school,
  'shop': Icons.shopping_bag, 'computer': Icons.computer, 'phone': Icons.phone_android, 'gift': Icons.card_giftcard,
  'health': Icons.medical_services, 'home': Icons.home, 'cash': Icons.payments, 'bank': Icons.account_balance,
  'wallet': Icons.account_balance_wallet, 'card': Icons.credit_card, 'save': Icons.savings, 'star': Icons.star,
};

/// 图标可以是 emoji、"icon:名字" 或 "img:base64 照片"。
class CatIcon extends StatelessWidget {
  final String value;
  final double size;
  const CatIcon(this.value, {super.key, this.size = 18});

  @override
  Widget build(BuildContext context) {
    if (value.startsWith('icon:')) {
      return Icon(kIconChoices[value.substring(5)] ?? Icons.label, size: size + 2);
    }
    if (value.startsWith('img:')) {
      return ClipOval(
        child: Image.memory(base64Decode(value.substring(4)),
            width: size * 1.6, height: size * 1.6, fit: BoxFit.cover, gaplessPlayback: true),
      );
    }
    return Text(value, style: TextStyle(fontSize: size));
  }
}

/// 返回选中的图标值；取消返回 null。
Future<String?> pickIcon(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('选择图标'),
      content: SizedBox(
        width: 300,
        child: Wrap(
          children: [
            for (final e in kIconChoices.entries)
              IconButton(icon: Icon(e.value), onPressed: () => Navigator.pop(ctx, 'icon:${e.key}')),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
            final bytes = res?.files.first.bytes;
            if (bytes == null) return;
            // 缩小后再保存，避免账本文件变太大
            final codec = await ui.instantiateImageCodec(bytes, targetWidth: 96);
            final frame = await codec.getNextFrame();
            final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
            if (png != null && ctx.mounted) Navigator.pop(ctx, 'img:${base64Encode(png.buffer.asUint8List())}');
          },
          child: const Text('选照片'),
        ),
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
      ],
    ),
  );
}

/// 头像：有照片或图标就显示，没有就显示昵称第一个字。
Widget userAvatar(String? value, String name, {double radius = 18}) {
  final photo = value != null && value.startsWith('img:') ? MemoryImage(base64Decode(value.substring(4))) : null;
  return CircleAvatar(
    radius: radius,
    backgroundColor: const Color(0xFF57B98A),
    foregroundColor: Colors.black,
    backgroundImage: photo,
    child: photo != null
        ? null
        : value != null
            ? CatIcon(value, size: radius)
            : Text(name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
                style: TextStyle(fontSize: radius * 0.85, fontWeight: FontWeight.w800)),
  );
}
