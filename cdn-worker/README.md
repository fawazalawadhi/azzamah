# CDN Worker — صور Supabase Storage

## خطوات الربط (تُنفَّذ مرة وحدة، من لوحة Cloudflare)

1. **DNS**: أضف سجل CNAME جديد `cdn.azzamah.com` → أي هدف مؤقت (Cloudflare
   يتجاهله لصالح الـWorker)، وتأكد إنه **مفعّل عليه Proxy (السحابة البرتقالية)**
   - نفس إعداد `invite.azzamah.com` الحالي بالضبط.
2. **Workers & Pages → Create Worker**: انشئ Worker جديد (مثلاً باسم
   `azzamah-cdn`)، والصق محتوى `worker.js` هذا كامل.
3. **Workers & Pages → azzamah-cdn → Settings → Triggers → Add Route**:
   أضف Route بالمسار `cdn.azzamah.com/*` مربوط بنفس الـWorker.
4. **Deploy**.

## اختبار

```
curl -I https://cdn.azzamah.com/covers/<اسم-ملف-فعلي-موجود>.jpg
```

أول طلب: `cf-cache-status: MISS`. طلب ثاني لنفس الملف: `cf-cache-status: HIT`.

## تفعيله بالتطبيق

بعد ما تتأكد إنه شغّال (الخطوة أعلاه)، افتح `lib/services/storage_service.dart`
وغيّر:

```dart
static const bool _cdnEnabled = false;
```

إلى `true`. من هذي اللحظة، كل صورة/فيديو/صوت **جديد** يترفع يرجع رابطه عبر
`cdn.azzamah.com` بدل رابط Supabase المباشر. الملفات القديمة المرفوعة قبل
التفعيل تبقى تعمل بروابطها الأصلية (Supabase) بدون أي مشكلة - ما تحتاج أي
هجرة أو تعديل عليها، لأن `cdn.azzamah.com/<bucket>/<path>` يعيد نفس الملف
بنفس المسار بالضبط، فحتى لو فعّلتها لاحقًا على قوالب قديمة يدويًا (بإعادة
توليد المصغّرة مثلاً) بيشتغل نفس الشيء.

## ملاحظة أمان

الـWorker يسمح فقط بمسارات الباكتات `covers` و`videos` و`audio` (القائمة
`ALLOWED_BUCKETS` بأعلى `worker.js`) - أي مسار غير هذي يرجع 404 فورًا، عشان
ما يتحول الـWorker لبروكسي مفتوح على أي مسار بمشروع Supabase.
