// azzamah-media-api
// - POST   /upload/<bucket>?ext=<ext>   رفع ملف (للمستخدم المسجّل فقط)
// - DELETE /object/<bucket>/<name>      حذف ملف (صاحبه فقط)
// - POST   /migrate/<bucket>?offset=N   نقل دفعة ملفات من Supabase (بكلمة سر)
// - GET    /admin/deletion-preview      وش الدعوات اللي جا وقت حذفها (بكلمة سر، بدون حذف)
// - كل ساعة (cron): يحذف بيانات الدعوات اللي جا وقت حذفها (بعد يوم
//   المناسبة بـ 30 يوم)، فقط لو AUTO_DELETE = "on"
//   (راجع security-fix/phase21_auto_delete_all.sql)
//
// القراءة ما تمر من هنا: الزوار يقرؤون من media.azzamah.com المربوط
// بالـ bucket مباشرة، عشان ما نستهلك حد طلبات الـ Worker اليومي.

const RULES = {
  covers: { exts: ['jpg', 'jpeg', 'png', 'webp', 'gif'], max: 3 * 1024 * 1024 },
  videos: { exts: ['mp4', 'mov', 'webm'], max: 15 * 1024 * 1024 },
  audio: { exts: ['mp3', 'wav', 'm4a', 'aac', 'ogg'], max: 8 * 1024 * 1024 },
};

// المخازن اللي ينقلها مسار النقل من Supabase (text_design = خطوط العناوين)
const MIGRATE_BUCKETS = ['covers', 'videos', 'audio', 'text_design'];

const CONTENT_TYPES = {
  jpg: 'image/jpeg', jpeg: 'image/jpeg', png: 'image/png', webp: 'image/webp', gif: 'image/gif',
  mp4: 'video/mp4', mov: 'video/quicktime', webm: 'video/webm',
  mp3: 'audio/mpeg', wav: 'audio/wav', m4a: 'audio/mp4', aac: 'audio/aac', ogg: 'audio/ogg',
  ttf: 'font/ttf', otf: 'font/otf', woff: 'font/woff', woff2: 'font/woff2',
};

const CACHE_FOREVER = 'public, max-age=31536000, immutable';
const MIGRATE_BATCH = 20;

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Authorization, Content-Type, X-Migrate-Token',
  'Access-Control-Max-Age': '86400',
};

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', ...CORS },
  });
}

function fail(status, message) {
  return json({ error: message }, status);
}

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });

    const url = new URL(request.url);
    const parts = url.pathname.split('/').filter(Boolean).map(decodeURIComponent);

    try {
      if (request.method === 'POST' && parts[0] === 'upload' && parts.length === 2) {
        return await handleUpload(request, env, parts[1], url);
      }
      if (request.method === 'DELETE' && parts[0] === 'object' && parts.length >= 3) {
        return await handleDelete(request, env, parts[1], parts.slice(2).join('/'));
      }
      if (request.method === 'POST' && parts[0] === 'migrate' && parts.length === 2) {
        return await handleMigrate(request, env, parts[1], url);
      }
      if (request.method === 'GET' && parts[0] === 'admin' && parts[1] === 'deletion-preview') {
        return await handleDeletionPreview(request, env);
      }
      if (request.method === 'GET' && parts.length === 0) return json({ ok: true });
      return fail(404, 'not found');
    } catch (e) {
      return fail(500, 'server error');
    }
  },

  // يشتغل حسب crons في wrangler.toml
  async scheduled(event, env, ctx) {
    ctx.waitUntil(runAutoDelete(env).then(
      (r) => console.log('auto-delete', JSON.stringify(r)),
      (e) => console.log('auto-delete failed', String(e && e.message || e)),
    ));
  },
};

// ---------------- الحذف التلقائي (phase21) ----------------

// نحدّ كل تشغيل بعدد قليل عشان نبقى تحت حد طلبات الـ Worker المجاني
const DELETE_BATCH = 10;
const SUPABASE_MEDIA_BUCKETS = ['covers', 'videos', 'audio'];

// رابط صفحة الدعوة اللي يفتحه الضيف (invitation-proxy)، عشان نمسحه من الكاش
const GUEST_PAGE_BASE = 'https://invite.azzamah.com/';
// Cloudflare يقبل 30 رابط بالطلب الواحد لمسح الكاش
const PURGE_CHUNK = 30;

