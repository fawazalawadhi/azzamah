// يختبر الحذف التلقائي في media-worker بدون إنترنت: fetch و R2 وهميين.
const path = require('path');
const { pathToFileURL } = require('url');

let failures = 0;
function check(name, ok) {
  console.log((ok ? 'PASS ' : 'FAIL ') + name);
  if (!ok) failures++;
}

function makeEnv(extra) {
  const r2Deleted = [];
  return {
    r2Deleted,
    env: Object.assign({
      SUPABASE_URL: 'https://sayhaiiirpecqioxhcke.supabase.co',
      SUPABASE_SERVICE_KEY: 'svc',
      PUBLIC_MEDIA_BASE: 'https://media.azzamah.com',
      AUTO_DELETE: 'on',
      MEDIA: { delete: async (k) => { r2Deleted.push(k); } },
    }, extra),
  };
}

function mockFetch(calls, opts) {
  return async (url, init) => {
    const body = init && init.body ? JSON.parse(init.body) : null;
    calls.push({ url: String(url), method: init && init.method, body });
    const u = String(url);
    if (u.endsWith('/rpc/deletion_due')) {
      return new Response(JSON.stringify([{
        invitation_id: 'inv-1', slug: 'ahmed-wedding', event_date: '2026-10-01',
        media: [
          'https://media.azzamah.com/covers/a.jpg',
          'https://sayhaiiirpecqioxhcke.supabase.co/storage/v1/object/public/videos/v.mp4',
          'https://evil.example.com/covers/x.jpg',
        ],
      }]), { status: 200 });
    }
    if (u.endsWith('/rpc/purge_invitation')) return new Response('true', { status: 200 });
    if (u.includes('/storage/v1/object/')) return new Response('[]', { status: 200 });
    if (u.includes('api.cloudflare.com')) return new Response('{}', { status: opts && opts.purgeStatus || 200 });
    return new Response('nope', { status: 404 });
  };
}

(async () => {
  const mod = await import(pathToFileURL(path.join(__dirname, '../../media-worker/src/index.js')).href);
  const worker = mod.default;
  const run = async (env) => {
    let p;
    await worker.scheduled({}, env, { waitUntil: (x) => { p = x; } });
    await p;
  };
  const logs = [];
  const origLog = console.log;

  // 1) كل شي موجود: يحذف من R2 و Supabase والصفحة، يمسح الكاش، وبعدين الصف
  {
    const calls = [];
    global.fetch = mockFetch(calls);
    const { env, r2Deleted } = makeEnv({ CF_ZONE_ID: 'zone1', CF_PURGE_TOKEN: 'tok' });
    await run(env);
    check('r2 file deleted', r2Deleted.length === 1 && r2Deleted[0] === 'covers/a.jpg');
    check('foreign url ignored', !r2Deleted.some((k) => k.includes('x.jpg')));
    const sbVideo = calls.find((c) => c.url.endsWith('/storage/v1/object/videos'));
    check('supabase video deleted', sbVideo && sbVideo.method === 'DELETE' && sbVideo.body.prefixes[0] === 'v.mp4');
    const html = calls.find((c) => c.url.endsWith('/storage/v1/object/invitations-html'));
    check('html page deleted', html && html.body.prefixes[0] === 'ahmed-wedding.html');
    const purge = calls.find((c) => c.url.includes('api.cloudflare.com/client/v4/zones/zone1/purge_cache'));
    check('cache purged for media and guest page', purge &&
      purge.body.files.includes('https://media.azzamah.com/covers/a.jpg') &&
      purge.body.files.includes('https://invite.azzamah.com/ahmed-wedding'));
    const order = calls.map((c) => c.url);
    const iPurgeRow = order.findIndex((u) => u.endsWith('/rpc/purge_invitation'));
    check('row deleted last', iPurgeRow === order.length - 1 && iPurgeRow > order.findIndex((u) => u.includes('purge_cache')));
  }

  // 2) بدون أسرار Cloudflare: الحذف يكمل والتقرير يقول skipped
  {
    const calls = [];
    global.fetch = mockFetch(calls);
    const { env } = makeEnv({});
    console.log = (...a) => logs.push(a.join(' '));
    await run(env);
    console.log = origLog;
    check('no CF secrets: no purge call', !calls.some((c) => c.url.includes('cloudflare')));
    check('no CF secrets: row still deleted', calls.some((c) => c.url.endsWith('/rpc/purge_invitation')));
    check('no CF secrets: reported', logs.some((l) => l.includes('skipped (no CF secrets)') && l.includes('"deleted":1')));
  }

  // 3) Cloudflare رفض: الحذف يكمل والخطأ في التقرير
  {
    const calls = [];
    logs.length = 0;
    global.fetch = mockFetch(calls, { purgeStatus: 403 });
    const { env } = makeEnv({ CF_ZONE_ID: 'z', CF_PURGE_TOKEN: 't' });
    console.log = (...a) => logs.push(a.join(' '));
    await run(env);
    console.log = origLog;
    check('purge failure does not block row delete', calls.some((c) => c.url.endsWith('/rpc/purge_invitation')));
    check('purge failure reported', logs.some((l) => l.includes('cache purge failed (403)')));
  }

  // 4) AUTO_DELETE مقفل: ما يسوي ولا طلب
  {
    const calls = [];
    global.fetch = mockFetch(calls);
    const { env } = makeEnv({ AUTO_DELETE: 'off' });
    console.log = () => {};
    await run(env);
    console.log = origLog;
    check('off: nothing called', calls.length === 0);
  }

  // 5) wrangler.toml: شغّال، كل ساعة
  const fs = require('fs');
  const toml = fs.readFileSync(path.join(__dirname, '../../media-worker/wrangler.toml'), 'utf8');
  check('wrangler: AUTO_DELETE on', /^AUTO_DELETE = "on"$/m.test(toml));
  check('wrangler: hourly cron', /^crons = \["0 \* \* \* \*"\]$/m.test(toml));

  console.log(failures ? failures + ' FAILED' : 'ALL PASSED');
  process.exit(failures ? 1 : 0);
})();
