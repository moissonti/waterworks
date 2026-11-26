-- =============================================================
-- WaterWorks · Migration 0001 · Identity, shops, addresses, settings
-- Ordering, slots and runs come in later migrations.
-- =============================================================

-- PostGIS gives us geography points and "distance from me" queries.
create extension if not exists postgis with schema extensions;

-- -------------------------------------------------------------
-- Enums
-- -------------------------------------------------------------
create type public.user_role as enum ('buyer', 'shop_owner', 'driver', 'admin');
create type public.shop_status as enum ('open', 'closed', 'out_of_stock', 'no_power');
create type public.fulfilment_mode as enum ('deposit_swap', 'collect_refill');

-- -------------------------------------------------------------
-- Profiles: one row per auth user (like AspNetUsers + role)
-- -------------------------------------------------------------
create table public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  role        public.user_role not null default 'buyer',
  full_name   text,
  phone       text,
  onboarded   boolean not null default false,
  created_at  timestamptz not null default now()
);

-- Create a profile automatically when someone signs up.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, phone)
  values (new.id, new.phone);
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Who am I? Used inside RLS policies.
-- security definer so it can read profiles without recursing into RLS.
create function public.my_role()
returns public.user_role
language sql
stable
security definer
set search_path = public
as $$
  select role from public.profiles where id = auth.uid();
$$;

-- -------------------------------------------------------------
-- Shops
-- -------------------------------------------------------------
create table public.shops (
  id                uuid primary key default gen_random_uuid(),
  owner_id          uuid references public.profiles (id) on delete set null, -- null = listed by us, not yet claimed
  name              text not null check (char_length(name) between 2 and 80),
  phone             text,
  address_text      text,
  location          extensions.geography (point, 4326) not null,
  status            public.shop_status not null default 'closed',
  price_per_litre   numeric(6, 2) not null default 1.00 check (price_per_litre > 0),
  daily_capacity_l  integer not null default 1000 check (daily_capacity_l >= 0),
  fulfilment_mode   public.fulfilment_mode not null default 'deposit_swap',
  verified_at       timestamptz,   -- set by admin only (see verify_shop)
  created_at        timestamptz not null default now()
);

create index shops_location_idx on public.shops using gist (location);
create index shops_owner_idx on public.shops (owner_id);

-- Container sizes and deposits per shop (table-driven, not hard-coded).
create table public.container_types (
  id          uuid primary key default gen_random_uuid(),
  shop_id     uuid not null references public.shops (id) on delete cascade,
  size_l      integer not null check (size_l in (5, 10, 20, 25)),
  deposit_r   numeric(6, 2) not null default 0 check (deposit_r >= 0),
  unique (shop_id, size_l)
);

-- -------------------------------------------------------------
-- Buyer addresses (GPS pin + landmark, for township addressing)
-- -------------------------------------------------------------
create table public.addresses (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  label       text not null default 'Home',
  location    extensions.geography (point, 4326) not null,
  plus_code   text,
  landmark    text,
  is_default  boolean not null default false,
  created_at  timestamptz not null default now()
);

create index addresses_user_idx on public.addresses (user_id);

-- -------------------------------------------------------------
-- Zones (delivery areas) and app settings
-- -------------------------------------------------------------
create table public.zones (
  id     uuid primary key default gen_random_uuid(),
  name   text not null unique,
  area   extensions.geography (polygon, 4326)
);

-- Business rules the research will tune: fees, commission, minimums.
create table public.app_settings (
  key         text primary key,
  value       jsonb not null,
  updated_at  timestamptz not null default now()
);

insert into public.app_settings (key, value) values
  ('min_order_litres',   '20'),
  ('delivery_fee_r',     '20'),
  ('small_order_fee_r',  '8'),
  ('commission_pct',     '10'),
  ('search_radius_m',    '10000');

-- =============================================================
-- Row-level security: the database enforces who sees what.
-- =============================================================
alter table public.profiles        enable row level security;
alter table public.shops           enable row level security;
alter table public.container_types enable row level security;
alter table public.addresses       enable row level security;
alter table public.zones           enable row level security;
alter table public.app_settings    enable row level security;

-- Profiles: see and edit your own; admins see all.
create policy "profiles: read own or admin" on public.profiles
  for select to authenticated
  using (id = auth.uid() or public.my_role() = 'admin');

create policy "profiles: update own" on public.profiles
  for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

-- Users may NOT change their own role or onboarded flag directly.
revoke update on public.profiles from authenticated, anon;
grant update (full_name, phone) on public.profiles to authenticated;

