-- WendMe matching RLS gap fix (docs/specs.md §6.1).
--
-- Context: 0001_init_schema.sql's "select rides in my organization" policy
-- only lets a passenger see rides if they can already see all rides in
-- their org -- fine for a generic ride list, but not sufficient/desirable
-- for matching (Phase 2), which needs to filter candidate rides by genuine
-- route overlap (corridor eligibility, §6.1) before a passenger ever sees
-- them. Rather than weakening/replacing the existing "own rows" policies
-- with a blanket "see all org rides" policy, this migration adds a
-- `security definer` function passengers call explicitly to fetch *eligible
-- candidate* rides for a search -- the corridor/time-window filtering happens
-- inside the function (in SQL, using PostGIS), not via RLS row visibility.
--
-- Run this once in the Supabase SQL Editor, after 0001_init_schema.sql.
-- Not yet executed against the live project.

-- ---------------------------------------------------------------------------
-- candidate_rides_for_passenger(...)
--
-- Returns Live rides, with at least one open seat, belonging to the calling
-- passenger's own organization (looked up via current_member_organization_id(),
-- defined in 0001_init_schema.sql), whose route polyline passes within
-- p_corridor_meters of BOTH the passenger's origin and destination points
-- (§6.1 "genuine route overlap, not just same general direction"), and whose
-- departure_time falls within the passenger's requested time window:
--   - 'now'       -> within p_now_tolerance_minutes of current time
--   - 'scheduled' -> within p_time_tolerance_minutes of p_requested_time
--   - 'later'     -> any time later today (rest of the calendar day, in the
--                    passenger's timezone, approximated here via date_trunc
--                    on the departure timestamp at UTC; calling code can
--                    callers needing a different cutoff can wrap this function)
--
-- This intentionally does NOT compute the pickup point or ranking score
-- (§6.2/§6.3) -- those need the Directions API for detour computation and
-- are expected to be layered on top (in a thin Edge Function or
-- application-side step) once the matching feature itself is implemented in
-- Phase 2. This function's job is just safe, RLS-respecting candidate
-- selection.
--
-- SECURITY DEFINER is required because the passenger calling this does not
-- have a generic SELECT-everything grant on `rides` -- the function runs
-- with the privileges of its owner (the migration role) so it can read rides
-- outside the passenger's own rows, while still scoping results to the
-- passenger's own organization and the eligibility predicate below. This is
-- the same pattern as current_member_organization_id() in 0001_init_schema.sql.
-- ---------------------------------------------------------------------------
create or replace function candidate_rides_for_passenger(
  p_origin geography(point, 4326),
  p_destination geography(point, 4326),
  p_time_mode text default 'now',
  p_requested_time timestamptz default null,
  p_corridor_meters numeric default 1000,
  p_now_tolerance_minutes numeric default 10,
  p_time_tolerance_minutes numeric default 10
)
returns setof rides
language sql
security definer
stable
as $$
  select r.*
  from rides r
  where p_time_mode in ('now', 'scheduled', 'later')
    -- Same organization only (§6.1 "belong to the same organisation").
    and r.organization_id = current_member_organization_id()
    -- Live and not full (§6.1 "status is Live ... and has at least one open seat").
    and r.status = 'live'
    and r.seats_available > 0
    -- Corridor eligibility: both the passenger's origin and destination must
    -- lie within the corridor distance of the driver's route polyline
    -- (§6.1 "genuine route overlap, not just same general direction").
    and ST_DWithin(r.route_polyline, p_origin, p_corridor_meters)
    and ST_DWithin(r.route_polyline, p_destination, p_corridor_meters)
    -- Time-window eligibility (§6.1).
    and (
      (p_time_mode = 'now'
        and r.departure_time between now() - (p_now_tolerance_minutes * interval '1 minute')
                                  and now() + (p_now_tolerance_minutes * interval '1 minute'))
      or (p_time_mode = 'scheduled'
        and p_requested_time is not null
        and r.departure_time between p_requested_time - (p_time_tolerance_minutes * interval '1 minute')
                                  and p_requested_time + (p_time_tolerance_minutes * interval '1 minute'))
      or (p_time_mode = 'later'
        and r.departure_time >= now()
        and r.departure_time < date_trunc('day', now()) + interval '1 day')
    )
  order by r.departure_time asc;
$$;

-- Passengers (any authenticated member) may call this function. It does not
-- grant table-level SELECT on `rides` -- access to row data only flows
-- through the function's own filtering logic above.
grant execute on function candidate_rides_for_passenger(
  geography(point, 4326), geography(point, 4326), text, timestamptz, numeric, numeric, numeric
) to authenticated;
