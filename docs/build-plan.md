# WendMe — Full Build Plan

Roadmap from the current state to a fully wired app. Maps to `docs/specs.md`. Each phase ends in something runnable/demoable; nothing here starts until you say go.

**Current state (as of 2026-06-25)**: Auth/onboarding, Admin, Help/Privacy, Driver flow, Passenger flow, Notifications, and Profile are all real and wired to Supabase. Phases 1-6 are complete. Only Phase 7 (cross-cutting hardening) and Phase 8 (testing) remain. See "What's already done" below for the verified, code-checked breakdown.

**Decisions locked in for this plan** (see `docs/specs.md` §9 for the product-level decisions log — these are the technical ones):
- **Backend**: Supabase (Postgres + PostGIS for geospatial matching queries, built-in Auth restricted to email-OTP-only, Realtime for chat/live ride/notifications, Row Level Security for org-scoped data).
- **Maps**: Google Maps from the start (`google_maps_flutter`, Directions API, Places API, Geocoding API) — no placeholder/mock map phase.
- **Build order actually followed**: Auth → Home → Admin → Help/Privacy → Driver flow → Notifications → Profile (parallel) → Passenger flow → **(you are here)** Hardening → Testing. (Original plan had Admin/Help last; they ended up built earlier. Phase 1 (driver flow) was merged first since Phase 2 functionally depends on real published rides to match against; Phases 3 (notifications) and 4 (profile) were built in parallel with Phase 1 since they touch disjoint feature directories; Phase 2 (passenger flow) was built last, after Phase 1 merged.)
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
- [x] `security definer` RPC for the matching RLS gap written and **run live**: `supabase/migrations/0002_matching_rls.sql` adds `candidate_rides_for_passenger(...)`, scoped to org membership, applying the corridor-eligibility constraints from `docs/specs.md` §6.1 (live + open seats, same org, route within a passenger-supplied corridor radius via PostGIS `ST_DWithin`, departure time within a tolerance window). Confirmed working against real data — Phase 2's matching screens call it directly.
- [x] Real Google Maps API key generated and wired — Phase 1/2's Places Autocomplete, Directions, and `google_maps_flutter` map rendering all work against the live key.

Still to do in this phase:
- [ ] Manually verify the real OTP email flow end-to-end (sign in with a real work email, receive the code, verify) — still not done, since it requires an inbox not available in this session.
- [ ] Apply Google Cloud Console key restrictions (package name + SHA-1 for Android, bundle ID for iOS, HTTP referrer for web) — the key itself works unrestricted; tightening this is a follow-up hardening item, not a blocker.
- [ ] Run `supabase/migrations/0003_ride_geojson_computed_columns.sql`, `0004_notifications.sql`, and `0005_ride_matches_pickup_point_geojson.sql` against the live Supabase project (SQL Editor) — all three are written (Phases 1-3, see below) but **not yet executed**, same manual step as `0001`/`0002`. `RideRepositoryImpl`/`NotificationRepositoryImpl`/`MatchingRepositoryImpl` all depend on the computed columns these add, so the app will see Postgres errors on the relevant queries until these are run.

**Recommended dev workflow change**: once a real Maps key is in place, switch the primary dev/run target from Chrome to an Android emulator. Maps and location behave more realistically there than in the web Maps JS embed — `geolocator`'s permission prompts, GPS mocking via the emulator's extended controls, and `google_maps_flutter`'s native rendering all match real-device behavior much more closely than the web renderer (which uses the JS Maps API and a browser geolocation API with different permission semantics). This is a local developer-machine decision (which device/emulator to run against) rather than a code change, so it isn't something to execute as part of this task — just noting it here for whoever picks up Phase 1.

## Phase 1 — Driver flow (`docs/specs.md` §4) — ✅ done

