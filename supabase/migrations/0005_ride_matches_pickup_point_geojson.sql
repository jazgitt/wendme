-- WendMe Phase 2 (passenger flow / matching) -- PostgREST computed column
-- exposing `ride_matches.pickup_point` (a PostGIS geography column, see
-- 0001_init_schema.sql) as GeoJSON.
--
-- Context: same need as 0003_ride_geojson_computed_columns.sql, but for
-- ride_matches.pickup_point -- MatchingRepositoryImpl (lib/features/rides/
-- data/repositories/matching_repository_impl.dart) reads this back after
-- insert/update (requestMatch/respondToMatch) and via watchMatch's refetch,
-- and needs it as GeoJSON rather than raw WKB hex so the Dart client can
-- parse it into a GeoPoint without touching WKB. PostgREST's `.select()`
-- syntax can't call st_asgeojson(...) inline, so this uses the same
-- "computed column" mechanism as 0003: a SQL function taking the table's
-- row type as its sole argument, which PostgREST exposes as if it were a
-- regular selectable column on that table.
--
-- Run this once in the Supabase SQL Editor, after 0001-0004. Not yet
-- executed against the live project.

create or replace function pickup_point_geojson(m ride_matches)
returns jsonb
language sql
stable
as $$
  select st_asgeojson(m.pickup_point)::jsonb;
$$;

-- Read-only derived value -- safe to expose to any authenticated member who
-- can already SELECT the underlying row per the existing "select own
-- matches" RLS policy (0001_init_schema.sql).
grant execute on function pickup_point_geojson(ride_matches) to authenticated;
