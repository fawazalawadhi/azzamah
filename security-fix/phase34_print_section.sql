-- =====================================================================
-- عزّامة - المرحلة 34: مطبوعات المناسبات
-- =====================================================================
-- شغّله مرة وحدة كاملاً في Supabase > SQL Editor. آمن لو انشغّل أكثر من
-- مرة. ما يغيّر أي قالب أو دعوة.
--
-- وش يضيف:
--   1) الأقسام والمناسبات (الأدمن يضيفها من التطبيق).
--   2) المنتجات: صور، سعر الحبة (اختياري)، أسعار للكميات، إضافات، عرض
--      مجاني، باكج، إظهار وإخفاء.
--   3) رسوم التوصيل (اختيارية).
--   4) طلبات العملاء: السعر ينحسب هنا في السيرفر، والعميل يتابع طلبه
--      برابط فيه رمز سري، والأدمن يغيّر حالته.
--   5) مخزن خاص لملفات التصميم اللي يرفعها العميل (الأدمن بس يقرأها).
--   6) إشعار تيليجرام مع كل طلب (لو كنت ربطته في المرحلة 27).
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.azz_is_admin()') is null then
    raise exception 'دالة azz_is_admin مو موجودة: شغّل ملفات security-fix السابقة أول.';
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 1) الأقسام والمناسبات
-- ---------------------------------------------------------------------
create table if not exists public.print_categories (
  id uuid primary key default gen_random_uuid(),
  kind text not null default 'section' check (kind in ('section', 'occasion')),
  name text not null check (char_length(btrim(name)) between 1 and 40),
  sort_order int not null default 0,
  visible boolean not null default true,
  created_at timestamptz not null default now()
);

-- بداية جاهزة (مرة وحدة)، وكلها تتعدّل وتنحذف من التطبيق
insert into public.print_categories (kind, name, sort_order)
select 'section', v.name, v.ord
from (values ('دعوات', 1), ('توزيعات', 2), ('زينة', 3)) as v(name, ord)
where not exists (select 1 from public.print_categories where kind = 'section');

insert into public.print_categories (kind, name, sort_order)
select 'occasion', v.name, v.ord
from (values ('زفاف', 1), ('خطوبة', 2), ('عقد قران', 3), ('مولود', 4),
             ('تخرج', 5), ('عيد ميلاد', 6), ('افتتاح محل', 7)) as v(name, ord)
where not exists (select 1 from public.print_categories where kind = 'occasion');

-- ---------------------------------------------------------------------
-- 2) المنتجات
-- ---------------------------------------------------------------------
create table if not exists public.print_products (
  id uuid primary key default gen_random_uuid(),
  category_id uuid references public.print_categories(id) on delete set null,
  name text not null check (char_length(btrim(name)) between 1 and 80),
  description text not null default '' check (char_length(description) <= 1000),
  images jsonb not null default '[]'::jsonb check (jsonb_typeof(images) = 'array'),
  price_yer int check (price_yer between 1 and 10000000),
  tiers jsonb not null default '[]'::jsonb check (jsonb_typeof(tiers) = 'array'),
  min_qty int not null default 1 check (min_qty between 1 and 5000),
  design_fee_yer int check (design_fee_yer between 0 and 10000000),
  addons jsonb not null default '[]'::jsonb check (jsonb_typeof(addons) = 'array'),
  offer jsonb not null default '{}'::jsonb check (jsonb_typeof(offer) = 'object'),
  occasions jsonb not null default '[]'::jsonb check (jsonb_typeof(occasions) = 'array'),
  is_package boolean not null default false,
  package_contents text not null default '' check (char_length(package_contents) <= 500),
  visible boolean not null default true,
  sort_order int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists print_products_category_idx on public.print_products(category_id);

-- عرض ورقية مع إلكترونية: باقة الدعوة الإلكترونية الداخلة في سعر المنتج
-- (فاضي = بدون). نفس الرموز تنكتب داخل الإضافة أو الهدية في حقل digital.
alter table public.print_products add column if not exists digital text
  check (digital in ('standard', 'standard_gate', 'plus', 'plus_gate'));

-- المنتج يطلع للناس؟ (ظاهر، وقسمه مو مخفي)
create or replace function public.print_product_public(p_visible boolean, p_category uuid)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select p_visible and (
    p_category is null
    or exists (select 1 from public.print_categories c where c.id = p_category and c.visible)
  );
$$;

-- ---------------------------------------------------------------------
-- 3) الإعدادات (صف واحد)
-- ---------------------------------------------------------------------
create table if not exists public.print_settings (
  id int primary key default 1 check (id = 1),
  delivery_fee_yer int check (delivery_fee_yer between 0 and 10000000),
  updated_at timestamptz not null default now()
);
insert into public.print_settings (id) values (1) on conflict (id) do nothing;

