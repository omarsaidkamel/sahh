import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:local_notifier/local_notifier.dart';
import 'smart_keyboard_desktop.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'settings_store.dart';

class SuggestionInfo {
  const SuggestionInfo({
    required this.id,
    required this.source,
    required this.candidate,
    required this.sourceLanguage,
    required this.createdAt,
  });

  final int id;
  final String source;
  final String candidate;
  final String sourceLanguage;
  final DateTime createdAt;

  String get direction => sourceLanguage == 'en'
      ? 'English → العربية'
      : 'العربية → English';
}

class CorrectionRecord {
  const CorrectionRecord({
    required this.source,
    required this.candidate,
    required this.createdAt,
  });

  final String source;
  final String candidate;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'source': source,
        'candidate': candidate,
        'createdAt': createdAt.toIso8601String(),
      };

  static CorrectionRecord? fromJson(Object? value) {
    if (value is! Map) return null;
    try {
      final Map<String, dynamic> map = Map<String, dynamic>.from(value);
      final String source = map['source']?.toString() ?? '';
      final String candidate = map['candidate']?.toString() ?? '';
      final DateTime? createdAt = DateTime.tryParse(map['createdAt']?.toString() ?? '');
      if (source.isEmpty || candidate.isEmpty || createdAt == null) return null;
      return CorrectionRecord(
        source: source,
        candidate: candidate,
        createdAt: createdAt,
      );
    } catch (_) {
      return null;
    }
  }
}

class AppController extends ChangeNotifier {
  bool initialized = false;
  bool monitoring = true;
  bool smartSuggestions = true;
  bool launchOnStartup = false;
  bool notificationsReady = false;
  bool hotkeyReady = false;
  bool selectedTextHotkeyReady = false;
  bool historyEnabled = true;
  String suggestionMode = 'balanced';
  String lastStatus = 'جارٍ التهيئة...';

  int sessionCorrections = 0;
  int detectedSuggestions = 0;
  SuggestionInfo? activeSuggestion;
  DateTime? pausedUntil;
  final List<CorrectionRecord> history = <CorrectionRecord>[];
  final Set<String> ignoredWords = <String>{};

  StreamSubscription<Map<String, dynamic>>? _eventsSubscription;
  LocalNotification? _activeNotification;
  Timer? _pauseTimer;

  bool get suggestionsPaused =>
      pausedUntil != null && pausedUntil!.isAfter(DateTime.now());

  String get pauseLabel {
    if (!suggestionsPaused || pausedUntil == null) return '';
    final Duration left = pausedUntil!.difference(DateTime.now());
    final int minutes = left.inMinutes + (left.inSeconds % 60 == 0 ? 0 : 1);
    return 'متوقف مؤقتًا ($minutes د)';
  }

  Future<void> initialize() async {
    try {
      final Map<String, dynamic> prefs = await SettingsStore.load();
      monitoring = prefs['monitoring'] is bool ? prefs['monitoring'] as bool : true;
      smartSuggestions = prefs['smartSuggestions'] is bool
          ? prefs['smartSuggestions'] as bool
          : true;
      historyEnabled = prefs['historyEnabled'] is bool
          ? prefs['historyEnabled'] as bool
          : true;
      suggestionMode = prefs['suggestionMode']?.toString() ?? 'balanced';
      if (!<String>{'careful', 'balanced', 'arabicFirst'}.contains(suggestionMode)) {
        suggestionMode = 'balanced';
      }

      final Object? ignored = prefs['ignoredWords'];
      if (ignored is List) {
        ignoredWords.addAll(
          ignored.map((Object? item) => item?.toString().trim() ?? '')
              .where((String item) => item.isNotEmpty),
        );
      }

      if (historyEnabled && prefs['history'] is List) {
        for (final Object? item in prefs['history'] as List) {
          final CorrectionRecord? record = CorrectionRecord.fromJson(item);
          if (record != null) history.add(record);
        }
        if (history.length > 30) history.removeRange(30, history.length);
      }

      await _setupLaunchAtStartup();
      await _setupNotifications();
      _eventsSubscription = SmartKeyboardDesktop.events.listen(
        _handleNativeEvent,
        onError: (_) {
          lastStatus = 'حدث خطأ في قناة مراقبة لوحة المفاتيح';
          notifyListeners();
        },
      );
      await _setupHotkeys();
      await _setupTray();

      if (!SmartKeyboardDesktop.automaticMonitoringSupported) {
        monitoring = false;
        await SmartKeyboardDesktop.stopMonitoring();
        lastStatus = Platform.isLinux
            ? (SmartKeyboardDesktop.selectedTextCorrectionSupported
                ? 'Linux/X11: حدّد النص واضغط Ctrl + Alt + Space للتصحيح؛ المراقبة التلقائية غير مفعلة'
                : 'Linux/Wayland: المحول اليدوي يعمل؛ المراقبة العامة للنص يمنعها Wayland')
            : 'المحول اليدوي متاح على هذا النظام';
      } else if (monitoring) {
        try {
          final bool ok = await SmartKeyboardDesktop.startMonitoring();
          monitoring = ok;
          lastStatus = ok
              ? 'جاهز على ${SmartKeyboardDesktop.platformLabel} — اكتب بشكل طبيعي وسيظهر اقتراح عند الحاجة'
              : (Platform.isMacOS
                  ? 'macOS يحتاج صلاحية Accessibility/Input Monitoring ثم أعد تفعيل المراقبة'
                  : 'تعذر تشغيل مراقبة لوحة المفاتيح');
        } catch (_) {
          monitoring = false;
          lastStatus = 'تعذر تشغيل مراقبة لوحة المفاتيح على ${SmartKeyboardDesktop.platformLabel}';
        }
      } else {
        await SmartKeyboardDesktop.stopMonitoring();
        lastStatus = 'المراقبة متوقفة';
      }

      await _saveSettings();
    } catch (_) {
      monitoring = false;
      lastStatus = 'تعذر إكمال التهيئة. يمكنك استخدام المحول اليدوي.';
    } finally {
      initialized = true;
      notifyListeners();
    }
  }

