import 'dart:io';
import 'package:flutter/foundation.dart';

void redirectToUrl(String url) {
  try {
    if (Platform.isLinux) {
      Process.start('xdg-open', [url], mode: ProcessStartMode.detached);
      return;
    }
    if (Platform.isMacOS) {
      Process.start('open', [url], mode: ProcessStartMode.detached);
      return;
    }
    if (Platform.isWindows) {
      Process.start('cmd', ['/c', 'start', '', url], mode: ProcessStartMode.detached);
      return;
    }
  } catch (e) {
    debugPrint('Impossible d\'ouvrir le navigateur pour $url : $e');
  }
  debugPrint('Redirection vers: $url');
}

