import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the UI fonts from their files at startup.
///
/// Flutter's Linux engine does not reliably find system fonts by name (Ubuntu Sans
/// silently fell back to the default), so the files are read directly. When they are
/// absent the system default is used; other scripts always come from system fallback.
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
