# جَذب · Jazb
رابط واحد… والباقي علينا — تطبيق ويندوز لتحميل الفيديو والصوت والقوائم بواجهة عربية أنيقة.

![Windows 10/11](assets/badge-windows.svg) ![Electron](assets/badge-electron.svg) ![MIT](assets/badge-license.svg) ![Version 1.0.0](assets/badge-version.svg)

![جذب — رابط واحد والباقي علينا](assets/readme-header.png)

<div dir="rtl">

## ما هو جَذب؟
جَذب تطبيق سطح مكتب مفتوح المصدر لويندوز 10 و11 (x64)، يجمع تنزيل الفيديو والصوت وإدارة قوائم التحميل في واجهة عربية RTL وإنجليزية LTR. يعتمد على yt-dlp وFFmpeg؛ توافر المواقع والجودات يتغير بحسب المصدر والمنطقة والصلاحيات.

## لقطات

![الرئيسية](assets/screenshot-01-home.png)

![تحميل فعلي وتقدم المهمة](assets/screenshot-02-downloading.png)

![اختيار عناصر الدفعة](assets/screenshot-03-playlist.png)

بقية الواجهات: [السجل](assets/screenshot-04-history.png) · [الإعدادات](assets/screenshot-05-settings.png) · [الوضع الفاتح](assets/screenshot-06-light.png) · [English](assets/screenshot-07-english.png).

## الميزات

- فيديو MP4 وMKV وWEBM، وصوت MP3 وM4A وWAV وFLAC؛ الجودة حسب المصدر.
- قوائم حتى 100 عنصر، تحديد نطاق وعكس التحديد وإعادة ترتيب ومعاينة أسماء الملفات.
- تحميل متزامن من 1 إلى 5 مهام، إيقاف واستئناف، وسجل مع بحث وتصدير JSON/CSV.
- استيراد TXT حتى 100 رابط فريد، وتحويل فيديو محلي باستخدام FFmpeg.
- وضع داكن وفاتح، إشعارات وصينية النظام، ولغتان دون CDN للخطوط.
- تحديث أدوات التحميل من الإعدادات، وحفظ الطابور محليًا واستعادته متوقفًا بعد إعادة التشغيل.
- تحديث التطبيق نفسه عبر GitHub Releases باستخدام electron-updater (نسخة المثبّت فقط): فحص عند التشغيل وكل 6 ساعات، ولا تنزيل ولا تثبيت دون موافقتك — راجع `UPDATE-AR.md`.

## كيف يعمل؟

1. ألصق الرابط أو اسحبه للنافذة؛ يعمل الاختصار Ctrl+V أيضًا.
2. راجع المعاينة، واختر الجودة والصيغة والعناصر المطلوبة ومجلد الحفظ.
3. ابدأ التحميل وتابع التقدم؛ افتح الملف أو المجلد عند الاكتمال.

يحتاج أول تشغيل إلى الإنترنت لتنزيل yt-dlp وFFmpeg وFFprobe من مصادرها الرسمية. لا تحتاج تثبيت Python أو FFmpeg يدويًا على ويندوز. استئناف الأجزاء يعتمد على الخادم والصيغة؛ قد تبدأ التحويلات مجددًا.

