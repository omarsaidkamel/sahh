صَحِّح 2.0.1 — إصلاح مسار Windows

على Windows شغّل RUN_WINDOWS.bat من المجلد الرئيسي.
السكربت ينشئ مسارًا قصيرًا مؤقتًا تلقائيًا لتجنب خطأ MSBuild الخاص بحد 260 حرفًا، حتى لو كان المشروع داخل Downloads.

صَحِّح 2.0 — مشروع واحد لـ Windows + macOS + Linux
==================================================

المشروع الفعلي داخل المجلد: sahh
نفس كود Flutter (lib/) ونفس محرك التحويل يُستخدمان على الأنظمة الثلاثة.

WINDOWS
-------
شغّل:
  RUN_WINDOWS.bat

macOS
-----
أول مرة اجعل الملف قابلًا للتنفيذ إن لزم:
  chmod +x RUN_MACOS.command BUILD_MACOS_RELEASE.command
ثم شغّل:
  ./RUN_MACOS.command

السكربت ينشئ macOS runner تلقائيًا باستخدام نسخة Flutter المثبتة على الـMac،
ويضبط إعدادات التطبيق اللازمة. عند تفعيل المراقبة اسمح لصَحِّح من
System Settings > Privacy & Security > Accessibility
وقد تحتاج أيضًا Input Monitoring.

LINUX (Ubuntu/Debian)
---------------------
أول مرة:
  chmod +x INSTALL_LINUX_DEPS.sh RUN_LINUX.sh BUILD_LINUX_RELEASE.sh
  ./INSTALL_LINUX_DEPS.sh
ثم:
  ./RUN_LINUX.sh

Linux/X11:
- التطبيق يعمل.
- المحول اليدوي يعمل.
- تصحيح النص المحدد Ctrl + Alt + Space متاح.

Linux/Wayland:
- التطبيق والمحول اليدوي يعملان.
- Wayland يقيد مراقبة/حقن لوحة المفاتيح عالميًا، لذلك هذه الوظائف لا تُفرض على النظام.

BUILD RELEASE
-------------
Windows: BUILD_WINDOWS_RELEASE.bat
macOS:   BUILD_MACOS_RELEASE.command (بعد RUN_MACOS.command مرة واحدة)
Linux:   ./BUILD_LINUX_RELEASE.sh

الاختصارات الأساسية
-------------------
Ctrl + Shift + Space : تصحيح آخر كلمة/اقتراح (Windows/macOS)
Ctrl + Alt + Space   : تصحيح النص المحدد (Windows/macOS/Linux X11)
Ctrl + Alt + S       : فتح صَحِّح

ملف المراجعة:
  sahh/VALIDATION_REPORT_CROSS_PLATFORM.txt
