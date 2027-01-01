-- Vunio Services: publish a controlled Data API surface in the already exposed public schema.
-- The internal services schema does not need to be added to PostgREST's exposed schema list.
-- All views use security_invoker and inherit the underlying RLS policies.

begin;
grant usage on schema services to anon,authenticated;

create or replace view public.service_provider_directory with (security_invoker=true)
as select * from services.public_providers;
create or replace view public.service_provider_specialties with (security_invoker=true)
as select * from services.provider_specialties;
create or replace view public.service_provider_credentials with (security_invoker=true)
as select * from services.provider_credentials;
create or replace view public.service_provider_affiliations with (security_invoker=true)
as select * from services.provider_affiliations;
create or replace view public.service_provider_locations with (security_invoker=true)
as select * from services.provider_locations;
create or replace view public.service_provider_capabilities with (security_invoker=true)
as select * from services.provider_capabilities;
create or replace view public.service_provider_verification_events with (security_invoker=true)
as select * from services.provider_verification_events;
create or replace view public.service_requests with (security_invoker=true)
as select * from services.service_requests;
create or replace view public.service_appointments with (security_invoker=true)
as select * from services.service_appointments;
create or replace view public.service_request_events with (security_invoker=true)
as select * from services.service_request_events;

revoke all on public.service_provider_directory,public.service_provider_specialties,
 public.service_provider_credentials,public.service_provider_affiliations,
 public.service_provider_locations,public.service_provider_capabilities,
 public.service_provider_verification_events,public.service_requests,
 public.service_appointments,public.service_request_events from public;
grant select on public.service_provider_directory to anon,authenticated;
grant select,insert,update,delete on public.service_provider_specialties,
 public.service_provider_affiliations,public.service_provider_locations,
 public.service_provider_capabilities to authenticated;
grant select,insert,update on public.service_provider_credentials to authenticated;
grant select on public.service_provider_verification_events,public.service_requests,
 public.service_appointments,public.service_request_events to authenticated;

create or replace function public.register_service_provider(
 p_entity_id uuid,p_provider_kind text,p_display_name text,p_description text default null
)
returns uuid language plpgsql set search_path=''
as $$
declare v_id uuid;
begin
 insert into services.providers(entity_id,provider_kind,display_name,description)
 values(p_entity_id,p_provider_kind,btrim(p_display_name),p_description)
 returning id into v_id;
 return v_id;
end;
$$;

create or replace function public.create_service_request(
 p_listing_id uuid,p_message text,p_requester_entity_id uuid default null,
 p_location_id uuid default null,p_preferred_start_at timestamptz default null,
 p_preferred_end_at timestamptz default null
)
returns uuid language sql set search_path=''
as $$ select services.create_service_request(p_listing_id,p_message,p_requester_entity_id,p_location_id,p_preferred_start_at,p_preferred_end_at) $$;

create or replace function public.respond_to_service_request(
 p_request_id uuid,p_action text,p_message text default null,
 p_proposed_start_at timestamptz default null,p_proposed_end_at timestamptz default null,
 p_offered_price numeric default null
)
returns void language sql set search_path=''
as $$ select services.respond_to_service_request(p_request_id,p_action,p_message,p_proposed_start_at,p_proposed_end_at,p_offered_price) $$;

create or replace function public.confirm_service_request(
 p_request_id uuid,p_starts_at timestamptz,p_ends_at timestamptz,
 p_agreed_price numeric default null,p_location_id uuid default null
)
returns uuid language sql set search_path=''
as $$ select services.confirm_service_request(p_request_id,p_starts_at,p_ends_at,p_agreed_price,p_location_id) $$;

create or replace function public.withdraw_service_request(p_request_id uuid,p_reason text default null)
returns void language sql set search_path=''
as $$ select services.withdraw_service_request(p_request_id,p_reason) $$;

create or replace function public.complete_service_request(p_request_id uuid)
returns void language sql set search_path=''
as $$ select services.complete_service_request(p_request_id) $$;

revoke all on function public.register_service_provider(uuid,text,text,text) from public,anon;
revoke all on function public.create_service_request(uuid,text,uuid,uuid,timestamptz,timestamptz) from public,anon;
revoke all on function public.respond_to_service_request(uuid,text,text,timestamptz,timestamptz,numeric) from public,anon;
revoke all on function public.confirm_service_request(uuid,timestamptz,timestamptz,numeric,uuid) from public,anon;
revoke all on function public.withdraw_service_request(uuid,text) from public,anon;
revoke all on function public.complete_service_request(uuid) from public,anon;

grant execute on function public.register_service_provider(uuid,text,text,text) to authenticated;
grant execute on function public.create_service_request(uuid,text,uuid,uuid,timestamptz,timestamptz) to authenticated;
grant execute on function public.respond_to_service_request(uuid,text,text,timestamptz,timestamptz,numeric) to authenticated;
grant execute on function public.confirm_service_request(uuid,timestamptz,timestamptz,numeric,uuid) to authenticated;
grant execute on function public.withdraw_service_request(uuid,text) to authenticated;
grant execute on function public.complete_service_request(uuid) to authenticated;
commit;
