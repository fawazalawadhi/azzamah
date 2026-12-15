-- =====================================================================
-- عزامة - المرحلة 7: سطر "لحضور" في صفحة تذكرة الضيف (azzamah.com/g/...)
-- =====================================================================
-- المشكلة: التذكرة تعرض تحت "لحضور" اسم المناسبة المكتوب يدوياً
-- (titleText). لما صاحب الدعوة يختار "تصميم للعنوان" (خط زخرفي)، الدعوة
-- نفسها تعرض التصميم وتخفي النص المكتوب، بس التذكرة تبقى تعرض النص
-- القديم المخفي (مثل "4").
-- الحل: لو الدعوة فيها تصميم عنوان، التذكرة ما تعرض النص المخفي، وتعرض
-- أسماء الختام بداله (لو موجودة)، وإلا يختفي السطر.
--
-- نفس مخرجات الدالة بالضبط، فصفحة التذكرة ما تحتاج أي تحديث.
-- شغّله مرة وحدة في Supabase > SQL Editor. آمن لو انشغّل مرتين.
-- =====================================================================

create or replace function public.guest_ticket_page(p_token text)
returns table(
  guest_name text,
  allowed_count int,
  remaining_count int,
  title text,
  host_line1 text,
  host_line2 text,
  couple_names text,
  event_date text,
  location_text text,
  location_map_url text
)
language sql stable security definer
set search_path = public
as $$
  select g.guest_name,
         g.allowed_count,
         g.remaining_count,
         case
           when nullif(btrim(i.draft_json->>'titleDesignFontFamily'), '') is not null
            and nullif(btrim(i.draft_json->>'titleDesignChar'), '') is not null
           then null
           else nullif(btrim(i.draft_json->>'titleText'), '')
         end,
         nullif(btrim(i.draft_json->>'hostFamilyLine1'), ''),
         nullif(btrim(i.draft_json->>'hostFamilyLine2'), ''),
         nullif(btrim(i.draft_json->>'closingNamesText'), ''),
         nullif(btrim(i.draft_json->>'eventDate'), ''),
         nullif(btrim(i.draft_json->>'locationText'), ''),
         nullif(btrim(i.draft_json->>'locationMapUrl'), '')
  from public.invitation_guests g
  join public.invitations i on i.id = g.invitation_id
  where g.checkin_token = p_token
  limit 1;
$$;

revoke all on function public.guest_ticket_page(text) from public;
grant execute on function public.guest_ticket_page(text) to anon, authenticated;

notify pgrst, 'reload schema';
