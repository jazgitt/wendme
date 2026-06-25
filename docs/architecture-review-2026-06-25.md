# wendme — Architecture & Code Review (2026-06-25)

**Update (same day):** all findings below have been fixed except C10/C11 (deferred — see "Deferred" section at the end). Fixes landed in `supabase/migrations/0006_hardening.sql` plus the Dart changes referenced inline; see `CLAUDE.md` and `docs/build-plan.md` Phase 7 for the consolidated summary. The original findings are kept below for the record, each now marked ✅ Fixed.

**Scope:** full codebase review covering data/domain/repository layer, presentation/state management, spec alignment, and a targeted bug/DRY/security pass via parallel exploration and code-review agents.

**Bottom line:** the codebase is unusually well-disciplined — consistent layering, every nontrivial decision documented with a comment tracing back to `docs/specs.md`, and CLAUDE.md's claims about project state check out against the actual code. The issues below are concentrated in three areas: two real RLS security holes, an unfinished match lifecycle (completion + cancellation), and a handful of DRY/efficiency cleanups. Nothing found suggests a redesign — these are fixes, not rework.

## What's solid (no action needed)

Repository/entity layering, cross-feature string-id convention, the matching/ranking algorithm vs spec §6, RLS's `SECURITY DEFINER` recursion-avoidance pattern, the org-provisioning trigger, admin console scope, and the deliberate v1 exclusions (payments, masked calling, push notifications, recurring rides) are all faithfully and consistently implemented.

---

## 🔴 Security

| # | Issue | Location | Severity | Status |
|---|---|---|---|---|
| S1 | Any member can self-promote to org admin — `update own member row` RLS policy has no `with check`, so a client can `UPDATE members SET is_org_admin = true WHERE id = auth.uid()` directly, bypassing the app UI. Same gap lets a member edit their own `rating`/stats columns. | `supabase/migrations/0001_init_schema.sql:249-250` | High | ✅ Fixed — `guard_member_privileged_columns` trigger + `current_member_is_org_admin()`/new admin-update policy in `0006_hardening.sql` |
| S2 | Passenger can self-confirm a match without driver consent — `ride_matches` update policy lets either party update any column with no state-machine check; a passenger can set `status='confirmed'` directly, skipping spec §7's two-sided confirmation (and fires a real notification to the driver). | `supabase/migrations/0001_init_schema.sql:272-273` | High | ✅ Fixed — `guard_ride_match_transition` trigger in `0006_hardening.sql` |
| S3 | Client fully controls match score/pickup-point fields on insert — nothing server-side recomputes or bounds `score`, walk/detour minutes, or `pickup_point`; a malicious passenger could fabricate a winning score. | `lib/features/rides/data/repositories/matching_repository_impl.dart:182-206` | Medium | ✅ Fixed (bounded, not recomputed) — `check` constraints on `ride_matches` in `0006_hardening.sql`. Full server-side score recomputation (re-running the ranking geometry/Directions-API call in Postgres) is a larger v2 item, not done here. |

---

## 🟠 Functional gaps — match lifecycle is incomplete

| # | Issue | Location | Severity | Status |
|---|---|---|---|---|
| F1 | `ride_matches.status` never reaches `'completed'` — `RideRepositoryImpl.endRide` only updates `rides.status`. `ConnectScreen`'s rating prompt is gated on `match.status == MatchStatus.completed`, making it unreachable in practice. | `ride_repository_impl.dart:128-137`, `connect_screen.dart:121,132,362` | High | ✅ Fixed — `complete_ride_matches` trigger cascades `rides.status='completed'` to confirmed matches, in `0006_hardening.sql` |
| F2 | `cancelMatch` is implemented but never called from any screen — spec §7.1's cancellation flow is unreachable from the UI. Even if wired up, it never restores `seats_available` or un-fulls a ride. | `matching_repository_impl.dart:262-274` | High | ✅ Fixed — "Cancel ride"/"Cancel request" UI added to `ConnectScreen`/`MatchFoundScreen`; seat restore now atomic in `guard_ride_match_transition` (`0006_hardening.sql`) |
| F3 | `MatchFoundScreen` only branches on `confirmed`/`declined`, not `cancelled` — a passenger whose match gets cancelled after confirmation is left stuck on screen with no navigation. | `match_found_screen.dart:366-374` | High | ✅ Fixed — `_WaitingForDriverView` now also handles `MatchStatus.cancelled` |
| F4 | `members.rating` is never recomputed from the `ratings` table after `RatingRepositoryImpl.submitRating` — the §6.3 ranking tie-breaker effectively always compares the same default `5.0` for every driver. | `rating_repository_impl.dart:16-25`, `matching_repository_impl.dart:304-314` | Medium | ✅ Fixed — `recompute_member_rating` trigger in `0006_hardening.sql` |
| F5 | `requestMatch` doesn't re-check seat availability/ride status at insert time — a stale candidate held client-side after `findCandidates` can be requested against an already-full or ended ride. | `matching_repository_impl.dart:182-206` | Medium | ✅ Fixed — `guard_ride_match_insert` trigger in `0006_hardening.sql` |
| F6 | Notifications stream throws inside `.map()` on any unrecognized `type` value — one malformed row permanently breaks `notificationsStreamProvider` for that user, a real risk while migrations 0003–0005 aren't yet run live. | `notification_repository_impl.dart:26-30,63-80` | Medium | ✅ Fixed — per-row try/catch with `whereType` filtering in `watchNotifications` |
| F7 | `findCandidates` calls the Directions API sequentially per candidate with no error isolation — one failing route call kills the whole search instead of just skipping that candidate. | `matching_repository_impl.dart:108-158` | Medium | ✅ Fixed — `Future.wait` with per-candidate try/catch |
| F8 | `seats_available` decrement in `respondToMatch` is a non-atomic read-then-write; the "driver only accepts one at a time" assumption isn't enforced by the UI (`PendingRequestsSheet` allows tapping Accept on multiple pending requests in quick succession). | `matching_repository_impl.dart:236-256` | Medium (acknowledged in code as v2 item, but not actually enforced) | ✅ Fixed — decrement folded into `guard_ride_match_transition`'s atomic `update rides ...` in the same trigger invocation as the status change |

