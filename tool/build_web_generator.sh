#!/bin/bash
# ==============================================================================
# يبني نسخة الويب من مولّد صفحة الدعوة (بدون فلاتر) إلى ملف JavaScript واحد،
# وينسخ ملفات الخطوط المحلية جنبه. تستخدمها صفحات الدعوة السريعة في public/q/.
#
# يشترط تشغيله من جذر المشروع بعد "flutter pub get" (يستخدم dart اللي مع فلاتر).
# ==============================================================================
set -e

OUT=public/q
mkdir -p "$OUT"

echo "1) بناء مولّد الدعوة للويب..."
dart compile js -O2 --no-source-maps -o "$OUT/azzamah-generator.js" tool/web_generator.dart
rm -f "$OUT/azzamah-generator.js.deps"

echo "2) نسخ ملفات الخطوط المحلية..."
rm -rf "$OUT/fonts"
mkdir -p "$OUT/fonts"
cp -r assets/fonts/* "$OUT/fonts/"

echo "تم: $(du -h "$OUT/azzamah-generator.js" | cut -f1) للمولّد."
