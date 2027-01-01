-- Vunio Marketplace: extend the existing listing source for service offers.
-- Product listings remain the default and preserve their existing stock/variant model.
-- Extension Services and Marketplace will read the same marketplace.listings rows.

begin;

alter table marketplace.listings
  add column if not exists listing_type text not null default 'product',
  add column if not exists service_provider_id uuid references services.providers(id) on delete restrict,
  add column if not exists service_category_id uuid references core.categories(id) on delete restrict,
  add column if not exists service_item_id uuid references core.items(id) on delete restrict,
  add column if not exists service_pricing_model text,
  add column if not exists service_funding_type text,
  add column if not exists service_delivery_mode text,
  add column if not exists service_duration_minutes integer;

alter table marketplace.listings alter column variant_id drop not null;

alter table marketplace.listings
  drop constraint if exists listings_quantity_source_consistency,
  add constraint listings_quantity_source_consistency check (
    (listing_type='product' and (
      (stock_id is not null and quantity_offered is null) or
      (stock_id is null and quantity_offered is not null)
    ))
    or
    (listing_type='service' and stock_id is null and quantity_offered is null and unit_id is null)
  ),
  add constraint listings_type_check check (listing_type in ('product','service')),
  add constraint listings_service_shape_check check (
    (listing_type='product'
      and variant_id is not null
      and service_provider_id is null
      and service_category_id is null
      and service_item_id is null
      and service_pricing_model is null
      and service_funding_type is null
      and service_delivery_mode is null
      and service_duration_minutes is null)
    or
    (listing_type='service'
      and variant_id is null
      and stock_id is null
      and quantity_offered is null
      and unit_id is null
      and service_provider_id is not null
      and service_category_id is not null
      and service_pricing_model in ('fixed','hourly','quote','free')
      and service_funding_type in ('commercial','public_free','sponsored','programme_supported','community_supported')
      and service_delivery_mode in ('remote','in_person','hybrid')
      and (service_duration_minutes is null or service_duration_minutes between 5 and 10080)
      and ((service_funding_type='commercial' and (
        (service_pricing_model in ('fixed','hourly') and price_per_unit > 0)
        or (service_pricing_model in ('quote','free') and price_per_unit=0)
      )) or (service_funding_type<>'commercial' and service_pricing_model='free' and price_per_unit=0))
    )
  );

create index if not exists listings_service_discovery_idx
  on marketplace.listings(listing_type,service_category_id,service_item_id,status)
  where listing_type='service';
create index if not exists listings_service_provider_idx
  on marketplace.listings(service_provider_id,status)
  where listing_type='service';

create or replace function marketplace.validate_service_listing()
returns trigger language plpgsql security definer
set search_path = pg_catalog, marketplace, services, core
as $$
declare
  v_provider services.providers%rowtype;
  v_category_domain text;
  v_item_category uuid;
begin
  if new.listing_type <> 'service' then return new; end if;

  select * into v_provider from services.providers where id=new.service_provider_id;
  if not found or v_provider.entity_id is distinct from new.entity_id then
    raise exception 'Service listing provider must belong to the listing Entity' using errcode='23514';
  end if;

  select d.name into v_category_domain
  from core.categories c join core.domains d on d.id=c.domain_id
  where c.id=new.service_category_id and c.is_active=true;
  if v_category_domain is distinct from 'services' then
    raise exception 'Service listing category must be active in the canonical services taxonomy' using errcode='23514';
  end if;

  if new.service_item_id is not null then
    select category_id into v_item_category from core.items
    where id=new.service_item_id and is_active=true;
    if v_item_category is distinct from new.service_category_id then
      raise exception 'Service item must be active and belong to the selected service category' using errcode='23514';
    end if;
  end if;

  if new.status='active' and (
    v_provider.lifecycle_status is distinct from 'active'
    or v_provider.verification_status is distinct from 'verified'
  ) then
    raise exception 'Only active, verified providers can publish service listings' using errcode='42501';
  end if;
  return new;
end;
$$;

drop trigger if exists validate_service_listing on marketplace.listings;
create trigger validate_service_listing
before insert or update of listing_type,entity_id,service_provider_id,service_category_id,service_item_id,status
on marketplace.listings for each row execute function marketplace.validate_service_listing();

drop policy if exists "Authenticated users can view active listings" on marketplace.listings;
create policy "Authenticated users can view active listings" on marketplace.listings
for select to authenticated
using (
  (
    marketplace.is_public_listing_active(status,entity_id)
    and (
      listing_type='product'
      or exists (select 1 from services.providers sp where sp.id=service_provider_id
        and sp.lifecycle_status='active' and sp.verification_status='verified')
    )
  )
  or marketplace.validate_listing_stock_ownership(entity_id,stock_id)
);

drop policy if exists listings_public_active_read on marketplace.listings;
create policy listings_public_active_read on marketplace.listings
for select to anon,authenticated
using (
  (
    marketplace.is_public_listing_active(status,entity_id)
    and (
      listing_type='product'
      or exists (select 1 from services.providers sp where sp.id=service_provider_id
        and sp.lifecycle_status='active' and sp.verification_status='verified')
    )
  )
  or (auth.role()='authenticated' and commerce.can_access_stock(entity_id))
);

revoke all on function marketplace.validate_service_listing() from public,anon,authenticated;

commit;
