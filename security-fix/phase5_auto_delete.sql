-- =====================================================================
-- عزامة - حذف بيانات الدعوة تلقائياً بعد يوم المناسبة بـ 30 يوم
-- =====================================================================
-- هذا الملف يجهّز الدوال فقط. ما يحذف أي شيء بنفسه.
-- الحذف الفعلي يسويه الـ Worker (media-worker) مرة باليوم، وما يشتغل إلا
-- لما تغيّر AUTO_DELETE إلى "on" في media-worker/wrangler.toml وتنشره.
--
-- وش ينحذف لكل دعوة مر على يوم مناسبتها 30 يوم:
--   - صف الدعوة نفسه، ومعه تلقائياً: قائمة الضيوف (الباركود) وردود الحضور
--   - صفحة الدعوة HTML من Supabase
--   - صور الغلاف والمعرض والفيديو والصوت الخاصة بالدعوة (R2 و Supabase)
-- ما ينحذف:
--   - أي ملف مستخدم في دعوة ثانية أو قالب
--   - الخطوط (text_design) لأنها مشتركة
--   - دعوة ما فيها تاريخ مناسبة
-- يبقى سطر في invitation_deletion_log (رقم الدعوة وتاريخها ووقت الحذف فقط،
-- بدون أي اسم أو رقم جوال).
-- =====================================================================

begin;

create table if not exists public.invitation_deletion_log (
  id bigserial primary key,
  invitation_id uuid not null,
  event_date date,
  media_count int not null default 0,
  deleted_at timestamptz not null default now()
);
alter table public.invitation_deletion_log enable row level security;
-- بدون أي policy: محد يقرأه غير service_role (الـ Worker) ولوحة Supabase.

-- تاريخ المناسبة من draft_json (أول 10 حروف YYYY-MM-DD)، أو null
create or replace function public.invitation_event_date(p_draft jsonb)
returns date
language plpgsql stable
set search_path = public
as $$
begin
  if (p_draft->>'eventDate') ~ '^\d{4}-\d{2}-\d{2}' then
    return to_date(left(p_draft->>'eventDate', 10), 'YYYY-MM-DD');
  end if;
  return null;
exception when others then
  return null; -- تاريخ تالف: نعتبرها بدون تاريخ وما تنحذف
end;
$$;

-- روابط ملفات الدعوة (غلاف، معرض، فيديو، صوت) اللي ما تستخدمها أي دعوة
-- ثانية أو قالب
create or replace function public.invitation_private_media(p_invitation_id uuid)
returns text[]
language sql stable security definer
set search_path = public
as $$
  with mine as (
    select distinct m[1] as url
    from public.invitations i,
         regexp_matches(
           i.draft_json::text,
           '(https://media\.azzamah\.com/(?:covers|videos|audio)/[^"\\\s?#]+|https://sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(?:covers|videos|audio)/[^"\\\s?#]+)',
           'g') as m
    where i.id = p_invitation_id
  )
  select coalesce(array_agg(url order by url), '{}')
  from mine
  where not exists (
          select 1 from public.invitations o
          where o.id <> p_invitation_id and strpos(o.draft_json::text, mine.url) > 0)
    and not exists (
          select 1 from public.templates t
          where strpos(t.draft_json::text, mine.url) > 0
             or strpos(coalesce(t.thumbnail_image_path, ''), mine.url) > 0);
$$;

-- الدعوات اللي جا وقت حذفها (للـ Worker فقط)
create or replace function public.deletion_due(p_limit int default 10)
returns table(invitation_id uuid, slug text, event_date date, media text[])
language sql stable security definer
set search_path = public
as $$
  select i.id, i.slug, public.invitation_event_date(i.draft_json),
         public.invitation_private_media(i.id)
  from public.invitations i
  where public.invitation_event_date(i.draft_json) is not null
    and public.invitation_event_date(i.draft_json) + 30 <= (now() at time zone 'Asia/Riyadh')::date
  order by public.invitation_event_date(i.draft_json)
  limit greatest(1, least(coalesce(p_limit, 10), 50));
$$;

-- يحذف صف الدعوة (والضيوف والردود معه) بعد ما الـ Worker يحذف الملفات.
-- يتأكد مرة ثانية إن وقتها جا، عشان ما تنحذف دعوة بالغلط.
create or replace function public.purge_invitation(p_invitation_id uuid, p_media_count int default 0)
returns boolean
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_date date;
begin
  select public.invitation_event_date(draft_json) into v_date
  from public.invitations where id = p_invitation_id;

  if v_date is null or v_date + 30 > (now() at time zone 'Asia/Riyadh')::date then
    return false;
  end if;

  delete from public.rsvp_responses where invitation_id = p_invitation_id;
  delete from public.invitation_guests where invitation_id = p_invitation_id;
  delete from public.invitations where id = p_invitation_id;

  insert into public.invitation_deletion_log(invitation_id, event_date, media_count)
  values (p_invitation_id, v_date, coalesce(p_media_count, 0));
  return true;
end;
$$;

revoke all on function public.invitation_private_media(uuid) from public, anon, authenticated;
revoke all on function public.deletion_due(int) from public, anon, authenticated;
revoke all on function public.purge_invitation(uuid, int) from public, anon, authenticated;
grant execute on function public.invitation_private_media(uuid) to service_role;
grant execute on function public.deletion_due(int) to service_role;
grant execute on function public.purge_invitation(uuid, int) to service_role;
grant execute on function public.invitation_event_date(jsonb) to anon, authenticated, service_role;

commit;

-- معاينة (قراءة فقط): وش الدعوات اللي بتنحذف لو اشتغل الحذف اليوم
-- select slug, event_date, cardinality(media) as files from public.deletion_due(50);

-- تراجع:
-- drop function if exists public.purge_invitation(uuid, int);
-- drop function if exists public.deletion_due(int);
-- drop function if exists public.invitation_private_media(uuid);
-- drop function if exists public.invitation_event_date(jsonb);
-- drop table if exists public.invitation_deletion_log;
