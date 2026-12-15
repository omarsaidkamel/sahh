import 'dart:convert';
import 'dart:io';

/// Lightweight local settings storage without an external persistence plugin.
class SettingsStore {
  SettingsStore._();

  static Future<Directory> _configDirectory() async {
    final String home = Platform.environment['HOME'] ?? Directory.current.path;
    late final String base;
    if (Platform.isWindows) {
      base = Platform.environment['APPDATA'] ??
          Platform.environment['LOCALAPPDATA'] ??
          Directory.current.path;
      return Directory('$base${Platform.pathSeparator}Sahh');
    }
    if (Platform.isMacOS) {
      return Directory(
        '$home${Platform.pathSeparator}Library${Platform.pathSeparator}'
        'Application Support${Platform.pathSeparator}Sahh',
      );
    }
    if (Platform.isLinux) {
      base = Platform.environment['XDG_CONFIG_HOME'] ??
          '$home${Platform.pathSeparator}.config';
      return Directory('$base${Platform.pathSeparator}sahh');
    }
    return Directory('$home${Platform.pathSeparator}.sahh');
  }

  static Future<File> _settingsFile() async {
    final Directory directory = await _configDirectory();
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return File('${directory.path}${Platform.pathSeparator}settings.json');
  }

  static Future<Map<String, dynamic>> load() async {
    try {
      final File file = await _settingsFile();
      if (!await file.exists()) return <String, dynamic>{};
      final String text = await file.readAsString();
      if (text.trim().isEmpty) return <String, dynamic>{};
      final Object? decoded = jsonDecode(text);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Corrupt/inaccessible settings should never stop app startup.
    }
    return <String, dynamic>{};
  }

  static Future<void> save(Map<String, dynamic> values) async {
    try {
      final File file = await _settingsFile();
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(values),
        flush: true,
      );
    } catch (_) {
      // A settings write failure must not stop correction features.
    }
  }
}
