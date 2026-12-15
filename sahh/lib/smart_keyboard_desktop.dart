import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Cross-platform bridge used by Sahh.
///
/// Windows and macOS provide automatic global keyboard monitoring.
/// Linux provides selected-text correction on X11; automatic monitoring is
/// intentionally disabled on Linux because modern Wayland sessions do not
/// expose a safe global keystroke stream to regular desktop apps.
class SmartKeyboardDesktop {
  SmartKeyboardDesktop._();

  static const MethodChannel _methods =
      MethodChannel('smart_keyboard/windows/methods');
  static const EventChannel _events =
      EventChannel('smart_keyboard/windows/events');

  static Stream<Map<String, dynamic>>? _eventStream;

  static Stream<Map<String, dynamic>> get events {
    if (Platform.isLinux) {
      return const Stream<Map<String, dynamic>>.empty();
    }
    _eventStream ??= _events.receiveBroadcastStream().map((dynamic event) {
      if (event is Map) return Map<String, dynamic>.from(event);
      return <String, dynamic>{'type': 'unknown'};
    });
    return _eventStream!;
  }

  static bool get automaticMonitoringSupported =>
      Platform.isWindows || Platform.isMacOS;

  static bool get selectedTextCorrectionSupported {
    if (Platform.isWindows || Platform.isMacOS) return true;
    if (Platform.isLinux) {
      final String session =
          (Platform.environment['XDG_SESSION_TYPE'] ?? '').toLowerCase();
      return session != 'wayland';
    }
    return false;
  }

  static String get platformLabel {
    if (Platform.isWindows) return 'Windows';
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isLinux) {
      final String session =
          (Platform.environment['XDG_SESSION_TYPE'] ?? '').toLowerCase();
      return session == 'wayland' ? 'Linux / Wayland' : 'Linux / X11';
    }
    return Platform.operatingSystem;
  }

  static Future<bool> startMonitoring() async {
    if (!automaticMonitoringSupported) return false;
    return await _methods.invokeMethod<bool>('startMonitoring') ?? false;
  }

  static Future<bool> stopMonitoring() async {
    if (!automaticMonitoringSupported) return true;
    return await _methods.invokeMethod<bool>('stopMonitoring') ?? false;
  }

  static Future<bool> acceptSuggestion(int tokenId) async {
    if (!automaticMonitoringSupported) return false;
    return await _methods.invokeMethod<bool>(
          'acceptSuggestion',
          <String, dynamic>{'tokenId': tokenId},
        ) ??
        false;
  }

  static Future<bool> rejectSuggestion(int tokenId) async {
    if (!automaticMonitoringSupported) return false;
    return await _methods.invokeMethod<bool>(
          'rejectSuggestion',
          <String, dynamic>{'tokenId': tokenId},
        ) ??
        false;
  }

  static Future<bool> fixLastToken() async {
    if (!automaticMonitoringSupported) return false;
    return await _methods.invokeMethod<bool>('fixLastToken') ?? false;
  }

  static Future<bool> fixSelectedText() async {
    if (!selectedTextCorrectionSupported) return false;
    return await _methods.invokeMethod<bool>('fixSelectedText') ?? false;
  }

  static Future<bool> isMonitoring() async {
    if (!automaticMonitoringSupported) return false;
    return await _methods.invokeMethod<bool>('isMonitoring') ?? false;
  }
}
