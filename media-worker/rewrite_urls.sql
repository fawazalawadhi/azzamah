-- يحوّل روابط الصور والفيديو والصوت المحفوظة في الدعوات والقوالب
-- من Supabase إلى R2 (media.azzamah.com).
--
-- شغّله في Supabase > SQL Editor **بعد** ما يخلص النقل (migrate.ps1)
-- ويطلع "الفاشل: 0". ما يحذف أي ملف من Supabase.
--
-- الخطوة 1 (عدّ فقط، ما يغيّر شي): كم صف بيتغيّر؟
select 'invitations' as tbl, count(*) from public.invitations
  where draft_json::text ~ 'sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/'
union all
select 'templates', count(*) from public.templates
  where coalesce(draft_json::text, '') ~ 'sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/'
     or coalesce(thumbnail_image_path, '') ~ 'sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/';

-- الخطوة 2 (التحويل الفعلي): ظلّل من begin إلى commit وشغّله مرة وحدة.
begin;

update public.invitations
set draft_json = regexp_replace(
      draft_json::text,
      'https://sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/',
      'https://media.azzamah.com/\1/',
      'g')::jsonb
where draft_json::text ~ 'sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/';

update public.templates
set draft_json = regexp_replace(
      draft_json::text,
      'https://sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/',
      'https://media.azzamah.com/\1/',
      'g')::jsonb
where draft_json is not null
  and draft_json::text ~ 'sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/';

update public.templates
set thumbnail_image_path = regexp_replace(
      thumbnail_image_path,
      'https://sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/',
      'https://media.azzamah.com/\1/',
      'g')
where thumbnail_image_path ~ 'sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/';

commit;

-- الخطوة 3 (تأكيد): لازم يطلع 0 في الاثنين.
select 'invitations' as tbl, count(*) from public.invitations
  where draft_json::text ~ 'sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/'
union all
select 'templates', count(*) from public.templates
  where coalesce(draft_json::text, '') ~ 'sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/'
     or coalesce(thumbnail_image_path, '') ~ 'sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/';

-- ── للتراجع (لو احتجت ترجع الروابط القديمة) ──
-- begin;
-- update public.invitations set draft_json = regexp_replace(draft_json::text,
--   'https://media\.azzamah\.com/(covers|videos|audio)/',
--   'https://sayhaiiirpecqioxhcke.supabase.co/storage/v1/object/public/\1/', 'g')::jsonb
--   where draft_json::text ~ 'media\.azzamah\.com/(covers|videos|audio)/';
-- update public.templates set draft_json = regexp_replace(draft_json::text,
--   'https://media\.azzamah\.com/(covers|videos|audio)/',
--   'https://sayhaiiirpecqioxhcke.supabase.co/storage/v1/object/public/\1/', 'g')::jsonb
--   where draft_json is not null and draft_json::text ~ 'media\.azzamah\.com/(covers|videos|audio)/';
-- update public.templates set thumbnail_image_path = regexp_replace(thumbnail_image_path,
--   'https://media\.azzamah\.com/(covers|videos|audio)/',
--   'https://sayhaiiirpecqioxhcke.supabase.co/storage/v1/object/public/\1/', 'g')
--   where thumbnail_image_path ~ 'media\.azzamah\.com/(covers|videos|audio)/';
-- commit;
