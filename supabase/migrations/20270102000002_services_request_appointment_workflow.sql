-- Vunio Services: secure service request and appointment workflow.
-- Requests are separate from orders/payments. Payment remains Commerce/Finance-owned.
-- Provider response and requester confirmation are performed through RPCs only.

begin;

create table if not exists services.service_requests (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references marketplace.listings(id) on delete restrict,
  provider_id uuid not null references services.providers(id) on delete restrict,
  requester_profile_id uuid not null references users.profiles(id) on delete restrict,
  requester_entity_id uuid references core.entities(id) on delete set null,
  request_message text not null check (length(btrim(request_message)) between 5 and 5000),
  location_id uuid references core.locations(id) on delete set null,
  preferred_start_at timestamptz,
  preferred_end_at timestamptz,
  proposed_start_at timestamptz,
  proposed_end_at timestamptz,
  offered_price numeric(14,2),
  agreed_price numeric(14,2),
  currency text not null default 'KES',
  status text not null default 'submitted'
    check (status in ('submitted','information_requested','proposed','accepted','scheduled','declined','withdrawn','completed','cancelled')),
  provider_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint service_request_preferred_window check (preferred_end_at is null or preferred_start_at is null or preferred_end_at > preferred_start_at),
  constraint service_request_proposed_window check (proposed_end_at is null or proposed_start_at is null or proposed_end_at > proposed_start_at),
  constraint service_request_prices_nonnegative check ((offered_price is null or offered_price >= 0) and (agreed_price is null or agreed_price >= 0))
);

create table if not exists services.service_appointments (
  id uuid primary key default gen_random_uuid(),
  service_request_id uuid not null references services.service_requests(id) on delete restrict,
  provider_id uuid not null references services.providers(id) on delete restrict,
  requester_profile_id uuid not null references users.profiles(id) on delete restrict,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  delivery_mode text not null check (delivery_mode in ('remote','in_person','hybrid')),
  location_id uuid references core.locations(id) on delete set null,
  meeting_details text,
  status text not null default 'confirmed' check (status in ('confirmed','completed','cancelled','no_show')),
  created_by_profile_id uuid not null references users.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint service_appointment_time_check check (ends_at > starts_at)
);

create unique index if not exists service_appointments_one_open_per_request
  on services.service_appointments(service_request_id) where status='confirmed';
create index if not exists service_requests_requester_idx on services.service_requests(requester_profile_id,status,created_at desc);
create index if not exists service_requests_provider_idx on services.service_requests(provider_id,status,created_at desc);
create index if not exists service_appointments_provider_time_idx on services.service_appointments(provider_id,starts_at,status);
create index if not exists service_appointments_requester_time_idx on services.service_appointments(requester_profile_id,starts_at,status);

create table if not exists services.service_request_events (
  id uuid primary key default gen_random_uuid(),
  service_request_id uuid not null references services.service_requests(id) on delete restrict,
  actor_profile_id uuid references users.profiles(id) on delete set null,
  event_type text not null,
  previous_status text,
  new_status text,
  message text,
  event_data jsonb not null default '{}'::jsonb check (jsonb_typeof(event_data)='object'),
  created_at timestamptz not null default now()
);

alter table services.service_requests enable row level security;
alter table services.service_appointments enable row level security;
alter table services.service_request_events enable row level security;

drop policy if exists service_requests_participant_read on services.service_requests;
create policy service_requests_participant_read on services.service_requests for select to authenticated
using (
 requester_profile_id=core.current_profile_id()
 or exists (select 1 from services.providers sp
  join core.entity_members em on em.entity_id=sp.entity_id
  join users.profiles p on p.id=em.profile_id
  where sp.id=service_requests.provider_id and p.auth_user_id=auth.uid()
   and em.is_active=true and em.membership_status='active' and em.can_manage=true)
);

