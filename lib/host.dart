/// What only the Android system can tell the app; the Linux build reads files
/// instead.
library;

import 'package:flutter/services.dart';

class AndroidHost {
  const AndroidHost();

  static const _channel = MethodChannel('app.athinkthings/host');

  /// The app's private folder for files, which no other app can read.
  Future<String> dataDirectory() async {
    final directory = await _channel.invokeMethod<String>('dataDirectory');
    if (directory == null || directory.isEmpty) {
      throw PlatformException(code: 'no-directory');
    }
    return directory;
  }

  /// The zone the phone is set to now, such as `Asia/Shanghai`; null if unknown.
  Future<String?> timeZone() async {
    try {
      return await _channel.invokeMethod<String>('timeZone');
    } on PlatformException {
      return null;
    }
  }
}
