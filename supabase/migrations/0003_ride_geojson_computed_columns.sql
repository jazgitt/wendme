-- WendMe Phase 1 (driver flow) -- PostgREST computed columns exposing the
-- `rides` table's PostGIS geography columns as GeoJSON.
--
-- Context: RideRepositoryImpl (lib/features/rides/data/repositories/
-- ride_repository_impl.dart) needs to read back `origin_point`,
-- `destination_point`, and `route_polyline` (all PostGIS `geography`
-- columns, see 0001_init_schema.sql) as GeoJSON so the Dart client can parse
-- them into GeoPoint/List<GeoPoint> without touching WKB. PostgREST's
-- `.select()` syntax only supports column names, casts, and renames -- not
-- arbitrary function calls like `st_asgeojson(origin_point) as foo` inline
-- in a select string. The supported mechanism for this is a PostgREST
-- "computed column": a SQL function taking the table's row type as its sole
-- argument, defined in the same exposed schema, which PostgREST then exposes
-- as if it were a regular selectable column on that table.
--
-- Run this once in the Supabase SQL Editor, after 0001_init_schema.sql and
-- 0002_matching_rls.sql. Not yet executed against the live project.

create or replace function origin_point_geojson(r rides)
returns jsonb
language sql
stable
as $$
  select st_asgeojson(r.origin_point)::jsonb;
$$;

create or replace function destination_point_geojson(r rides)
returns jsonb
language sql
stable
as $$
  select st_asgeojson(r.destination_point)::jsonb;
$$;

create or replace function route_polyline_geojson(r rides)
returns jsonb
language sql
stable
as $$
  select st_asgeojson(r.route_polyline)::jsonb;
$$;

-- These are read-only derived values -- safe to expose to any authenticated
-- member who can already SELECT the underlying row per the existing
-- "select rides in my organization" / "manage own rides" RLS policies.
grant execute on function origin_point_geojson(rides) to authenticated;
grant execute on function destination_point_geojson(rides) to authenticated;
grant execute on function route_polyline_geojson(rides) to authenticated;
