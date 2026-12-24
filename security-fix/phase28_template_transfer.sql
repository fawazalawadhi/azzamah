-- phase28: تصدير القالب واستيراده كملف ZIP (للأدمن فقط)
--
-- التطبيق يقرأ القالب للتصدير ويحفظ القالب المستورد عبر دالتين هنا بس،
-- وكل وحدة تتحقق من صلاحية الأدمن بالسيرفر (مو بالواجهة):
--   admin_template_export(id)   -> بيانات القالب للتصدير
--   admin_import_template(...)  -> يحفظ القالب المستورد خاص دايماً
--
-- رفع الوسائط نفسه يمر بخادم الوسائط (media-worker) اللي يتحقق من تسجيل
-- الدخول والنوع والحجم ومحتوى الملف. هذي الدالة تتأكد إن كل رابط وسائط
-- بالقالب من مخازننا بس.
--
-- آمن للتشغيل أكثر من مرة. ما يلمس أي قالب أو دعوة موجودة.

-- ---------------------------------------------------------------------
-- 1) قراءة قالب للتصدير
-- ---------------------------------------------------------------------
create or replace function public.admin_template_export(p_id uuid)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  v jsonb;
begin
  if not public.azz_is_admin() then
    raise exception 'غير مصرّح - أدمن فقط' using errcode = '42501';
  end if;

  select jsonb_build_object(
           'id', t.id,
           'name', t.name,
           'category', t.category,
           'required_plan', t.required_plan,
           'is_system_template', t.is_system_template,
           'draft_json', t.draft_json)
    into v
  from public.templates t
  where t.id = p_id;

  if v is null then
    raise exception 'القالب غير موجود' using errcode = 'P0002';
  end if;
  return v;
end;
$$;

revoke all on function public.admin_template_export(uuid) from public, anon;
grant execute on function public.admin_template_export(uuid) to authenticated;

-- ---------------------------------------------------------------------
-- 2) هل الرابط من مخازن الوسائط حقتنا؟ (أو صورة مشحونة مع التطبيق)
-- ---------------------------------------------------------------------
create or replace function public.azz_is_own_media_url(p text)
returns boolean
language sql immutable
as $$
  select p is null
      or p = ''
      or (p ~ '^assets/[A-Za-z0-9_./-]+$' and position('..' in p) = 0)
      or (p ~ '^https://media\.azzamah\.com/(covers|videos|audio)/[A-Za-z0-9_./%-]+$' and position('..' in p) = 0)
      or (p ~ '^https://sayhaiiirpecqioxhcke\.supabase\.co/storage/v1/object/public/(covers|videos|audio)/[A-Za-z0-9_./%-]+$'
          and position('..' in p) = 0);
$$;

-- ---------------------------------------------------------------------
-- 3) حفظ القالب المستورد (خاص دائماً)
-- ---------------------------------------------------------------------
-- p_replace_id: قالب خاص للأدمن نفسه ينكتب فوقه (اختيار "استبدال")،
-- أو null لقالب جديد. القالب العام ما ينستبدل من هنا أبداً.
create or replace function public.admin_import_template(
  p_name text,
  p_category text,
  p_required_plan text,
  p_draft jsonb,
  p_thumbnail text,
  p_replace_id uuid default null
)
returns uuid
language plpgsql volatile security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_name text := btrim(coalesce(p_name, ''));
  v_id uuid;
  v_path text;
  v_bad text;