  Future<void> _setupLaunchAtStartup() async {
    // launch_at_startup requires an extra Xcode/SwiftPM helper on macOS.
    // Keep a zero-setup build: startup auto-launch is enabled on Windows/Linux
    // and gracefully disabled on macOS.
    if (Platform.isMacOS) {
      launchOnStartup = false;
      return;
    }
    try {
      launchAtStartup.setup(
        appName: 'Sahh',
        appPath: Platform.resolvedExecutable,
      );
      launchOnStartup = await launchAtStartup.isEnabled();
    } catch (_) {
      launchOnStartup = false;
    }
  }

  Future<void> _setupNotifications() async {
    try {
      await localNotifier.setup(
        appName: 'صَحِّح',
        shortcutPolicy: ShortcutPolicy.requireCreate,
      );
      notificationsReady = true;
    } catch (_) {
      notificationsReady = false;
    }
  }

  Future<void> _setupHotkeys() async {
    try {
      await hotKeyManager.unregisterAll();

      final HotKey fixLast = HotKey(
        key: PhysicalKeyboardKey.space,
        modifiers: <HotKeyModifier>[
          HotKeyModifier.control,
          HotKeyModifier.shift,
        ],
        scope: HotKeyScope.system,
      );
      await hotKeyManager.register(
        fixLast,
        keyDownHandler: (HotKey key) async => fixLastTokenNow(),
      );
      hotkeyReady = true;

      final HotKey fixSelected = HotKey(
        key: PhysicalKeyboardKey.space,
        modifiers: <HotKeyModifier>[
          HotKeyModifier.control,
          HotKeyModifier.alt,
        ],
        scope: HotKeyScope.system,
      );
      await hotKeyManager.register(
        fixSelected,
        keyDownHandler: (HotKey key) async => fixSelectedTextNow(),
      );
      selectedTextHotkeyReady = true;

      final HotKey showApp = HotKey(
        key: PhysicalKeyboardKey.keyS,
        modifiers: <HotKeyModifier>[
          HotKeyModifier.control,
          HotKeyModifier.alt,
        ],
        scope: HotKeyScope.system,
      );
      await hotKeyManager.register(
        showApp,
        keyDownHandler: (HotKey key) async => showWindow(),
      );
    } catch (_) {
      hotkeyReady = false;
      selectedTextHotkeyReady = false;
    }
  }

  Future<void> _setupTray() async {
    try {
      final String exeDir = File(Platform.resolvedExecutable).parent.path;
      final String sep = Platform.pathSeparator;
      final String assetName = Platform.isWindows ? 'tray_icon.ico' : 'tray_icon.png';
      final String iconPath = Platform.isMacOS
          ? '$exeDir${sep}..${sep}Frameworks${sep}App.framework${sep}Resources${sep}flutter_assets${sep}assets${sep}$assetName'
          : '$exeDir${sep}data${sep}flutter_assets${sep}assets${sep}$assetName';
      if (File(iconPath).existsSync()) {
        await trayManager.setIcon(iconPath);
      }
      if (!Platform.isLinux) {
        await trayManager.setToolTip('صَحِّح — تصحيح لغة الكيبورد');
      }
      await _refreshTrayMenu();
    } catch (_) {
      // Tray is optional; core correction keeps working without it.
    }
  }

