-- Dream Space: private broker-to-client property sharing
-- Run once in Supabase SQL Editor after reviewing the existing schema.

create table if not exists public.ds_v2_property_shares (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.ds_v2_properties(id) on delete cascade,
  broker_id uuid not null default auth.uid() references public.ds_v2_profiles(id) on delete cascade,
  token text not null unique default replace(gen_random_uuid()::text, '-', ''),
  expires_at timestamptz not null default (now() + interval '30 days'),
  revoked_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists ds_v2_property_shares_property_broker_idx
  on public.ds_v2_property_shares(property_id, broker_id, created_at desc);
create index if not exists ds_v2_property_shares_token_idx
  on public.ds_v2_property_shares(token);

alter table public.ds_v2_property_shares enable row level security;

revoke all on public.ds_v2_property_shares from anon, authenticated;
grant select on public.ds_v2_property_shares to authenticated;
grant insert (property_id, expires_at) on public.ds_v2_property_shares to authenticated;
grant update (revoked_at) on public.ds_v2_property_shares to authenticated;

drop policy if exists "Brokers view own property shares" on public.ds_v2_property_shares;
create policy "Brokers view own property shares"
on public.ds_v2_property_shares for select to authenticated
using (
  broker_id = auth.uid()
  or exists (
    select 1 from public.ds_v2_profiles p
    where p.id = auth.uid() and p.active = true
      and p.role in ('super_admin','team_member')
  )
);

drop policy if exists "Assigned brokers create private property shares" on public.ds_v2_property_shares;
create policy "Assigned brokers create private property shares"
on public.ds_v2_property_shares for insert to authenticated
with check (
  broker_id = auth.uid()
  and exists (
    select 1 from public.ds_v2_profiles me
    where me.id = auth.uid() and me.active = true and me.role = 'broker'
  )
  and exists (
    select 1 from public.ds_v2_properties p
    where p.id = property_id
      and coalesce(p.inventory_category, '') <> 'public'
      and p.availability in ('available','under_offer')
      and (
        p.assigned_to = auth.uid()
        or exists (
          select 1 from public.ds_v2_property_brokers pb
          where pb.property_id = p.id and pb.broker_id = auth.uid()
        )
      )
  )
);

drop policy if exists "Brokers and admins revoke property shares" on public.ds_v2_property_shares;
create policy "Brokers and admins revoke property shares"
on public.ds_v2_property_shares for update to authenticated
using (
  broker_id = auth.uid()
  or exists (
    select 1 from public.ds_v2_profiles p
    where p.id = auth.uid() and p.active = true
      and p.role in ('super_admin','team_member')
  )
)
with check (
  broker_id = auth.uid()
  or exists (
    select 1 from public.ds_v2_profiles p
    where p.id = auth.uid() and p.active = true
      and p.role in ('super_admin','team_member')
  )
);

-- No anonymous table access is granted. Public visitors use the Edge Function,
-- which validates the random token and returns only approved property details.
