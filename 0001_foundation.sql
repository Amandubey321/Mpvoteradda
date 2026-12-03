-- MP VoterAdda foundation. Apply with: supabase db push
create extension if not exists pgcrypto;

create type public.app_role as enum ('owner','admin','analyst','viewer');
create type public.geo_level as enum ('state','division','district','lok_sabha','assembly','tehsil_block','local_body','ward','polling_station');
create type public.dataset_status as enum ('draft','validated','published','rejected');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  preferred_language text not null default 'en' check (preferred_language in ('en','hi')),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);

create table public.organisations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);
create table public.memberships (
  organisation_id uuid not null references public.organisations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.app_role not null default 'viewer',
  invited_by uuid references auth.users(id),
  joined_at timestamptz not null default now(),
  primary key (organisation_id,user_id)
);
create table public.invitations (
  id uuid primary key default gen_random_uuid(), organisation_id uuid not null references public.organisations(id) on delete cascade,
  email text not null, role public.app_role not null default 'viewer', token_hash text not null unique,
  expires_at timestamptz not null, accepted_at timestamptz, created_by uuid not null references auth.users(id), created_at timestamptz not null default now()
);

-- Global, official geography only. Names/codes must be loaded from an approved source.
create table public.geo_nodes (
  id uuid primary key default gen_random_uuid(), parent_id uuid references public.geo_nodes(id),
  level public.geo_level not null, code text, name_en text not null, name_hi text,
  source_name text not null, source_url text, source_record_id text,
  effective_from date, effective_to date, is_active boolean not null default true,
  imported_at timestamptz not null default now(), unique(level,source_name,source_record_id)
);
create index geo_nodes_parent_idx on public.geo_nodes(parent_id);
create index geo_nodes_level_idx on public.geo_nodes(level);

create table public.data_sources (
  id uuid primary key default gen_random_uuid(), name text not null, authority text not null,
  official_url text not null unique, description text, created_at timestamptz not null default now()
);
create table public.datasets (
  id uuid primary key default gen_random_uuid(), organisation_id uuid references public.organisations(id) on delete cascade,
  source_id uuid references public.data_sources(id), dataset_key text not null, title text not null,
  status public.dataset_status not null default 'draft', source_url text not null,
  source_published_at timestamptz, imported_at timestamptz not null default now(),
  last_verified_at timestamptz, version integer not null default 1, checksum text,
  row_count integer not null default 0, validation_summary jsonb not null default '{}'::jsonb,
  created_by uuid references auth.users(id), published_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
create index datasets_org_key_idx on public.datasets(organisation_id,dataset_key,version desc);

create table public.elections (
  id uuid primary key default gen_random_uuid(), organisation_id uuid references public.organisations(id) on delete cascade,
  geo_node_id uuid not null references public.geo_nodes(id), dataset_id uuid not null references public.datasets(id),
  election_type text not null check (election_type in ('lok_sabha','vidhan_sabha','local_body','other')),
  election_name text not null, election_date date, year integer, created_at timestamptz not null default now()
);
create table public.aggregate_results (
  id uuid primary key default gen_random_uuid(), organisation_id uuid references public.organisations(id) on delete cascade,
  election_id uuid not null references public.elections(id) on delete cascade,
  geo_node_id uuid not null references public.geo_nodes(id), dataset_id uuid not null references public.datasets(id),
  candidate_label text, party_label text, votes bigint check (votes is null or votes >= 0),
  electors bigint check (electors is null or electors >= 0), turnout_percent numeric(6,3) check (turnout_percent is null or turnout_percent between 0 and 100),
  valid_votes bigint check (valid_votes is null or valid_votes >= 0), rejected_votes bigint check (rejected_votes is null or rejected_votes >= 0),
  created_at timestamptz not null default now()
);
create index aggregate_results_scope_idx on public.aggregate_results(organisation_id,election_id,geo_node_id);

create table public.audit_logs (
  id uuid primary key default gen_random_uuid(), organisation_id uuid references public.organisations(id) on delete cascade,
  actor_id uuid references auth.users(id), action text not null, entity_type text not null, entity_id text,
  details jsonb not null default '{}'::jsonb, created_at timestamptz not null default now()
);

create or replace function public.create_organisation(org_name text, org_slug text)
returns uuid language plpgsql security definer set search_path = public
as $$ declare new_id uuid; begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  insert into public.organisations(name,slug,created_by) values(trim(org_name),lower(trim(org_slug)),auth.uid()) returning id into new_id;
  insert into public.memberships(organisation_id,user_id,role) values(new_id,auth.uid(),'owner');
  insert into public.audit_logs(organisation_id,actor_id,action,entity_type,entity_id,details) values(new_id,auth.uid(),'organisation.created','organisation',new_id::text,jsonb_build_object('name',trim(org_name)));
  return new_id;
end $$;
grant execute on function public.create_organisation(text,text) to authenticated;

create or replace function public.is_org_member(org_id uuid)
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from public.memberships m where m.organisation_id = org_id and m.user_id = auth.uid()) $$;
create or replace function public.has_org_role(org_id uuid, allowed public.app_role[])
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from public.memberships m where m.organisation_id = org_id and m.user_id = auth.uid() and m.role = any(allowed)) $$;
grant execute on function public.is_org_member(uuid) to authenticated;
grant execute on function public.has_org_role(uuid,public.app_role[]) to authenticated;

