-- ============================================
-- إضافات دالتين فقط فوق سكيمة الحراسة الموجودة عندك
-- (لا تلمس invitation_guests ولا guard_checkin ولا guest_reduce_remaining إطلاقاً)
-- ============================================

-- ------------------------------------------------------------------
-- 1) التحقق من الرمز السري عند دخول الحارس لأول مرة (بدون كشف أي
--    بيانات عن الدعوة - بس true/false)
-- ------------------------------------------------------------------
create or replace function public.guard_verify_code(p_guard_code text)
returns boolean as $$
begin
  return exists (
    select 1 from public.invitations where guard_access_code = p_guard_code
  );
end;
$$ language plpgsql security definer;

-- ------------------------------------------------------------------
-- 2) "نظرة" على الباركود بعد التصوير مباشرة - بدون أي خصم -
--    تسمح للحارس يشوف الاسم والعدد المتبقي، ويسأل "باقي متأخرين؟"
--    قبل ما يأكد فعلياً عبر guard_checkin (الموجودة أصلاً عندك)
-- ------------------------------------------------------------------
create or replace function public.guard_peek_ticket(p_guard_code text, p_checkin_token text)
returns table(guest_name text, allowed_count int, remaining_count int, status text) as $$
declare
  v_invitation_id uuid;
  v_guest record;
begin
  select id into v_invitation_id from public.invitations where guard_access_code = p_guard_code;
  if v_invitation_id is null then
    return query select null::text, null::int, null::int, 'invalid_guard_code'::text;
    return;
  end if;

  select * into v_guest from public.invitation_guests
  where checkin_token = p_checkin_token and invitation_id = v_invitation_id;

  if v_guest is null then
    return query select null::text, null::int, null::int, 'invalid_ticket'::text;
    return;
  end if;

  if v_guest.remaining_count <= 0 then
    return query select v_guest.guest_name, v_guest.allowed_count, 0, 'already_used'::text;
    return;
  end if;

  return query select v_guest.guest_name, v_guest.allowed_count, v_guest.remaining_count, 'ok'::text;
end;
$$ language plpgsql security definer;