  Future<void> _refreshTrayMenu() async {
    try {
      await trayManager.setContextMenu(
        Menu(
          items: <MenuItem>[
            MenuItem(key: 'show', label: 'فتح صَحِّح'),
            MenuItem.separator(),
            MenuItem(key: 'fix', label: 'تصحيح آخر كلمة'),
            MenuItem(key: 'fix_selected', label: 'تصحيح النص المحدد'),
            MenuItem.separator(),
            MenuItem(
              key: suggestionsPaused ? 'resume' : 'pause',
              label: suggestionsPaused ? 'استئناف الاقتراحات' : 'إيقاف الاقتراحات 10 دقائق',
            ),
            MenuItem.separator(),
            MenuItem(key: 'exit', label: 'خروج'),
          ],
        ),
      );
    } catch (_) {}
  }

  Future<void> handleTrayAction(String key) async {
    switch (key) {
      case 'show':
        await showWindow();
        break;
      case 'fix':
        await fixLastTokenNow();
        break;
      case 'fix_selected':
        await fixSelectedTextNow();
        break;
      case 'pause':
        await pauseSuggestions(const Duration(minutes: 10));
        break;
      case 'resume':
        await resumeSuggestions();
        break;
      case 'exit':
        await exitApp();
        break;
    }
  }

  Future<void> setMonitoring(bool value) async {
    if (!SmartKeyboardDesktop.automaticMonitoringSupported) {
      monitoring = false;
      lastStatus = Platform.isLinux
          ? 'المراقبة التلقائية غير متاحة على Linux في هذه النسخة؛ استخدم تصحيح النص المحدد أو المحول'
          : 'المراقبة التلقائية غير متاحة على هذا النظام';
      await _saveSettings();
      notifyListeners();
      return;
    }
    try {
      final bool ok = value
          ? await SmartKeyboardDesktop.startMonitoring()
          : await SmartKeyboardDesktop.stopMonitoring();
      monitoring = value ? ok : false;
      lastStatus = monitoring
          ? 'المراقبة الذكية تعمل الآن على ${SmartKeyboardDesktop.platformLabel}'
          : value
              ? (Platform.isMacOS
                  ? 'اسمح لـ «صَحِّح» من Accessibility/Input Monitoring ثم حاول مرة أخرى'
                  : 'تعذر تشغيل المراقبة الذكية')
              : 'المراقبة متوقفة';
    } catch (_) {
      monitoring = false;
      lastStatus = 'تعذر تغيير حالة المراقبة';
    }
    await _saveSettings();
    notifyListeners();
  }

  Future<void> setSmartSuggestions(bool value) async {
    smartSuggestions = value;
    if (!value) await rejectActiveSuggestion();
    await _saveSettings();
    notifyListeners();
  }

  Future<void> setSuggestionMode(String value) async {
    if (!<String>{'careful', 'balanced', 'arabicFirst'}.contains(value)) return;
    suggestionMode = value;
    await _saveSettings();
    notifyListeners();
  }

  Future<void> setHistoryEnabled(bool value) async {
    historyEnabled = value;
    if (!value) history.clear();
    await _saveSettings();
    notifyListeners();
  }

  Future<void> setLaunchOnStartup(bool value) async {
    if (Platform.isMacOS) {
      launchOnStartup = false;
      lastStatus = 'التشغيل مع بدء macOS غير مفعّل في النسخة صفر-إعدادات؛ يمكنك إضافته لاحقًا من إعدادات النظام';
      notifyListeners();
      return;
    }
    try {
      if (value) {
        await launchAtStartup.enable();
      } else {
        await launchAtStartup.disable();
      }
      launchOnStartup = await launchAtStartup.isEnabled();
      lastStatus = launchOnStartup
          ? 'سيعمل صَحِّح تلقائيًا مع بدء ${SmartKeyboardDesktop.platformLabel}'
          : 'تم إلغاء التشغيل التلقائي مع ${SmartKeyboardDesktop.platformLabel}';
    } catch (_) {
      lastStatus = 'تعذر تغيير إعداد التشغيل التلقائي';
    }
    notifyListeners();
  }

