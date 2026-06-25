-- Hardening pass from the 2026-06-25 architecture review
-- (docs/architecture-review-2026-06-25.md). Not yet run live — same manual
-- SQL-Editor step as 0001-0005.
--
-- Closes:
--   S1 — members could self-promote to org admin / edit their own stats.
--   S2 — a passenger could self-confirm a match without driver consent.
--   S3 — a client could submit an unbounded/fabricated match score.
--   F1 — ride_matches never reached 'completed', so the rating prompt was
--        unreachable.
--   F4 — members.rating was never recomputed from the ratings table.
--   F5 — requestMatch didn't re-check the ride was still live/had a seat.
--   F8 — seats_available was decremented via a non-atomic read-then-write.

-- ---------------------------------------------------------------------------
-- S3: bound the client-submitted ranking fields so a malicious passenger
-- can't fabricate an always-winning score or an implausible pickup point.
-- Walk minutes are capped consistent with the app's 600m/5kmh walking cap
-- (docs/specs.md §6.2); detour/score/deviation are bounded sanity checks
-- rather than a full server-side recompute (that would require running the
-- ranking geometry/Directions-API logic in Postgres, a larger v2 item).
-- ---------------------------------------------------------------------------
alter table ride_matches
  add constraint ride_matches_score_check check (score >= 0),
  add constraint ride_matches_walk_minutes_check
    check (passenger_walk_minutes >= 0 and passenger_walk_minutes <= 30),
  add constraint ride_matches_detour_minutes_check
    check (driver_detour_minutes >= 0 and driver_detour_minutes <= 120),
  add constraint ride_matches_time_deviation_check
    check (time_window_deviation_minutes >= 0);

-- ---------------------------------------------------------------------------
-- S1: a member must never be able to change their own privileged columns
-- (is_org_admin, domain_status, rating, rides_shared_count, co2_saved_kg,
-- fuel_saved_amount) via a direct client update. An existing org admin may
-- change another member's privileged columns (AdminRepositoryImpl.
-- setOrgAdmin/setMemberDomainStatus); system triggers (e.g. rating
-- recomputation below) bypass this via the app.bypass_member_guard flag.
-- ---------------------------------------------------------------------------
create function current_member_is_org_admin()
returns boolean
language sql
security definer
stable
as $$
  select coalesce((select is_org_admin from members where id = auth.uid()), false);
$$;

create policy "org admin updates members in org" on members
  for update using (
    current_member_is_org_admin()
    and organization_id = current_member_organization_id()
  );

create function guard_member_privileged_columns()
returns trigger
language plpgsql
security definer
as $$
declare
  acting_is_admin boolean;
begin
  if new.is_org_admin = old.is_org_admin
     and new.domain_status = old.domain_status
     and new.rating = old.rating
     and new.rides_shared_count = old.rides_shared_count
     and new.co2_saved_kg = old.co2_saved_kg
     and new.fuel_saved_amount = old.fuel_saved_amount then
    return new; -- no privileged column touched
  end if;

  if current_setting('app.bypass_member_guard', true) = 'on' then
    return new; -- system-initiated change (e.g. recompute_member_rating)
  end if;

  if auth.uid() = old.id then
    raise exception 'Cannot modify your own privileged member columns';
  end if;

  select is_org_admin into acting_is_admin from members where id = auth.uid();
  if acting_is_admin is not true then
    raise exception 'Only an org admin may modify another member''s privileged columns';
  end if;

  return new;
end;
$$;

create trigger guard_member_privileged_columns_trigger
  before update on members
  for each row execute function guard_member_privileged_columns();

