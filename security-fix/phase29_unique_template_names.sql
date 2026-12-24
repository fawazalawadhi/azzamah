-- phase29: أسماء القوالب ما تتكرر
--
-- الاسم محجوز لو فيه قالب عام، أو قالب خاص لنفس المستخدم، بنفس الاسم.
-- ما تفرق المسافات الزائدة ولا حالة الحروف ولا التشكيل، وأ/إ/آ مثل ا،
-- وة مثل ه، وى مثل ي.
--
-- يشتغل وقت إضافة قالب أو تغيير اسمه بس. القوالب المكررة من قبل ما تنمسح
-- ولا يتغير اسمها، وتقدر تعدّل تصميمها عادي.
--
-- آمن للتشغيل أكثر من مرة. آخر سطر يطلع لك الأسماء المكررة من قبل.

-- صيغة المقارنة (لازم تطابق templateNameKey في lib/models/template_name.dart)
create or replace function public.azz_template_name_key(p text)
returns text
language sql immutable
as $$
  select btrim(regexp_replace(
           translate(
             regexp_replace(lower(coalesce(p, '')),
               E'[\u064B-\u065F\u0670\u0640\u061C\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]', '', 'g'),
             'أإآٱةى', 'ااااهي'),
           E'[\\s\u00A0\u202F]+', ' ', 'g'));
$$;

create or replace function public.azz_unique_template_name()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare
  v_key text := public.azz_template_name_key(new.name);
  v_owner uuid;
begin
  -- نفس الاسم لنفس القالب: ما نفحص (يخلي المكرر القديم يتعدّل عادي)
  if tg_op = 'UPDATE' then
    if v_key = public.azz_template_name_key(old.name)
       and new.is_system_template = old.is_system_template
       and new.owner_user_id is not distinct from old.owner_user_id then
      return new;
    end if;
  end if;

  if v_key = '' then
    raise exception 'اسم القالب مطلوب' using errcode = '23514';
  end if;

  -- القالب العام ما له صاحب: نقارنه كمان بقوالب اللي يحفظه
  v_owner := coalesce(new.owner_user_id, auth.uid());

  -- حفظين بنفس اللحظة وبنفس الاسم: واحد ينتظر الثاني
  perform pg_advisory_xact_lock(hashtext('azz_template_name:' || v_key));

  if exists (
    select 1 from public.templates t
    where t.id <> new.id
      and public.azz_template_name_key(t.name) = v_key
      and (t.is_system_template or t.owner_user_id = v_owner)
  ) then
    raise exception 'اسم القالب محجوز: فيه قالب ثاني بنفس الاسم. اختر اسم غيره.'
      using errcode = '23505', detail = 'azz_template_name_taken';
  end if;

  return new;
end;
$$;

drop trigger if exists trg_f_unique_template_name on public.templates;
create trigger trg_f_unique_template_name
  before insert or update of name, is_system_template, owner_user_id on public.templates
  for each row execute function public.azz_unique_template_name();

-- الأسماء المكررة من قبل (للعلم فقط، ما يتغير شي)
with d as (
  select public.azz_template_name_key(t.name) as k,
         string_agg(t.name || case when t.is_system_template then ' (عام)' else ' (خاص)' end,
                    ' ، ' order by t.created_at) as names
  from public.templates t
  where exists (
    select 1 from public.templates o
    where o.id <> t.id
      and public.azz_template_name_key(o.name) = public.azz_template_name_key(t.name)
      and (o.is_system_template or t.is_system_template or o.owner_user_id = t.owner_user_id)
  )
  group by 1
)
select 'الحماية تركّبت، وهذا اسم مكرر من قبل' as "النتيجة", names as "القوالب" from d
union all
select 'الحماية تركّبت، وما فيه أسماء مكررة', null
where not exists (select 1 from d);