  Future<void> _saveSettings() async {
    await SettingsStore.save(<String, dynamic>{
      'monitoring': monitoring,
      'smartSuggestions': smartSuggestions,
      'suggestionMode': suggestionMode,
      'historyEnabled': historyEnabled,
      'ignoredWords': ignoredWords.toList()..sort(),
      'history': historyEnabled
          ? history.take(30).map((CorrectionRecord item) => item.toJson()).toList()
          : <Object>[],
    });
  }

  Future<void> fixLastTokenNow() async {
    if (!SmartKeyboardDesktop.automaticMonitoringSupported) {
      lastStatus = 'تصحيح آخر كلمة يحتاج المراقبة التلقائية؛ استخدم «تصحيح النص المحدد» بدلًا منه';
      notifyListeners();
      return;
    }
    if (activeSuggestion != null) {
      await acceptActiveSuggestion();
      return;
    }
    try {
      final bool ok = await SmartKeyboardDesktop.fixLastToken();
      if (ok) sessionCorrections++;
      lastStatus = ok
          ? 'تم تصحيح آخر كلمة — Ctrl + Shift + Space'
          : 'لا توجد كلمة حديثة قابلة للتصحيح الآن';
    } catch (_) {
      lastStatus = 'تعذر تنفيذ التصحيح السريع';
    }
    notifyListeners();
  }

  Future<void> fixSelectedTextNow() async {
    if (!SmartKeyboardDesktop.selectedTextCorrectionSupported) {
      lastStatus = Platform.isLinux
          ? 'Wayland يمنع التحكم العام بالنص المحدد؛ استخدم المحول اليدوي داخل صَحِّح'
          : 'تصحيح النص المحدد غير متاح على هذا النظام';
      notifyListeners();
      return;
    }
    try {
      final bool ok = await SmartKeyboardDesktop.fixSelectedText();
      if (ok) sessionCorrections++;
      lastStatus = ok
          ? 'تم تصحيح النص المحدد — Ctrl + Alt + Space'
          : 'حدد كلمة أو عبارة قابلة للتحويل ثم أعد المحاولة';
    } catch (_) {
      lastStatus = 'تعذر تصحيح النص المحدد في هذا البرنامج';
    }
    notifyListeners();
  }

  Future<void> acceptActiveSuggestion() async {
    final SuggestionInfo? suggestion = activeSuggestion;
    if (suggestion == null) return;
    _clearNotificationOnly();
    bool ok = false;
    try {
      ok = await SmartKeyboardDesktop.acceptSuggestion(suggestion.id);
    } catch (_) {
      ok = false;
    }
    activeSuggestion = null;
    if (ok) {
      sessionCorrections++;
      await _recordCorrection(suggestion.source, suggestion.candidate);
      lastStatus = 'تم التصحيح: ${suggestion.candidate}';
    } else {
      lastStatus = 'انتهت صلاحية الاقتراح أو تحرك مؤشر الكتابة';
    }
    notifyListeners();
  }

  Future<void> rejectActiveSuggestion() async {
    final SuggestionInfo? suggestion = activeSuggestion;
    _clearNotificationOnly();
    activeSuggestion = null;
    if (suggestion != null) {
      try {
        await SmartKeyboardDesktop.rejectSuggestion(suggestion.id);
      } catch (_) {}
      lastStatus = 'تم تجاهل الاقتراح';
    }
    notifyListeners();
  }

  Future<void> ignoreActiveSource() async {
    final SuggestionInfo? suggestion = activeSuggestion;
    if (suggestion == null) return;
    ignoredWords.add(suggestion.source.trim().toLowerCase());
    await rejectActiveSuggestion();
    await _saveSettings();
    lastStatus = 'لن يتم اقتراح تصحيح «${suggestion.source}» مرة أخرى';
    notifyListeners();
  }

  Future<void> addIgnoredWord(String value) async {
    final String word = value.trim().toLowerCase();
    if (word.isEmpty) return;
    ignoredWords.add(word);
    await _saveSettings();
    notifyListeners();
  }

  Future<void> removeIgnoredWord(String value) async {
    ignoredWords.remove(value);
    await _saveSettings();
    notifyListeners();
  }

  Future<void> clearHistory() async {
    history.clear();
    await _saveSettings();
    lastStatus = 'تم مسح سجل التصحيحات المحلي';
    notifyListeners();
  }

