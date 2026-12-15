# صَحِّح 2.0 — Windows + macOS + Linux

مشروع Flutter Desktop واحد لتصحيح النص الذي كُتب بتخطيط لوحة مفاتيح خاطئ بين العربية والإنجليزية.

## المنصات

| النظام | تشغيل التطبيق | المراقبة التلقائية | تصحيح النص المحدد | المحول اليدوي |
|---|---:|---:|---:|---:|
| Windows | ✅ | ✅ | ✅ | ✅ |
| macOS | ✅ | ✅ بعد منح Accessibility/Input Monitoring | ✅ | ✅ |
| Linux X11 | ✅ | — | ✅ | ✅ |
| Linux Wayland | ✅ | — | محدود بسبب قيود Wayland | ✅ |

## Windows

من المجلد الأب شغّل:

```bat
RUN_WINDOWS.bat
```

أو داخل هذا المجلد:

```bat
RUN.bat
```

## macOS

من المجلد الأب شغّل `RUN_MACOS.command`.

الملف يقوم تلقائيًا أول مرة بـ:

1. إضافة macOS runner باستخدام نسخة Flutter المثبتة لديك.
2. تعطيل App Sandbox لأن ميزة التصحيح خارج التطبيق تحتاج Accessibility.
3. ضبط اسم التطبيق والأيقونة قدر الإمكان.
4. `flutter pub get`.
5. `flutter run -d macos`.

عند أول محاولة لتفعيل المراقبة، اسمح لـ **صَحِّح** من:

**System Settings → Privacy & Security → Accessibility**

وقد يظهر أيضًا ضمن **Input Monitoring** حسب نسخة macOS.

## Linux

على Ubuntu/Debian شغّل أول مرة من المجلد الأب:

```bash
chmod +x INSTALL_LINUX_DEPS.sh RUN_LINUX.sh
./INSTALL_LINUX_DEPS.sh
./RUN_LINUX.sh
```

الاعتمادات الإضافية مطلوبة للـHotkeys وTray وNotifications وX11 selected-text correction.

### X11

حدد كلمة أو عبارة في البرنامج الذي تعمل فيه واضغط:

`Ctrl + Alt + Space`

فيتم تحويل النص المحدد بين تخطيط العربية والإنجليزية.

### Wayland

Wayland مصمم لمنع التطبيقات العامة من التقاط أو حقن ضغطات لوحة المفاتيح عالميًا دون بروتوكول/تكامل خاص ببيئة سطح المكتب. لذلك يستمر **المحول اليدوي** والواجهة والسجل والإعدادات بالعمل، بينما التصحيح العام خارج التطبيق يكون محدودًا.

## الاختصارات

- `Ctrl + Shift + Space`: تصحيح آخر كلمة/اقتراح — Windows وmacOS.
- `Ctrl + Alt + Space`: تصحيح النص المحدد — Windows وmacOS وLinux/X11.
- `Ctrl + Alt + S`: فتح نافذة صَحِّح — عندما يدعم مدير الاختصارات النظام ذلك.

## الخصوصية

- محرك تحويل التخطيط محلي بالكامل.
- لا يتم إرسال النصوص إلى الإنترنت.
- سجل التصحيحات — إذا فُعّل — يحفظ محليًا فقط.

## البناء Release

- Windows: `BUILD_WINDOWS_RELEASE.bat` من المجلد الأب.
- macOS: شغّل `RUN_MACOS.command` مرة واحدة ثم `BUILD_MACOS_RELEASE.command`.
- Linux: `./BUILD_LINUX_RELEASE.sh`.

## ملاحظات تقنية

- Flutter يدعم Windows وmacOS وLinux كمنصات Desktop.
- Windows يستخدم Win32 low-level keyboard hook الموجود من النسخة المستقرة السابقة.
- macOS يستخدم CGEvent Tap وTIS input-source APIs.
- Linux/X11 يستخدم XTest + GTK clipboard لتصحيح النص المحدد.
