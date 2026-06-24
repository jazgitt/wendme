-- WendMe initial schema. Mirrors lib/features/*/domain/entities/.
-- Run this once in the Supabase SQL Editor (or via `supabase db push` if you
-- adopt the CLI later). Not yet executed against the live project.

create extension if not exists postgis;

-- ---------------------------------------------------------------------------
-- organizations
-- ---------------------------------------------------------------------------
create table organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  domain text not null unique,
  member_count integer not null default 0,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- members (id == auth.users.id; a member is created on first sign-in, see
-- handle_new_user() below — implements docs/specs.md §3 self-serve org
-- provisioning).
-- ---------------------------------------------------------------------------
create table members (
  id uuid primary key references auth.users (id) on delete cascade,
  organization_id uuid not null references organizations (id),
  full_name text not null,
  work_email text not null unique,
  phone_number text,
  photo_url text,
  is_org_admin boolean not null default false,
  is_driving_mode_enabled boolean not null default false,
  domain_status text not null default 'verified'
    check (domain_status in ('verified', 'pending_review')),
  rating numeric not null default 5.0,
  rides_shared_count integer not null default 0,
  co2_saved_kg numeric not null default 0,
  fuel_saved_amount numeric not null default 0,
  created_at timestamptz not null default now()
);

create index members_organization_id_idx on members (organization_id);

-- SECURITY DEFINER helper so RLS policies can look up "my organization"
-- without recursively re-triggering RLS on members.
create function current_member_organization_id()
returns uuid
language sql
security definer
stable
as $$
  select organization_id from members where id = auth.uid();
$$;

-- ---------------------------------------------------------------------------
-- vehicles
-- ---------------------------------------------------------------------------
create table vehicles (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references members (id) on delete cascade,
  make text not null,
  model text not null,
  color text not null,
  plate_number text not null
);

create index vehicles_owner_id_idx on vehicles (owner_id);

-- ---------------------------------------------------------------------------
-- rides (docs/specs.md §4, §6.4)
-- ---------------------------------------------------------------------------
create table rides (
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null references members (id),
  organization_id uuid not null references organizations (id),
  vehicle_id uuid not null references vehicles (id),
  origin_label text not null,
  origin_address text not null,
  origin_point geography(point, 4326) not null,
  destination_label text not null,
  destination_address text not null,
  destination_point geography(point, 4326) not null,
  route_polyline geography(linestring, 4326) not null,
  departure_time timestamptz not null,
  seats_total integer not null,
  seats_available integer not null,
  distance_meters numeric not null,
  duration_minutes integer not null,
  status text not null default 'draft'
    check (status in ('draft', 'live', 'full', 'completed', 'cancelled')),
  created_at timestamptz not null default now(),
  started_at timestamptz,
  completed_at timestamptz,
  cancelled_at timestamptz
);

create index rides_organization_id_idx on rides (organization_id);
create index rides_status_idx on rides (status);
create index rides_route_polyline_idx on rides using gist (route_polyline);

-- ---------------------------------------------------------------------------
-- ride_matches (docs/specs.md §6-§7 — explicit two-sided confirmation)
-- ---------------------------------------------------------------------------
create table ride_matches (
  id uuid primary key default gen_random_uuid(),
  ride_id uuid not null references rides (id),
  driver_id uuid not null references members (id),
  passenger_id uuid not null references members (id),
  pickup_point geography(point, 4326) not null,
  pickup_label text not null,
  pickup_time timestamptz not null,
  passenger_walk_minutes numeric not null,
  driver_detour_minutes numeric not null,
  time_window_deviation_minutes numeric not null,
  score numeric not null,
  status text not null default 'requested'
    check (status in (
      'requested', 'accepted', 'declined', 'confirmed', 'completed', 'cancelled'
    )),
  requested_at timestamptz not null default now(),
  responded_at timestamptz,
  confirmed_at timestamptz,
  completed_at timestamptz,
  cancelled_at timestamptz,
  cancelled_by uuid references members (id)
);

create index ride_matches_ride_id_idx on ride_matches (ride_id);
create index ride_matches_passenger_id_idx on ride_matches (passenger_id);
create index ride_matches_driver_id_idx on ride_matches (driver_id);

-- ---------------------------------------------------------------------------
-- chat_messages (docs/specs.md §7)
-- ---------------------------------------------------------------------------
create table chat_messages (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references ride_matches (id) on delete cascade,
  sender_id uuid not null references members (id),
  text text not null,
  sent_at timestamptz not null default now()
);

create index chat_messages_match_id_idx on chat_messages (match_id);

-- ---------------------------------------------------------------------------
-- ratings (docs/specs.md §7.1 — no-shows handled via ratings only in v1)
-- ---------------------------------------------------------------------------
create table ratings (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references ride_matches (id),
  rater_id uuid not null references members (id),
  ratee_id uuid not null references members (id),
  stars integer not null check (stars between 1 and 5),
  note text,
  created_at timestamptz not null default now()
);

create index ratings_ratee_id_idx on ratings (ratee_id);

-- ---------------------------------------------------------------------------
-- notifications (docs/specs.md §8)
-- ---------------------------------------------------------------------------
create table notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references members (id),
  type text not null check (type in (
    'match_found', 'request_received', 'request_accepted',
    'request_declined', 'ride_mate_joined', 'org_update'
  )),
  title text not null,
  body text not null,
  related_ride_id uuid references rides (id),
  related_match_id uuid references ride_matches (id),
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create index notifications_recipient_id_idx on notifications (recipient_id);

-- ---------------------------------------------------------------------------
-- Self-serve org provisioning (docs/specs.md §3): on first sign-in, look up
-- the org by email domain; create one if it doesn't exist yet (and make this
-- member its initial Org Admin).
-- ---------------------------------------------------------------------------
create function handle_new_user()
returns trigger
language plpgsql
security definer
as $$
declare
  email_domain text;
  org_id uuid;
  org_is_new boolean := false;
begin
  email_domain := split_part(new.email, '@', 2);

  select id into org_id from organizations where domain = email_domain;

  if org_id is null then
    insert into organizations (name, domain) values (email_domain, email_domain)
    returning id into org_id;
    org_is_new := true;
  else
    update organizations set member_count = member_count + 1 where id = org_id;
  end if;

  insert into members (id, organization_id, full_name, work_email, is_org_admin)
  values (
    new.id,
    org_id,
    coalesce(new.raw_user_meta_data ->> 'full_name', split_part(new.email, '@', 1)),
    new.email,
    org_is_new
  );

  if org_is_new then
    update organizations set member_count = 1 where id = org_id;
  end if;

  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function handle_new_user();

-- ---------------------------------------------------------------------------
-- Row Level Security: every table is scoped to "my organization".
-- TODO before going further: review these policies for the matching feature
-- (Phase 2) — passengers/drivers need to see candidate rides/matches outside
-- a simple "own row" check, which may need additional policies once the
-- matching RPC function is written.
-- ---------------------------------------------------------------------------
alter table organizations enable row level security;
alter table members enable row level security;
alter table vehicles enable row level security;
alter table rides enable row level security;
alter table ride_matches enable row level security;
alter table chat_messages enable row level security;
alter table ratings enable row level security;
alter table notifications enable row level security;

create policy "select own organization" on organizations
  for select using (id = current_member_organization_id());

create policy "select members in my organization" on members
  for select using (organization_id = current_member_organization_id());

create policy "update own member row" on members
  for update using (id = auth.uid());

create policy "select vehicles in my organization" on vehicles
  for select using (
    owner_id in (select id from members where organization_id = current_member_organization_id())
  );

create policy "manage own vehicles" on vehicles
  for all using (owner_id = auth.uid());

create policy "select rides in my organization" on rides
  for select using (organization_id = current_member_organization_id());

create policy "manage own rides" on rides
  for all using (driver_id = auth.uid());

create policy "select own matches" on ride_matches
  for select using (driver_id = auth.uid() or passenger_id = auth.uid());

create policy "passenger creates match request" on ride_matches
  for insert with check (passenger_id = auth.uid());

create policy "driver or passenger updates own match" on ride_matches
  for update using (driver_id = auth.uid() or passenger_id = auth.uid());

create policy "select chat for own matches" on chat_messages
  for select using (
    match_id in (
      select id from ride_matches where driver_id = auth.uid() or passenger_id = auth.uid()
    )
  );

create policy "send chat for own matches" on chat_messages
  for insert with check (
    sender_id = auth.uid()
    and match_id in (
      select id from ride_matches where driver_id = auth.uid() or passenger_id = auth.uid()
    )
  );

create policy "select ratings about me or by me" on ratings
  for select using (rater_id = auth.uid() or ratee_id = auth.uid());

create policy "create own ratings" on ratings
  for insert with check (rater_id = auth.uid());

create policy "select own notifications" on notifications
  for select using (recipient_id = auth.uid());

create policy "mark own notifications read" on notifications
  for update using (recipient_id = auth.uid());
