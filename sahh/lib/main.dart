import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'app_controller.dart';
import 'layout_mapper.dart';
import 'smart_keyboard_desktop.dart';

const String kAppName = 'صَحِّح';

Future<File> _startupLogFile() async {
  final String home = Platform.environment['HOME'] ?? Directory.current.path;
  late final Directory dir;
  if (Platform.isWindows) {
    final String base = Platform.environment['LOCALAPPDATA'] ??
        Platform.environment['APPDATA'] ??
        Directory.current.path;
    dir = Directory('$base${Platform.pathSeparator}Sahh');
  } else if (Platform.isMacOS) {
    dir = Directory(
      '$home${Platform.pathSeparator}Library${Platform.pathSeparator}'
      'Logs${Platform.pathSeparator}Sahh',
    );
  } else if (Platform.isLinux) {
    final String base = Platform.environment['XDG_STATE_HOME'] ??
        '$home${Platform.pathSeparator}.local${Platform.pathSeparator}state';
    dir = Directory('$base${Platform.pathSeparator}sahh');
  } else {
    dir = Directory('$home${Platform.pathSeparator}.sahh');
  }
  if (!await dir.exists()) await dir.create(recursive: true);
  return File('${dir.path}${Platform.pathSeparator}startup.log');
}

Future<void> _writeStartupLog(Object error, StackTrace stack) async {
  try {
    final File file = await _startupLogFile();
    await file.writeAsString(
      '[${DateTime.now().toIso8601String()}]\n$error\n$stack\n\n',
      mode: FileMode.append,
      flush: true,
    );
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    unawaited(_writeStartupLog(
        details.exception, details.stack ?? StackTrace.current));
  };

  bool windowManagerReady = false;
  try {
    await windowManager.ensureInitialized();
    windowManagerReady = true;
  } catch (error, stack) {
    await _writeStartupLog(error, stack);
  }

  final AppController controller = AppController();
  runApp(SahhApp(controller: controller));

  if (windowManagerReady) {
    const WindowOptions options = WindowOptions(
      size: Size(1080, 760),
      minimumSize: Size(860, 660),
      center: true,
      title: kAppName,
      skipTaskbar: false,
    );

    try {
      await windowManager.setPreventClose(true);
      await windowManager.waitUntilReadyToShow(options, () async {
        await windowManager.show();
        await windowManager.focus();
      });
    } catch (error, stack) {
      await _writeStartupLog(error, stack);
    }
  }
}

