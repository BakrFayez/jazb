# جَذب Jazb

[English](README.md) · [الموقع](https://bakrfayez.github.io/jazb/)

![واجهة جذب](assets/readme-header.png)

## التحميل

جَذب 1.0.2 لسطح المكتب متاح لويندوز ولينكس وماك، وجَذب للأندرويد على الإصدار 1.1. كل النسخ على [GitHub Releases](https://github.com/BakrFayez/jazb/releases). تحقّق من SHA-256 باستخدام `SHA256SUMS.txt` المرفق بكل إصدار.

- **ويندوز 10/11 (x64):** [المثبّت](https://github.com/BakrFayez/jazb/releases/download/v1.0.2/Jazb-1.0.2-x64.exe) مع تحديثات داخل التطبيق، أو [الحزمة المحمولة](https://github.com/BakrFayez/jazb/releases/download/v1.0.2/Jazb-1.0.2-x64-portable.zip) دون تثبيت.
- **أندرويد:** [ملف APK](https://github.com/BakrFayez/jazb/releases/download/android-v1.1/Jazb-Android-v1.1.apk) — يتطلب أندرويد 8.0 أو أحدث. تحديثات التطبيق تصل عبر قناة الإصدارات نفسها وتكون إجبارية عند نشرها.
- **لينكس:** [AppImage](https://github.com/BakrFayez/jazb/releases/download/v1.0.2/Jazb-1.0.2-x86_64.AppImage) يعمل دون تثبيت، و[حزمة .deb](https://github.com/BakrFayez/jazb/releases/download/v1.0.2/Jazb-1.0.2-amd64.deb) لديبيان/أوبونتو، و[tar.gz](https://github.com/BakrFayez/jazb/releases/download/v1.0.2/Jazb-1.0.2-x64.tar.gz).
- **ماك:** [Apple Silicon](https://github.com/BakrFayez/jazb/releases/download/v1.0.2/Jazb-1.0.2-arm64.zip) و[Intel](https://github.com/BakrFayez/jazb/releases/download/v1.0.2/Jazb-1.0.2-x64.zip) — نسخ غير موقعة؛ عند أول تشغيل اضغط بالزر الأيمن على التطبيق واختر «فتح».

تطبيق سطح مكتب Electron + TypeScript + Vite بواجهة عربية RTL وإنجليزية LTR. خط Cairo متغيّر محليًا (400/600/700/900)، وInter للإنجليزية والأرقام. يعمل دون CDN.

## الاستخدام
على Windows 10/11 x64، شغّل `Jazb-1.0.2-x64.exe` أو فك الحزمة المحمولة وشغّل `Jazb.exe`. لا يلزم Python أو FFmpeg على ويندوز؛ يُنزّل أول تشغيل yt-dlp وFFmpeg وFFprobe من مستودعاتها الرسمية إلى `%APPDATA%\jazb\engines` مع تقدم فعلي. **يلزم الإنترنت في أول تشغيل.** النسخة غير موقعة رقميًا وقد يحذر SmartScreen.

ألصق رابطًا بـ Ctrl+V في أي مكان أو اسحبه إلى النافذة؛ اختر الجودة والصيغة ومجلد الإخراج واضغط تحميل. الافتراضي مجلد `Downloads\جذب` الخاص بالمستخدم. غيّره من الرئيسية أو الإعدادات بمنتقي مجلد النظام. يدعم المحرك أكثر من 1000 موقع؛ الإتاحة تعتمد على الموقع والمنطقة والصلاحيات، ولا توجد تغطية لكل موقع بلا استثناء.

- قوائم حتى 100 عنصر: تحديد/نطاق/عكس، ترتيب بالسحب أو الاسم، ترقيم موحد ومعاينة، تزامن 1–5، إيقاف واستئناف الكل، ومجموعات في السجل.
- فيديو MP4/MKV/WEBM؛ صوت MP3/M4A/WAV/FLAC مع جودة صوت، وتحويل فيديو محلي بواسطة FFmpeg. جودة الفيديو المتاحة تأتي من المصدر. خيار «بدون إعادة ترميز» يحافظ على جودة المصدر؛ خفض دقة الملف المباشر يحتاج تعطيله.
- السجل: بحث وفلترة وتجميع بالتاريخ وفتح المجلد وإعادة التحميل وتصدير JSON/CSV. استيراد ملف TXT حتى 100 رابط فريد؛ يتم تنزيل الروابط مباشرة إلى الطابور دون شاشة اختيار لكل رابط.
- إعدادات الشبكة: بروكسي HTTP/SOCKS دون اعتماد داخل الرابط، مهلة، IPv4، كوكيز متصفح اختيارية أو Netscape، وتجاوز SSL اختياري. الكوكيز لا تُرفع لخادم؛ بعض المتصفحات تمنع فك تشفيرها.
- تنظيف روابط المشاركة والتتبع، مستخرج yt-dlp ثم محاولات كوكيز/ترويسات/اكتشاف HTML/HLS/مستخرج عام. الروابط المباشرة تُحمّل مع دعم Range إذا أتاحه الخادم. لا يوجد متصفح خفي لتنفيذ JavaScript المعقد.
- حفظ محلي للطابور والإعدادات باستبدال ذري لـ `state.json`. بعد إغلاق/انهيار تُستعاد العناصر غير المكتملة **متوقفة مؤقتًا**؛ اضغط استئناف. تُحفظ `.part`، لكن استئناف البايتات يعتمد على الخادم والصيغة. تحويلات FFmpeg قد تبدأ من جديد. الإلغاء لا يحذف الأجزاء؛ حذف السجل لا يحذف ملفاتك.
- تحديث أدوات التحميل من الإعدادات مع تقدم وحالة نجاح/فشل. تحديث التطبيق نفسه منفصل ويستخدم GitHub Releases عبر electron-updater؛ التثبيت من داخل التطبيق متاح لنسخة مثبّت ويندوز وAppImage على لينكس، أما الحزمة المحمولة و.deb وtar.gz ونسخ ماك غير الموقعة فتُحدّث بتنزيل الإصدار الجديد.
- إشعارات، tray، بدء مع ويندوز، مراقبة حافظة اختيارية ومعطلة افتراضيًا، تأكيد الإغلاق أثناء التحميل، وفحص أولي لمساحة حرة 100 MB (ليس ضمانًا لمساحة الملف كاملة).

الاختصارات: Ctrl+V، Ctrl+Enter للتحميل، Ctrl+, للإعدادات، Esc للرئيسية. تبديل اللغة من شريط العنوان أو الإعدادات. ملفات `src/locales/ar.json` و`en.json` لترجمة الواجهة، و`electron/locales/` لرسائل النظام. أسماء المنتجات والمطور تبقى كما هي.

## التشغيل والبناء
Node.js 22.12+ وnpm:
```
npm ci
npm run build
npm start
```
Electron يعرض renderer معزولًا؛ معاينة Vite وحدها لا تملك IPC. على Linux وmacOS يُستخدم FFmpeg النظامي إن وُجد، وإلا يُنزّله التطبيق تلقائيًا عند أول تشغيل.

المسار المستخدم فعليًا للبناء على Linux (NSIS وresedit، دون Wine):
```
npm run dist:linux-win
```
يُنتج electron-builder مجلد Windows x64 مع `signAndEditExecutable:false`، ثم يضيف resedit أيقونة ICO ذات 7 مقاسات وبيانات الناشر إلى PE، ويُنشئ makensis الأصلي المثبت العربي واختصارات سطح المكتب/ابدأ وإلغاء التثبيت. تُحفظ تنزيلات المستخدم عند إزالة البرنامج. `npm run dist:win` هو المسار الاعتيادي عبر electron-builder NSIS في بيئة Windows/Wine سليمة. الحزمة غير موقعة؛ واختُبر التثبيت والتشغيل والتحديث الداخلي من إصدار أقدم على جهاز Windows حقيقي في 2026-12-11.

## الاختبار
راجع `evidence/REPORT-AR.md` وملفات JSON. الاختبارات تفتح Electron الحقيقي في Xvfb وتُنزّل ملفات حقيقية؛ ليست mockups. لإعادة الاختبار:
```
python3 scripts/make-fixtures.py
npm run build
DISPLAY=:99 node scripts/integration.cjs
DISPLAY=:99 node scripts/product-check.cjs
```
يلزم Xvfb بدقة 1440×900، FFmpeg، وإنترنت. الاختبار يغيّر ملف تعريف خاصًا داخل `evidence/final-profile`، ويستخدم stub لنتيجة منتقي الملف/مجلد الحفظ فقط؛ لا يُزيّف التحميل أو تقدمه.

## الخصوصية والقانون
`contextIsolation=true`، `nodeIntegration=false`، sandbox، preload بقائمة IPC وفحص المرسل، CSP ومنع التنقل، وspawn دون shell. إعدادات وسجل محليان؛ المصغرات من مصادرها. سجلات تشخيص محلية مختصرة دون معاملات URL. لا تضمّن بياناتك الخاصة في أرشيف المصدر.

**حمّل فقط محتوى تملك حق تحميله. لا يتجاوز جَذب DRM.** yt-dlp (Unlicense)، Electron/React (MIT)، Cairo وInter (SIL OFL). FFmpeg على ويندوز من https://github.com/yt-dlp/FFmpeg-Builds وقد يتضمن GPL؛ وعلى macOS ولينكس من بنايات ffmpeg-static الثابتة عند غياب نسخة النظام؛ راجع المصادر وتراخيصها هناك. شعار GitHub الرسمي من Primer Octicons، يستخدم للإشارة إلى رابط المطور.


## تحديث البرنامج الداخلي

يُحدّث Jazb نفسه عبر `electron-updater` وGitHub Releases، مع موافقة قبل التنزيل وتقدم وإعادة تشغيل اختيارية، وبأداة التحديث المناسبة لكل نظام (NSIS لويندوز، وAppImage للينكس، وMacUpdater لماك). المصدر الافتراضي `BakrFayez/jazb` قابل للتغيير من `update.config.json` والإعدادات المتقدمة. راجع [دليل التحديث والإصدار وحدود الأمان](UPDATE-AR.md). التحقق SHA-512 يكشف تلف الحزمة، لكنه لا يعوّض توقيع الناشر؛ النسخ غير موقعة. أحدث إصدار: [v1.0.2](https://github.com/BakrFayez/jazb/releases/tag/v1.0.2).