  Future<void> pauseSuggestions(Duration duration) async {
    pausedUntil = DateTime.now().add(duration);
    _pauseTimer?.cancel();
    _pauseTimer = Timer(duration, () {
      pausedUntil = null;
      lastStatus = 'تم استئناف الاقتراحات الذكية';
      unawaited(_refreshTrayMenu());
      notifyListeners();
    });
    await rejectActiveSuggestion();
    lastStatus = 'تم إيقاف الاقتراحات مؤقتًا لمدة ${duration.inMinutes} دقائق';
    await _refreshTrayMenu();
    notifyListeners();
  }

  Future<void> resumeSuggestions() async {
    _pauseTimer?.cancel();
    pausedUntil = null;
    lastStatus = 'تم استئناف الاقتراحات الذكية';
    await _refreshTrayMenu();
    notifyListeners();
  }

  Future<void> _recordCorrection(String source, String candidate) async {
    if (!historyEnabled) return;
    history.insert(
      0,
      CorrectionRecord(
        source: source,
        candidate: candidate,
        createdAt: DateTime.now(),
      ),
    );
    if (history.length > 30) history.removeRange(30, history.length);
    await _saveSettings();
  }

  void _handleNativeEvent(Map<String, dynamic> event) {
    final String type = event['type']?.toString() ?? '';
    if (type == 'invalidated') {
      final int? id = event['id'] is int ? event['id'] as int : null;
      if (id != null && activeSuggestion?.id == id) {
        activeSuggestion = null;
        _clearNotificationOnly();
        notifyListeners();
      }
      return;
    }

    if (type != 'token' || !monitoring || !smartSuggestions) return;

    final int? id = event['id'] is int ? event['id'] as int : null;
    final String source = event['source']?.toString() ?? '';
    final String candidate = event['candidate']?.toString() ?? '';
    final String sourceLanguage = event['sourceLanguage']?.toString() ?? '';
    final bool likelyWrong = event['likelyWrong'] == true;
    if (id == null || source.trim().length < 3 || candidate.isEmpty) return;

    final String normalized = source.trim().toLowerCase();
    if (ignoredWords.contains(normalized)) return;

    bool shouldSuggest = likelyWrong;
    if (suggestionMode == 'careful') {
      shouldSuggest = likelyWrong && source.trim().length >= 4;
    } else if (suggestionMode == 'arabicFirst' && sourceLanguage == 'en') {
      shouldSuggest = true;
    }
    if (!shouldSuggest || suggestionsPaused) return;

    detectedSuggestions++;
    activeSuggestion = SuggestionInfo(
      id: id,
      source: source,
      candidate: candidate,
      sourceLanguage: sourceLanguage,
      createdAt: DateTime.now(),
    );
    lastStatus = 'اقتراح جاهز: $source → $candidate';
    notifyListeners();

    if (!notificationsReady) return;
    _showSuggestion(activeSuggestion!);
  }

  void _showSuggestion(SuggestionInfo suggestion) {
    _clearNotificationOnly();
    final String title = suggestion.sourceLanguage == 'en'
        ? 'هل كنت تقصد العربية؟'
        : 'هل كنت تقصد الإنجليزية؟';
    final LocalNotification notification = LocalNotification(
      title: title,
      body: '${suggestion.source}  →  ${suggestion.candidate}\nاضغط للتصحيح — أو افتح صَحِّح للمزيد',
    );
    _activeNotification = notification;

    notification.onClick = () async {
      if (activeSuggestion?.id != suggestion.id) return;
      await acceptActiveSuggestion();
      notification.close();
    };

    notification.onClose = (LocalNotificationCloseReason reason) {
      if (_activeNotification == notification) {
        _activeNotification = null;
      }
    };

    try {
      notification.show();
    } catch (_) {
      _activeNotification = null;
      notificationsReady = false;
      lastStatus = 'تم اكتشاف اقتراح. افتح التطبيق أو استخدم الاختصار.';
      notifyListeners();
    }
  }

  void _clearNotificationOnly() {
    final LocalNotification? notification = _activeNotification;
    _activeNotification = null;
    try {
      notification?.close();
    } catch (_) {}
  }

  Future<void> showWindow() async {
    try {
      await windowManager.show();
      await windowManager.focus();
    } catch (_) {}
  }

  Future<void> exitApp() async {
    _clearNotificationOnly();
    _pauseTimer?.cancel();
    try {
      await hotKeyManager.unregisterAll();
    } catch (_) {}
    try {
      await SmartKeyboardDesktop.stopMonitoring();
    } catch (_) {}
    try {
      await trayManager.destroy();
    } catch (_) {}
    await windowManager.destroy();
  }

  @override
  void dispose() {
    _pauseTimer?.cancel();
    _eventsSubscription?.cancel();
    super.dispose();
  }
}
