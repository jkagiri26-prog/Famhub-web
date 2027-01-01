-- Vunio Services: provider self-service workspace read and submission API.
-- Applied to production project erbxiqdfjmqnoeyjupru on 2027-01-02.
-- Provider ownership remains enforced by services.providers RLS.

begin;

create or replace view public.service_provider_workspace with (security_invoker=true) as
select id,entity_id,provider_kind,display_name,description,public_email,public_phone,
 public_website,verification_status,lifecycle_status,submitted_at,verified_at,created_at,updated_at
from services.providers;
revoke all on public.service_provider_workspace from public,anon;
grant select on public.service_provider_workspace to authenticated;

create or replace function public.submit_service_provider(p_provider_id uuid)
returns void language plpgsql set search_path=''
as $$
begin
 update services.providers
 set lifecycle_status='submitted', submitted_at=now(), updated_at=now()
 where id=p_provider_id and lifecycle_status='draft';
 if not found then
  raise exception 'Provider profile is unavailable or has already been submitted' using errcode='P0002';
 end if;
end;
$$;
revoke all on function public.submit_service_provider(uuid) from public,anon;
grant execute on function public.submit_service_provider(uuid) to authenticated;

commit;