-- Shops: verified shops are visible to everyone signed in;
-- owners see their own (even unverified); admins see all.
create policy "shops: read" on public.shops
  for select to authenticated
  using (
    verified_at is not null
    or owner_id = auth.uid()
    or public.my_role() = 'admin'
  );

create policy "shops: owner creates" on public.shops
  for insert to authenticated
  with check (owner_id = auth.uid() and public.my_role() = 'shop_owner');

create policy "shops: owner or admin updates" on public.shops
  for update to authenticated
  using (owner_id = auth.uid() or public.my_role() = 'admin')
  with check (owner_id = auth.uid() or public.my_role() = 'admin');

-- Owners can't verify themselves.
revoke update on public.shops from authenticated, anon;
grant update (name, phone, address_text, location, status, price_per_litre,
              daily_capacity_l, fulfilment_mode)
  on public.shops to authenticated;

-- Container types follow their shop.
create policy "containers: read" on public.container_types
  for select to authenticated
  using (exists (select 1 from public.shops s where s.id = shop_id));

create policy "containers: owner manages" on public.container_types
  for all to authenticated
  using (exists (select 1 from public.shops s where s.id = shop_id and s.owner_id = auth.uid()))
  with check (exists (select 1 from public.shops s where s.id = shop_id and s.owner_id = auth.uid()));

-- Addresses: strictly your own.
create policy "addresses: own" on public.addresses
  for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Zones and settings: everyone signed in reads; only admins write.
create policy "zones: read" on public.zones
  for select to authenticated using (true);
create policy "zones: admin writes" on public.zones
  for all to authenticated
  using (public.my_role() = 'admin') with check (public.my_role() = 'admin');

create policy "settings: read" on public.app_settings
  for select to authenticated using (true);
create policy "settings: admin writes" on public.app_settings
  for all to authenticated
  using (public.my_role() = 'admin') with check (public.my_role() = 'admin');

-- Nothing for signed-out visitors.
revoke all on public.profiles, public.shops, public.container_types,
              public.addresses, public.zones, public.app_settings from anon;

-- =============================================================
-- RPC functions (called from repositories via supabase.rpc)
-- =============================================================

-- Onboarding: pick a role once. Admin can never be self-assigned.
create function public.complete_onboarding(p_role public.user_role, p_full_name text)
returns public.profiles
language plpgsql
security definer
set search_path = public
as $$
declare
  result public.profiles;
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  if p_role = 'admin' then
    raise exception 'Admin role cannot be self-assigned';
  end if;

  update public.profiles
     set role = p_role,
         full_name = p_full_name,
         onboarded = true
   where id = auth.uid()
     and onboarded = false
  returning * into result;

  if result.id is null then
    raise exception 'Profile already onboarded';
  end if;
  return result;
end;
$$;

-- Admin verifies a shop (shows it to buyers).
create function public.verify_shop(p_shop_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if public.my_role() is distinct from 'admin' then
    raise exception 'Only admins can verify shops';
  end if;
  update public.shops set verified_at = now() where id = p_shop_id;
end;
$$;

-- Nearest shops to a point. security invoker = RLS still applies.
create function public.nearest_shops(p_lat double precision, p_lng double precision, p_radius_m integer default 10000)
returns table (
  id               uuid,
  name             text,
  address_text     text,
  status           public.shop_status,
  price_per_litre  numeric,
  fulfilment_mode  public.fulfilment_mode,
  lat              double precision,
  lng              double precision,
  distance_m       double precision
)
language sql
stable
security invoker
set search_path = public, extensions
as $$
  with me as (
    select st_setsrid(st_makepoint(p_lng, p_lat), 4326)::geography as point
  )
  select s.id, s.name, s.address_text, s.status, s.price_per_litre, s.fulfilment_mode,
         st_y(s.location::geometry) as lat,
         st_x(s.location::geometry) as lng,
         st_distance(s.location, me.point) as distance_m
    from public.shops s, me
   where st_dwithin(s.location, me.point, p_radius_m)
   order by distance_m
   limit 50;
$$;

revoke execute on function public.complete_onboarding(public.user_role, text) from public, anon;
revoke execute on function public.verify_shop(uuid) from public, anon;
revoke execute on function public.nearest_shops(double precision, double precision, integer) from public, anon;
grant execute on function public.complete_onboarding(public.user_role, text) to authenticated;
grant execute on function public.verify_shop(uuid) to authenticated;
grant execute on function public.nearest_shops(double precision, double precision, integer) to authenticated;