-- ---------------------------------------------------------------------
-- صلاحيات الأقسام والمنتجات والإعدادات: الكل يقرأ الظاهر، والأدمن يكتب
-- ---------------------------------------------------------------------
alter table public.print_categories enable row level security;
alter table public.print_products enable row level security;
alter table public.print_settings enable row level security;

revoke all on public.print_categories, public.print_products, public.print_settings from anon, authenticated;
grant select on public.print_categories, public.print_products, public.print_settings to anon, authenticated;
grant insert, update, delete on public.print_categories, public.print_products to authenticated;
grant update on public.print_settings to authenticated;

drop policy if exists print_categories_read on public.print_categories;
create policy print_categories_read on public.print_categories
  for select to anon, authenticated using (visible or public.azz_is_admin());
drop policy if exists print_categories_admin on public.print_categories;
create policy print_categories_admin on public.print_categories
  for all to authenticated using (public.azz_is_admin()) with check (public.azz_is_admin());

drop policy if exists print_products_read on public.print_products;
create policy print_products_read on public.print_products
  for select to anon, authenticated
  using (public.print_product_public(visible, category_id) or public.azz_is_admin());
drop policy if exists print_products_admin on public.print_products;
create policy print_products_admin on public.print_products
  for all to authenticated using (public.azz_is_admin()) with check (public.azz_is_admin());

drop policy if exists print_settings_read on public.print_settings;
create policy print_settings_read on public.print_settings
  for select to anon, authenticated using (true);
drop policy if exists print_settings_admin on public.print_settings;
create policy print_settings_admin on public.print_settings
  for update to authenticated using (public.azz_is_admin()) with check (public.azz_is_admin());