class SahhApp extends StatelessWidget {
  const SahhApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0A65C7),
      brightness: Brightness.light,
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: kAppName,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colors,
        scaffoldBackgroundColor: const Color(0xFFF5F8FC),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFD9E4F2)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFD9E4F2)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: colors.primary, width: 1.6),
          ),
        ),
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: HomePage(controller: controller),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WindowListener, TrayListener {
  int _pageIndex = 0;
  final TextEditingController _manualInput = TextEditingController();
  final TextEditingController _ignoreInput = TextEditingController();

  AppController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    try {
      windowManager.addListener(this);
    } catch (_) {}
    try {
      trayManager.addListener(this);
    } catch (_) {}
    unawaited(controller.initialize());
  }

  @override
  void dispose() {
    try {
      windowManager.removeListener(this);
    } catch (_) {}
    try {
      trayManager.removeListener(this);
    } catch (_) {}
    _manualInput.dispose();
    _ignoreInput.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  void onWindowClose() async {
    try {
      await windowManager.hide();
    } catch (_) {}
  }

  @override
  void onTrayIconMouseDown() => unawaited(controller.showWindow());

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    if (menuItem.key != null)
      unawaited(controller.handleTrayAction(menuItem.key!));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (BuildContext context, Widget? child) {
        return Scaffold(
          body: controller.initialized
              ? Row(
                  children: <Widget>[
                    _sideBar(),
                    Expanded(
                      child: Column(
                        children: <Widget>[
                          _topBar(),
                          Expanded(
                            child: SingleChildScrollView(
                              padding:
                                  const EdgeInsets.fromLTRB(22, 10, 22, 24),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 180),
                                child: _currentPage(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : const Center(child: CircularProgressIndicator()),
        );
      },
    );
  }

  Widget _sideBar() {
    return Container(
      width: 214,
      decoration: const BoxDecoration(
        color: Color(0xFF072A59),
        boxShadow: <BoxShadow>[
          BoxShadow(
              color: Color(0x14000000), blurRadius: 16, offset: Offset(-2, 0)),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 18, 14, 16),
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset('assets/app_icon.png',
                        width: 54, height: 54),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          kAppName,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'اكتب بثقة',
                          style:
                              TextStyle(color: Color(0xFFBBD5F6), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _navButton(0, Icons.home_rounded, 'الرئيسية'),
              _navButton(1, Icons.swap_horiz_rounded, 'المحول'),
              _navButton(2, Icons.history_rounded, 'السجل'),
              _navButton(3, Icons.settings_rounded, 'الإعدادات'),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      controller.monitoring
                          ? '● يعمل في الخلفية'
                          : (SmartKeyboardDesktop.automaticMonitoringSupported
                              ? '● المراقبة متوقفة'
                              : '● وضع التصحيح اليدوي'),
                      style: TextStyle(
                        color: controller.monitoring
                            ? const Color(0xFF76E6A6)
                            : const Color(0xFFFFB4AB),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'لا يرسل ما تكتبه للإنترنت',
                      style: TextStyle(color: Color(0xFFBBD5F6), fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                onPressed: _showHelpDialog,
                icon: const Icon(Icons.help_outline_rounded),
                label: const Text('دليل الاستخدام'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navButton(int index, IconData icon, String label) {
    final bool selected = _pageIndex == index;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? const Color(0xFF146FD1) : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () => setState(() => _pageIndex = index),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: <Widget>[
                Icon(icon,
                    color: selected ? Colors.white : const Color(0xFFC5DCF7)),
                const SizedBox(width: 11),
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? Colors.white : const Color(0xFFC5DCF7),
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      color: const Color(0xFFF5F8FC),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  <String>[
                    'لوحة التحكم',
                    'المحول الذكي',
                    'سجل التصحيحات',
                    'الإعدادات والاختصارات'
                  ][_pageIndex],
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  controller.lastStatus,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(color: Color(0xFF5C6B7A), fontSize: 12.5),
                ),
              ],
            ),
          ),
          _StatusPill(
            active: controller.monitoring && !controller.suggestionsPaused,
            text: controller.suggestionsPaused
                ? controller.pauseLabel
                : controller.monitoring
                    ? 'جاهز'
                    : 'متوقف',
          ),
        ],
      ),
    );
  }

  Widget _currentPage() {
    switch (_pageIndex) {
      case 1:
        return _converterPage(key: const ValueKey<String>('converter'));
      case 2:
        return _historyPage(key: const ValueKey<String>('history'));
      case 3:
        return _settingsPage(key: const ValueKey<String>('settings'));
      default:
        return _dashboardPage(key: const ValueKey<String>('dashboard'));
    }
  }

  Widget _dashboardPage({Key? key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _heroCard(),
        const SizedBox(height: 16),
        if (controller.activeSuggestion != null) ...<Widget>[
          _activeSuggestionCard(controller.activeSuggestion!),
          const SizedBox(height: 16),
        ],
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool narrow = constraints.maxWidth < 760;
            final List<Widget> metrics = <Widget>[
              _MetricCard(
                icon: Icons.check_circle_outline_rounded,
                value: '${controller.sessionCorrections}',
                label: 'تصحيح هذه الجلسة',
              ),
              _MetricCard(
                icon: Icons.auto_awesome_rounded,
                value: '${controller.detectedSuggestions}',
                label: 'اقتراح تم اكتشافه',
              ),
              _MetricCard(
                icon: Icons.block_rounded,
                value: '${controller.ignoredWords.length}',
                label: 'استثناء محفوظ',
              ),
            ];
            if (narrow) {
              return Column(
                children: metrics
                    .map((Widget item) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: item,
                        ))
                    .toList(),
              );
            }
            return Row(
              children: metrics
                  .map((Widget item) => Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: item,
                        ),
                      ))
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 16),
        _quickActionsCard(),
        const SizedBox(height: 16),
        _howToCard(),
      ],
    );
  }

  Widget _heroCard() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[Color(0xFF0A65C7), Color(0xFF073A79)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.asset('assets/app_icon.png', width: 86, height: 86),
          ),
          const SizedBox(width: 18),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'لا تقلق من لغة الكيبورد بعد الآن',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 7),
                Text(
                  'اكتب بشكل طبيعي. لو نسيت تحويل اللغة، سيقترح صَحِّح النتيجة ويترك القرار لك.',
                  style: TextStyle(color: Color(0xFFD8E9FF), height: 1.55),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF0A65C7),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            onPressed: controller.monitoring
                ? () => controller.setMonitoring(false)
                : () => controller.setMonitoring(true),
            icon: Icon(controller.monitoring
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded),
            label: Text(
                controller.monitoring ? 'إيقاف المراقبة' : 'تشغيل المراقبة'),
          ),
        ],
      ),
    );
  }

  Widget _activeSuggestionCard(SuggestionInfo suggestion) {
    return _SectionCard(
      title: 'اقتراح جاهز للتصحيح',
      icon: Icons.auto_fix_high_rounded,
      trailing: _StatusPill(active: true, text: suggestion.direction),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                  child: _TextPreview(
                      label: 'المكتوب',
                      value: suggestion.source,
                      warning: true)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Icon(Icons.arrow_back_rounded,
                    size: 30, color: Color(0xFF6B7A8B)),
              ),
              Expanded(
                  child: _TextPreview(
                      label: 'المقترح', value: suggestion.candidate)),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              FilledButton.icon(
                onPressed: controller.acceptActiveSuggestion,
                icon: const Icon(Icons.check_rounded),
                label: const Text('تصحيح الآن'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                      ClipboardData(text: suggestion.candidate));
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم نسخ النص المقترح')),
                    );
                  }
                },
                icon: const Icon(Icons.copy_rounded),
                label: const Text('نسخ المقترح'),
              ),
              OutlinedButton.icon(
                onPressed: controller.rejectActiveSuggestion,
                icon: const Icon(Icons.close_rounded),
                label: const Text('تجاهل'),
              ),
              TextButton.icon(
                onPressed: controller.ignoreActiveSource,
                icon: const Icon(Icons.visibility_off_outlined),
                label: const Text('لا تقترح هذه الكلمة مجددًا'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'نصيحة: إذا كان الاقتراح قديمًا أو حرّكت مؤشر الكتابة، تجاهله واستخدم «تصحيح النص المحدد» بدلًا منه.',
            style: TextStyle(color: Color(0xFF667788), fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _quickActionsCard() {
    return _SectionCard(
      title: 'إجراءات سريعة',
      icon: Icons.flash_on_rounded,
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: <Widget>[
          _ActionTile(
            icon: Icons.auto_fix_high_rounded,
            title: 'صحّح آخر كلمة',
            subtitle: 'Ctrl + Shift + Space',
            onTap: controller.fixLastTokenNow,
          ),
          _ActionTile(
            icon: Icons.select_all_rounded,
            title: 'صحّح النص المحدد',
            subtitle: 'حدد النص ثم Ctrl + Alt + Space',
            onTap: _showHelpDialog,
          ),
          _ActionTile(
            icon: controller.suggestionsPaused
                ? Icons.play_arrow_rounded
                : Icons.snooze_rounded,
            title: controller.suggestionsPaused
                ? 'استئناف الاقتراحات'
                : 'هدوء 10 دقائق',
            subtitle: controller.suggestionsPaused
                ? 'استئناف فورًا'
                : 'بدون إيقاف المحرك',
            onTap: controller.suggestionsPaused
                ? controller.resumeSuggestions
                : () =>
                    controller.pauseSuggestions(const Duration(minutes: 10)),
          ),
          _ActionTile(
            icon: Icons.swap_horiz_rounded,
            title: 'محول يدوي',
            subtitle: 'جرّب أي نص قبل استبداله',
            onTap: () async {
              setState(() => _pageIndex = 1);
            },
          ),
        ],
      ),
    );
  }

  Widget _howToCard() {
    return _SectionCard(
      title: 'أسهل طريقة للاستخدام',
      icon: Icons.lightbulb_outline_rounded,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
              child: _Step(
                  number: '1',
                  title: 'اكتب عادي',
                  text:
                      'لا تغيّر عادتك في الكتابة. البرنامج يعمل في الخلفية.')),
          const SizedBox(width: 12),
          Expanded(
              child: _Step(
                  number: '2',
                  title: 'شاهد الاقتراح',
                  text: 'إذا اكتشف تخطيطًا خاطئًا سيظهر لك النص قبل تغييره.')),
          const SizedBox(width: 12),
          Expanded(
              child: _Step(
                  number: '3',
                  title: 'اختر ما يناسبك',
                  text: 'صحّح، انسخ، تجاهل، أو أضف الكلمة إلى الاستثناءات.')),
        ],
      ),
    );
  }

  Widget _converterPage({Key? key}) {
    final String input = _manualInput.text;
    final String output =
        input.trim().isEmpty ? '' : LayoutMapper.autoFix(input);
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SectionCard(
          title: 'المحول اليدوي الآمن',
          icon: Icons.swap_horiz_rounded,
          trailing: Text(
            LayoutMapper.directionLabel(input),
            style: const TextStyle(
                color: Color(0xFF607286), fontWeight: FontWeight.w600),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                'اكتب أو الصق أي كلمة أو جملة. سترى النتيجة قبل أن تنسخها، بدون تغيير أي شيء في برامجك.',
                style: TextStyle(color: Color(0xFF5F7082), height: 1.5),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _manualInput,
                minLines: 4,
                maxLines: 8,
                textDirection: LayoutMapper.containsArabic(input)
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'النص الأصلي',
                  hintText: 'مثال: hgsghl ugd;l',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                constraints: const BoxConstraints(minHeight: 120),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF7EF),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFBFE7CE)),
                ),
                child: SelectableText(
                  output.isEmpty ? 'ستظهر النتيجة هنا' : output,
                  textDirection: LayoutMapper.containsArabic(output)
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  style: TextStyle(
                    fontSize: output.isEmpty ? 15 : 22,
                    fontWeight:
                        output.isEmpty ? FontWeight.w400 : FontWeight.w700,
                    color: output.isEmpty
                        ? const Color(0xFF778899)
                        : const Color(0xFF126B38),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: output.isEmpty
                        ? null
                        : () async {
                            await Clipboard.setData(
                                ClipboardData(text: output));
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('تم نسخ النتيجة')),
                              );
                            }
                          },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('نسخ النتيجة'),
                  ),
                  OutlinedButton.icon(
                    onPressed: output.isEmpty
                        ? null
                        : () {
                            _manualInput.text = output;
                            _manualInput.selection =
                                TextSelection.collapsed(offset: output.length);
                            setState(() {});
                          },
                    icon: const Icon(Icons.swap_vert_rounded),
                    label: const Text('اجعل النتيجة هي الأصل'),
                  ),
                  TextButton.icon(
                    onPressed: input.isEmpty
                        ? null
                        : () {
                            _manualInput.clear();
                            setState(() {});
                          },
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('مسح'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: 'تصحيح نص محدد داخل أي برنامج',
          icon: Icons.select_all_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                'حدد الكلمة أو العبارة في Word أو المتصفح أو أي مربع كتابة، ثم اضغط الاختصار التالي. سيقرأ النص المحدد محليًا ويكتب المقابل في نفس المكان.',
                style: TextStyle(height: 1.55),
              ),
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerRight,
                child: _ShortcutChip(keys: <String>['Ctrl', 'Alt', 'Space']),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7E1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'مهم: استخدم الاختصار وأنت ما زلت داخل البرنامج الذي حددت فيه النص؛ فتح نافذة صَحِّح أولًا يلغي التحديد في بعض البرامج.',
                  style: TextStyle(height: 1.5),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _historyPage({Key? key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SectionCard(
          title: 'سجل التصحيحات المحلي',
          icon: Icons.history_rounded,
          trailing: controller.history.isEmpty
              ? null
              : TextButton.icon(
                  onPressed: controller.clearHistory,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('مسح السجل'),
                ),
          child: controller.history.isEmpty
              ? const _EmptyState(
                  icon: Icons.history_toggle_off_rounded,
                  title: 'لا توجد تصحيحات محفوظة بعد',
                  text: 'عند قبول اقتراح سيظهر هنا إذا كان حفظ السجل مفعّلًا.',
                )
              : Column(
                  children: controller.history
                      .map((CorrectionRecord record) =>
                          _HistoryRow(record: record))
                      .toList(),
                ),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: 'الخصوصية',
          icon: Icons.lock_outline_rounded,
          child: const Text(
            'السجل موجود على جهازك فقط داخل إعدادات التطبيق. لا يتم رفع الكلمات أو التصحيحات إلى خادم أو خدمة خارجية. يمكنك إيقاف السجل أو مسحه في أي وقت.',
            style: TextStyle(height: 1.6, color: Color(0xFF5F7082)),
          ),
        ),
      ],
    );
  }

  Widget _settingsPage({Key? key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SectionCard(
          title: 'الإعدادات الأساسية',
          icon: Icons.tune_rounded,
          child: Column(
            children: <Widget>[
              SwitchListTile(
                value: controller.monitoring,
                title: Text(
                    'مراقبة الكتابة تلقائيًا — ${SmartKeyboardDesktop.platformLabel}'),
                subtitle: Text(
                  SmartKeyboardDesktop.automaticMonitoringSupported
                      ? 'يكتشف نسيان تغيير لغة الكيبورد أثناء الكتابة في البرامج الأخرى'
                      : 'غير متاحة تلقائيًا على Linux؛ استخدم تصحيح النص المحدد أو المحول اليدوي',
                ),
                onChanged: SmartKeyboardDesktop.automaticMonitoringSupported
                    ? controller.setMonitoring
                    : null,
              ),
              const Divider(),
              SwitchListTile(
                value: controller.smartSuggestions,
                title: const Text('إظهار الاقتراحات الذكية'),
                subtitle: const Text(
                    'لا يغير النص تلقائيًا — أنت من يوافق على التصحيح'),
                onChanged: controller.monitoring
                    ? controller.setSmartSuggestions
                    : null,
              ),
              const Divider(),
              ListTile(
                title: const Text('حساسية الاكتشاف'),
                subtitle: const Text(
                    'ابدأ بالمتوازن. استخدم الحذر لو كانت لديك أسماء ومصطلحات كثيرة.'),
                trailing: DropdownButton<String>(
                  value: controller.suggestionMode,
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                        value: 'careful', child: Text('حذر')),
                    DropdownMenuItem<String>(
                        value: 'balanced', child: Text('متوازن')),
                    DropdownMenuItem<String>(
                        value: 'arabicFirst', child: Text('العربية أولًا')),
                  ],
                  onChanged: (String? value) {
                    if (value != null)
                      unawaited(controller.setSuggestionMode(value));
                  },
                ),
              ),
              const Divider(),
              SwitchListTile(
                value: controller.launchOnStartup,
                title:
                    Text('تشغيل مع بدء ${SmartKeyboardDesktop.platformLabel}'),
                subtitle: Text(
                  Platform.isMacOS
                      ? 'معطل افتراضيًا في نسخة macOS صفر-إعدادات'
                      : 'ابدأ صَحِّح تلقائيًا بعد تسجيل الدخول إلى النظام',
                ),
                onChanged:
                    Platform.isMacOS ? null : controller.setLaunchOnStartup,
              ),
              const Divider(),
              SwitchListTile(
                value: controller.historyEnabled,
                title: const Text('حفظ آخر التصحيحات محليًا'),
                subtitle: const Text('حتى 30 تصحيحًا على جهازك فقط'),
                onChanged: controller.setHistoryEnabled,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: 'قائمة الاستثناءات',
          icon: Icons.visibility_off_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                'أضف أسماء الأشخاص أو الاختصارات أو المصطلحات التي لا تريد أن يقترح البرنامج تغييرها.',
                style: TextStyle(color: Color(0xFF5F7082)),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _ignoreInput,
                      decoration: const InputDecoration(
                          hintText: 'مثال: chatgpt أو اسم مختصر'),
                      onSubmitted: (String value) => _addIgnoreWord(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _addIgnoreWord,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('إضافة'),
                  ),
                ],
              ),
              if (controller.ignoredWords.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: controller.ignoredWords
                      .map(
                        (String item) => InputChip(
                          label: Text(item),
                          onDeleted: () => controller.removeIgnoredWord(item),
                        ),
                      )
                      .toList(),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: 'الاختصارات',
          icon: Icons.keyboard_rounded,
          child: const Column(
            children: <Widget>[
              _ShortcutRow(
                title: 'تصحيح آخر كلمة / عبارة',
                keys: <String>['Ctrl', 'Shift', 'Space'],
              ),
              Divider(),
              _ShortcutRow(
                title: 'تصحيح النص المحدد',
                keys: <String>['Ctrl', 'Alt', 'Space'],
              ),
              Divider(),
              _ShortcutRow(
                title: 'فتح نافذة التطبيق',
                keys: <String>['Ctrl', 'Alt', 'S'],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: 'عن التطبيق',
          icon: Icons.info_outline_rounded,
          child: Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child:
                    Image.asset('assets/app_icon.png', width: 64, height: 64),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('صَحِّح 2.0',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 18)),
                    SizedBox(height: 4),
                    Text(
                        'مساعد محلي متعدد الأنظمة لتصحيح اختلاف تخطيط لوحة المفاتيح العربية والإنجليزية.'),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: _showHelpDialog,
                icon: const Icon(Icons.help_outline_rounded),
                label: const Text('شرح الاستخدام'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _addIgnoreWord() {
    final String value = _ignoreInput.text.trim();
    if (value.isEmpty) return;
    unawaited(controller.addIgnoredWord(value));
    _ignoreInput.clear();
  }

  Future<void> _showHelpDialog() async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child:
                    Image.asset('assets/app_icon.png', width: 42, height: 42),
              ),
              const SizedBox(width: 10),
              const Text('كيف تستخدم صَحِّح؟'),
            ],
          ),
          content: const SizedBox(
            width: 620,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _HelpPoint(
                  number: '1',
                  title: 'اكتب بشكل طبيعي',
                  text:
                      'التطبيق يراقب تخطيط الكيبورد محليًا في الخلفية ولا يرسل ما تكتبه للإنترنت.',
                ),
                _HelpPoint(
                  number: '2',
                  title: 'عند ظهور اقتراح',
                  text:
                      'يمكنك الضغط على إشعار النظام أو فتح التطبيق ورؤية المكتوب والمقترح قبل الموافقة.',
                ),
                _HelpPoint(
                  number: '3',
                  title: 'لو تريد كلمة بعينها',
                  text:
                      'حددها في البرنامج الذي تعمل عليه واضغط Ctrl + Alt + Space لتصحيح النص المحدد فقط.',
                ),
                _HelpPoint(
                  number: '4',
                  title: 'لو ظهرت اقتراحات مزعجة',
                  text:
                      'أضف المصطلح إلى الاستثناءات أو اختر وضع «حذر» أو أوقف الاقتراحات مؤقتًا لعشر دقائق.',
                ),
              ],
            ),
          ),
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('فهمت'),
            ),
          ],
        );
      },
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE0E8F2)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
              color: Color(0x0A0A2E57), blurRadius: 18, offset: Offset(0, 6)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFE9F3FF),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: const Color(0xFF0A65C7), size: 21),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard(
      {required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFE0E8F2)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF3FF),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: const Color(0xFF0A65C7)),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(value,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w900)),
              Text(label,
                  style: const TextStyle(
                      color: Color(0xFF68798B), fontSize: 12.5)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 205,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => unawaited(onTap()),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF7FAFE),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFDCE7F4)),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, color: const Color(0xFF0A65C7)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: const TextStyle(
                            fontSize: 11.5, color: Color(0xFF6E7F90))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TextPreview extends StatelessWidget {
  const _TextPreview(
      {required this.label, required this.value, this.warning = false});

  final String label;
  final String value;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: warning ? const Color(0xFFFFF7E1) : const Color(0xFFEAF7EF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: warning ? const Color(0xFFF0D58A) : const Color(0xFFBFE7CE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(label,
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF6A7A8A))),
          const SizedBox(height: 5),
          SelectableText(
            value,
            textDirection: LayoutMapper.containsArabic(value)
                ? TextDirection.rtl
                : TextDirection.ltr,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.text});

  final String number;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        CircleAvatar(
          radius: 16,
          backgroundColor: const Color(0xFF0A65C7),
          foregroundColor: Colors.white,
          child:
              Text(number, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 8),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(text,
            style: const TextStyle(
                color: Color(0xFF667788), height: 1.45, fontSize: 12.5)),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.active, required this.text});

  final bool active;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: active ? const Color(0xFFE7F7ED) : const Color(0xFFFFEFEF),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: active ? const Color(0xFF18A957) : const Color(0xFFD84A4A),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              color: active ? const Color(0xFF13713E) : const Color(0xFFA43131),
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortcutChip extends StatelessWidget {
  const _ShortcutChip({required this.keys});
  final List<String> keys;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        for (int i = 0; i < keys.length; i++) ...<Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFEDF4FC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFD4E2F1)),
            ),
            child: Text(keys[i],
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          if (i != keys.length - 1)
            const Text('+', style: TextStyle(color: Color(0xFF667788))),
        ],
      ],
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({required this.title, required this.keys});
  final String title;
  final List<String> keys;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(
              child: Text(title,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
          _ShortcutChip(keys: keys),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.record});
  final CorrectionRecord record;

  @override
  Widget build(BuildContext context) {
    String two(int value) => value.toString().padLeft(2, '0');
    final String time =
        '${two(record.createdAt.hour)}:${two(record.createdAt.minute)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFD),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFE1E9F2)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.check_circle_rounded, color: Color(0xFF18A957)),
          const SizedBox(width: 10),
          Expanded(child: SelectableText(record.source, maxLines: 2)),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: Icon(Icons.arrow_back_rounded, color: Color(0xFF758596)),
          ),
          Expanded(
            child: SelectableText(
              record.candidate,
              maxLines: 2,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 10),
          Text(time,
              style: const TextStyle(color: Color(0xFF718194), fontSize: 11)),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(
      {required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: <Widget>[
          Icon(icon, size: 48, color: const Color(0xFF9EB0C4)),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF728396))),
        ],
      ),
    );
  }
}

class _HelpPoint extends StatelessWidget {
  const _HelpPoint(
      {required this.number, required this.title, required this.text});
  final String number;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          CircleAvatar(
            radius: 16,
            backgroundColor: const Color(0xFF0A65C7),
            foregroundColor: Colors.white,
            child: Text(number,
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(text,
                    style:
                        const TextStyle(height: 1.5, color: Color(0xFF607286))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