## التحميل
من [GitHub Releases](https://github.com/BakrFayez/jazb/releases/latest)، نزّل `Jazb-1.0.0-x64.exe` للتثبيت أو `Jazb-1.0.0-x64-portable.zip` للحزمة المحمولة، ثم شغّل `Jazb.exe` بعد فكها. قارن البصمات بملف SHA256SUMS المرفق بالإصدار. ملاحظة: التحديث التلقائي داخل التطبيق يعمل لنسخة المثبّت فقط؛ الحزمة المحمولة تُحدَّث يدويًا بتنزيل أحدث إصدار.

## البناء من المصدر
المتطلبات: Node.js 22.12 أو أحدث وnpm. المصدر موجود في جذر هذا المستودع؛ نفّذ الأوامر داخل المجلد الذي يحتوي `package.json`.

</div>

```sh
npm ci
npm run build
npm start
```

<div dir="rtl">

لإنتاج مثبت وحزمة Windows x64 من بيئة Windows مجهزة:

</div>

```sh
npm run dist:win
```

<div dir="rtl">

الناتج داخل `release/`. يوجد أيضًا `npm run dist:linux-win` لبناء NSIS عبر Linux مع `makensis`؛ هذا المسار يستخدم تعديل PE ولا يوقّع الملف. معاينة `npm run dev` وحدها لا تملك وظائف Electron IPC. الأوامر مطابقة لـ package.json. تم التحقق من بناء المصدر بنجاح (`npm ci` ثم `npm run build`) أثناء تجهيز هذا المستودع؛ مثبّت ويندوز المنشور في Releases هو بناء المطوّر ومتحقق من بصمته SHA-512 مقابل `latest.yml`.

## الإعدادات
افتح الإعدادات عبر Ctrl+, لتغيير المجلد والجودة والتزامن واللغة والمظهر والإشعارات وبدء التشغيل. مراقبة الحافظة اختيارية ومعطلة افتراضيًا. إعدادات الشبكة تشمل البروكسي والمهلة وIPv4 وكوكيز اختيارية؛ لا تشارك ملفات الكوكيز. اترك التحقق من SSL مفعّلًا. المجلد الافتراضي `Downloads\جذب`، وأدوات التحميل في `%APPDATA%\jazb\engines`.

## الخصوصية
يحفظ التطبيق الإعدادات والطابور والسجل محليًا. يتصل بمصادر المحتوى والمصغرات ومستودعات الأدوات عند الحاجة؛ الكوكيز تُستخدم محليًا ولا تُرفع إلى خادم جذب. قد تحتوي الروابط والسجلات على معلومات خاصة: احذفها قبل مشاركة تقرير أو أرشيف. هذه خلاصة سلوك المصدر المرفق، وليست تدقيقًا أمنيًا مستقلًا.

## الحدود

- حمّل فقط ما تملك حق تحميله. لا يتجاوز جذب DRM أو حماية المحتوى أو متطلبات الصلاحية.
- قد لا تعمل المواقع التي تتطلب تنفيذ JavaScript معقدًا أو تمنع أدوات التنزيل؛ دعم الموقع قابل للتغير.
- هذا الإصدار غير موقّع بشهادة توقيع تجاري، وقد يظهر تحذير Windows SmartScreen. تحقق من المصدر والبصمة قبل التشغيل؛ لا تتجاوز التحذير لملف مجهول.
- يحدّث جذب نفسه عبر GitHub Releases باستخدام electron-updater — لنسخة المثبّت (NSIS) فقط، والحزمة المحمولة خارج قناة التحديث. تحديث المحركات من الإعدادات مختلف عن تحديث التطبيق. لم يُتحقق من التثبيت على جهاز Windows فعلي ضمن هذه العدّة.
- حذف السجل لا يحذف ملفات التنزيل، والإلغاء قد يترك أجزاء `.part`.

## استكشاف الأعطال

| المشكلة | ما الذي تراجعه؟ |
| --- | --- |
| تجهيز الأدوات لا يكتمل | اتصال الإنترنت والبروكسي وجدار الحماية، ثم أعد المحاولة من الإعدادات. |
| رابط مرفوض أو بلا جودة متاحة | افتحه في المتصفح، تحقق من الصلاحية، وحدّث yt-dlp. المحتوى المحمي غير مدعوم. |
| فيديو بلا صوت أو تعذر الدمج | تحقق من اكتمال تجهيز FFmpeg والمساحة الحرة. |
| مهمة متوقفة بعد التشغيل | استأنفها من الطابور؛ الاستعادة المتوقفة مقصودة. |
| تعذر الحفظ | اختر مجلدًا قابلًا للكتابة وتحقق من المساحة والصلاحيات. |

للبلاغات: [Issues](https://github.com/BakrFayez/jazb/issues)، مع إصدار ويندوز والبرنامج وخطوات الإعادة ورسالة الخطأ بعد تنقيح البيانات الخاصة.

## شكر
بُني باستخدام [Electron](https://www.electronjs.org/)، React، TypeScript وVite، ومحرك [yt-dlp](https://github.com/yt-dlp/yt-dlp) و[FFmpeg](https://ffmpeg.org/). الخطوط Cairo وInter (SIL OFL)، وأيقونة GitHub من Primer Octicons (MIT). رخص المكونات مستقلة؛ قد تتضمن بنية FFmpeg مكونات GPL، فراجع ترخيص البنية قبل إعادة توزيعها. ترخيص شيفرة جذب: [MIT](LICENSE).

## المطور
**تم التطوير بواسطة بكر فايز**  
[![GitHub](assets/github.png) Bakr Fayez · BakrFayez](https://github.com/BakrFayez)

</div>

---

## English

### What is Jazb?
An open-source Windows 10/11 x64 desktop downloader for video, audio and playlists, with Arabic RTL and English LTR interfaces. **One link. We take care of the rest.**

### Screenshots
See the three screenshots above and the [English interface](assets/screenshot-07-english.png).

### Features
Video/audio formats, playlist selection, 1–5 concurrent downloads, resumable queue, searchable history, local conversion, dark/light themes and optional clipboard monitoring. Availability depends on the source.

### How it works
Paste a link, select quality/format and destination, then download. The first launch needs internet to install yt-dlp, FFmpeg and FFprobe.

### Download
Get the installer or the portable ZIP from [Releases](https://github.com/BakrFayez/jazb/releases/latest). Verify SHA-256 checksums against the SHA256SUMS file attached to the release. In-app automatic updates apply to the installer edition only; the portable ZIP is updated manually.

### Build from source
Requires Node.js 22.12+ and npm. From the repository root, run `npm ci`, `npm run build`, then `npm start`. On Windows, `npm run dist:win` creates artifacts in `release/`. Commands match package.json. The source build was verified (`npm ci` + `npm run build`) while preparing this repository; the published Windows installer is the developer's build, hash-verified (SHA-512) against latest.yml. No Windows installation test was run in this round.

### Settings
Use Ctrl+, for destination, quality, concurrency, theme, language and network preferences. Clipboard monitoring is optional and off by default.

### Privacy
Settings and history stay local. Media sources and tool repositories receive necessary network requests. Cookies remain local; redact private links and logs before sharing.

### Limitations
No DRM bypass or protected-content access. Download only authorized content. The unsigned release may trigger SmartScreen. Resume depends on the server. The app updates itself from GitHub Releases via electron-updater (checks on launch and every 6 hours; nothing downloads or installs without your approval; installer edition only — see UPDATE-AR.md). Engine updates are separate.

### Troubleshooting
Check connectivity, permissions, disk space and engine setup. Resume restored paused jobs manually. Report reproducible issues without private data via [Issues](https://github.com/BakrFayez/jazb/issues).

### Thanks
Electron, React, TypeScript, Vite, yt-dlp, FFmpeg, Cairo, Inter and Primer Octicons. Third-party licenses apply independently; Jazb uses [MIT](LICENSE).

### Developer
[![GitHub](assets/github.png) Developed by Bakr Fayez](https://github.com/BakrFayez)
