import 'dart:io';

import 'package:flutter/services.dart';

/// 启动时按文件加载界面字体。
///
/// Flutter 的 Linux 引擎按名称查找系统字体并不可靠（实测找不到 Ubuntu Sans，
/// 会静默退回默认字体），所以这里直接读文件。文件不存在时使用系统默认字体；
/// 中文始终由系统字体回退提供。
Future<void> loadUiFonts({
  String root = '/usr/share/fonts/truetype/ubuntu',
}) async {
  const families = {
    'Ubuntu Sans': 'UbuntuSans[wdth,wght].ttf',
    'Ubuntu Sans Mono': 'UbuntuSansMono[wght].ttf',
  };
  for (final MapEntry(key: family, value: name) in families.entries) {
    final file = File('$root/$name');
    if (!file.existsSync()) continue;
    final loader = FontLoader(family)
      ..addFont(file.readAsBytes().then(ByteData.sublistView));
    await loader.load();
  }
}
