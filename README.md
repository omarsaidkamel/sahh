# صَحِّح — Sahh

<p align="center"><img src="Sahh_Icon.png" width="112" alt="Sahh application icon"></p>

**Fix Arabic/English text typed with the wrong keyboard layout — locally on your desktop.**

[Download](https://github.com/omarsaidkamel/sahh/releases/latest) · [Source build](#البناء-من-المصدر) · [Release guide](docs/PUBLISHING.md)

## Quick example | مثال سريع

| Typed with the wrong layout | Corrected text |
| --- | --- |
| `hgsghl ugd;l` | السلام عليكم |

For a first try, open the manual converter with a short sample sentence. On supported Windows and Linux/X11 sessions, select text and use **Ctrl + Alt + Space**. Windows also supports **Ctrl + Shift + Space** for the last-word/suggestion action. The platform details and privacy behavior are documented below.

### Developer map

- [`sahh/lib/`](sahh/lib/): Flutter desktop UI and application logic.
- [`sahh/test/`](sahh/test/): Dart/Flutter tests.
- [`sahh/packages/`](sahh/packages/): platform integration packages.
- [`docs/`](docs/): verification and release documentation.

The image above is the application's existing icon, not a screenshot. This documentation update did not rerun the release tests; the linked reports retain their original scope.

---

تطبيق سطح مكتب لتصحيح النص المكتوب بتخطيط لوحة مفاتيح خاطئ بين العربية والإنجليزية. مثال: `hgsghl ugd;l` ← `السلام عليكم`.

## التحميل والاستخدام

حمّل الملفات من [آخر إصدار على GitHub](https://github.com/omarsaidkamel/sahh/releases/latest). الإصدار **2.0.2** متاح الآن. لا تحتاج Flutter لتشغيل النسخ الجاهزة.

| النظام | الملف | التشغيل |
|---|---|---|
| Windows 10/11 — x64 | `Sahh-…-windows-x64.zip` | فك الضغط بالكامل وافتح `Sahh/smart_language.exe`. احتفظ بملفات DLL ومجلد data بجوار البرنامج. |
| Ubuntu 22.04+ — x64 | `Sahh-…-linux-amd64.deb` | ثبّت الحزمة بالأمر أدناه، ثم افتح Sahh من قائمة التطبيقات. |
| Linux متوافق — x64 | `Sahh-…-linux-x64.tar.gz` | فك الضغط وشغّل `./Sahh/smart_language` بعد تثبيت مكتبات التشغيل. |

```bash
sudo apt install ./Sahh-2.0.2-linux-amd64.deb
```

لحزمة Linux المضغوطة على Ubuntu/Debian:

```bash
sudo apt install libegl1 libgles2 libgtk-3-0 libkeybinder-3.0-0 libayatana-appindicator3-1 libnotify4 libx11-6 libxtst6
```

تتوفر بصمات الملفات في `SHA256SUMS.txt`. نسخة Windows غير موقعة رقميًا حاليًا، وقد يعرض النظام تحذيرًا من ناشر غير معروف.

روابط الإصدار 2.0.2: [Windows ZIP](https://github.com/omarsaidkamel/sahh/releases/download/v2.0.2/Sahh-2.0.2-windows-x64.zip) · [Linux DEB](https://github.com/omarsaidkamel/sahh/releases/download/v2.0.2/Sahh-2.0.2-linux-amd64.deb) · [Linux tar.gz](https://github.com/omarsaidkamel/sahh/releases/download/v2.0.2/Sahh-2.0.2-linux-x64.tar.gz).

## المزايا والاختصارات

- تحويل يدوي بين تخطيطي العربية والإنجليزية.
- `Ctrl + Alt + Space`: تصحيح النص المحدد على Windows وLinux/X11.
- `Ctrl + Shift + Space`: تصحيح آخر كلمة/اقتراح على Windows.
- `Ctrl + Alt + S`: إظهار النافذة عندما تدعم الجلسة الاختصارات العامة.
- أيقونة بجوار الساعة وإعدادات وسجل محلي اختياري. إغلاق النافذة يخفيها؛ للخروج استخدم قائمة أيقونة البرنامج.

على **Linux/X11** يتوفر تصحيح النص المحدد، ولا تتوفر المراقبة التلقائية. على **Wayland** يعمل المحول اليدوي، وتقيّد الجلسة الاختصارات العامة وقراءة النصوص وحقن ضغطات المفاتيح. قد تحتاج إضافة لدعم أيقونات AppIndicator في GNOME.

## الخصوصية

محرك التحويل محلي ولا يرسل النصوص إلى الإنترنت. ميزات التصحيح العام تتعامل مع ضغطات المفاتيح أو الحافظة؛ استخدمها باختيارك. السجل الاختياري قد يحتوي نصوصًا صححتها ويُحفظ محليًا مع الإعدادات. لا ترفق ملفات الإعدادات أو نصوصًا خاصة عند الإبلاغ عن مشكلة.

## البناء من المصدر

الكود داخل `sahh/`. استخدم Flutter **3.47.1** والأدوات الأصلية للنظام المستهدف، ثم:

```bash
cd sahh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build linux --release --no-pub
# على Windows: flutter build windows --release --no-pub
```

على Ubuntu/Debian يثبت `bash INSTALL_LINUX_DEPS.sh` مكتبات البناء. Windows يحتاج Visual Studio مع Desktop development with C++.

## المساهمة والإصدارات

مرحب بالتبليغ عن الأخطاء وطلبات التحسين وPull Requests. اذكر نظام التشغيل وإصدار التطبيق، وعلى Linux اذكر X11 أو Wayland. شغّل التحليل والاختبارات قبل إرسال التغيير.

يدير [سير عمل الإصدارات](.github/workflows/desktop-release.yml) فحص الكود وبناء المنصتين. نشر وسم مطابق للإصدار مثل `v2.0.2` ينشئ ملفات التحميل بعد نجاح البناءين. راجع [دليل النشر](docs/PUBLISHING.md).

## الترخيص

المشروع مفتوح المصدر بترخيص [MIT](LICENSE). تراخيص حزم Flutter الخارجية محفوظة في إشعارات التراخيص المضمّنة مع التطبيق.

تتضمن الحزم مجلد `licenses` لتراخيص Flutter ومحركه. ملفات Microsoft Visual C++ المصاحبة لنسخة Windows تخضع لترخيص Microsoft الخاص بها؛ ترخيص MIT يخص كود صحح.

## نتائج اختبار الإصدار

[تقرير اختبار Windows وLinux بالعربية](docs/TEST_REPORT_AR.md) · [التفاصيل والأدلة الفنية](docs/VERIFICATION.md).
