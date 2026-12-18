# نقل الصور والفيديو والصوت إلى Cloudflare R2

## الفكرة باختصار
- **العرض:** الزوار يشوفون الملفات من `media.azzamah.com` (مربوط بالـ bucket مباشرة، بدون Worker، فما يستهلك حد الطلبات اليومي).
- **الرفع والحذف:** التطبيق يرسل الملف لـ `media-api.azzamah.com` (هذا الـ Worker). يتأكد إن المستخدم مسجّل دخول عند Supabase، ويفحص النوع والحجم، ويحذف الملف لصاحبه فقط.
- **النقل:** نفس الـ Worker ينسخ الملفات القديمة من Supabase إلى R2 بكلمة سر، بدون ما يحذف شي من Supabase.
- صفحات الدعوات HTML تبقى في Supabase مثل ما هي.

حدود الخطة المجانية في R2: ‏10 جيجا تخزين، ومليون رفع و10 ملايين قراءة بالشهر، والتحميل للزوار مجاني. Cloudflare تطلب **إضافة وسيلة دفع** قبل تفعيل R2 حتى لو بتبقى ضمن المجاني.

## خطواتك بالترتيب

### 1) إنشاء الـ bucket (لوحة Cloudflare)
1. **R2 Object Storage** ← فعّله (هنا يطلب وسيلة الدفع).
2. **Create bucket** ← الاسم: `azzamah-media` ← Create.

### 2) ربط دومين العرض
1. افتح `azzamah-media` ← **Settings** ← **Custom Domains** ← **Connect Domain**.
2. اكتب `media.azzamah.com` ← Continue ← Connect.

### 3) السماح للموقع يقرأ الملفات (CORS)
في نفس **Settings** ← **CORS Policy** ← Add/Edit، والصق:
```json
[
  {
    "AllowedOrigins": ["*"],
    "AllowedMethods": ["GET", "HEAD"],
    "AllowedHeaders": ["*"],
    "MaxAgeSeconds": 86400
  }
]
```

### 4) نشر الـ Worker (من اللابتوب)
يحتاج Node.js. افتح PowerShell داخل مجلد `media-worker` في المشروع:
```powershell
npx wrangler login
npx wrangler deploy
```
`login` يفتح المتصفح تسجّل فيه دخولك لـ Cloudflare وتوافق. بعد `deploy` افتح https://media-api.azzamah.com لازم يطلع `{"ok":true}`.

### 5) الأسرار (ما ترسلها لأحد، ولا لي)
اعمل كلمة سر للنقل:
```powershell
[guid]::NewGuid().ToString("N") + [guid]::NewGuid().ToString("N")
```
انسخ الناتج واحفظه عندك، بعدين:
```powershell
npx wrangler secret put MIGRATE_TOKEN
```
والصق الكلمة لما يطلب.

ومفتاح Supabase السري (من Supabase ← Project Settings ← API Keys ← مفتاح **service_role** أو **secret**):
```powershell
npx wrangler secret put SUPABASE_SERVICE_KEY
```

### 6) نقل الملفات القديمة
```powershell
powershell -ExecutionPolicy Bypass -File .\migrate.ps1 -Token "كلمة_السر_من_خطوة_5"
```
آمن تعيده أكثر من مرة: الملف المنقول يتخطّاه. لازم آخر سطر يقول **الفاشل: 0**.
للتأكد افتح أي صورة قديمة بعد تغيير بداية رابطها إلى `https://media.azzamah.com/covers/...`.

### 7) تشغيل R2 في التطبيق
كلّمني وأقلب `_r2Enabled` إلى `true` في `lib/services/storage_service.dart` بطلب دمج صغير. بعد الدمج:
- انشر نسخة الويب كالعادة (Firebase).
- ابنِ APK جديد برقم إصدار أعلى ووزّعه.

