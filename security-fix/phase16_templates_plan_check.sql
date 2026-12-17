-- phase16: allow the Wedding plan ('plus') on templates.required_plan
-- The live check only allowed free / standard / professional.
alter table public.templates
  drop constraint if exists templates_required_plan_check;

alter table public.templates
  add constraint templates_required_plan_check
  check (required_plan in ('free', 'standard', 'plus', 'professional'));

select pg_get_constraintdef(oid) as rule
from pg_constraint
where conname = 'templates_required_plan_check';
