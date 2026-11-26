-- =============================================================
-- WaterWorks · DEMO seed data
-- SAMPLE shops only, at approximate KuGompo / Mdantsane locations.
-- Replace with real shops (with their permission) before any demo.
-- st_makepoint takes LONGITUDE first, then LATITUDE.
-- =============================================================

insert into public.shops
  (name, address_text, location, status, price_per_litre, daily_capacity_l, fulfilment_mode, verified_at)
values
  ('Sample Water Shop - Southernwood', 'Southernwood (sample)', st_setsrid(st_makepoint(27.9030, -33.0010), 4326)::geography, 'open',         1.00, 2000, 'deposit_swap',   now()),
  ('Sample Water Shop - Quigney',      'Quigney (sample)',      st_setsrid(st_makepoint(27.9220, -33.0130), 4326)::geography, 'open',         1.00, 1500, 'deposit_swap',   now()),
  ('Sample Water Shop - Vincent',      'Vincent (sample)',      st_setsrid(st_makepoint(27.9020, -32.9900), 4326)::geography, 'out_of_stock', 1.20, 1200, 'collect_refill', now()),
  ('Sample Water Shop - Amalinda',     'Amalinda (sample)',     st_setsrid(st_makepoint(27.8730, -32.9990), 4326)::geography, 'open',         1.00, 1800, 'collect_refill', now()),
  ('Sample Water Shop - Beacon Bay',   'Beacon Bay (sample)',   st_setsrid(st_makepoint(27.9450, -32.9600), 4326)::geography, 'closed',       1.50, 1000, 'deposit_swap',   now()),
  ('Sample Water Shop - Mdantsane NU6','Mdantsane NU 6 (sample)', st_setsrid(st_makepoint(27.7400, -32.9450), 4326)::geography, 'open',       1.00, 2500, 'deposit_swap',   now()),
  ('Sample Water Shop - Unverified',   'Should NOT show to buyers', st_setsrid(st_makepoint(27.9100, -33.0050), 4326)::geography, 'open',     1.00, 1000, 'deposit_swap',   null);

-- Every sample shop offers 5 L, 10 L and 20 L containers.
insert into public.container_types (shop_id, size_l, deposit_r)
select s.id, c.size_l, c.deposit_r
  from public.shops s
 cross join (values (5, 30.00), (10, 40.00), (20, 60.00)) as c(size_l, deposit_r);

insert into public.zones (name) values ('Southernwood'), ('Mdantsane NU'), ('Beacon Bay');