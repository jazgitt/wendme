-- WendMe notifications triggers (docs/specs.md §8, build-plan Phase 3).
--
-- Context: 0001_init_schema.sql already created the `notifications` table
-- and its "select own notifications" / "mark own notifications read" RLS
-- policies, but nothing populates the table yet -- there is no INSERT
-- policy and no triggers. This migration adds the trigger functions that
-- write notification rows for the ride_matches lifecycle events described
-- in docs/specs.md §6.4/§7/§8:
--   - a passenger requests to join a ride       -> notify the driver
--   - the driver accepts a request               -> notify the passenger
--   - the driver declines a request               -> notify the passenger
--   - a match becomes confirmed ("match found")   -> notify both parties
--   - a new passenger is confirmed on a ride that
--     already has other confirmed passengers      -> notify the existing
--                                                    ride-mates
--
-- Run this once in the Supabase SQL Editor, after 0001_init_schema.sql and
-- 0002_matching_rls.sql. Not yet executed against the live project.

-- ---------------------------------------------------------------------------
-- Security model: every trigger function below is SECURITY DEFINER, the
-- same pattern as handle_new_user() (0001_init_schema.sql) and
-- candidate_rides_for_passenger() (0002_matching_rls.sql). This lets the
-- functions insert notification rows for *other* members (e.g. the driver
-- notifying a passenger, or vice versa) despite RLS, without needing a
-- general-purpose INSERT policy on `notifications` for `authenticated`
-- users -- we deliberately do NOT want passengers/drivers to be able to
-- insert arbitrary notification rows for other members directly. All writes
-- to `notifications` therefore flow only through these trigger functions.
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- notify_on_match_request()
--
-- Fires after a new ride_matches row is inserted with status = 'requested'
-- (the only status a new match request can be inserted with, per the
-- 'requested' default and the "passenger creates match request" RLS policy
-- in 0001_init_schema.sql). Notifies the driver (docs/specs.md §7 step 2:
-- "Driver sees the incoming request").
-- ---------------------------------------------------------------------------
create function notify_on_match_request()
returns trigger
language plpgsql
security definer
as $$
begin
  if new.status = 'requested' then
    insert into notifications (recipient_id, type, title, body, related_ride_id, related_match_id)
    values (
      new.driver_id,
      'request_received',
      'New ride request',
      'A colleague requested to join your ride at ' || to_char(new.pickup_time, 'HH24:MI') || '.',
      new.ride_id,
      new.id
    );
  end if;
  return new;
end;
$$;

create trigger on_match_requested
  after insert on ride_matches
  for each row execute function notify_on_match_request();

-- ---------------------------------------------------------------------------
-- notify_on_match_status_change()
--
-- Fires after a ride_matches row is updated, when `status` actually changes.
-- Handles the accepted/declined/confirmed transitions (docs/specs.md §6.4,
-- §7):
--   - 'accepted'  -> notify the passenger (driver said yes; ride is not yet
--                    locked in -- see the 'confirmed' case below for that).
--   - 'declined'  -> notify the passenger so they can return to searching
--                    (§7 step 4).
--   - 'confirmed' -> "match found" notification to both driver and
--                    passenger. We picked `confirmed` rather than `accepted`
--                    as the match-found moment because docs/specs.md §7
--                    step 3 says "Only once the driver accepts does the ride
--                    move to locked in / confirmed status and the Connect
--                    screen unlocks for both parties" -- i.e. `confirmed` is
--                    the state where the match is actually final and the
--                    Connect screen (the natural deep-link target for a
--                    "match found" notification) becomes available. An
--                    `accepted` match that has not yet reached `confirmed`
--                    would deep-link to a screen that isn't unlocked yet,
--                    so `confirmed` is the more useful trigger point for end
--                    users even though `accepted` is also a defensible
--                    reading of "match found".
--   - also on 'confirmed': notify existing ride-mates (see below).
-- ---------------------------------------------------------------------------
create function notify_on_match_status_change()
returns trigger
language plpgsql
security definer
as $$
declare
  mate record;
