-- Vunio Universal Services: Entity-backed provider registry.
-- Applied to production project erbxiqdfjmqnoeyjupru on 2027-01-02.
-- Existing services.services legacy table is intentionally retained and not repurposed.

begin;

create table if not exists services.providers (
  id uuid primary key default gen_random_uuid(),
  entity_id uuid not null unique references core.entities(id) on delete restrict,
  provider_kind text not null check (provider_kind in ('individual','organisation','institution')),
  display_name text not null check (length(btrim(display_name)) between 2 and 180),
  description text,
  public_email text,
  public_phone text,
  public_website text,
  verification_status text not null default 'pending'
    check (verification_status in ('pending','verified','rejected','expired')),
  lifecycle_status text not null default 'draft'
    check (lifecycle_status in ('draft','submitted','active','suspended','archived')),
  submitted_at timestamptz,
  verified_at timestamptz,
  verified_by_profile_id uuid references users.profiles(id) on delete set null,
  verification_note text,
  metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(metadata)='object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists services.provider_specialties (
  id uuid primary key default gen_random_uuid(),
  provider_id uuid not null references services.providers(id) on delete cascade,
  category_id uuid references core.categories(id) on delete restrict,
  item_id uuid references core.items(id) on delete restrict,
  is_primary boolean not null default false,
  created_at timestamptz not null default now(),
  constraint provider_specialty_one_taxon check (
    (category_id is not null and item_id is null) or
    (category_id is null and item_id is not null)
  ),
  constraint provider_specialty_unique_category unique(provider_id, category_id),
  constraint provider_specialty_unique_item unique(provider_id, item_id)
);

create table if not exists services.provider_credentials (
  id uuid primary key default gen_random_uuid(),
  provider_id uuid not null references services.providers(id) on delete cascade,
  credential_type text not null check (length(btrim(credential_type)) between 2 and 80),
  credential_name text not null check (length(btrim(credential_name)) between 2 and 180),
  issuing_authority text,
  credential_reference text,
  issued_on date,
  expires_on date,
  verification_status text not null default 'pending'
    check (verification_status in ('pending','verified','rejected','expired','revoked')),
  evidence_object_path text,
  verified_by_profile_id uuid references users.profiles(id) on delete set null,
  verified_at timestamptz,
  verification_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint provider_credential_expiry_check check (expires_on is null or issued_on is null or expires_on >= issued_on)
);