// يمسح روابط من كاش Cloudflare، عشان الملف المحذوف ما يظل يطلع من نسخة
// مخزنة. يحتاج السرّين CF_ZONE_ID و CF_PURGE_TOKEN (README: الحذف التلقائي).
// يرجع 'skipped' لو السرّين مو موجودين، أو يرمي خطأ لو Cloudflare رفض.
async function purgeCache(env, urls) {
  if (!urls.length) return 'nothing';
  if (!env.CF_ZONE_ID || !env.CF_PURGE_TOKEN) return 'skipped';
  for (let i = 0; i < urls.length; i += PURGE_CHUNK) {
    const res = await fetch(`https://api.cloudflare.com/client/v4/zones/${env.CF_ZONE_ID}/purge_cache`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${env.CF_PURGE_TOKEN}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ files: urls.slice(i, i + PURGE_CHUNK) }),
    });
    if (!res.ok) throw new Error(`cache purge failed (${res.status})`);
  }
  return 'purged';
}

function serviceHeaders(env) {
  return {
    apikey: env.SUPABASE_SERVICE_KEY,
    Authorization: `Bearer ${env.SUPABASE_SERVICE_KEY}`,
    'Content-Type': 'application/json',
  };
}

async function serviceRpc(env, fn, body) {
  const res = await fetch(`${env.SUPABASE_URL}/rest/v1/rpc/${fn}`, {
    method: 'POST',
    headers: serviceHeaders(env),
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`${fn} failed (${res.status})`);
  return res.json();
}

// يحوّل رابط ملف إلى مكانه: R2 أو Supabase، أو null لو مو من ملفاتنا
function mediaLocation(env, url) {
  const r2 = `${env.PUBLIC_MEDIA_BASE}/`;
  if (url.startsWith(r2)) {
    const key = decodeURIComponent(url.slice(r2.length));
    const bucket = key.split('/')[0];
    if (!RULES[bucket] || key.includes('..')) return null;
    return { where: 'r2', key };
  }
  const sb = `${env.SUPABASE_URL}/storage/v1/object/public/`;
  if (url.startsWith(sb)) {
    const rest = decodeURIComponent(url.slice(sb.length));
    const i = rest.indexOf('/');
    const bucket = rest.slice(0, i);
    const path = rest.slice(i + 1);
    if (!SUPABASE_MEDIA_BUCKETS.includes(bucket) || !path || path.includes('..')) return null;
    return { where: 'supabase', bucket, path };
  }
  return null;
}

async function deleteSupabaseObjects(env, bucket, paths) {
  if (!paths.length) return;
  const res = await fetch(`${env.SUPABASE_URL}/storage/v1/object/${bucket}`, {
    method: 'DELETE',
    headers: serviceHeaders(env),
    body: JSON.stringify({ prefixes: paths }),
  });
  if (!res.ok) throw new Error(`storage delete ${bucket} failed (${res.status})`);
}

async function runAutoDelete(env) {
  if (env.AUTO_DELETE !== 'on') return { skipped: 'AUTO_DELETE is not on' };
  if (!env.SUPABASE_SERVICE_KEY) return { skipped: 'service key not set' };

  const due = await serviceRpc(env, 'deletion_due', { p_limit: DELETE_BATCH });
  const report = { due: due.length, deleted: 0, failed: [], cache: [] };

  for (const inv of due) {
    try {
      const media = Array.isArray(inv.media) ? inv.media : [];
      const bySupabaseBucket = {};
      const cachedUrls = [];
      for (const url of media) {
        const loc = mediaLocation(env, url);
        if (!loc) continue;
        if (loc.where === 'r2') {
          await env.MEDIA.delete(loc.key);
          cachedUrls.push(url);
        } else {
          (bySupabaseBucket[loc.bucket] ||= []).push(loc.path);
        }
      }
      for (const [bucket, paths] of Object.entries(bySupabaseBucket)) {
        await deleteSupabaseObjects(env, bucket, paths);
      }
      // صفحة الدعوة HTML
      if (typeof inv.slug === 'string' && /^[a-z0-9-]+$/i.test(inv.slug)) {
        await deleteSupabaseObjects(env, 'invitations-html', [`${inv.slug}.html`]);
        cachedUrls.push(GUEST_PAGE_BASE + inv.slug);
      }
      // مسح النسخ المخزنة في كاش Cloudflare. لو فشل ما يوقف الحذف (الملفات
      // انحذفت من مكانها)، بس ينكتب في التقرير.
      try {
        const c = await purgeCache(env, cachedUrls);
        if (c === 'skipped') report.cache.push({ id: inv.invitation_id, cache: 'skipped (no CF secrets)' });
      } catch (e) {
        report.cache.push({ id: inv.invitation_id, cache: String(e && e.message || e) });
      }
      // آخر خطوة: صف الدعوة (الضيوف والردود معه). لو فشل، يعيد المحاولة بكرة.
      const ok = await serviceRpc(env, 'purge_invitation', {
        p_invitation_id: inv.invitation_id,
        p_media_count: media.length,
      });
      if (ok === true) report.deleted++;
      else report.failed.push({ id: inv.invitation_id, reason: 'not due' });
    } catch (e) {
      report.failed.push({ id: inv.invitation_id, reason: String(e && e.message || e) });
    }
  }
  return report;
}

async function handleDeletionPreview(request, env) {
  const token = request.headers.get('X-Migrate-Token') || '';
  if (!env.MIGRATE_TOKEN || env.MIGRATE_TOKEN.length < 24 || !safeEqual(token, env.MIGRATE_TOKEN)) {
    return fail(401, 'bad token');
  }
  if (!env.SUPABASE_SERVICE_KEY) return fail(500, 'service key not set');
  const due = await serviceRpc(env, 'deletion_due', { p_limit: 50 });
  return json({
    autoDelete: env.AUTO_DELETE === 'on' ? 'on' : 'off',
    cachePurge: env.CF_ZONE_ID && env.CF_PURGE_TOKEN ? 'ready' : 'missing CF_ZONE_ID or CF_PURGE_TOKEN',
    count: due.length,
    invitations: due.map((d) => ({
      slug: d.slug,
      eventDate: d.event_date,
      files: Array.isArray(d.media) ? d.media.length : 0,
    })),
  });
}

// يتحقق من توكن المستخدم عند Supabase نفسه ويرجع رقمه، أو null
async function currentUserId(request, env) {
  const auth = request.headers.get('Authorization') || '';
  if (!auth.startsWith('Bearer ') || auth.length < 20) return null;
  const res = await fetch(`${env.SUPABASE_URL}/auth/v1/user`, {
    headers: { apikey: env.SUPABASE_ANON_KEY, Authorization: auth },
  });
  if (!res.ok) return null;
  const user = await res.json();
  return typeof user?.id === 'string' && user.id ? user.id : null;
}

async function handleUpload(request, env, bucket, url) {
  const rule = RULES[bucket];
  if (!rule) return fail(400, 'bucket not allowed');

  const ext = (url.searchParams.get('ext') || '').toLowerCase();
  if (!rule.exts.includes(ext)) return fail(400, 'file type not allowed');

  const declared = Number(request.headers.get('Content-Length') || '0');
  if (declared > rule.max) return fail(413, 'file too large');

  const userId = await currentUserId(request, env);
  if (!userId) return fail(401, 'sign in required');

  const bytes = new Uint8Array(await request.arrayBuffer());
  if (bytes.length === 0) return fail(400, 'empty file');
  if (bytes.length > rule.max) return fail(413, 'file too large');
  if (!looksLike(ext, bytes)) return fail(400, 'file content does not match its type');

  const name = `${crypto.randomUUID()}.${ext}`;
  const key = `${bucket}/${name}`;
  await env.MEDIA.put(key, bytes, {
    httpMetadata: { contentType: CONTENT_TYPES[ext], cacheControl: CACHE_FOREVER },
    customMetadata: { owner: userId },
  });

  return json({ url: `${env.PUBLIC_MEDIA_BASE}/${key}`, key });
}

async function handleDelete(request, env, bucket, name) {
  if (!RULES[bucket]) return fail(400, 'bucket not allowed');
  if (name.includes('..')) return fail(400, 'bad name');

  const userId = await currentUserId(request, env);
  if (!userId) return fail(401, 'sign in required');

  const key = `${bucket}/${name}`;
  const head = await env.MEDIA.head(key);
  if (!head) return json({ deleted: false, reason: 'not found' });

  // الملفات المنقولة من Supabase ما معها اسم صاحبها، فما تنحذف من هنا
  // (أأمن من إن أي مستخدم يقدر يحذف ملف قالب أو دعوة غيره).
  if (head.customMetadata?.owner !== userId) return fail(403, 'not the owner');

  await env.MEDIA.delete(key);
  return json({ deleted: true });
}

async function handleMigrate(request, env, bucket, url) {
  const token = request.headers.get('X-Migrate-Token') || '';
  if (!env.MIGRATE_TOKEN || env.MIGRATE_TOKEN.length < 24 || !safeEqual(token, env.MIGRATE_TOKEN)) {
    return fail(401, 'bad token');
  }
  if (!env.SUPABASE_SERVICE_KEY) return fail(500, 'service key not set');
  if (!MIGRATE_BUCKETS.includes(bucket)) return fail(400, 'bucket not allowed');

  const prefix = (url.searchParams.get('prefix') || '').replace(/^\/+|\/+$/g, '');
  const offset = Math.max(0, parseInt(url.searchParams.get('offset') || '0', 10) || 0);

  const listRes = await fetch(`${env.SUPABASE_URL}/storage/v1/object/list/${bucket}`, {
    method: 'POST',
    headers: {
      apikey: env.SUPABASE_SERVICE_KEY,
      Authorization: `Bearer ${env.SUPABASE_SERVICE_KEY}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ prefix, limit: MIGRATE_BATCH, offset, sortBy: { column: 'name', order: 'asc' } }),
  });
  if (!listRes.ok) return fail(502, `supabase list failed (${listRes.status})`);
  const items = await listRes.json();

  const result = { bucket, prefix, offset, copied: 0, alreadyThere: 0, failed: [], folders: [] };

  for (const item of items) {
    const path = prefix ? `${prefix}/${item.name}` : item.name;
    // العنصر اللي ما له id مجلد، نرجّع اسمه عشان ينقل بـ prefix
    if (!item.id) {
      result.folders.push(path);
      continue;
    }
    const key = `${bucket}/${path}`;
    if (await env.MEDIA.head(key)) {
      result.alreadyThere++;
      continue;
    }
    const src = await fetch(
      `${env.SUPABASE_URL}/storage/v1/object/public/${bucket}/${path.split('/').map(encodeURIComponent).join('/')}`,
    );
    if (!src.ok) {
      result.failed.push({ path, status: src.status });
      continue;
    }
    const ext = path.includes('.') ? path.split('.').pop().toLowerCase() : '';
    const contentType = CONTENT_TYPES[ext] || src.headers.get('Content-Type') || 'application/octet-stream';
    await env.MEDIA.put(key, await src.arrayBuffer(), {
      httpMetadata: { contentType, cacheControl: CACHE_FOREVER },
      customMetadata: { migratedFrom: 'supabase' },
    });
    result.copied++;
  }

  result.done = items.length < MIGRATE_BATCH;
  result.nextOffset = offset + items.length;
  return json(result);
}

function safeEqual(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

// فحص بسيط لأول بايتات الملف عشان ما ينرفع ملف HTML أو سكربت باسم صورة
function looksLike(ext, b) {
  const at = (i, ...vals) => vals.every((v, j) => b[i + j] === v);
  const ascii = (i, s) => [...s].every((c, j) => b[i + j] === c.charCodeAt(0));
  switch (ext) {
    case 'jpg':
    case 'jpeg':
      return at(0, 0xff, 0xd8, 0xff);
    case 'png':
      return at(0, 0x89, 0x50, 0x4e, 0x47);
    case 'gif':
      return ascii(0, 'GIF8');
    case 'webp':
      return ascii(0, 'RIFF') && ascii(8, 'WEBP');
    case 'mp4':
    case 'm4a':
    case 'mov':
      return ascii(4, 'ftyp') || ascii(4, 'moov') || ascii(4, 'wide') || ascii(4, 'mdat') || ascii(4, 'free');
    case 'webm':
      return at(0, 0x1a, 0x45, 0xdf, 0xa3);
    case 'mp3':
      return ascii(0, 'ID3') || (b[0] === 0xff && (b[1] & 0xe0) === 0xe0);
    case 'aac':
      return b[0] === 0xff && (b[1] & 0xf0) === 0xf0;
    case 'wav':
      return ascii(0, 'RIFF') && ascii(8, 'WAVE');
    case 'ogg':
      return ascii(0, 'OggS');
    default:
      return false;
  }
}