begin
  if new.status = old.status then
    return new;
  end if;

  if new.status = 'accepted' then
    insert into notifications (recipient_id, type, title, body, related_ride_id, related_match_id)
    values (
      new.passenger_id,
      'request_accepted',
      'Request accepted',
      'Your driver accepted your request for ' || to_char(new.pickup_time, 'HH24:MI') || '.',
      new.ride_id,
      new.id
    );

  elsif new.status = 'declined' then
    insert into notifications (recipient_id, type, title, body, related_ride_id, related_match_id)
    values (
      new.passenger_id,
      'request_declined',
      'Request declined',
      'Your driver declined your request. Search again to find another match.',
      new.ride_id,
      new.id
    );

  elsif new.status = 'confirmed' then
    insert into notifications (recipient_id, type, title, body, related_ride_id, related_match_id)
    values
      (new.driver_id, 'match_found', 'Match confirmed',
       'Your ride match is locked in for ' || to_char(new.pickup_time, 'HH24:MI') || '.',
       new.ride_id, new.id),
      (new.passenger_id, 'match_found', 'Match confirmed',
       'Your ride match is locked in for ' || to_char(new.pickup_time, 'HH24:MI') || '.',
       new.ride_id, new.id);

    -- "Ride-mate joined" (docs/specs.md §8): best-effort fan-out to every
    -- *other* already-confirmed passenger on the same ride, so existing
    -- ride-mates learn a new colleague has joined (and, per spec, are
    -- prompted to rate -- the prompt-to-rate itself is a presentation-layer
    -- concern handled by the notifications screen/rating feature, not this
    -- trigger). Implementation notes / known edge cases:
    --   - This only fires on the *new* passenger's transition to
    --     'confirmed', and only notifies passengers who were already
    --     'confirmed' at that moment -- it does not retroactively notify
    --     the new passenger about ride-mates who joined earlier (the new
    --     passenger sees the existing ride-mates when they land on the
    --     Connect/live-ride screen instead, so this is not a gap in
    --     practice).
    --   - If multiple passengers are confirmed in the same transaction in
    --     rapid succession, each transition fires its own trigger
    --     invocation and fans out independently -- there is a theoretical
    --     window for duplicate-ish notifications under concurrent
    --     confirmations, but ride_matches confirmations are driver-driven
    --     one at a time in the current flow (§7), so this is not expected
    --     to occur in practice.
    --   - Does not notify the driver again here (the driver already got a
    --     'match_found' notification above for this same passenger).
    for mate in
      select rm.passenger_id
      from ride_matches rm
      where rm.ride_id = new.ride_id
        and rm.status = 'confirmed'
        and rm.passenger_id <> new.passenger_id
    loop
      insert into notifications (recipient_id, type, title, body, related_ride_id, related_match_id)
      values (
        mate.passenger_id,
        'ride_mate_joined',
        'A new ride-mate joined',
        'A colleague joined your ride. Say hi, and remember to rate your ride-mates afterwards.',
        new.ride_id,
        new.id
      );
    end loop;
  end if;

  return new;
end;
$$;

create trigger on_match_status_changed
  after update on ride_matches
  for each row execute function notify_on_match_status_change();

-- ---------------------------------------------------------------------------
-- Org-level updates (type 'org_update', e.g. "3 new colleagues verified" in
-- the prototype) -- DEFERRED, not implemented in this migration.
--
-- Scope decision: a trigger on `members` insert that notifies every existing
-- member of the same organisation would fan out to the entire org on every
-- single sign-up (potentially hundreds of notification rows per new member
-- for a large org), which is both expensive (one insert per existing member,
-- per new member) and likely noisy/low-value for end users compared to the
-- other notification types here, which are all about the recipient's own
-- rides/matches. Per the task's own guidance, the simplest and recommended
-- option is to skip this fan-out trigger for now and leave it for a
-- deliberate follow-up (e.g. a batched/digest job -- "12 new colleagues this
-- week" -- rather than one row per signup, or a capped fan-out limited to
-- org admins only) once real usage data suggests it's worth the cost. No
-- code or schema change needed here beyond this comment; revisit when
-- picked up explicitly.
-- ---------------------------------------------------------------------------
