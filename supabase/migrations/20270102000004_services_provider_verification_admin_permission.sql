-- Grant provider verification to the global Vunio Admin role only.
-- Provider Entity owners may submit credentials but cannot self-verify them.

insert into core.role_permissions(role_id,permission_id,is_active)
select r.id,p.id,true
from core.user_roles r
join core.permissions p on p.code='services.verify_providers'
where r.name='Admin' and r.type='administration' and r.is_active=true
and not exists (
  select 1 from core.role_permissions rp
  where rp.role_id=r.id and rp.permission_id=p.id
);
