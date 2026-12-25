-- =====================================================================
-- عزامة - المرحلة 31: قوالب ومنشورات الشريك عند الأدمن، وحد قوالبه
-- =====================================================================
--   1) حد القوالب الخاصة لكل شريك (الافتراضي 3)، يحدده الأدمن بس.
--   2) الأدمن يقرأ قائمة قوالب الشريك (للعرض والتنزيل).
--   3) دعوات الشريك اللي انحفظت وما انرفعت صفحتها ترجع «غير منشورة»،
--      فيظهر له زر «نشر» بدل رابط ميت.
--
-- الترتيب: بعد phase9_partners.sql و phase28_template_transfer.sql.
-- شغّله في Supabase > SQL Editor. آمن لو انشغّل أكثر من مرة.
-- ما يحذف أي دعوة أو قالب.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1) حد القوالب
-- ---------------------------------------------------------------------
-- جدول partners مقفول على التطبيق (RLS بدون سياسات)، فالشريك ما يقدر
-- يغيّر حده بنفسه.
alter table public.partners
  add column if not exists template_limit int
  check (template_limit is null or template_limit between 0 and 1000);

create or replace function public.enforce_template_limit()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare
  is_caller_admin boolean;
  current_count integer;
  v_limit integer;
begin
  -- القوالب العامة غير محدودة (الأدمن بس يقدر يضيفها، بسياسة insert)
  if new.is_system_template then
    return new;
  end if;

  select (role = 'admin') into is_caller_admin from public.profiles where id = new.owner_user_id;
  if coalesce(is_caller_admin, false) then
    return new;
  end if;

  -- الشريك: حده اللي حدده الأدمن. غيره (أو بدون تحديد): 3.
  select template_limit into v_limit from public.partners where user_id = new.owner_user_id;
  v_limit := coalesce(v_limit, 3);

  select count(*) into current_count
  from public.templates
  where owner_user_id = new.owner_user_id and is_system_template = false;

  if current_count >= v_limit then
    raise exception 'وصلت الحد الأقصى للقوالب الخاصة (%). تواصل مع عزّامة لزيادة العدد.', v_limit;
  end if;

  return new;
end;
$$;

drop trigger if exists trg_enforce_template_limit on public.templates;
create trigger trg_enforce_template_limit
  before insert on public.templates
  for each row execute procedure public.enforce_template_limit();

create or replace function public.admin_set_partner_template_limit(p_user_id uuid, p_limit int)
returns void
language plpgsql volatile security definer
set search_path = public
as $$
begin
  if not public.azz_is_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  update public.partners
     set template_limit = p_limit, updated_at = now()
   where user_id = p_user_id;
  if not found then
    raise exception 'user_not_found' using errcode = 'P0002';
  end if;
end;
$$;

-- ---------------------------------------------------------------------
-- 2) قوالب الشريك الخاصة (للأدمن). للشركاء بس، مو لأي حساب.
--    التنزيل نفسه عبر admin_template_export (phase28).
-- ---------------------------------------------------------------------
create or replace function public.admin_partner_templates(p_user_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  v_limit int;
  v_rows jsonb;
begin
  if not public.azz_is_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;

  select coalesce(template_limit, 3) into v_limit from public.partners where user_id = p_user_id;
  if v_limit is null then
    raise exception 'user_not_found' using errcode = 'P0002';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', t.id,
           'name', t.name,
           'category', t.category,
           'required_plan', t.required_plan,
           'thumbnail_image_path', t.thumbnail_image_path,
           'created_at', t.created_at)
           order by t.created_at desc), '[]'::jsonb)
    into v_rows
  from public.templates t
  where t.owner_user_id = p_user_id and t.is_system_template = false;

  return jsonb_build_object('template_limit', v_limit, 'templates', v_rows);
end;
$$;

revoke all on function public.admin_set_partner_template_limit(uuid, int) from public, anon;
grant execute on function public.admin_set_partner_template_limit(uuid, int) to authenticated;
revoke all on function public.admin_partner_templates(uuid) from public, anon;
grant execute on function public.admin_partner_templates(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 3) دعوات الشريك اللي ما لها ملف صفحة: نرجعها «غير منشورة»
-- ---------------------------------------------------------------------
update public.invitations i
   set draft_json = jsonb_set(i.draft_json, '{isPublished}', 'false'::jsonb)
 where i.issued_by_partner
   and i.draft_json ->> 'isPublished' = 'true'
   and not exists (
     select 1 from storage.objects o
      where o.bucket_id = 'invitations-html' and o.name = i.slug || '.html'
   );

commit;

notify pgrst, 'reload schema';

-- فحص سريع (قراءة فقط): لازم يطلع 3 صفوف
select proname from pg_proc
where proname in ('enforce_template_limit', 'admin_set_partner_template_limit', 'admin_partner_templates')
order by proname;
