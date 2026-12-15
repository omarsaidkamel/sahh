import 'dart:async';

import 'package:flutter/services.dart';

class SmartKeyboardWindows {
  SmartKeyboardWindows._();

  static const MethodChannel _methods = MethodChannel('smart_keyboard/windows/methods');
  static const EventChannel _events = EventChannel('smart_keyboard/windows/events');

  static Stream<Map<String, dynamic>>? _eventStream;

  static Stream<Map<String, dynamic>> get events {
    _eventStream ??= _events.receiveBroadcastStream().map((dynamic event) {
      if (event is Map) return Map<String, dynamic>.from(event);
      return <String, dynamic>{'type': 'unknown'};
    });
    return _eventStream!;
  }

  static Future<bool> startMonitoring() async =>
      await _methods.invokeMethod<bool>('startMonitoring') ?? false;

  static Future<bool> stopMonitoring() async =>
      await _methods.invokeMethod<bool>('stopMonitoring') ?? false;

  static Future<bool> acceptSuggestion(int tokenId) async =>
      await _methods.invokeMethod<bool>(
        'acceptSuggestion',
        <String, dynamic>{'tokenId': tokenId},
      ) ?? false;

  static Future<bool> rejectSuggestion(int tokenId) async =>
      await _methods.invokeMethod<bool>(
        'rejectSuggestion',
        <String, dynamic>{'tokenId': tokenId},
      ) ?? false;

  static Future<bool> fixLastToken() async =>
      await _methods.invokeMethod<bool>('fixLastToken') ?? false;

  static Future<bool> fixSelectedText() async =>
      await _methods.invokeMethod<bool>('fixSelectedText') ?? false;

  static Future<bool> isMonitoring() async =>
      await _methods.invokeMethod<bool>('isMonitoring') ?? false;
}
