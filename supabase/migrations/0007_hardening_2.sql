-- Second hardening pass (2026-06-25 security review). Not yet run live --
-- same manual SQL-Editor step as 0001-0006.
--
-- Closes:
--   S4 — a ride_matches insert's driver_id was entirely client-supplied and
--        never checked against the referenced ride's real driver, letting an
--        attacker spoof themselves as the driver of someone else's ride and
--        self-confirm a match (bypassing the two-sided confirmation
--        guard_ride_match_transition from 0006 relies on driver_id being
--        trustworthy).
--   S5 — ratings had no check that the rater/ratee were actually the two
--        participants of a completed match, and no uniqueness constraint,
--        letting any member fabricate unlimited ratings against (or for)
--        anyone, manipulating the matching ranking tie-break (docs/specs.md
--        §6.3).
--   S6 — rides could be inserted/updated with an organization_id that didn't
--        match the driver's real organization, letting a member inject
--        fabricated rides into another organization's candidate pool.

-- ---------------------------------------------------------------------------
-- S4: never trust the client-supplied driver_id on a new ride_matches row --
-- overwrite it from the referenced ride's actual driver_id. This makes the
-- "driver self-confirms a match they don't actually drive" exploit
-- impossible rather than merely detected, and requires no client change
-- since the legitimate flow already sends the correct value.
-- ---------------------------------------------------------------------------
create or replace function guard_ride_match_insert()
returns trigger
language plpgsql
security definer
as $$
declare
  ride_status text;
  ride_seats integer;
  real_driver_id uuid;
begin
  select status, seats_available, driver_id
    into ride_status, ride_seats, real_driver_id
  from rides where id = new.ride_id;

  if ride_status is distinct from 'live' or ride_seats <= 0 then
    raise exception 'This ride is no longer accepting passengers';
  end if;

  new.driver_id := real_driver_id;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- S5: enforce that a rating's rater/ratee are actually the two participants
-- of a *completed* match, and that the rater is rating the other party (not
-- themselves, not an unrelated member). One rating per rater per match.
-- ---------------------------------------------------------------------------
alter table ratings
  add constraint ratings_one_per_rater_per_match unique (match_id, rater_id);

create function guard_rating_insert()
returns trigger
language plpgsql
security definer
as $$
declare
  m record;
begin
  select status, driver_id, passenger_id into m
  from ride_matches where id = new.match_id;

  if m.status is distinct from 'completed' then
    raise exception 'Can only rate a completed match';
  end if;

  if auth.uid() = m.driver_id then
    if new.rater_id <> m.driver_id or new.ratee_id <> m.passenger_id then
      raise exception 'Invalid rater/ratee for this match';
    end if;
  elsif auth.uid() = m.passenger_id then
    if new.rater_id <> m.passenger_id or new.ratee_id <> m.driver_id then
      raise exception 'Invalid rater/ratee for this match';
    end if;
  else
    raise exception 'Only a match participant may submit a rating';
  end if;

  return new;
end;
$$;

create trigger guard_rating_insert_trigger
  before insert on ratings
  for each row execute function guard_rating_insert();

-- ---------------------------------------------------------------------------
-- S6: replace the blanket "manage own rides" policy (which let
-- organization_id go unchecked on insert/update) with command-specific
-- policies that pin organization_id to the driver's real organization on
-- both insert and update.
-- ---------------------------------------------------------------------------
drop policy "manage own rides" on rides;

create policy "insert own rides in own org" on rides
  for insert with check (
    driver_id = auth.uid()
    and organization_id = current_member_organization_id()
  );

create policy "update own rides in own org" on rides
  for update using (driver_id = auth.uid())
  with check (
    driver_id = auth.uid()
    and organization_id = current_member_organization_id()
  );

create policy "delete own rides" on rides
  for delete using (driver_id = auth.uid());