### 8) تحويل الروابط المحفوظة
1. شغّل `migrate.ps1` مرة ثانية (يلقط اللي انرفع لـ Supabase قبل التحديث).
2. في Supabase ← SQL Editor شغّل `rewrite_urls.sql` على 3 خطوات كما هو مكتوب فيه. آخر خطوة لازم تطلع 0.

تقدر تعيد الخطوتين هذي بعدين (مثلًا بعد ما الكل يحدّث الـ APK)، ما يضر.

### 9) لا تحذف شي من Supabase الحين
صفحات الدعوات المنشورة فيها الروابط القديمة، فالملفات القديمة لازم تبقى لين نعيد نشر الصفحات. هذي خطوة لاحقة.

## للتراجع
- اقلب `_r2Enabled` إلى `false` وانشر: الرفع يرجع لـ Supabase.
- في `rewrite_urls.sql` قسم تراجع يرجّع الروابط القديمة.
- ملفات R2 تقدر تحذفها من اللوحة، وملفات Supabase ما انحذفت أصلًا.

## الحذف التلقائي بعد 30 يوم

الـ Worker يشتغل كل ساعة ويحذف كل بيانات الدعوة اللي جا وقت حذفها:

- **متى:** بعد يوم المناسبة بـ 30 يوم. الحجز اللي ما انتدفع: بعد حفظه بـ 30 يوم. الدعوة المدفوعة اللي ما فيها تاريخ مناسبة: بعد حفظها بـ 90 يوم.
- **من Supabase:** صف الدعوة، ردود الحضور، قائمة الضيوف والتذاكر، رمز بوابة العميل، سجل فتح الدعوة، وصفحة الدعوة HTML، وصورها وفيديوها وصوتها لو كانت هناك.
- **من Cloudflare R2:** صور الدعوة وفيديوها وصوتها.
- **من كاش Cloudflare:** نفس الملفات ورابط صفحة الدعوة، عشان ما تظل نسخة مخزنة تطلع للناس.

ما ينحذف: أي ملف تستخدمه دعوة ثانية أو قالب، والأصوات الجاهزة، والخطوط، وحساب صاحب الدعوة. يبقى سطر في `invitation_deletion_log` فيه رقم الدعوة وتاريخها وعدد ملفاتها بس، بدون أسماء أو أرقام.

الحذف نهائي وما يرجع.

### خطواتك بالترتيب
1. شغّل `security-fix/phase21_auto_delete_all.sql` في Supabase (SQL Editor). ما يحذف شي، يجهّز الدوال بس.
2. شوف المعاينة في نفس الـ SQL Editor (قراءة بس). الاستعلامين مكتوبين آخر الملف: كم دعوة بتنحذف أول ما يشتغل، وأسماءها.
3. سوّ توكن لمسح الكاش في Cloudflare: My Profile > API Tokens > Create Token > Custom token، الصلاحية **Zone > Cache Purge > Purge**، والدومين **azzamah.com** بس. وانسخ **Zone ID** من صفحة azzamah.com (Overview، يمين تحت).
4. من مجلد `media-worker` أضف السرّين وانشر:
   ```powershell
   npx wrangler secret put CF_ZONE_ID
   npx wrangler secret put CF_PURGE_TOKEN
   npx wrangler deploy
   ```
   `AUTO_DELETE` صار `"on"` في `wrangler.toml`، فالحذف يبدأ من أول ساعة بعد النشر.
5. تأكد إن كل شي جاهز (بدون حذف). استخدم نفس كلمة سر النقل:
   ```powershell
   Invoke-RestMethod -Uri https://media-api.azzamah.com/admin/deletion-preview -Headers @{ "X-Migrate-Token" = "كلمة_السر" } | ConvertTo-Json -Depth 5
   ```
   لازم يطلع `autoDelete: on` و `cachePurge: ready`.

لإيقافه بأي وقت: غيّر `AUTO_DELETE` إلى `"off"` وانشر.

يحذف 10 دعوات بالتشغيل الواحد (حد الـ Worker المجاني)، يعني 240 باليوم. سجل كل تشغيل في Cloudflare > Workers > azzamah-media-api > Logs.