create table if not exists services.provider_affiliations (
  id uuid primary key default gen_random_uuid(),
  provider_id uuid not null references services.providers(id) on delete cascade,
  institution_entity_id uuid not null references core.entities(id) on delete restrict,
  affiliation_title text,
  starts_on date,
  ends_on date,
  status text not null default 'pending' check (status in ('pending','active','ended','rejected')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint provider_affiliation_dates check (ends_on is null or starts_on is null or ends_on >= starts_on),
  constraint provider_affiliation_unique unique(provider_id,institution_entity_id)
);

create table if not exists services.provider_locations (
  id uuid primary key default gen_random_uuid(),
  provider_id uuid not null references services.providers(id) on delete cascade,
  location_id uuid not null references core.locations(id) on delete restrict,
  coverage_type text not null default 'serves' check (coverage_type in ('based_at','serves','field_visit','remote')),
  created_at timestamptz not null default now(),
  constraint provider_location_unique unique(provider_id,location_id,coverage_type)
);

create table if not exists services.provider_capabilities (
  id uuid primary key default gen_random_uuid(),
  provider_id uuid not null references services.providers(id) on delete cascade,
  capability_code text not null check (capability_code ~ '^[a-z][a-z0-9_]{1,79}$'),
  display_name text not null check (length(btrim(display_name)) between 2 and 120),
  delivery_mode text not null default 'in_person' check (delivery_mode in ('remote','in_person','hybrid')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint provider_capability_unique unique(provider_id,capability_code)
);

create table if not exists services.provider_verification_events (
  id uuid primary key default gen_random_uuid(),
  provider_id uuid not null references services.providers(id) on delete restrict,
  actor_profile_id uuid references users.profiles(id) on delete set null,
  event_type text not null,
  old_status text,
  new_status text,
  note text,
  created_at timestamptz not null default now()
);

create index if not exists providers_public_discovery_idx on services.providers(lifecycle_status,verification_status,provider_kind);
create index if not exists provider_specialties_category_idx on services.provider_specialties(category_id) where category_id is not null;
create index if not exists provider_specialties_item_idx on services.provider_specialties(item_id) where item_id is not null;
create index if not exists provider_credentials_provider_idx on services.provider_credentials(provider_id,verification_status);
create index if not exists provider_affiliations_institution_idx on services.provider_affiliations(institution_entity_id,status);
create index if not exists provider_locations_location_idx on services.provider_locations(location_id);
create index if not exists provider_capabilities_code_idx on services.provider_capabilities(capability_code) where is_active;

alter table services.providers enable row level security;
alter table services.provider_specialties enable row level security;
alter table services.provider_credentials enable row level security;
alter table services.provider_affiliations enable row level security;
alter table services.provider_locations enable row level security;
alter table services.provider_capabilities enable row level security;
alter table services.provider_verification_events enable row level security;

drop policy if exists providers_public_read on services.providers;
create policy providers_public_read on services.providers for select to anon,authenticated
using (lifecycle_status='active' and verification_status='verified');
drop policy if exists providers_entity_manage on services.providers;
create policy providers_entity_manage on services.providers for all to authenticated
using (exists (select 1 from core.entity_members em join users.profiles p on p.id=em.profile_id
 where em.entity_id=providers.entity_id and p.auth_user_id=auth.uid()
 and em.is_active=true and em.membership_status='active' and em.can_manage=true))
with check (exists (select 1 from core.entity_members em join users.profiles p on p.id=em.profile_id
 where em.entity_id=providers.entity_id and p.auth_user_id=auth.uid()
 and em.is_active=true and em.membership_status='active' and em.can_manage=true));

drop policy if exists provider_specialties_public_read on services.provider_specialties;
create policy provider_specialties_public_read on services.provider_specialties for select to anon,authenticated
using (exists (select 1 from services.providers p where p.id=provider_specialties.provider_id
 and p.lifecycle_status='active' and p.verification_status='verified'));
drop policy if exists provider_specialties_entity_manage on services.provider_specialties;
create policy provider_specialties_entity_manage on services.provider_specialties for all to authenticated
using (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id
 join users.profiles u on u.id=em.profile_id where p.id=provider_specialties.provider_id
 and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true))
with check (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id
 join users.profiles u on u.id=em.profile_id where p.id=provider_specialties.provider_id
 and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true));

drop policy if exists provider_credentials_entity_read on services.provider_credentials;
create policy provider_credentials_entity_read on services.provider_credentials for select to authenticated
using (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id
 join users.profiles u on u.id=em.profile_id where p.id=provider_credentials.provider_id
 and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true)
 or core.has_permission('services.verify_providers'));
drop policy if exists provider_credentials_entity_insert on services.provider_credentials;
create policy provider_credentials_entity_insert on services.provider_credentials for insert to authenticated
with check (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id
 join users.profiles u on u.id=em.profile_id where p.id=provider_credentials.provider_id
 and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true));
drop policy if exists provider_credentials_entity_update on services.provider_credentials;
create policy provider_credentials_entity_update on services.provider_credentials for update to authenticated
using (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id
 join users.profiles u on u.id=em.profile_id where p.id=provider_credentials.provider_id
 and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true))
with check (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id
 join users.profiles u on u.id=em.profile_id where p.id=provider_credentials.provider_id
 and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true));

drop policy if exists provider_affiliations_public_read on services.provider_affiliations;
create policy provider_affiliations_public_read on services.provider_affiliations for select to anon,authenticated
using (status='active' and exists (select 1 from services.providers p where p.id=provider_affiliations.provider_id and p.lifecycle_status='active' and p.verification_status='verified'));
drop policy if exists provider_affiliations_entity_manage on services.provider_affiliations;
create policy provider_affiliations_entity_manage on services.provider_affiliations for all to authenticated
using (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id join users.profiles u on u.id=em.profile_id
 where p.id=provider_affiliations.provider_id and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true))
with check (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id join users.profiles u on u.id=em.profile_id
 where p.id=provider_affiliations.provider_id and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true));

drop policy if exists provider_locations_public_read on services.provider_locations;
create policy provider_locations_public_read on services.provider_locations for select to anon,authenticated
using (exists (select 1 from services.providers p where p.id=provider_locations.provider_id and p.lifecycle_status='active' and p.verification_status='verified'));
drop policy if exists provider_locations_entity_manage on services.provider_locations;
create policy provider_locations_entity_manage on services.provider_locations for all to authenticated
using (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id join users.profiles u on u.id=em.profile_id
 where p.id=provider_locations.provider_id and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true))
