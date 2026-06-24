# WendMe — Full Build Plan

Roadmap from the current state (auth + home onboarding slice, built on fake in-memory data) to a fully wired app. Maps to `docs/specs.md`. Each phase ends in something runnable/demoable; nothing here starts until you say go.

**Decisions locked in for this plan** (see `docs/specs.md` §9 for the product-level decisions log — these are the technical ones):
- **Backend**: Supabase (Postgres + PostGIS for geospatial matching queries, built-in Auth restricted to email-OTP-only, Realtime for chat/live ride/notifications, Row Level Security for org-scoped data).
- **Maps**: Google Maps from the start (`google_maps_flutter`, Directions API, Places API, Geocoding API) — no placeholder/mock map phase.
- **Build order**: Driver flow → Passenger flow → Notifications → Profile → Admin → Help.
- **Testing**: deferred to a dedicated phase at the end, not per-slice.

---

## Phase 0 — Infrastructure (prerequisite for everything else)

**Status: nearly done — one manual item left.**

Done:
- [x] Google Cloud + Supabase credentials obtained, stored in `.env` (gitignored; `.env.example` is the committed template).
- [x] `lib/core/config/env.dart` loads them; `flutter_dotenv` added.
- [x] `supabase_flutter` added; `Supabase.initialize()` wired in `main.dart`.
- [x] `lib/core/services/api_client.dart` now wraps a real `SupabaseClient` (was a placeholder); `apiClientProvider` (Riverpod) added in `lib/core/providers/`.
- [x] Postgres schema + RLS policies + self-serve org-provisioning trigger written and **run** against the live Supabase project: `supabase/migrations/0001_init_schema.sql`.
- [x] Supabase Auth restricted to email OTP only (phone/password disabled), per `docs/specs.md` §3.
- [x] `FakeAuthRepository` replaced by a real `SupabaseAuthRepository` implementing the existing `AuthRepository` interface unchanged — `authRepositoryProvider` now returns it. `FakeAuthRepository` itself is kept around (unused in production) as a candidate test double for Phase 8.
- [x] `test/widget_test.dart`'s smoke test now needs `Supabase.initialize()` context it doesn't have — marked `skip: true` with a comment, rather than improvising a workaround; real fix is Phase 8.
- [x] Added `google_maps_flutter` and `geolocator` to `pubspec.yaml` (`flutter pub get` run, resolves cleanly against the existing SDK constraints).
- [x] Platform config for the Maps API key wired (key itself still a placeholder until a real one is generated/restricted in Google Cloud Console — see below):
  - Android: `android/app/build.gradle.kts` reads `googleMaps.apiKey` from the gitignored `android/local.properties` and exposes it as a `manifestPlaceholders["googleMapsApiKey"]`; `android/app/src/main/AndroidManifest.xml` consumes it via a `com.google.android.geo.API_KEY` meta-data tag, plus `ACCESS_FINE_LOCATION`/`ACCESS_COARSE_LOCATION` permissions for `geolocator`.
  - iOS: new gitignored `ios/ApiKeys.xcconfig` (included from `Debug.xcconfig`/`Release.xcconfig`) defines `GOOGLE_MAPS_API_KEY`; `ios/Runner/Info.plist` exposes it as `GMSApiKey` (`$(GOOGLE_MAPS_API_KEY)`) plus `NSLocationWhenInUseUsageDescription`; `ios/Runner/AppDelegate.swift` calls `GMSServices.provideAPIKey(...)` reading that Info.plist value.
  - Web: `web/index.html` has a Google Maps JS API `<script>` tag with a `GOOGLE_MAPS_API_KEY_PLACEHOLDER` token — static HTML can't read `.env`, so whatever deploys the web build needs to template that placeholder with the real key at build/deploy time.
  - All of the above use placeholder key values (`YOUR_GOOGLE_MAPS_API_KEY` / `GOOGLE_MAPS_API_KEY_PLACEHOLDER`) checked into gitignored files or clearly marked as templating points — no real key is hardcoded or committed anywhere. Per-platform key restrictions in Google Cloud Console (package name/SHA-1, bundle ID, HTTP referrer) still need to happen once a real key is generated — that's a Google Cloud Console action, not a code change.
- [x] `security definer` RPC for the matching RLS gap written: `supabase/migrations/0002_matching_rls.sql` adds `candidate_rides_for_passenger(...)`, scoped to org membership, applying the corridor-eligibility constraints from `docs/specs.md` §6.1 (live + open seats, same org, route within a passenger-supplied corridor radius via PostGIS `ST_DWithin`, departure time within a tolerance window). **Not run against the live Supabase project** — written but not executed, per instructions; run it manually via the SQL Editor like `0001_init_schema.sql` was.

