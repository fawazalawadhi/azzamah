-- =====================================================================
-- عزّامة - المرحلة 27: رسالة تيليجرام لك مع كل طلب باقة
-- =====================================================================
-- شغّله مرة وحدة كاملاً في Supabase > SQL Editor. آمن لو انشغّل مرتين
-- (يحتفظ بالبوت والمحادثة لو كنت ربطتهم).
-- الترتيب: بعد phase25 (أعمدة الطلب والترقية).
--
-- وش يسوي:
--   1) يفعّل pg_net (إضافة من Supabase نفسها، ترسل طلب ويب من قاعدة
--      البيانات بدون ما تأخّر حفظ الدعوة).
--   2) جدول خاص فيه توكن البوت ورقم محادثتك (ما يقرأه أحد من التطبيق
--      أو الموقع). التوكن ما ينكتب بهذا الملف لأن المستودع عام.
--   3) تريغر على invitations يرسل لك رسالة من البوت:
--        - طلب جديد: دعوة جديدة بانتظار الدفع (من التطبيق أو من /q).
--        - طلب ترقية: العميل طلب ترقية دعوة مدفوعة (upgrade_requested_at).
--      دعوات الأدمن والشركاء ما ترسل شي.
--      لو الإرسال فشل لأي سبب، الدعوة تنحفظ عادي (الإشعار ما يوقف الطلب).
--
-- الرسالة فيها: نوع الطلب، الباقة، والرقم المرجعي. بدون أسماء أو أرقام.
--
-- الربط بعد التشغيل (مرة وحدة):
--   1) في تيليجرام افتح @BotFather، أرسل /newbot، واختر اسم ومعرّف
--      للبوت (المعرّف لازم ينتهي بـ bot). بيعطيك توكن شكله
--      123456789:ABC...  لا ترسله لأحد.
--   2) افتح البوت الجديد (الرابط اللي يعطيك BotFather) واضغط Start.
--   3) هنا في SQL Editor شغّل (حط التوكن بين العلامتين):
--        select public.azz_telegram_setup('التوكن هنا');
--   4) انتظر 5 ثواني وشغّل:
--        select public.azz_telegram_finish();
--      يحفظ رقم محادثتك ويرسل لك رسالة تجربة.
--
-- تجربة بأي وقت:     select public.azz_notify_test();
-- إيقاف الإشعارات:   update public.azz_notify_telegram set enabled = false;
-- لو غيّرت التوكن:   كرر الخطوات 3 و 4.
-- =====================================================================

begin;

create extension if not exists pg_net;

-- نسخة أولى من هذا الملف كانت تستخدم ntfy. نشيلها لو انشغّلت.
drop table if exists public.azz_notify_settings;
drop function if exists public.azz_notify_send(text, text, text[]);

-- ---------------------------------------------------------------------
-- 2) الإعدادات (صف واحد)
-- ---------------------------------------------------------------------
create table if not exists public.azz_notify_telegram (
  id int primary key default 1 check (id = 1),
  bot_token text,
  chat_id text,
  setup_request_id bigint,
  enabled boolean not null default true,
  updated_at timestamptz not null default now()
);

alter table public.azz_notify_telegram enable row level security;
revoke all on table public.azz_notify_telegram from public, anon, authenticated;

insert into public.azz_notify_telegram (id) values (1)
on conflict (id) do nothing;

comment on table public.azz_notify_telegram is 'بوت تيليجرام لإشعار الطلبات (خاص بالأدمن، لا يُقرأ من التطبيق)';

-- ---------------------------------------------------------------------
-- الإرسال
-- ---------------------------------------------------------------------
create or replace function public.azz_notify_send(p_text text)
returns void
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_token text;
  v_chat text;
begin
  select t.bot_token, t.chat_id into v_token, v_chat
  from public.azz_notify_telegram t
  where t.id = 1 and t.enabled;

  if coalesce(v_token, '') = '' or coalesce(v_chat, '') = '' then
    return;
  end if;

  perform net.http_post(
    url := 'https://api.telegram.org/bot' || v_token || '/sendMessage',
    body := jsonb_build_object('chat_id', v_chat, 'text', p_text),
    headers := '{"Content-Type": "application/json"}'::jsonb
  );
exception when others then
  -- الإشعار ما يوقف أي شي
  raise warning 'azz_notify_send: %', sqlerrm;
end;
$$;