drop policy if exists service_appointments_participant_read on services.service_appointments;
create policy service_appointments_participant_read on services.service_appointments for select to authenticated
using (
 requester_profile_id=core.current_profile_id()
 or exists (select 1 from services.providers sp
  join core.entity_members em on em.entity_id=sp.entity_id
  join users.profiles p on p.id=em.profile_id
  where sp.id=service_appointments.provider_id and p.auth_user_id=auth.uid()
   and em.is_active=true and em.membership_status='active' and em.can_manage=true)
);

drop policy if exists service_request_events_participant_read on services.service_request_events;
create policy service_request_events_participant_read on services.service_request_events for select to authenticated
using (exists (select 1 from services.service_requests r
 where r.id=service_request_events.service_request_id
 and (r.requester_profile_id=core.current_profile_id()
  or exists (select 1 from services.providers sp
   join core.entity_members em on em.entity_id=sp.entity_id
   join users.profiles p on p.id=em.profile_id
   where sp.id=r.provider_id and p.auth_user_id=auth.uid()
    and em.is_active=true and em.membership_status='active' and em.can_manage=true)))
);

revoke all on services.service_requests,services.service_appointments,services.service_request_events from public,anon,authenticated;
grant select on services.service_requests,services.service_appointments,services.service_request_events to authenticated;

create or replace function services.create_service_request(
 p_listing_id uuid,p_message text,p_requester_entity_id uuid default null,
 p_location_id uuid default null,p_preferred_start_at timestamptz default null,
 p_preferred_end_at timestamptz default null
)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_profile uuid; v_provider uuid; v_provider_entity uuid; v_request uuid;
begin
 v_profile:=core.current_profile_id();
 if v_profile is null then raise exception 'Authentication required' using errcode='42501'; end if;
 if p_message is null or length(btrim(p_message))<5 or length(p_message)>5000 then
  raise exception 'Request message must contain 5 to 5000 characters' using errcode='23514';
 end if;
 if (p_preferred_start_at is null) <> (p_preferred_end_at is null)
  or (p_preferred_start_at is not null and (p_preferred_start_at<=now() or p_preferred_end_at<=p_preferred_start_at)) then
  raise exception 'Preferred time window is invalid' using errcode='23514';
 end if;
 select l.service_provider_id,sp.entity_id into v_provider,v_provider_entity
 from marketplace.listings l join services.providers sp on sp.id=l.service_provider_id
 where l.id=p_listing_id and l.listing_type='service' and l.status='active' and l.deleted_at is null
  and sp.lifecycle_status='active' and sp.verification_status='verified'
 for share of l,sp;
 if v_provider is null then raise exception 'Service listing is unavailable' using errcode='P0002'; end if;
 if p_requester_entity_id is not null then
  if p_requester_entity_id=v_provider_entity or not exists (
   select 1 from core.entity_members em where em.entity_id=p_requester_entity_id
    and em.profile_id=v_profile and em.is_active=true and em.membership_status='active'
  ) then raise exception 'Requester Entity is not available to this account' using errcode='42501'; end if;
 end if;
 insert into services.service_requests(listing_id,provider_id,requester_profile_id,requester_entity_id,
  request_message,location_id,preferred_start_at,preferred_end_at)
 values(p_listing_id,v_provider,v_profile,p_requester_entity_id,btrim(p_message),p_location_id,
  p_preferred_start_at,p_preferred_end_at) returning id into v_request;
 insert into services.service_request_events(service_request_id,actor_profile_id,event_type,new_status,message)
 values(v_request,v_profile,'request_submitted','submitted',btrim(p_message));
 return v_request;
end;
$$;