-- ---------------------------------------------------------------------
-- 4) الطلبات
-- ---------------------------------------------------------------------
create table if not exists public.print_orders (
  id bigint generated always as identity (start with 1001) primary key,
  token uuid not null unique default gen_random_uuid(),
  product_id uuid references public.print_products(id) on delete set null,
  product_name text not null,
  product_image text,
  unit_label text not null default 'حبة',
  quantity int not null check (quantity between 1 and 5000),
  unit_price_yer int,
  addons jsonb not null default '[]'::jsonb,   -- [{name, per, count, price, total}]
  gift jsonb,                                  -- {name, count}
  design_choice text not null default 'same' check (design_choice in ('same', 'own', 'custom')),
  design_fee_yer int,
  total_yer int,                               -- بدون التوصيل. فاضي = السعر حسب الطلب
  delivery_fee_yer int,
  customer_name text not null,
  phone text not null,
  occasion text not null default '',
  needed_on date not null,
  card_text text not null default '',
  attachment_path text,
  status text not null default 'new' check (status in
    ('new', 'deposit', 'proof', 'changes', 'approved', 'printing', 'ready', 'delivered', 'cancelled')),
  agreed_total_yer int check (agreed_total_yer >= 0),
  deposit_yer int check (deposit_yer >= 0),
  proof_url text,
  customer_note text,
  admin_note text,
  history jsonb not null default '[]'::jsonb,  -- [{status, at}]
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists print_orders_status_idx on public.print_orders(status, created_at desc);
create index if not exists print_orders_phone_idx on public.print_orders(phone, created_at);
-- الدعوة الإلكترونية الداخلة في سعر المنتج وقت الطلب
alter table public.print_orders add column if not exists digital text;

-- العميل ما يلمس الجدول مباشرة: كل شي عن طريق الدوال تحت. الأدمن يقرأ ويعدّل.
alter table public.print_orders enable row level security;
revoke all on public.print_orders from anon, authenticated;
grant select, update, delete on public.print_orders to authenticated;

drop policy if exists print_orders_admin on public.print_orders;
create policy print_orders_admin on public.print_orders
  for all to authenticated using (public.azz_is_admin()) with check (public.azz_is_admin());

-- سجل الحالات
create or replace function public.print_order_track()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    new.history := jsonb_build_array(jsonb_build_object('status', new.status, 'at', now()));
  elsif new.status is distinct from old.status then
    new.history := old.history || jsonb_build_object('status', new.status, 'at', now());
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_print_order_track on public.print_orders;
create trigger trg_print_order_track
  before insert or update on public.print_orders
  for each row execute function public.print_order_track();

-- ---------------- إرسال طلب ----------------
-- p = {product_id, quantity, addons:[{id,count}], gift_id, design, name, phone,
--      occasion, needed_on, card_text}
-- السعر ينحسب هنا من بيانات المنتج، ما ينقبل من المتصفح.
create or replace function public.print_place_order(p jsonb)
returns jsonb
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_product public.print_products%rowtype;
  v_qty int;
  v_unit int;
  v_name text := btrim(coalesce(p ->> 'name', ''));
  v_phone text := translate(coalesce(p ->> 'phone', ''), '٠١٢٣٤٥٦٧٨٩', '0123456789');
  v_design text := coalesce(p ->> 'design', 'same');
  v_fee int;
  v_needed date;
  v_today date := (now() at time zone 'Asia/Aden')::date;
  v_addons jsonb := '[]'::jsonb;
  v_addons_total bigint := 0;
  v_gift jsonb;
  v_total bigint;
  v_delivery int;
  v_item jsonb;
  v_sel jsonb;
  v_count int;
  v_price int;
  v_id bigint;
  v_token uuid;
begin
  select * into v_product from public.print_products pr
  where pr.id = (p ->> 'product_id')::uuid
    and public.print_product_public(pr.visible, pr.category_id);
  if not found then
    raise exception 'product_unavailable';
  end if;

  v_qty := (p ->> 'quantity')::int;
  if v_qty is null or v_qty < v_product.min_qty or v_qty > 5000 then
    raise exception 'bad_quantity';
  end if;

  v_phone := regexp_replace(v_phone, '[^0-9]', '', 'g');
  if char_length(v_name) < 2 or char_length(v_name) > 60 then
    raise exception 'bad_name';
  end if;
  if char_length(v_phone) < 7 or char_length(v_phone) > 15 then
    raise exception 'bad_phone';
  end if;
  if v_design not in ('same', 'own', 'custom') then
    raise exception 'bad_design';
  end if;
  v_needed := (p ->> 'needed_on')::date;
  if v_needed is null or v_needed < v_today + 7 or v_needed > v_today + 730 then
    raise exception 'bad_date';
  end if;
  if char_length(coalesce(p ->> 'card_text', '')) > 1500 or char_length(coalesce(p ->> 'occasion', '')) > 40 then
    raise exception 'too_long';
  end if;

  -- حماية من الإغراق
  perform pg_advisory_xact_lock(hashtext('print_place_order'));
  if (select count(*) from public.print_orders o
      where o.phone = v_phone and o.created_at > now() - interval '24 hours') >= 5
     or (select count(*) from public.print_orders o
         where o.created_at > now() - interval '1 hour') >= 40 then
    raise exception 'too_many';
  end if;

  -- سعر الحبة: أعلى شريحة كمية وصلها العدد
  v_unit := v_product.price_yer;
  if v_unit is not null then
    select (t ->> 'price')::int into v_price
    from jsonb_array_elements(v_product.tiers) t
    where (t ->> 'min')::int <= v_qty
    order by (t ->> 'min')::int desc
    limit 1;
    v_unit := coalesce(v_price, v_unit);
  end if;

  -- الإضافات المدفوعة
  for v_sel in select value from jsonb_array_elements(
    case when jsonb_typeof(p -> 'addons') = 'array' then p -> 'addons' else '[]'::jsonb end)
  loop
    select value into v_item from jsonb_array_elements(v_product.addons)
    where value ->> 'id' = v_sel ->> 'id' limit 1;
    if v_item is null then
      raise exception 'product_changed';
    end if;
    if exists (select 1 from jsonb_array_elements(v_addons) a where a ->> 'id' = v_item ->> 'id') then
      continue;
    end if;
    v_price := (v_item ->> 'price')::int;
    -- الدعوة الإلكترونية مرة وحدة للطلبية، مو لكل حبة
    if v_item ->> 'per' = 'unit' and coalesce(v_item ->> 'digital', '') = '' then
      v_count := coalesce((v_sel ->> 'count')::int, v_qty);
      if v_count < 1 or v_count > 5000 then
        raise exception 'bad_quantity';
      end if;
    else
      v_count := 1;
    end if;
    v_addons := v_addons || jsonb_build_object(
      'id', v_item ->> 'id', 'name', v_item ->> 'name',
      'per', case when coalesce(v_item ->> 'digital', '') = '' then v_item ->> 'per' else 'order' end,
      'count', v_count, 'price', v_price, 'total', v_price::bigint * v_count,
      'digital', nullif(v_item ->> 'digital', ''));
    v_addons_total := v_addons_total + v_price::bigint * v_count;
  end loop;

  -- العرض المجاني
  if coalesce((v_product.offer ->> 'active')::boolean, false)
     and v_qty >= coalesce((v_product.offer ->> 'from')::int, 2147483647)
     and jsonb_typeof(v_product.offer -> 'gifts') = 'array'
     and jsonb_array_length(v_product.offer -> 'gifts') > 0 then
    select value into v_item from jsonb_array_elements(v_product.offer -> 'gifts')
    where value ->> 'id' = p ->> 'gift_id' limit 1;
    if v_item is null then
      v_item := v_product.offer -> 'gifts' -> 0;
    end if;
    v_gift := jsonb_build_object('name', v_item ->> 'name', 'count', (v_item ->> 'count')::int,
      'digital', nullif(v_item ->> 'digital', ''));
  end if;

  v_fee := case when v_design = 'custom' then v_product.design_fee_yer end;
  if v_unit is not null then
    v_total := v_unit::bigint * v_qty + v_addons_total + coalesce(v_fee, 0);
    if v_total > 2000000000 then
      raise exception 'bad_quantity';
    end if;
  end if;
  select s.delivery_fee_yer into v_delivery from public.print_settings s where s.id = 1;

  insert into public.print_orders (
    product_id, product_name, product_image, unit_label, quantity, unit_price_yer,
    addons, gift, design_choice, design_fee_yer, total_yer, delivery_fee_yer,
    customer_name, phone, occasion, needed_on, card_text, digital
  ) values (
    v_product.id, v_product.name, v_product.images ->> 0,
    case when v_product.is_package then 'باكج' else 'حبة' end, v_qty, v_unit,
    v_addons, v_gift, v_design, v_fee, v_total::int, v_delivery,
    v_name, v_phone, btrim(coalesce(p ->> 'occasion', '')), v_needed, btrim(coalesce(p ->> 'card_text', '')),
    v_product.digital
  )
  returning print_orders.id, print_orders.token into v_id, v_token;

  return jsonb_build_object('order_no', v_id, 'token', v_token);
end;
$$;

-- ---------------- متابعة الطلب ----------------
create or replace function public.print_get_order(p_token uuid)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
    'order_no', o.id, 'status', o.status, 'product_name', o.product_name,
    'product_image', o.product_image, 'unit_label', o.unit_label, 'quantity', o.quantity,
    'addons', o.addons, 'gift', o.gift, 'digital', o.digital, 'design_choice', o.design_choice,
    'total_yer', coalesce(o.agreed_total_yer, o.total_yer), 'agreed', o.agreed_total_yer is not null,
    'delivery_fee_yer', case when o.agreed_total_yer is null then o.delivery_fee_yer end,
    'deposit_yer', o.deposit_yer, 'needed_on', o.needed_on, 'proof_url', o.proof_url,
    'has_attachment', o.attachment_path is not null,
    'history', o.history, 'created_at', o.created_at)
  from public.print_orders o
  where o.token = p_token;