---

## 🟡 Convention & quality cleanups

| # | Issue | Location | Status |
|---|---|---|---|
| C1 | `_OtherPartyHeader` queries Supabase directly from a widget's `build`, bypassing the repository pattern — the one place this happens in `presentation/` rather than `data/`. | `connect_screen.dart:169-174` | ✅ Fixed — moved to `memberNameProvider`/`memberSummaryProvider`/`rideVehicleProvider` in `rides_providers.dart` |
| C2 | WKT/GeoJSON conversion helpers (`_pointWkt`, `_geoPointFromGeojson`, etc.) duplicated verbatim across two repository impls. | `ride_repository_impl.dart`, `matching_repository_impl.dart` | ✅ Fixed — extracted to `lib/features/rides/data/services/postgis_codec.dart` |
| C3 | `EnumType.values.firstWhere((s) => s.name == value)` status-mapping pattern duplicated in two places, with no shared error handling for an unrecognized value. | `ride_repository_impl.dart:235-237`, `matching_repository_impl.dart:476-478` | ✅ Fixed — extracted to `lib/core/utils/enum_utils.dart`'s `enumFromName` |
| C4 | "Initials from name" UI logic duplicated identically in two screens. | `connect_screen.dart:177-179`, `match_found_screen.dart:193-195` | ✅ Fixed — extracted to `lib/core/utils/initials.dart`'s `initialsFor` |
| C5 | `AdminRepositoryImpl._dailyRideCounts` issues 7 sequential count queries instead of one grouped query or `Future.wait`. | `admin_repository_impl.dart:159-177` | ✅ Fixed — now `Future.wait` |
| C6 | Inconsistent `sessionProvider` consumption — some screens use `.when()` (correct loading/error handling), others use `.value` and silently collapse loading/error into "signed out". | `connect_screen.dart:31`, `find_ride_screen.dart:113`, `match_found_screen.dart:35`, `offer_ride_screen.dart:162,216` | ✅ Fixed where it gated a screen render (`connect_screen.dart`, now `.when()`); the other three sites are action-handler/non-gating reads, not a UI gap — left as-is |
| C7 | No route guards in `app_router.dart` — every screen individually (and inconsistently) checks `session == null`; `/admin`, `/connect/:matchId` etc. are directly reachable while signed out. | `lib/core/routing/app_router.dart` | ✅ Fixed — global `redirect` added (see CLAUDE.md) |
| C8 | Deep-link paths hardcoded as literal strings instead of `AppRoutes` constants, with a stale "may not exist yet" comment. | `notifications_screen.dart:121-125` | ✅ Fixed |
| C9 | Theme tokens incomplete — several hex colors repeated across 4+ files instead of being promoted into `AppColors` (only 11 entries). | `app_colors.dart` vs. `find_ride_screen.dart`, `connect_screen.dart`, `help_faq_screen.dart`, `privacy_security_screen.dart`, `searching_screen.dart`, `profile_screen.dart`, `notifications_screen.dart`, `admin_screen.dart` | ✅ Fixed — `successBorder`/`mutedSlate`/`warningTint`/`warningDeep`/`neutralTint`/`neutralLine` added |
| C10 | Zero test coverage for `rides`/`notifications` features (the most complex state machines in the app); the existing smoke test is `skip: true` but `admin_screen_test.dart` already shows the override pattern that would unblock it. | `test/widget_test.dart:8`, `test/features/admin/.../admin_screen_test.dart` | ⏸ Deferred — Phase 8 per `docs/build-plan.md`, out of scope for this hardening pass |
| C11 | `lib/core/errors/` is empty — no domain-level failure types; all Postgrest/network errors bubble raw to the UI as generic strings. | `lib/core/errors/` | ⏸ Deferred — Phase 8, needs a deliberate error-type design rather than a quick patch |

---

## Deferred

**C10 (test coverage) and C11 (domain error types)** were intentionally left out of this fix pass — both call for upfront design work (a test-double strategy for `rides`/`notifications`; an error-hierarchy design for repository failures) rather than a mechanical fix, and both are already tracked as Phase 8 in `docs/build-plan.md`. Picking them up properly deserves its own pass rather than being squeezed in alongside the S/F/C1-C9 fixes above.

Everything else in this report (S1-S3, F1-F8, C1-C9) is fixed in code/migrations as of this update. The new migration (`supabase/migrations/0006_hardening.sql`) still needs to be **run live** via the Supabase SQL Editor before these fixes take effect against the real database — see `CLAUDE.md` and `docs/build-plan.md` Phase 7.
