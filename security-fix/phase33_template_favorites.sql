-- =====================================================================
-- عزامة - المرحلة 33: قلب «المفضلة» على القوالب
-- =====================================================================
--   1) كل مستخدم مسجّل يضيف القوالب العامة لمفضلته، ويشوف مفضلته هو بس.
--   2) عدد الإعجابات لكل قالب يطلع للأدمن بس.
--
-- شغّله في Supabase > SQL Editor. آمن لو انشغّل أكثر من مرة.
-- ما يغيّر أي قالب أو دعوة.
-- =====================================================================

begin;

do $$
begin
  if to_regprocedure('public.azz_is_admin()') is null then
    raise exception 'دالة azz_is_admin مو موجودة: شغّل ملفات security-fix السابقة أول.';
  end if;
end $$;

create table if not exists public.template_favorites (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  template_id uuid not null references public.templates(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, template_id)
);
create index if not exists template_favorites_template_idx on public.template_favorites(template_id);

-- كل واحد يقرأ ويضيف ويشيل صفوفه هو بس. الزائر ما له أي صلاحية.
alter table public.template_favorites enable row level security;
revoke all on public.template_favorites from anon, authenticated;
grant select, insert, delete on public.template_favorites to authenticated;

drop policy if exists template_favorites_select_own on public.template_favorites;
create policy template_favorites_select_own on public.template_favorites
  for select to authenticated using (user_id = auth.uid());

drop policy if exists template_favorites_insert_own on public.template_favorites;
create policy template_favorites_insert_own on public.template_favorites
  for insert to authenticated with check (
    user_id = auth.uid()
    and exists (select 1 from public.templates t where t.id = template_id and t.is_system_template)
  );

drop policy if exists template_favorites_delete_own on public.template_favorites;
create policy template_favorites_delete_own on public.template_favorites
  for delete to authenticated using (user_id = auth.uid());

-- العدد للأدمن (أرقام بس، بدون من ضغط القلب).
create or replace function public.admin_template_like_counts()
returns table(template_id uuid, likes bigint)
language plpgsql stable security definer
set search_path = public
as $$
begin
  if not public.azz_is_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  return query
    select f.template_id, count(*) from public.template_favorites f group by f.template_id;
end;
$$;

revoke all on function public.admin_template_like_counts() from public, anon;
grant execute on function public.admin_template_like_counts() to authenticated;

commit;

notify pgrst, 'reload schema';

-- فحص سريع (قراءة فقط): لازم تطلع true في العمودين
select to_regclass('public.template_favorites') is not null as has_table,
       to_regprocedure('public.admin_template_like_counts()') is not null as has_counts;
