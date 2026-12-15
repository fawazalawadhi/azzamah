# شاشة "حدّث التطبيق" (نسخة الـ APK فقط)

الكود صار داخل التطبيق: `lib/services/app_update_gate.dart`، وملفوف حول التطبيق في `lib/main.dart`.
الويب ما يتأثر. ورقم النسخة صار `1.0.1+2` (الرقم بعد `+` هو اللي تقارنه الشاشة).

## خطواتك
1. بعد الدمج، في Android Studio اضغط **Pub get** (أو `flutter pub get`) لأن فيه مكتبة جديدة `package_info_plus`.
2. في Supabase ← SQL Editor شغّل `update-gate/app_config.sql` مرة وحدة (جدول جديد، ما يلمس شي موجود).
3. ابنِ: `flutter build apk --release`، جرّبه على جوالك، ووزّعه بالرابط المباشر.
4. حط رابط التحميل في الجدول:
   ```sql
   update public.app_config
   set android_download_url = 'https://رابط-التحميل-حقك',
       android_latest_build = 2, updated_at = now()
   where id = 1;
   ```

## بعدين
- تنبيه اختياري (شريط تحت يقدر يقفله): ارفع `android_latest_build`.
- تحديث إجباري: ارفع `android_min_build` لرقم النسخة الجديدة.
- لو صار شي غلط: `update public.app_config set android_min_build = 0 where id = 1;`

## ملاحظات
- لو النت مقطوع أو الجدول مو موجود، التطبيق يفتح عادي.
- النسخ اللي عند الناس الحين ما فيها الشاشة، فهذي النسخة لازم توصلهم بنفسك مرة وحدة. بعدها أي تحديث تقدر تجبره من Supabase.