revoke all on function public.azz_notify_send(text) from public, anon, authenticated;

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
          '🎉 طلب باقة جديد' || chr(10) || azz_plan_label(v_tier, v_gate) || chr(10) || 'رقم مرجعي: ' || v_ref
        );
      end if;

    elsif tg_op = 'UPDATE' then
      v_old := to_jsonb(old);
      -- طلب ترقية جديد (أو تغيير طلب ترقية قائم)
      if v_new ->> 'upgrade_requested_at' is not null
         and (v_new ->> 'upgrade_requested_at') is distinct from (v_old ->> 'upgrade_requested_at') then
        perform public.azz_notify_send(
          '⬆️ طلب ترقية' || chr(10) || 'إلى ' || azz_plan_label(v_tier, v_gate) || chr(10) || 'رقم مرجعي: ' || v_ref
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
-- 4) الربط والتجربة (من SQL Editor فقط)
-- ---------------------------------------------------------------------

-- الخطوة 3: يحفظ التوكن ويسأل تيليجرام عن آخر رسالة وصلت للبوت.
create or replace function public.azz_telegram_setup(p_token text)
returns text
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_token text := trim(coalesce(p_token, ''));
  v_req bigint;
begin
  if v_token !~ '^[0-9]+:[A-Za-z0-9_-]+$' then
    return 'التوكن مو صحيح. انسخه كامل من BotFather (شكله 123456789:ABC...)';
  end if;

  v_req := net.http_get(url := 'https://api.telegram.org/bot' || v_token || '/getUpdates');

  update public.azz_notify_telegram
     set bot_token = v_token, setup_request_id = v_req, updated_at = now()
   where id = 1;

  return 'تمام. انتظر 5 ثواني وشغّل: select public.azz_telegram_finish();';
end;
$$;

revoke all on function public.azz_telegram_setup(text) from public, anon, authenticated;

-- الخطوة 4: يقرأ رد تيليجرام، يحفظ رقم محادثتك، ويرسل رسالة تجربة.
create or replace function public.azz_telegram_finish()
returns text
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_req bigint;
  v_status int;
  v_content text;
  v_err text;
  v_json jsonb;
  v_chat text;
begin
  select setup_request_id into v_req from public.azz_notify_telegram where id = 1;
  if v_req is null then
    return 'شغّل أول: select public.azz_telegram_setup(''التوكن'');';
  end if;

  select r.status_code, r.content, r.error_msg into v_status, v_content, v_err
  from net._http_response r where r.id = v_req;

  if not found then
    return 'لسه ما وصل رد تيليجرام. انتظر شوي وشغّل azz_telegram_finish مرة ثانية.';
  end if;
  if v_status = 401 or v_status = 404 then
    return 'تيليجرام رفض التوكن. انسخه من BotFather من جديد وكرر الخطوة 3.';
  end if;
  if v_status is distinct from 200 then
    return 'ما قدرت أوصل لتيليجرام (' || coalesce(v_status::text, coalesce(v_err, 'بدون رد')) || '). كرر الخطوة 3.';
  end if;

  v_json := v_content::jsonb;
  select x.e -> 'message' -> 'chat' ->> 'id' into v_chat
  from jsonb_array_elements(coalesce(v_json -> 'result', '[]'::jsonb)) with ordinality as x(e, n)
  where x.e -> 'message' -> 'chat' ->> 'type' = 'private'
  order by x.n desc
  limit 1;

  if v_chat is null then
    return 'البوت ما وصلته رسالة منك. افتح البوت واضغط Start (أو أرسل له أي كلمة)، وبعدها كرر الخطوة 3.';
  end if;

  update public.azz_notify_telegram
     set chat_id = v_chat, enabled = true, updated_at = now()
   where id = 1;

  perform public.azz_notify_send('✅ تم ربط إشعارات عزّامة. بتوصلك رسالة هنا مع كل طلب باقة.');
  return 'تم الربط. شيّك على تيليجرام، المفروض وصلتك رسالة تجربة.';
end;
$$;

revoke all on function public.azz_telegram_finish() from public, anon, authenticated;

create or replace function public.azz_notify_test()
returns text
language plpgsql volatile security definer
set search_path = public
as $$
begin
  if not exists (select 1 from public.azz_notify_telegram where id = 1 and coalesce(bot_token, '') <> '' and coalesce(chat_id, '') <> '') then
    return 'البوت لسه مو مربوط. شوف خطوات الربط أول الملف.';
  end if;
  perform public.azz_notify_send('تجربة إشعار عزّامة ✅');
  return 'أرسلت رسالة تجربة';
end;
$$;

revoke all on function public.azz_notify_test() from public, anon, authenticated;

commit;

select 'تم. الحين اربط البوت: الخطوات من 1 إلى 4 أول الملف' as "الخطوة الجاية";

-- لو ما وصلت رسالة: آخر الطلبات لتيليجرام (status_code لازم 200)
-- select id, status_code, left(content, 200) as content, error_msg, created
-- from net._http_response order by created desc limit 5;
