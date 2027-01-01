-- Harden service request RPCs against inactive/deleted profiles.
-- Provider-side actions require an active authenticated profile and active manager membership.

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
 if v_profile is null or not exists (
  select 1 from users.profiles p where p.id=v_profile and p.auth_user_id=auth.uid()
   and p.is_active=true and p.account_status='active' and p.deleted_at is null
 ) then raise exception 'An active authenticated profile is required' using errcode='42501'; end if;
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
  where em.entity_id=v_entity and p.auth_user_id=auth.uid() and p.is_active=true
   and p.account_status='active' and p.deleted_at is null
   and em.is_active=true and em.membership_status='active' and em.can_manage=true) then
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

create or replace function services.complete_service_request(p_request_id uuid)
returns void language plpgsql security definer set search_path=''
as $$
declare v_request services.service_requests%rowtype; v_entity uuid;
begin
 select * into v_request from services.service_requests where id=p_request_id for update;
 if not found then raise exception 'Service request not found' using errcode='P0002'; end if;
 select entity_id into v_entity from services.providers where id=v_request.provider_id;
 if not exists (select 1 from core.entity_members em join users.profiles p on p.id=em.profile_id
  where em.entity_id=v_entity and p.auth_user_id=auth.uid() and p.is_active=true
   and p.account_status='active' and p.deleted_at is null
   and em.is_active=true and em.membership_status='active' and em.can_manage=true) then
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
revoke all on function services.complete_service_request(uuid) from public,anon;
grant execute on function services.create_service_request(uuid,text,uuid,uuid,timestamptz,timestamptz) to authenticated;
grant execute on function services.respond_to_service_request(uuid,text,text,timestamptz,timestamptz,numeric) to authenticated;
grant execute on function services.complete_service_request(uuid) to authenticated;