$$;

-- ---------------- موافقة العميل على التصميم أو طلب تعديل ----------------
create or replace function public.print_customer_reply(p_token uuid, p_approve boolean, p_note text default null)
returns jsonb
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_note text := left(btrim(coalesce(p_note, '')), 600);
  v_id bigint;
begin
  if p_approve is null or (not p_approve and v_note = '') then
    raise exception 'note_required';
  end if;
  update public.print_orders
     set status = case when p_approve then 'approved' else 'changes' end,
         customer_note = case when p_approve then customer_note else v_note end
   where token = p_token and status = 'proof' and proof_url is not null
  returning id into v_id;
  if v_id is null then
    raise exception 'not_waiting';
  end if;
  begin
    if to_regprocedure('public.azz_notify_send(text)') is not null then
      execute 'select public.azz_notify_send($1)' using
        case when p_approve then '✅ العميل وافق على التصميم' else '✏️ العميل يشتي تعديل' end
        || chr(10) || 'طلب مطبوعات رقم ' || v_id;
    end if;
  exception when others then
    raise warning 'print notify: %', sqlerrm;
  end;
  return public.print_get_order(p_token);
end;
$$;

-- ---------------- ملف تصميم العميل ----------------
-- مجلد باسم رمز الطلب، ملف design.<ext>، خلال ساعة من الطلب، ومرة وحدة.
create or replace function public.print_can_upload(p_name text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select p_name ~ '^[0-9a-f-]{36}/design\.(pdf|jpg|png|webp)$'
     and exists (
       select 1 from public.print_orders o
       where o.token::text = split_part(p_name, '/', 1)
         and o.attachment_path is null
         and o.created_at > now() - interval '1 hour');
$$;

create or replace function public.print_set_attachment(p_token uuid, p_path text)
returns void
language plpgsql volatile security definer
set search_path = public
as $$
begin
  if p_path is null or p_path !~ ('^' || p_token::text || '/design\.(pdf|jpg|png|webp)$') then
    raise exception 'bad_path';
  end if;
  update public.print_orders
     set attachment_path = p_path
   where token = p_token and attachment_path is null and created_at > now() - interval '1 hour';
end;
$$;

revoke all on function public.print_place_order(jsonb), public.print_get_order(uuid),
  public.print_customer_reply(uuid, boolean, text), public.print_can_upload(text),
  public.print_set_attachment(uuid, text), public.print_order_track() from public;
grant execute on function public.print_place_order(jsonb), public.print_get_order(uuid),
  public.print_customer_reply(uuid, boolean, text), public.print_can_upload(text),
  public.print_set_attachment(uuid, text) to anon, authenticated;
grant execute on function public.print_product_public(boolean, uuid) to anon, authenticated;

-- ---------------------------------------------------------------------
-- 5) مخزن ملفات تصميم العملاء (خاص)
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('print-uploads', 'print-uploads', false, 8388608,
        array['application/pdf', 'image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists print_uploads_insert on storage.objects;
create policy print_uploads_insert on storage.objects
  for insert to anon, authenticated
  with check (bucket_id = 'print-uploads' and public.print_can_upload(name));

drop policy if exists print_uploads_admin_read on storage.objects;
create policy print_uploads_admin_read on storage.objects
  for select to authenticated using (bucket_id = 'print-uploads' and public.azz_is_admin());

drop policy if exists print_uploads_admin_delete on storage.objects;
create policy print_uploads_admin_delete on storage.objects
  for delete to authenticated using (bucket_id = 'print-uploads' and public.azz_is_admin());

-- ---------------------------------------------------------------------
-- 6) إشعار تيليجرام مع كل طلب جديد (بدون أسماء أو أرقام)
-- ---------------------------------------------------------------------
create or replace function public.print_notify_order()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  begin
    if to_regprocedure('public.azz_notify_send(text)') is not null then
      execute 'select public.azz_notify_send($1)' using
        '🖨️ طلب مطبوعات جديد' || chr(10) || 'رقم ' || new.id || ' · ' || new.quantity || ' ' || new.unit_label;
    end if;
  exception when others then
    raise warning 'print_notify_order: %', sqlerrm;
  end;
  return null;
end;
$$;
revoke all on function public.print_notify_order() from public, anon, authenticated;

drop trigger if exists trg_print_notify_order on public.print_orders;
create trigger trg_print_notify_order
  after insert on public.print_orders
  for each row execute function public.print_notify_order();

notify pgrst, 'reload schema';

commit;