Still to do in this phase:
- [ ] Manually verify the real OTP email flow end-to-end (sign in with a real work email, receive the code, verify) — still not done, since it requires an inbox not available in this session.
- [ ] Generate a real Google Maps API key per platform and apply Google Cloud Console restrictions (package name + SHA-1 for Android, bundle ID for iOS, HTTP referrer for web), then drop it into `android/local.properties` / `ios/ApiKeys.xcconfig` / the web deploy templating step (not `.env` directly for native — Gradle/Xcode can't read it, see above).
- [ ] Run `supabase/migrations/0002_matching_rls.sql` against the live Supabase project (SQL Editor), same manual step as `0001_init_schema.sql`.

**Recommended dev workflow change**: once a real Maps key is in place, switch the primary dev/run target from Chrome to an Android emulator. Maps and location behave more realistically there than in the web Maps JS embed — `geolocator`'s permission prompts, GPS mocking via the emulator's extended controls, and `google_maps_flutter`'s native rendering all match real-device behavior much more closely than the web renderer (which uses the JS Maps API and a browser geolocation API with different permission semantics). This is a local developer-machine decision (which device/emulator to run against) rather than a code change, so it isn't something to execute as part of this task — just noting it here for whoever picks up Phase 1.

## Phase 1 — Driver flow (`docs/specs.md` §4)

- `Vehicle` setup: a member needs at least one saved vehicle before publishing a ride — small form/dialog, not a full screen.
- `OfferRideScreen`: From/To address fields with Places Autocomplete, departure time, seats; calls Directions API for route/distance/ETA preview (matches the prototype's map-preview card).
- Wire `RideRepository.publishRide` against Supabase (insert ride + polyline).
- `LiveRideScreen`: real `google_maps_flutter` map, live driver position via `geolocator`, matched-passenger list, end-ride action. `RideRepository.watchRide` via Supabase Realtime.

## Phase 2 — Passenger flow (`docs/specs.md` §5–§7)

- This is the highest-risk phase: implement `MatchingRepository.findCandidates` as a Postgres function using PostGIS (`ST_DWithin` for corridor eligibility per §6.1, nearest-point-on-route for pickup point per §6.2, the weighted score from §6.3 computed in SQL or in a thin Edge Function wrapping the SQL).
- `FindRideScreen`, `SearchingScreen`, `MatchFoundScreen` UI, matching the prototype.
- Two-sided confirmation flow (§7): `requestMatch` / `respondToMatch`, driver-side incoming-request UI (not in the original prototype screens explicitly — needs a small addition: a "Pending requests" view/badge for drivers, since §7 requires the driver to see and accept/decline).
- `ConnectScreen`: chat via `ChatRepository` over Supabase Realtime, milestone timeline driven by ride/match status changes.
- Post-ride rating prompt using `RatingRepository` (§7.1).

## Phase 3 — Notifications (`docs/specs.md` §8)

- `NotificationRepository` via a Supabase Realtime subscription on a `notifications` table (Postgres triggers create rows on match-found/request-received/accepted/declined/ride-mate-joined/org-update events).
- `NotificationsScreen` + tap-to-deep-link into the relevant ride/match/connect screen.
- **Open sub-decision, not yet made**: actual push notifications (so users get notified when the app isn't open) need Firebase Cloud Messaging or similar — Supabase doesn't do push natively. Flagging now; can be deferred to a later phase since in-app notifications work standalone.

## Phase 4 — Profile

- `ProfileScreen` matching the prototype: stats (rides shared, CO₂/fuel saved — already on `Member`), driving-mode toggle (reusing existing `setDrivingModeEnabled`), vehicle management, links to Admin/Help.
- Move/duplicate the sign-out action here from Home (built in the previous session) — prototype's actual home for "Sign out" is Profile.
- Phone number capture (used only for masked calling per §3/§7) — likely lives here as a profile field.

## Phase 5 — Admin (`docs/specs.md` §8)

- `AdminRepository` via Supabase: stats queries/views (verified members + trend, rides this month + trend, active now, match rate, 7-day ride counts), member list with domain status, promote/demote Org Admin.
- `AdminScreen` matching the prototype's stat cards + bar chart + member list.

## Phase 6 — Help & Privacy

- Static content screens (Help & FAQ, Privacy & Security) — lowest complexity, mostly copy from the prototype, no new data layer.

## Phase 7 — Cross-cutting hardening

- Masked in-app calling (§7) — needs a VoIP provider (e.g. Twilio); **explicitly deferred decision**, not blocking the rest of the app.
- Push notifications (if deferred from Phase 3).
- Loading/error/empty states pass across all screens built in Phases 1-6.

## Phase 8 — Testing (deferred per your preference)

- Once the above exists: widget tests per screen, `integration_test` for the full auth → driver-publish → passenger-match → connect flow, and reconsider whether device-level E2E tooling (e.g. Patrol) is worth it at that point.

---

## What's already done (from earlier sessions)

- `docs/specs.md` — full functional spec, all open questions resolved.
- Domain entities + repository interfaces for all features (auth, rides, notifications, admin) — `lib/features/*/domain/`.
- Theme ported from the prototype (`lib/core/theme/`).
- Onboarding + Home running end-to-end on `FakeAuthRepository` (splash → sign-in → OTP → role-select → home, plus a sign-out action on Home).
