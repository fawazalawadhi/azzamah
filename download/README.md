# رفع تطبيق الأندرويد لصفحة التحميل

صفحة التحميل: `https://azzamah.com/download/`
رابط الملف الثابت: `https://azzamah.com/download/azzamah.apk`، وهذا الرابط يحوّل إلى
`https://media.azzamah.com/app/azzamah.apk` على Cloudflare R2.

الملف على R2 لأن التحميل منه مجاني. على Firebase Hosting، ملف 115 ميجا يخلّص حد النقل
اليومي للخطة المجانية (360 ميجا) بثلاث تحميلات تقريباً، وبعدها ممكن يوقف الموقع كله لين يتجدد الحد.

## كل ما تطلع نسخة جديدة
1. ابنِ: `flutter build apk --release`
2. ارفع الملف على R2 بنفس الاسم، بطريقة من الاثنتين:
   - **الأمر (أسهل للتحديث):**
     ```
     npx wrangler r2 object put azzamah-media/app/azzamah.apk --file build/app/outputs/flutter-apk/app-release.apk --content-type application/vnd.android.package-archive --cache-control no-cache --remote
     ```
   - **لوحة Cloudflare:** R2 ← `azzamah-media` ← افتح مجلد `app` (أو أنشئه) ← Upload ← اختر
     `app-release.apk` بعد ما تغيّر اسمه إلى `azzamah.apk`. لو رفعت من اللوحة، امسح الكاش
     للرابط من Caching ← Purge Cache عشان الناس تاخذ النسخة الجديدة فوراً.
3. افتح `https://azzamah.com/download/` من جوالك وتأكد إن الحجم ظاهر تحت الزر.

## شاشة «حدّث التطبيق»
حط نفس الرابط في Supabase مرة وحدة:
```sql
update public.app_config
set android_download_url = 'https://azzamah.com/download/azzamah.apk', updated_at = now()
where id = 1;
```