with check (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id join users.profiles u on u.id=em.profile_id
 where p.id=provider_locations.provider_id and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true));

drop policy if exists provider_capabilities_public_read on services.provider_capabilities;
create policy provider_capabilities_public_read on services.provider_capabilities for select to anon,authenticated
using (is_active and exists (select 1 from services.providers p where p.id=provider_capabilities.provider_id and p.lifecycle_status='active' and p.verification_status='verified'));
drop policy if exists provider_capabilities_entity_manage on services.provider_capabilities;
create policy provider_capabilities_entity_manage on services.provider_capabilities for all to authenticated
using (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id join users.profiles u on u.id=em.profile_id
 where p.id=provider_capabilities.provider_id and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true))
with check (exists (select 1 from services.providers p join core.entity_members em on em.entity_id=p.entity_id join users.profiles u on u.id=em.profile_id
 where p.id=provider_capabilities.provider_id and u.auth_user_id=auth.uid() and em.is_active=true and em.membership_status='active' and em.can_manage=true));

drop policy if exists provider_events_verifier_read on services.provider_verification_events;
create policy provider_events_verifier_read on services.provider_verification_events for select to authenticated
using (core.has_permission('services.verify_providers'));

revoke all on services.providers,services.provider_specialties,services.provider_credentials,
 services.provider_affiliations,services.provider_locations,services.provider_capabilities,
 services.provider_verification_events from public,anon,authenticated;
grant select on services.providers,services.provider_specialties,services.provider_affiliations,
 services.provider_locations,services.provider_capabilities to anon,authenticated;
grant insert,update,delete on services.providers,services.provider_specialties,
 services.provider_affiliations,services.provider_locations,services.provider_capabilities to authenticated;
grant select,insert,update on services.provider_credentials to authenticated;
grant select on services.provider_verification_events to authenticated;

insert into core.permissions(code,description,module,scope_type)
values ('services.verify_providers','Verify or reject service providers and professional credentials',null,'global')
on conflict (code) do nothing;

create or replace function services.guard_provider_verification_changes()
returns trigger language plpgsql security definer
set search_path = pg_catalog, core, services
as $$
begin
  if tg_table_name='providers' then
    if tg_op='INSERT' then
      if (new.verification_status <> 'pending' or new.verified_at is not null
          or new.verified_by_profile_id is not null or new.verification_note is not null)
         and not core.has_permission('services.verify_providers') then
        raise exception 'Initial provider verification requires services.verify_providers permission' using errcode='42501';
      end if;
    elsif (new.verification_status is distinct from old.verification_status
        or new.verified_at is distinct from old.verified_at
        or new.verified_by_profile_id is distinct from old.verified_by_profile_id
        or new.verification_note is distinct from old.verification_note)
       and not core.has_permission('services.verify_providers') then
      raise exception 'Provider verification requires services.verify_providers permission' using errcode='42501';
    end if;
    if new.lifecycle_status='active' and new.verification_status <> 'verified' then
      raise exception 'A provider must be verified before activation' using errcode='23514';
    end if;
  else
    if tg_op='INSERT' then
      if (new.verification_status <> 'pending' or new.verified_by_profile_id is not null
          or new.verified_at is not null or new.verification_note is not null)
         and not core.has_permission('services.verify_providers') then
        raise exception 'Initial credential verification requires services.verify_providers permission' using errcode='42501';
      end if;
    elsif (new.verification_status is distinct from old.verification_status
        or new.verified_by_profile_id is distinct from old.verified_by_profile_id
        or new.verified_at is distinct from old.verified_at
        or new.verification_note is distinct from old.verification_note)
       and not core.has_permission('services.verify_providers') then
      raise exception 'Credential verification requires services.verify_providers permission' using errcode='42501';
    end if;
    if new.expires_on is not null and new.expires_on < current_date
       and new.verification_status='verified' then
      raise exception 'Expired credentials cannot remain verified' using errcode='23514';
    end if;
  end if;
  return new;
end;
$$;

