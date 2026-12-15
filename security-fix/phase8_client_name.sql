-- =====================================================================
-- عزامة - المرحلة 8: اسم العميل للدعوات اللي يصممها الأدمن لعملائه
-- =====================================================================
-- عمود جديد invitations.client_name:
--   * فاضي (null) = التصميم للأدمن نفسه.
--   * فيه اسم = التصميم مسوّى لعميل، ويظهر الاسم على بطاقة الدعوة في
--     "دعواتي" عند الأدمن فقط.
-- الاسم منفصل عن draft_json عمداً، لأن draft_json يوصل لأي أحد عنده رابط
-- الدعوة (get_public_invitation)، وهذا العمود ما يطلع للضيوف أبداً.
--
-- التطبيق يشتغل عادي قبل تشغيل هذا الملف (بس اسم العميل ما ينحفظ).
-- شغّله مرة وحدة في Supabase > SQL Editor. آمن لو انشغّل مرتين.
-- =====================================================================

alter table public.invitations
  add column if not exists client_name text;

-- حد معقول لطول الاسم
do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'invitations_client_name_len'
      and conrelid = 'public.invitations'::regclass
  ) then
    alter table public.invitations
      add constraint invitations_client_name_len
      check (client_name is null or char_length(client_name) <= 80);
  end if;
end $$;