create or replace function services.respond_to_service_request(
 p_request_id uuid,p_action text,p_message text default null,
 p_proposed_start_at timestamptz default null,p_proposed_end_at timestamptz default null,
 p_offered_price numeric default null
)
returns void language plpgsql security definer set search_path=''
as $$
declare v_request services.service_requests%rowtype; v_entity uuid; v_next text;
begin
 select r.* into v_request from services.service_requests r where r.id=p_request_id for update;
 if not found then raise exception 'Service request not found' using errcode='P0002'; end if;
 select entity_id into v_entity from services.providers where id=v_request.provider_id;
 if not exists (select 1 from core.entity_members em join users.profiles p on p.id=em.profile_id
  where em.entity_id=v_entity and p.auth_user_id=auth.uid() and em.is_active=true
   and em.membership_status='active' and em.can_manage=true) then
  raise exception 'Provider management access required' using errcode='42501';
 end if;
 if v_request.status not in ('submitted','information_requested') then
  raise exception 'This request can no longer be responded to' using errcode='55000';
 end if;
 if p_action not in ('request_information','propose','accept','decline') then
  raise exception 'Unsupported response action' using errcode='22023';
 end if;
 if p_offered_price is not null and p_offered_price<0 then
  raise exception 'Offered price cannot be negative' using errcode='23514';
 end if;
 if p_action='propose' and (p_proposed_start_at is null or p_proposed_end_at is null
  or p_proposed_start_at<=now() or p_proposed_end_at<=p_proposed_start_at) then
  raise exception 'A valid future time window is required for a proposal' using errcode='23514';
 end if;
 v_next:=case p_action when 'request_information' then 'information_requested'
  when 'propose' then 'proposed' when 'accept' then 'accepted' when 'decline' then 'declined' end;
 update services.service_requests set status=v_next,
  provider_message=nullif(btrim(coalesce(p_message,'')),''),
  proposed_start_at=case when p_action='propose' then p_proposed_start_at else proposed_start_at end,
  proposed_end_at=case when p_action='propose' then p_proposed_end_at else proposed_end_at end,
  offered_price=coalesce(p_offered_price,offered_price),updated_at=now()
 where id=p_request_id;
 insert into services.service_request_events(service_request_id,actor_profile_id,event_type,previous_status,new_status,message,event_data)
 values(p_request_id,core.current_profile_id(),'provider_'||p_action,v_request.status,v_next,p_message,
  jsonb_strip_nulls(jsonb_build_object('offered_price',p_offered_price,'proposed_start_at',p_proposed_start_at,'proposed_end_at',p_proposed_end_at)));
end;
$$;

create or replace function services.confirm_service_request(
 p_request_id uuid,p_starts_at timestamptz,p_ends_at timestamptz,
 p_agreed_price numeric default null,p_location_id uuid default null
)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_request services.service_requests%rowtype; v_listing marketplace.listings%rowtype;
 v_appointment uuid; v_price numeric(14,2);
begin
 select * into v_request from services.service_requests where id=p_request_id for update;
 if not found then raise exception 'Service request not found' using errcode='P0002'; end if;
 if v_request.requester_profile_id<>core.current_profile_id() then
  raise exception 'Only the requester can confirm this appointment' using errcode='42501';
 end if;
 if v_request.status not in ('accepted','proposed') then
  raise exception 'Request is not ready for appointment confirmation' using errcode='55000';
 end if;
 if p_starts_at is null or p_ends_at is null or p_starts_at<=now() or p_ends_at<=p_starts_at then
  raise exception 'Appointment must have a valid future time window' using errcode='23514';
 end if;
 select * into v_listing from marketplace.listings where id=v_request.listing_id;
 v_price:=coalesce(v_request.offered_price,
  case when v_listing.service_pricing_model in ('fixed','hourly') then v_listing.price_per_unit
   when v_listing.service_pricing_model='free' then 0 end);
 if v_price is null or v_price<0 then
  raise exception 'The provider must agree a price before appointment confirmation' using errcode='23514';
 end if;
 if p_agreed_price is not null and p_agreed_price is distinct from v_price then
  raise exception 'The requester cannot change the provider-confirmed price' using errcode='42501';
 end if;
 if v_listing.service_funding_type<>'commercial' and v_price<>0 then
  raise exception 'Sponsored or programme-supported services cannot charge the requester' using errcode='23514';
 end if;
 insert into services.service_appointments(service_request_id,provider_id,requester_profile_id,
  starts_at,ends_at,delivery_mode,location_id,status,created_by_profile_id)
 values(p_request_id,v_request.provider_id,v_request.requester_profile_id,p_starts_at,p_ends_at,
  v_listing.service_delivery_mode,coalesce(p_location_id,v_request.location_id),'confirmed',core.current_profile_id())
 returning id into v_appointment;
 update services.service_requests set status='scheduled',agreed_price=v_price,updated_at=now() where id=p_request_id;
 insert into services.service_request_events(service_request_id,actor_profile_id,event_type,previous_status,new_status,event_data)
 values(p_request_id,core.current_profile_id(),'appointment_confirmed',v_request.status,'scheduled',
  jsonb_build_object('appointment_id',v_appointment,'agreed_price',v_price,'currency',v_request.currency));
 return v_appointment;
