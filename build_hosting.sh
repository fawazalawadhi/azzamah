#!/bin/bash
# ==============================================================================
# يجهّز مجلد public/ الكامل الجاهز للرفع بأمر: firebase deploy --only hosting
#
# البنية النهائية:
#   public/
#     index.html          <- الصفحة الثابتة (من marketing-site/)
#     assets/...           <- صور وخطوط الصفحة الثابتة
#     app/                 <- ناتج بناء Flutter web كامل
#       index.html
#       main.dart.js
#       assets/...
#       canvaskit/...
#
# يشترط تشغيله من جذر المشروع (نفس مجلد pubspec.yaml).
# ==============================================================================
set -e

echo "1) تنظيف public/app القديم..."
# ما نمسح public/ كله: فيه صفحات ثابتة ما تجي من marketing-site
# (تذكرة الضيف g/ وبوابة الحارس guard/ وصفحة الردود r/ و vendor/ و brand/)
rm -rf public/app
mkdir -p public

echo "2) نسخ الصفحة الثابتة..."
cp -r marketing-site/* public/

echo "3) بناء تطبيق Flutter web مع base-href=/app/ ..."
# ملاحظة: MSYS_NO_PATHCONV=1 ضرورية لو تشغّل هذا السكربت من Git Bash على
# ويندوز - بدونها، Git Bash يحوّل "/app/" تلقائياً لمسار ويندوز خاطئ
# (مثلاً C:/Program Files/Git/app/) ويفشل الأمر. على ماك/لينكس هذا
# المتغيّر بدون أي تأثير، فالسطر آمن على كل الأنظمة.
MSYS_NO_PATHCONV=1 flutter build web --release --base-href=/app/

echo "4) نسخ ناتج البناء لمسار public/app ..."
mkdir -p public/app
cp -r build/web/* public/app/

echo "5) بناء مولّد الدعوة للويب (صفحات الدعوة السريعة public/q/) ..."
./tool/build_web_generator.sh

# ملاحظة: ملف تطبيق الأندرويد (APK) ما يُرفع مع الموقع. مكانه Cloudflare R2
# (التحميل منه مجاني) على https://media.azzamah.com/app/azzamah.apk،
# ورابط azzamah.com/download/azzamah.apk يحوّل له (firebase.json).
# الخطوات في download/README.md.

echo "تم. راجع مجلد public/ ثم نفّذ: firebase deploy --only hosting"
