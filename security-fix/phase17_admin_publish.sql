-- المرحلة 17: السماح للمدير ينشر دعوة لعميل بحالة دفع مفعّلة
-- يعيد تعريف دالة الحماية بس، وما يلمس أي دعوة.

create or replace function public.protect_invitation_columns()
returns trigger
language plpgsql
as $$
declare
  v_new jsonb := to_jsonb(new);
  v_old jsonb;
  v_col text;
begin
  -- المدير يتجاوز الحماية (ينشر لعميل بباقة وحالة دفع مفعّلة)
  if not public.is_client_request() or public.is_admin() then
    return new;
  end if;

  if tg_op = 'INSERT' then
    -- كل دعوة جديدة من العميل تبدأ مجانية، والرقم المرجعي يولّده التريغر
    new := jsonb_populate_record(new, jsonb_build_object('plan_tier', 'free', 'reference_code', null));
    -- حالة الدفع: المسموح من العميل فاضية أو pending فقط (طلب ترقية)
    if (v_new ? 'payment_status')
       and (v_new ->> 'payment_status') is not null
       and (v_new ->> 'payment_status') <> 'pending' then
      raise exception 'حالة الدفع غير مسموحة' using errcode = '42501';
    end if;
    return new;
  end if;

  v_old := to_jsonb(old);
  foreach v_col in array array['plan_tier', 'payment_status', 'reference_code',
                                'guard_access_code', 'owner_user_id', 'slug']
  loop
    if (v_new -> v_col) is distinct from (v_old -> v_col) then
      raise exception 'تعديل % غير مسموح', v_col using errcode = '42501';
    end if;
  end loop;

  return new;
end;
$$;