end;
$$;

create or replace function services.withdraw_service_request(p_request_id uuid,p_reason text default null)
returns void language plpgsql security definer set search_path=''
as $$
declare v_request services.service_requests%rowtype;
begin
 select * into v_request from services.service_requests where id=p_request_id for update;
 if not found then raise exception 'Service request not found' using errcode='P0002'; end if;
 if v_request.requester_profile_id<>core.current_profile_id() then
  raise exception 'Only the requester can withdraw this request' using errcode='42501';
 end if;
 if v_request.status not in ('submitted','information_requested','proposed','accepted') then
  raise exception 'This request can no longer be withdrawn' using errcode='55000';
 end if;
 update services.service_requests set status='withdrawn',updated_at=now() where id=p_request_id;
 insert into services.service_request_events(service_request_id,actor_profile_id,event_type,previous_status,new_status,message)
 values(p_request_id,core.current_profile_id(),'request_withdrawn',v_request.status,'withdrawn',p_reason);
end;
$$;

create or replace function services.complete_service_request(p_request_id uuid)
returns void language plpgsql security definer set search_path=''
as $$
declare v_request services.service_requests%rowtype; v_entity uuid;
begin
 select * into v_request from services.service_requests where id=p_request_id for update;
 if not found then raise exception 'Service request not found' using errcode='P0002'; end if;
 select entity_id into v_entity from services.providers where id=v_request.provider_id;
 if not exists (select 1 from core.entity_members em join users.profiles p on p.id=em.profile_id
  where em.entity_id=v_entity and p.auth_user_id=auth.uid() and em.is_active=true
   and em.membership_status='active' and em.can_manage=true) then
  raise exception 'Provider management access required' using errcode='42501';
 end if;
 if v_request.status<>'scheduled' then
  raise exception 'Only scheduled services can be marked completed' using errcode='55000';
 end if;
 update services.service_requests set status='completed',updated_at=now() where id=p_request_id;
 update services.service_appointments set status='completed',updated_at=now()
 where service_request_id=p_request_id and status='confirmed';
 insert into services.service_request_events(service_request_id,actor_profile_id,event_type,previous_status,new_status)
 values(p_request_id,core.current_profile_id(),'service_completed','scheduled','completed');
end;
$$;

revoke all on function services.create_service_request(uuid,text,uuid,uuid,timestamptz,timestamptz) from public,anon;
revoke all on function services.respond_to_service_request(uuid,text,text,timestamptz,timestamptz,numeric) from public,anon;
revoke all on function services.confirm_service_request(uuid,timestamptz,timestamptz,numeric,uuid) from public,anon;
revoke all on function services.withdraw_service_request(uuid,text) from public,anon;
revoke all on function services.complete_service_request(uuid) from public,anon;
grant execute on function services.create_service_request(uuid,text,uuid,uuid,timestamptz,timestamptz) to authenticated;
grant execute on function services.respond_to_service_request(uuid,text,text,timestamptz,timestamptz,numeric) to authenticated;
grant execute on function services.confirm_service_request(uuid,timestamptz,timestamptz,numeric,uuid) to authenticated;
grant execute on function services.withdraw_service_request(uuid,text) to authenticated;
grant execute on function services.complete_service_request(uuid) to authenticated;

commit;