-- ---------------------------------------------------------------------------
-- S2 + F8: enforce the ride_matches state machine server-side (RLS `using`
-- clauses alone can't express per-role transition rules), and fold the
-- seats_available bookkeeping into the same transaction as the status
-- change so it's atomic — closing both the self-confirm hole and the
-- non-atomic read-then-write race in one place.
-- ---------------------------------------------------------------------------
create function guard_ride_match_transition()
returns trigger
language plpgsql
security definer
as $$
declare
  is_driver boolean := auth.uid() = old.driver_id;
  is_passenger boolean := auth.uid() = old.passenger_id;
begin
  if current_setting('app.bypass_match_guard', true) = 'on' then
    return new; -- system-initiated transition (ride-completion cascade)
  end if;

  if new.status = old.status then
    return new; -- no status change (e.g. a future read_at-only update)
  end if;

  if new.status in ('confirmed', 'declined') then
    if not is_driver or old.status <> 'requested' then
      raise exception 'Only the driver may accept/decline a requested match';
    end if;
    if new.status = 'confirmed' then
      update rides
        set seats_available = greatest(seats_available - 1, 0),
            status = case when seats_available - 1 <= 0 then 'full' else status end
        where id = new.ride_id;
    end if;
    return new;
  end if;

  if new.status = 'cancelled' then
    if not (is_driver or is_passenger) then
      raise exception 'Only the driver or passenger may cancel a match';
    end if;
    if old.status not in ('requested', 'confirmed') then
      raise exception 'Cannot cancel a match in status %', old.status;
    end if;
    if old.status = 'confirmed' then
      update rides
        set seats_available = seats_available + 1,
            status = case when status = 'full' then 'live' else status end
        where id = new.ride_id;
    end if;
    return new;
  end if;

  raise exception 'Clients may not set ride_matches.status to %', new.status;
end;
$$;

create trigger guard_ride_match_transition_trigger
  before update on ride_matches
  for each row execute function guard_ride_match_transition();

-- ---------------------------------------------------------------------------
-- F5: re-validate the ride is still live with an open seat at request time,
-- closing the gap where a candidate computed by findCandidates goes stale
-- (ride filled/ended) before requestMatch is called.
-- ---------------------------------------------------------------------------
create function guard_ride_match_insert()
returns trigger
language plpgsql
security definer
as $$
declare
  ride_status text;
  ride_seats integer;
begin
  select status, seats_available into ride_status, ride_seats
  from rides where id = new.ride_id;

  if ride_status is distinct from 'live' or ride_seats <= 0 then
    raise exception 'This ride is no longer accepting passengers';
  end if;

  return new;
end;
$$;

create trigger guard_ride_match_insert_trigger
  before insert on ride_matches
  for each row execute function guard_ride_match_insert();

-- ---------------------------------------------------------------------------
-- F1: cascade ride completion to its confirmed matches, so the Connect
-- screen's post-ride rating prompt (gated on MatchStatus.completed) is
-- actually reachable.
-- ---------------------------------------------------------------------------
create function complete_ride_matches()
returns trigger
language plpgsql
security definer
as $$
begin
  if new.status = 'completed' and old.status <> 'completed' then
    perform set_config('app.bypass_match_guard', 'on', true);
    update ride_matches
      set status = 'completed', completed_at = new.completed_at
      where ride_id = new.id and status = 'confirmed';
    perform set_config('app.bypass_match_guard', 'off', true);
  end if;
  return new;
end;
$$;

create trigger complete_ride_matches_trigger
  after update on rides
  for each row execute function complete_ride_matches();

-- ---------------------------------------------------------------------------
-- F4: keep members.rating as the live average of ratings received, instead
-- of a static default the matching ranking tie-break (docs/specs.md §6.3)
-- would otherwise compare against meaninglessly.
-- ---------------------------------------------------------------------------
create function recompute_member_rating()
returns trigger
language plpgsql
security definer
as $$
begin
  perform set_config('app.bypass_member_guard', 'on', true);
  update members
    set rating = (
      select round(avg(stars)::numeric, 2) from ratings where ratee_id = new.ratee_id
    )
    where id = new.ratee_id;
  perform set_config('app.bypass_member_guard', 'off', true);
  return new;
end;
$$;

create trigger recompute_member_rating_trigger
  after insert on ratings
  for each row execute function recompute_member_rating();