begin
  if v_uid is null or not public.azz_is_admin() then
    raise exception 'غير مصرّح - أدمن فقط' using errcode = '42501';
  end if;

  if v_name = '' or char_length(v_name) > 80 then
    raise exception 'name: اسم القالب مطلوب وما يزيد عن 80 حرف' using errcode = '22023';
  end if;
  if p_category is null or p_category not in ('wedding', 'engagement', 'newborn', 'graduation', 'general') then
    raise exception 'category: قيمة غير مسموحة' using errcode = '22023';
  end if;
  if p_required_plan is null or p_required_plan not in ('free', 'standard', 'plus', 'professional') then
    raise exception 'requiredPlan: قيمة غير مسموحة' using errcode = '22023';
  end if;
  if p_draft is null or jsonb_typeof(p_draft) <> 'object' then
    raise exception 'draft: لازم كائن' using errcode = '22023';
  end if;
  if octet_length(p_draft::text) > 512 * 1024 then
    raise exception 'draft: أكبر من 512 كيلو' using errcode = '22023';
  end if;
  foreach v_path in array array['primaryColorValue', 'secondaryColorValue', 'backgroundColorValue'] loop
    if jsonb_typeof(p_draft -> v_path) is distinct from 'number' then
      raise exception 'draft.%: حقل مطلوب', v_path using errcode = '22023';
    end if;
  end loop;

  -- كل روابط الوسائط لازم تكون من مخازننا
  select x.field into v_bad
  from (
    select 'coverImagePath' as field, p_draft ->> 'coverImagePath' as url
    union all select 'backgroundImagePath', p_draft ->> 'backgroundImagePath'
    union all select 'revealVideoPath', p_draft ->> 'revealVideoPath'
    union all select 'gateImagePath', p_draft ->> 'gateImagePath'
    union all select 'fallingParticleImagePath', p_draft ->> 'fallingParticleImagePath'
    union all select 'backgroundAudioPath', p_draft ->> 'backgroundAudioPath'
    union all select 'slideshowImagePaths', e #>> '{}'
      from jsonb_array_elements(case when jsonb_typeof(p_draft -> 'slideshowImagePaths') = 'array'
                                     then p_draft -> 'slideshowImagePaths' else '[]'::jsonb end) e
    union all select 'galleryImagePaths', e #>> '{}'
      from jsonb_array_elements(case when jsonb_typeof(p_draft -> 'galleryImagePaths') = 'array'
                                     then p_draft -> 'galleryImagePaths' else '[]'::jsonb end) e
    union all select 'overlayElements.imagePath', e ->> 'imagePath'
      from jsonb_array_elements(case when jsonb_typeof(p_draft -> 'overlayElements') = 'array'
                                     then p_draft -> 'overlayElements' else '[]'::jsonb end) e
    union all select 'sectionBackgroundImage.' || k, v #>> '{}'
      from jsonb_each(case when jsonb_typeof(p_draft -> 'sectionBackgroundImage') = 'object'
                           then p_draft -> 'sectionBackgroundImage' else '{}'::jsonb end) as s(k, v)
  ) x
  where not public.azz_is_own_media_url(x.url)
  limit 1;

  if v_bad is not null then
    raise exception 'draft.%: رابط ملف من خارج مخازن عزّامة', v_bad using errcode = '22023';
  end if;
  if not public.azz_is_own_media_url(p_thumbnail) then
    raise exception 'thumbnail: رابط من خارج مخازن عزّامة' using errcode = '22023';
  end if;

  -- القالب المستورد ما ينشر نفسه
  p_draft := p_draft - 'slug' - 'baseTemplateId' || jsonb_build_object('isPublished', false, 'category', p_category);

  if p_replace_id is not null then
    update public.templates t
       set draft_json = p_draft,
           category = p_category,
           required_plan = p_required_plan,
           thumbnail_image_path = coalesce(nullif(p_thumbnail, ''), t.thumbnail_image_path)
     where t.id = p_replace_id
       and t.owner_user_id = v_uid
       and t.is_system_template = false
    returning t.id into v_id;
    if v_id is null then
      raise exception 'القالب المطلوب استبداله مو من قوالبك الخاصة' using errcode = '42501';
    end if;
    return v_id;
  end if;

  insert into public.templates (name, category, is_system_template, owner_user_id, thumbnail_image_path, draft_json, required_plan)
  values (v_name, p_category, false, v_uid, coalesce(p_thumbnail, ''), p_draft, p_required_plan)
  returning id into v_id;
  return v_id;
end;
$$;

revoke all on function public.admin_import_template(text, text, text, jsonb, text, uuid) from public, anon;
grant execute on function public.admin_import_template(text, text, text, jsonb, text, uuid) to authenticated;

-- فحص سريع بعد التشغيل: لازم يطلع الصفين
select proname from pg_proc
where proname in ('admin_template_export', 'admin_import_template')
order by proname;
