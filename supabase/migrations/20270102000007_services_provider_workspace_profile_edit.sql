-- Vunio Services: permit Entity managers to edit only their provider profile fields.
-- Applied to production project erbxiqdfjmqnoeyjupru on 2027-01-02.
-- The security-invoker view retains the underlying providers RLS policy.

begin;
grant update (provider_kind,display_name,description)
on public.service_provider_workspace to authenticated;
commit;
