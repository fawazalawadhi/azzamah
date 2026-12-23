-- =====================================================================
-- عزّامة - المرحلة 27: إشعار على جوالك مع كل طلب باقة
-- =====================================================================
-- شغّله مرة وحدة كاملاً في Supabase > SQL Editor. آمن لو انشغّل مرتين
-- (يحتفظ بنفس القناة، فما تحتاج تشترك من جديد).
-- الترتيب: بعد phase25 (أعمدة الطلب والترقية).
--
-- وش يسوي:
--   1) يفعّل pg_net (إضافة من Supabase نفسها، ترسل طلب ويب من قاعدة
--      البيانات بدون ما تأخّر حفظ الدعوة).
--   2) جدول خاص فيه اسم قناة الإشعار (ما يقرأه أحد من التطبيق أو الموقع).
--      الاسم يتولّد عشوائي هنا، مو مكتوب بالملف، لأن المستودع عام.
--   3) تريغر على invitations يرسل إشعار عبر ntfy.sh (مجاني، بدون حساب):
--        - طلب جديد: دعوة جديدة بانتظار الدفع (من التطبيق أو من /q).
--        - طلب ترقية: العميل طلب ترقية دعوة مدفوعة (upgrade_requested_at).
--      دعوات الأدمن والشركاء ما ترسل إشعار.
--      لو الإرسال فشل لأي سبب، الدعوة تنحفظ عادي (الإشعار ما يوقف الطلب).
--   4) دالة تجربة: select public.azz_notify_test();
--
-- الإشعار فيه: نوع الطلب، الباقة، والرقم المرجعي. بدون أسماء أو أرقام.
--
-- بعد التشغيل:
--   - آخر نتيجة تعرض اسم القناة (يبدأ بـ azz).
--   - نزّل تطبيق ntfy من Google Play، اضغط +، واكتب اسم القناة بالضبط،
--     واترك السيرفر ntfy.sh. بيوصلك إشعار تجربة.
--   - لا تشارك اسم القناة مع أحد: أي واحد يعرفه يقدر يشوف الإشعارات.
--
-- لإيقاف الإشعارات:  update public.azz_notify_settings set enabled = false;
-- لتغيير القناة:     update public.azz_notify_settings set ntfy_topic = 'azz...';
-- =====================================================================

begin;

create extension if not exists pg_net;

-- ---------------------------------------------------------------------
-- 2) الإعدادات (صف واحد)
-- ---------------------------------------------------------------------
create table if not exists public.azz_notify_settings (
  id int primary key default 1 check (id = 1),
  ntfy_topic text not null,
  enabled boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.azz_notify_settings enable row level security;
revoke all on table public.azz_notify_settings from public, anon, authenticated;

insert into public.azz_notify_settings (id, ntfy_topic)
values (1, 'azz' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 14))
on conflict (id) do nothing;

comment on table public.azz_notify_settings is 'قناة إشعار الطلبات على ntfy.sh (خاص بالأدمن، لا يُقرأ من التطبيق)';

-- ---------------------------------------------------------------------
-- الإرسال
-- ---------------------------------------------------------------------
create or replace function public.azz_notify_send(p_title text, p_message text, p_tags text[])
returns void
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_topic text;
begin
  select s.ntfy_topic into v_topic
  from public.azz_notify_settings s
  where s.id = 1 and s.enabled;

  if v_topic is null or v_topic = '' then
    return;
  end if;

  perform net.http_post(
    url := 'https://ntfy.sh',
    body := jsonb_build_object(
      'topic', v_topic,
      'title', p_title,
      'message', p_message,
      'tags', to_jsonb(coalesce(p_tags, array[]::text[])),
      'priority', 4
    ),
    headers := '{"Content-Type": "application/json"}'::jsonb
  );
exception when others then
  -- الإشعار ما يوقف أي شي
  raise warning 'azz_notify_send: %', sqlerrm;
end;
$$;

revoke all on function public.azz_notify_send(text, text, text[]) from public, anon, authenticated;

create or replace function public.azz_plan_label(p_tier text, p_gate boolean)
returns text
language sql immutable
as $$
  select case
    when p_tier = 'professional' then 'الزفاف + البوابة'
    when p_tier = 'plus' and coalesce(p_gate, false) then 'الزفاف + البوابة'
    when p_tier = 'plus' then 'الزفاف'
    when p_tier = 'standard' and coalesce(p_gate, false) then 'البسيطة + البوابة'
    when p_tier = 'standard' then 'البسيطة'
    else coalesce(p_tier, 'غير محددة')
  end;
$$;

-- ---------------------------------------------------------------------
-- 3) التريغر
-- ---------------------------------------------------------------------
create or replace function public.azz_notify_order()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb;
  v_tier text := v_new ->> 'requested_plan_tier';
  v_gate boolean := coalesce((v_new ->> 'requested_gate')::boolean, false);
  v_ref text := coalesce(v_new ->> 'reference_code', '—');
begin
  begin
    if tg_op = 'INSERT' then
      -- دعوة جديدة بانتظار الدفع، مو من شريك (الشريك تتفعّل باقته مباشرة)
      if v_new ->> 'payment_status' = 'pending'
         and v_tier is not null
         and coalesce((v_new ->> 'issued_by_partner')::boolean, false) = false then
        perform public.azz_notify_send(
          'طلب باقة جديد',
          azz_plan_label(v_tier, v_gate) || ' · رقم مرجعي ' || v_ref,
          array['tada']
        );
      end if;

    elsif tg_op = 'UPDATE' then
      v_old := to_jsonb(old);
      -- طلب ترقية جديد (أو تغيير طلب ترقية قائم)
      if v_new ->> 'upgrade_requested_at' is not null
         and (v_new ->> 'upgrade_requested_at') is distinct from (v_old ->> 'upgrade_requested_at') then
        perform public.azz_notify_send(
          'طلب ترقية',
          'إلى ' || azz_plan_label(v_tier, v_gate) || ' · رقم مرجعي ' || v_ref,
          array['arrow_up']
        );
      end if;
    end if;
  exception when others then
    raise warning 'azz_notify_order: %', sqlerrm;
  end;
  return null;
end;
$$;

revoke all on function public.azz_notify_order() from public, anon, authenticated;

drop trigger if exists trg_z_notify_order on public.invitations;
create trigger trg_z_notify_order
  after insert or update on public.invitations
  for each row execute function public.azz_notify_order();

-- ---------------------------------------------------------------------
-- 4) تجربة (من SQL Editor فقط)
-- ---------------------------------------------------------------------
create or replace function public.azz_notify_test()
returns text
language plpgsql volatile security definer
set search_path = public
as $$
begin
  perform public.azz_notify_send('تجربة إشعار عزّامة', 'الإشعارات شغالة. بيوصلك إشعار مع كل طلب باقة.', array['white_check_mark']);
  return 'أرسلت إشعار تجربة';
end;
$$;

revoke all on function public.azz_notify_test() from public, anon, authenticated;

commit;

-- إشعار تجربة (يوصلك بعد ما تشترك بالقناة، ntfy يحفظه 12 ساعة)
select public.azz_notify_test();

-- اسم القناة: اكتبه بتطبيق ntfy
select ntfy_topic as "اسم القناة في تطبيق ntfy", enabled as "شغال"
from public.azz_notify_settings;

-- للتأكد إن الإرسال نجح (بعد ثواني): status_code لازم 200
-- select id, status_code, left(content, 120) as content, error_msg, created
-- from net._http_response order by created desc limit 5;