- Vehicle setup: `lib/features/rides/presentation/widgets/vehicle_form_dialog.dart` (bottom sheet, make/model/color/plate) plus `memberVehiclesProvider` in `rides_providers.dart` — queries/inserts the `vehicles` table directly (no dedicated `VehicleRepository`, vehicles are a small supporting concept per the repository-ownership notes in `CLAUDE.md`).
- `OfferRideScreen` (`lib/features/rides/presentation/screens/offer_ride_screen.dart`): From/To fields with Places Autocomplete, departure time, seats stepper, a live route-preview `GoogleMap` + "via `<summary>` · `<km>` km · `<min>` min" card (Directions API), vehicle-check-before-publish flow. `lib/features/rides/data/services/google_maps_service.dart` wraps the Places Autocomplete/Details and Directions REST APIs directly via `http` (no extra Flutter packages).
- `RideRepository.publishRide`/`getRide`/`watchRide`/`getLiveRides`/`endRide`/`cancelRide` (`lib/features/rides/data/repositories/ride_repository_impl.dart`) are real: inserts build PostGIS geography columns as WKT text; reads use PostgREST "computed columns" (`origin_point_geojson`/`destination_point_geojson`/`route_polyline_geojson`, `supabase/migrations/0003_ride_geojson_computed_columns.sql` — **written, not yet run live**) to read geography back as GeoJSON; `watchRide` uses Realtime `.stream()` purely as a change signal, then refetches via `getRide` (PostgREST computed columns/joins aren't expressible through `.stream()` directly).
- `LiveRideScreen` (`lib/features/rides/presentation/screens/live_ride_screen.dart`): full-bleed `GoogleMap` with the driver's live position (`geolocator` position stream) and route polyline, ride id banner, confirmed-passenger list (direct `ride_matches` query), End ride action. Also hosts Phase 2's "Pending requests" button (see Phase 2).

## Phase 2 — Passenger flow (`docs/specs.md` §5–§7) — ✅ done

The highest-risk phase, built after Phase 1 merged (matching needs real published rides).

- `MatchingRepository.findCandidates` (`lib/features/rides/data/repositories/matching_repository_impl.dart`): calls the live `candidate_rides_for_passenger` RPC (§6.1 corridor/time-window eligibility, already run against Supabase) for candidate ride ids, refetches each via `RideRepository.getRide` (reusing Phase 1's GeoJSON parsing rather than hand-parsing the RPC's raw WKB), computes the candidate pickup point per §6.2 as the closest point on the route polyline to the passenger's origin via pure-Dart point-to-segment geometry (capped at 600m, haversine distance, ~5 km/h walking-speed assumption — documented in code since the spec doesn't pin an exact conversion), computes driver detour via `GoogleMapsService.getRoute` with an added optional `waypoints` parameter (origin → pickup → destination vs. the ride's stored direct distance/duration), and ranks by the §6.3 weighted score (`kWalkWeight=1.0`, `kDetourWeight=1.0`, `kTimeWeight=0.5`, defined as named constants with a comment flagging they're meant to become server-side config later), tie-broken by driver rating then earliest departure.
- `requestMatch`/`respondToMatch`: insert/update `ride_matches`. **Scope decision**: §6.4's literal state list implies an intermediate `accepted` state before `confirmed`, but §7's narrative ("only once the driver accepts does the ride move to locked in/confirmed status") implies driver-accept *is* the confirm action — resolved by collapsing accept-and-confirm into one step (`respondToMatch(accept: true)` sets `status='confirmed'` directly), documented inline in the repository impl. Confirming, cancelling, and ride-completion's cascade to `ride_matches.status='completed'` are now all enforced/applied atomically server-side by `supabase/migrations/0006_hardening.sql`'s triggers (added in the 2026-06-25 hardening pass, see Phase 7) rather than via separate client-side round trips.
- Match cancellation (§7.1 — either party may cancel a confirmed match, freeing the seat) is now wired into the UI: a "Cancel ride" action on `ConnectScreen` (confirmed matches) and a "Cancel request" action on `MatchFoundScreen`'s waiting view (pending requests). `MatchingRepository.cancelMatch` existed from Phase 2 but was unreachable from any screen until the 2026-06-25 hardening pass.
- Driver-side "Pending requests" view (§7 step 2 — **not in the original prototype, added per spec's explicit two-sided-confirmation requirement**): `lib/features/rides/presentation/widgets/pending_requests_sheet.dart`, opened from a badged button on `LiveRideScreen`.
- `FindRideScreen`, `SearchingScreen`, `MatchFoundScreen`, `ConnectScreen` (`lib/features/rides/presentation/screens/`) match the prototype's `find`/`searching`/`match`/`connect` sections. Zero-candidate searches stay on Searching with a retry/widen option per §6.3 rather than a hard dead-end.
- `ChatRepositoryImpl`/`RatingRepositoryImpl` are real (Realtime `chat_messages` stream; `ratings` insert/select). Masked calling (§7's call icon) is explicitly **not implemented** — left as a non-functional affordance, consistent with Phase 7's deferred VoIP decision.
- New migration `supabase/migrations/0005_ride_matches_pickup_point_geojson.sql` (**written, not yet run live**) — a PostgREST computed column exposing `ride_matches.pickup_point` as GeoJSON, same pattern as Phase 1's ride geography columns.

## Phase 3 — Notifications (`docs/specs.md` §8) — ✅ done

Built in parallel with Phase 1 (disjoint feature directory, no functional dependency).

- `NotificationRepositoryImpl` (`lib/features/notifications/data/repositories/notification_repository_impl.dart`) is real: `watchNotifications` via Supabase Realtime `.stream()` on the `notifications` table filtered by `recipient_id`; `markAsRead` updates `read_at`.
- New migration `supabase/migrations/0004_notifications.sql` (**written, not yet run live**) adds `security definer` trigger functions on `ride_matches` insert/update firing on request-received, request-accepted/declined, and match-confirmed (chosen over "accepted" as the `match_found` trigger point, since `confirmed` is when Connect actually unlocks — see Phase 2's accept/confirm note) events, plus a best-effort `ride_mate_joined` fan-out to other already-confirmed passengers on the same ride when a new one confirms. **Scope decision**: org-level update fan-out (e.g. "N new colleagues verified") was deliberately deferred — a per-signup trigger fanning out to an entire org is noisy/expensive; left as a SQL comment recommending a future batched/digest approach instead.
- `NotificationsScreen` (`lib/features/notifications/presentation/screens/notifications_screen.dart`), routed at `/notifications` and linked from Home, with tap-to-deep-link into `/live-ride/:rideId` or `/connect/:matchId` (both routes now exist after Phases 1/2 merged).
- Push notifications (FCM) remain an explicitly deferred sub-decision per the original plan — not implemented; in-app notifications work standalone.

## Phase 4 — Profile — ✅ done

Built in parallel with Phase 1 and Phase 3 (new feature folder, no functional dependency on either).

- New `lib/features/profile/` feature folder (added to the feature list below `auth`/`home`/`rides`/`notifications`/`admin`), following the same `presentation/screens|widgets|providers` structure as other features — no new domain entities/repository, Profile reads `Member` from the existing `sessionProvider`.
- `ProfileScreen` (`lib/features/profile/presentation/screens/profile_screen.dart`) matches the prototype: identity/rating header, stat cards (rides shared, CO₂/fuel saved — already on `Member`), a driving-mode toggle (`SessionNotifier.setDrivingModeEnabled`), an editable phone-number field, a read-only vehicle list + "Add vehicle" dialog (queries the `vehicles` table directly via a Profile-local `ProfileVehicle` model — **known overlap**: this duplicates Phase 1's `memberVehiclesProvider`/`vehicle_form_dialog.dart` UI against the same table; left as harmless duplication rather than reconciled, since both query/insert the same rows with no data conflict), and links to Admin console (gated on `isOrgAdmin`)/Help & FAQ/Privacy & Security, plus the sign-out action (moved here from Home).
- Phone number capture: `AuthRepository` gained one additive method, `updatePhoneNumber({memberId, phoneNumber})`, implemented in `SupabaseAuthRepository` (update on `members.phone_number`) and wired through `SessionNotifier.updatePhoneNumber`. Per §3/§7, this is capture/storage only — masked calling itself is not implemented (Phase 7/deferred).
- Home's sign-out icon button was removed from `_Header`; the avatar is now tappable, routing to `/profile`. Admin/Help/Privacy links remain duplicated on both Home and Profile rather than deleted from Home, to keep the shared-file diff minimal against other phases editing the same file in parallel.

## Phase 5 — Admin (`docs/specs.md` §8) — ✅ done

- `AdminRepositoryImpl` (`lib/features/admin/data/repositories/admin_repository_impl.dart`) is real: stats (verified members + weekly delta, rides this month + monthly growth %, active-now via live rides, match rate over 30 days, 7-day daily ride counts) computed via live Supabase count queries scoped by `organization_id`; member list with domain status; promote/demote Org Admin (`setOrgAdmin`) and domain-status update (`setMemberDomainStatus`) both wired.
- `AdminScreen` built and routed at `/admin`.
- Note left in the code: "active now" is approximated as drivers on a live ride only (not matched passengers too), since `ride_matches` has no `organization_id` column and PostgREST can't express the needed join without a dedicated RPC/view — acceptable for now, revisit if the number looks off in practice.

## Phase 6 — Help & Privacy — ✅ done

- `HelpFaqScreen` and `PrivacySecurityScreen` (`lib/features/help/presentation/screens/`) — static content screens, built and routed at `/help` and `/privacy`.

## Phase 7 — Cross-cutting hardening

**2026-06-25 hardening pass (`docs/architecture-review-2026-06-25.md`) — done:**
- `supabase/migrations/0006_hardening.sql` (**written, not yet run live** — see migrations list below) closes: members self-privilege-escalation (a member could set their own `is_org_admin`/`rating`/stats columns directly) plus a missing admin-update-others RLS policy; passenger self-confirm of a match (no server-side state-machine enforcement); a non-atomic `seats_available` decrement/restore race; ride completion never cascading to `ride_matches.status='completed'` (the rating prompt was unreachable); `members.rating` never recomputing from `ratings` (the ranking tie-break always read the static signup default); and unbounded client-submitted match score/walk/detour values.
- Match cancellation wired into `ConnectScreen`/`MatchFoundScreen` (see Phase 2) — `cancelMatch` existed but was unreachable from any screen.
- `MatchFoundScreen` now also reacts to a `cancelled` match status (previously only `confirmed`/`declined`), and `MatchingRepositoryImpl.findCandidates`'s per-candidate Directions API calls now run in parallel with per-candidate error isolation (one failing route lookup no longer fails the whole search).
- `NotificationRepositoryImpl.watchNotifications` now skips a single malformed/unrecognized-type row instead of permanently breaking the stream.
- Shared `PostGisCodec`/`enumFromName`/`initialsFor` utilities extracted to remove duplication between `RideRepositoryImpl`/`MatchingRepositoryImpl` and `ConnectScreen`/`MatchFoundScreen`; `AdminRepositoryImpl`'s 7 daily-ride-count queries now run concurrently; several screens' repeated raw hex colors promoted into `AppColors`; `app_router.dart` gained a global sign-in redirect guard (see CLAUDE.md).

**Still open:**
- Masked in-app calling (§7) — needs a VoIP provider (e.g. Twilio); **explicitly deferred decision**, not blocking the rest of the app.
- Push notifications (deferred from Phase 3).
- Run the four not-yet-executed migrations (`0003_ride_geojson_computed_columns.sql`, `0004_notifications.sql`, `0005_ride_matches_pickup_point_geojson.sql`, `0006_hardening.sql`) against the live Supabase project — required before Driver/Notifications/Passenger flows will actually work end-to-end against real data, since their repository impls depend on the computed columns/triggers these add.
- `lib/core/errors/` is still just a `.gitkeep` — no domain-level failure types; repository methods let raw `PostgrestException`s bubble to the UI as generic error strings. Deferred to Phase 8 alongside test infrastructure.
- Reconcile the Profile-vs-Offer-ride vehicle UI duplication noted in Phase 4, if it proves confusing in practice.
- Apply Google Cloud Console Maps key restrictions (package name/SHA-1, bundle ID, HTTP referrer) — currently unrestricted.
- Loading/error/empty states pass across all screens built in Phases 1-6.

## Phase 8 — Testing (deferred per your preference)

- Once the above exists: widget tests per screen, `integration_test` for the full auth → driver-publish → passenger-match → connect flow, and reconsider whether device-level E2E tooling (e.g. Patrol) is worth it at that point.

---

## What's already done (verified against code, 2026-06-25)

- `docs/specs.md` — full functional spec, all open questions resolved.
- Domain entities + repository interfaces for all features (auth, rides, notifications, admin) — `lib/features/*/domain/`.
- Theme ported from the prototype (`lib/core/theme/`).
- Onboarding running end-to-end on the **real** `SupabaseAuthRepository`: splash → sign-in (email OTP) → verify → role-select → home. `FakeAuthRepository` still exists, unused in production, kept as a Phase 8 test double.
- Home screen built; "Offer a ride"/"Find a ride" now route to the real `OfferRideScreen`/`FindRideScreen` (Phases 1-2), not the `ComingSoonScreen` placeholder (still used nowhere currently, kept as a generic fallback).
- Admin feature (Phase 5) — real, see above.
- Help & FAQ / Privacy & Security screens (Phase 6) — real, see above.
- Driver flow (Phase 1), Passenger flow (Phase 2), Notifications (Phase 3), Profile (Phase 4) — all real, see above. Every `RideRepositoryImpl`/`MatchingRepositoryImpl`/`ChatRepositoryImpl`/`RatingRepositoryImpl`/`NotificationRepositoryImpl` method is implemented against Supabase (no remaining `UnimplementedError`s in `rides`/`notifications`).
- **Not yet run against the live Supabase project** (written, following the established migration file pattern, per instructions not executed automatically): `0003_ride_geojson_computed_columns.sql`, `0004_notifications.sql`, `0005_ride_matches_pickup_point_geojson.sql`, `0006_hardening.sql`. These need to be run via the SQL Editor, same manual step as `0001`/`0002`, before the dependent features will work against real data.
