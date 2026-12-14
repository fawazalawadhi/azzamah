// Worker لباكتات صور/ملفات Supabase Storage العامة (covers, videos, audio).
// نفس فكرة الـWorker الموجود فعلاً لـinvite.azzamah.com (invitation-proxy)،
// بس هذا يقف أمام Supabase Storage مباشرة بدل ملف HTML واحد بالباكت.
//
// المسار: cdn.azzamah.com/<bucket>/<path>
// مثال:   cdn.azzamah.com/covers/9f1c...-thumb.jpg
//   يقابل تماماً رابط Supabase العام:
//   https://sayhaiiirpecqioxhcke.supabase.co/storage/v1/object/public/covers/9f1c...-thumb.jpg
//
// الفايدة: Cloudflare عنده نقاط حضور (PoPs) أقرب جغرافياً لليمن من مركز
// بيانات Supabase نفسه، فبمجرد ما أول زائر يجيب صورة معيّنة، تنكاش على
// حافة الشبكة القريبة، وأي زائر بعده (حتى من جهاز/متصفح مختلف) ياخذها من
// هناك مباشرة بدون ما تروح الطلبة لـSupabase أصلاً.

const SUPABASE_HOST = 'sayhaiiirpecqioxhcke.supabase.co';
const STORAGE_PREFIX = '/storage/v1/object/public';

// الباكتات المسموح تمريرها فقط - أي مسار غير هذي يترفض فورًا، عشان الـ
// Worker ما يتحول لبروكسي عام مفتوح لأي مسار على مشروع Supabase.
const ALLOWED_BUCKETS = new Set(['covers', 'videos', 'audio']);

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    const [, bucket] = url.pathname.split('/');

    if (!ALLOWED_BUCKETS.has(bucket)) {
      return new Response('Not found', { status: 404 });
    }

    const upstreamUrl = `https://${SUPABASE_HOST}${STORAGE_PREFIX}${url.pathname}`;

    // كاش Cloudflare الافتراضي (على مستوى نفس نقطة الحضور) - كل ملف
    // مرفوع باسم UUID فريد لا يتغيّر محتواه أبداً بعد الرفع (راجع
    // storage_service.dart)، فآمن تمامًا نكاشه طويل وبقوة.
    const cache = caches.default;
    const cacheKey = new Request(upstreamUrl, request);

    let response = await cache.match(cacheKey);
    if (response) return response;

    const upstreamResponse = await fetch(upstreamUrl, {
      cf: { cacheEverything: true, cacheTtl: 31536000 },
    });

    if (!upstreamResponse.ok) return upstreamResponse;

    response = new Response(upstreamResponse.body, upstreamResponse);
    response.headers.set('Cache-Control', 'public, max-age=31536000, immutable');
    response.headers.set('Access-Control-Allow-Origin', '*');

    ctx.waitUntil(cache.put(cacheKey, response.clone()));
    return response;
  },
};
