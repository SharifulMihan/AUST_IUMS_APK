import 'package:flutter/services.dart';

abstract final class NoticeLinks {
  static const channel = MethodChannel(
    'edu.aust.unofficial.aust_iums/notice_links',
  );

  static Uri? parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty ||
        RegExp(r'[\x00-\x1f\\]').hasMatch(text) ||
        text.startsWith('#') ||
        text.startsWith('?')) {
      return null;
    }
    try {
      final uri = Uri.parse('https://aust.edu/').resolve(text);
      if (uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          uri.authority.contains('@') ||
          !RegExp(r'^[a-zA-Z0-9.-]+$').hasMatch(uri.host) ||
          !uri.host.contains('.') ||
          uri.host.split('.').any((part) => part.isEmpty) ||
          uri.port > 65535 ||
          uri.port == 0) {
        return null;
      }
      if (uri.scheme == 'http' && isAust(uri)) {
        return uri.replace(scheme: 'https');
      }
      return uri.scheme == 'https' ? uri : null;
    } on FormatException {
      return null;
    }
  }

  static bool isAust(Uri uri) =>
      uri.host == 'aust.edu' || uri.host.endsWith('.aust.edu');
  static bool isPdf(Uri uri) =>
      uri.pathSegments.isNotEmpty &&
      uri.pathSegments.last.toLowerCase().endsWith('.pdf');

  static Future<bool> open(Uri uri) async {
    if (parse(uri.toString()) != uri) return false;
    try {
      return await channel.invokeMethod<bool>('open', uri.toString()) ?? false;
    } catch (_) {
      return false;
    }
  }
}