create or replace function public.bootstrap_profile()
returns trigger language plpgsql security definer set search_path = public
as $$ begin insert into public.profiles(id,full_name) values(new.id, coalesce(new.raw_user_meta_data->>'full_name','')) on conflict (id) do nothing; return new; end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.bootstrap_profile();

alter table public.profiles enable row level security;
alter table public.organisations enable row level security;
alter table public.memberships enable row level security;
alter table public.invitations enable row level security;
alter table public.geo_nodes enable row level security;
alter table public.data_sources enable row level security;
alter table public.datasets enable row level security;
alter table public.elections enable row level security;
alter table public.aggregate_results enable row level security;
alter table public.audit_logs enable row level security;

create policy "profile read self" on public.profiles for select to authenticated using (id = auth.uid());
create policy "profile update self" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
create policy "org read members" on public.organisations for select to authenticated using (public.is_org_member(id));
-- Organisation creation is performed through create_organisation() so owner membership is atomic.
create policy "org update admins" on public.organisations for update to authenticated using (public.has_org_role(id,array['owner','admin']::public.app_role[])) with check (public.has_org_role(id,array['owner','admin']::public.app_role[]));
create policy "membership read same org" on public.memberships for select to authenticated using (public.is_org_member(organisation_id));
create policy "membership admin manage" on public.memberships for all to authenticated using (public.has_org_role(organisation_id,array['owner','admin']::public.app_role[])) with check (public.has_org_role(organisation_id,array['owner','admin']::public.app_role[]));
create policy "invitation admin manage" on public.invitations for all to authenticated using (public.has_org_role(organisation_id,array['owner','admin']::public.app_role[])) with check (public.has_org_role(organisation_id,array['owner','admin']::public.app_role[]));
create policy "geography authenticated read" on public.geo_nodes for select to authenticated using (true);
create policy "data sources authenticated read" on public.data_sources for select to authenticated using (true);
create policy "datasets scoped read" on public.datasets for select to authenticated using (organisation_id is null or public.is_org_member(organisation_id));
create policy "datasets admin write" on public.datasets for all to authenticated using (organisation_id is not null and public.has_org_role(organisation_id,array['owner','admin']::public.app_role[])) with check (organisation_id is not null and public.has_org_role(organisation_id,array['owner','admin']::public.app_role[]));
create policy "elections scoped read" on public.elections for select to authenticated using (organisation_id is not null and public.is_org_member(organisation_id));
create policy "elections analyst write" on public.elections for all to authenticated using (organisation_id is not null and public.has_org_role(organisation_id,array['owner','admin','analyst']::public.app_role[])) with check (organisation_id is not null and public.has_org_role(organisation_id,array['owner','admin','analyst']::public.app_role[]));
create policy "results scoped read" on public.aggregate_results for select to authenticated using (organisation_id is not null and public.is_org_member(organisation_id));
create policy "results analyst write" on public.aggregate_results for all to authenticated using (organisation_id is not null and public.has_org_role(organisation_id,array['owner','admin','analyst']::public.app_role[])) with check (organisation_id is not null and public.has_org_role(organisation_id,array['owner','admin','analyst']::public.app_role[]));
create policy "audit read admins" on public.audit_logs for select to authenticated using (organisation_id is not null and public.has_org_role(organisation_id,array['owner','admin']::public.app_role[]));
create policy "audit insert members" on public.audit_logs for insert to authenticated with check (organisation_id is not null and public.is_org_member(organisation_id) and actor_id = auth.uid());

-- No direct client-side geography writes. Seed/import via trusted migration or server-side service role.
revoke insert, update, delete on public.geo_nodes from authenticated;
revoke insert, update, delete on public.data_sources from authenticated;

revoke insert on public.organisations from authenticated;