create or replace function services.record_provider_verification_event()
returns trigger language plpgsql security definer
set search_path = pg_catalog, core, services
as $$
declare v_provider_id uuid; v_old text; v_new text; v_event text;
begin
  if tg_table_name='providers' then
    v_provider_id:=new.id; v_old:=old.verification_status; v_new:=new.verification_status;
    v_event:='provider_verification_status_changed';
  else
    v_provider_id:=new.provider_id; v_old:=old.verification_status; v_new:=new.verification_status;
    v_event:='credential_verification_status_changed';
  end if;
  if v_old is distinct from v_new then
    insert into services.provider_verification_events(provider_id,actor_profile_id,event_type,old_status,new_status,note)
    values(v_provider_id,core.current_profile_id(),v_event,v_old,v_new,new.verification_note);
  end if;
  return new;
end;
$$;

create or replace function services.touch_updated_at()
returns trigger language plpgsql set search_path=pg_catalog
as $$ begin new.updated_at:=now(); return new; end $$;

drop trigger if exists guard_provider_verification_changes on services.providers;
create trigger guard_provider_verification_changes before insert or update on services.providers
for each row execute function services.guard_provider_verification_changes();
drop trigger if exists guard_provider_credential_verification_changes on services.provider_credentials;
create trigger guard_provider_credential_verification_changes before insert or update on services.provider_credentials
for each row execute function services.guard_provider_verification_changes();
drop trigger if exists record_provider_verification_event on services.providers;
create trigger record_provider_verification_event after update on services.providers
for each row execute function services.record_provider_verification_event();
drop trigger if exists record_provider_credential_verification_event on services.provider_credentials;
create trigger record_provider_credential_verification_event after update on services.provider_credentials
for each row execute function services.record_provider_verification_event();
drop trigger if exists providers_touch_updated_at on services.providers;
create trigger providers_touch_updated_at before update on services.providers
for each row execute function services.touch_updated_at();
drop trigger if exists provider_credentials_touch_updated_at on services.provider_credentials;
create trigger provider_credentials_touch_updated_at before update on services.provider_credentials
for each row execute function services.touch_updated_at();
drop trigger if exists provider_affiliations_touch_updated_at on services.provider_affiliations;
create trigger provider_affiliations_touch_updated_at before update on services.provider_affiliations
for each row execute function services.touch_updated_at();

revoke all on function services.guard_provider_verification_changes() from public,anon,authenticated;
revoke all on function services.record_provider_verification_event() from public,anon,authenticated;
revoke all on function services.touch_updated_at() from public,anon,authenticated;

revoke select on services.providers from anon,authenticated;
grant select (id,entity_id,provider_kind,display_name,description,public_email,public_phone,public_website,
 verification_status,lifecycle_status,submitted_at,verified_at,created_at,updated_at)
on services.providers to anon,authenticated;

drop view if exists services.public_providers;
create view services.public_providers with (security_invoker=true) as
select id,provider_kind,display_name,description,public_email,public_phone,public_website,
 verification_status,lifecycle_status,verified_at,created_at,updated_at
from services.providers where lifecycle_status='active' and verification_status='verified';
revoke all on services.public_providers from public;
grant select on services.public_providers to anon,authenticated;

drop policy if exists provider_evidence_private_read on storage.objects;
create policy provider_evidence_private_read on storage.objects for select to authenticated
using (
 bucket_id='media'
 and name ~* '^documents/service_providers/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.][a-z0-9]{1,10}$'
 and (
  exists (select 1 from services.providers sp
   join core.entity_members em on em.entity_id=sp.entity_id
   join users.profiles p on p.id=em.profile_id
   where sp.id=(storage.foldername(objects.name))[3]::uuid
    and p.auth_user_id=auth.uid() and em.is_active=true
    and em.membership_status='active' and em.can_manage=true)
  or core.has_permission('services.verify_providers')
 )
);
drop policy if exists provider_evidence_private_upload on storage.objects;
create policy provider_evidence_private_upload on storage.objects for insert to authenticated
with check (
 bucket_id='media'
 and name ~* '^documents/service_providers/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.][a-z0-9]{1,10}$'
 and exists (select 1 from services.providers sp
  join core.entity_members em on em.entity_id=sp.entity_id
  join users.profiles p on p.id=em.profile_id
  where sp.id=(storage.foldername(objects.name))[3]::uuid
   and p.auth_user_id=auth.uid() and em.is_active=true
   and em.membership_status='active' and em.can_manage=true)
);

commit;
