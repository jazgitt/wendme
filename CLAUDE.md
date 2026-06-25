# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project status

`wendme` is a Flutter mobile app scaffolded with a feature-first folder structure. The `android/` and `ios/` platform directories have been generated via `flutter create .` and contain real platform projects.

Functional specs live in `docs/specs.md` — read it before implementing features; it defines the ranking/matching algorithm, ride and match state machines, org provisioning, and what's explicitly out of scope for v1 (payments, platform-wide admin, recurring rides). The interactive prototype (`docs/prototype/wendme-prototype.html`) is the source of truth for screens and flows. Domain entities under `lib/features/*/domain/entities/` are scaffolded to match `docs/specs.md` — keep them in sync if the spec changes. `docs/build-plan.md` has the phased roadmap (backend: Supabase, maps: Google Maps from the start) from current state to a fully wired app — check it for what phase/feature is next and its prerequisites before starting new work.

## Commands

(Require the Flutter SDK on PATH.)

- `flutter pub get` — install dependencies
- `flutter run` — run the app on a connected device/emulator
- `flutter test` — run all tests
- `flutter test test/path/to/file_test.dart` — run a single test file
- `flutter analyze` — static analysis / lint (rules from `analysis_options.yaml`, based on `flutter_lints`)

## Architecture

Feature-first layout under `lib/`:

- `lib/core/` — app-wide, cross-feature code: `constants/`, `theme/`, `utils/`, `widgets/` (shared widgets), `routing/`, `services/`, `errors/`.
- `lib/features/<feature>/` — one folder per feature (`auth`, `home`, `rides`, `notifications`, `admin`, `profile`), each split into:
  - `domain/entities/` — plain immutable entity classes (no codegen/serialization yet)
  - `domain/repositories/` — abstract repository interfaces consumed by presentation/business logic; these define *what* data operations exist, independent of backend choice
  - `data/repositories/` — concrete `*RepositoryImpl` classes implementing the domain interfaces, taking a single `ApiClient` (`lib/core/services/api_client.dart`, wraps the real `SupabaseClient`) constructor dependency. `auth`'s `SupabaseAuthRepository`, `rides`' `RideRepositoryImpl`/`MatchingRepositoryImpl`/`ChatRepositoryImpl`/`RatingRepositoryImpl`, and `notifications`' `NotificationRepositoryImpl` are all wired up and live; `profile` has no repository of its own (reads `Member` from `auth`'s `sessionProvider` and reuses `AuthRepository` directly, including the additive `updatePhoneNumber` method).
  - `presentation/` — `screens/`, `widgets/`, and `providers/` for that feature's UI
- Entity ownership: `auth` owns `Member`/`Organization`/`MemberDomainStatus`; `rides` owns `Ride`, `RideMatch`, `PassengerSearch`, `Vehicle`, `Address`/`GeoPoint`, `ChatMessage`, `Rating`, and the `RideStatus`/`MatchStatus`/`TimeMode` enums; `notifications` owns `AppNotification`/`NotificationType`; `admin` owns `AdminStats`. `profile` owns no entities of its own (a small local `ProfileVehicle` read model exists for its vehicle-list UI, querying the `vehicles` table directly rather than reusing `rides`' `Vehicle`/`VehicleRepository`-shaped code — a known, harmless UI duplication between Profile's vehicle list and the Offer-ride flow's vehicle form, both against the same `vehicles` table). Cross-feature references use plain string ids (e.g. `Ride.driverId`), not object references, to keep features decoupled.
- Repository ownership: `AuthRepository` (auth); `RideRepository`, `MatchingRepository`, `ChatRepository`, `RatingRepository` (rides — split by responsibility rather than one giant repository, since publishing a ride, matching, chat, and rating are independent concerns per `docs/specs.md` §4-§7); `NotificationRepository` (notifications); `AdminRepository` (admin, depends on `auth`'s `Member`/`MemberDomainStatus` for member management). `profile` has no repository.
- `lib/l10n/` — localization resources.
- `test/` mirrors `lib/` (`test/core/`, `test/features/`).
- `assets/images/`, `assets/icons/`, `assets/fonts/` — static assets, registered in `pubspec.yaml`.

Most feature subfolders currently only contain a `.gitkeep` placeholder — populate them as real features are built out, and remove the placeholder once a folder has real content.

## State management, navigation, theming

- **State**: Riverpod (`flutter_riverpod`). Each feature exposes its providers from `presentation/providers/<feature>_providers.dart`. The auth session lives in `sessionProvider` (`AsyncNotifierProvider<SessionNotifier, Member?>` in `lib/features/auth/presentation/providers/auth_providers.dart`) — `null` means signed out; screens watch this rather than holding their own auth state.
- **Navigation**: `go_router`, configured in `lib/core/routing/app_router.dart` (routes listed in `AppRoutes`). Navigation between auth steps is imperative (`context.go`) driven by each screen's own logic (e.g. splash reads `sessionProvider` once and routes to sign-in or home) rather than a global `redirect` — kept simple for the current onboarding-only scope; revisit if more routes need guarding.
- **Theming**: `lib/core/theme/` (`app_colors.dart`, `app_text_styles.dart`, `app_radii.dart`, `app_theme.dart`) ports the exact design tokens from `docs/prototype/wendme-prototype.html`'s CSS (`:root` variables, Plus Jakarta Sans / JetBrains Mono via `google_fonts`). When building new screens, reuse these tokens rather than hardcoding colors/fonts so the app stays visually consistent with the prototype.
- **Backend**: Supabase. `lib/core/config/env.dart` loads `SUPABASE_URL`/`SUPABASE_ANON_KEY`/`GOOGLE_MAPS_API_KEY` from a gitignored `.env` (`.env.example` is the committed template — copy it and fill in real values, never commit `.env`). `main()` calls `Env.load()` then `Supabase.initialize()` before `runApp`. Schema + RLS + the self-serve org-provisioning trigger live in `supabase/migrations/0001_init_schema.sql` (run manually via the Supabase SQL Editor — no CLI/migration tooling wired up yet).
- **`authRepositoryProvider`** now returns `SupabaseAuthRepository` (real backend). `FakeAuthRepository` still exists in the same folder but is unused in production — keep it around as a candidate test double for Phase 8 rather than deleting it.
- **Tests need Supabase context**: any widget test that mounts a screen reading `sessionProvider` will hit `SupabaseAuthRepository`, which requires `Supabase.initialize()` (never called in plain `flutter_test`, only in `main()`). `test/widget_test.dart`'s smoke test is currently `skip: true` for this reason — fix is a dedicated Phase 8 concern (mock `ApiClient`/`AuthRepository` or initialize a test Supabase instance), not something to improvise per-test.
- **Built so far**: onboarding (`splash` → `sign-in` → `verify` → `role` → `home`), Admin console, Help & FAQ / Privacy & Security, Driver flow (vehicle setup, `OfferRideScreen`, `LiveRideScreen`), Passenger flow (`FindRideScreen` → `SearchingScreen` → `MatchFoundScreen` → `ConnectScreen`, two-sided request/accept confirmation, driver-side pending-requests view, chat, post-ride rating), Notifications (`NotificationsScreen`, Realtime-backed, deep-links into ride/match screens), and Profile (`ProfileScreen` — stats, driving-mode toggle, vehicle list, phone capture, sign-out) — all running against the real Supabase backend. Three migrations are written but **not yet run live**: `supabase/migrations/0003_ride_geojson_computed_columns.sql`, `0004_notifications.sql`, `0005_ride_matches_pickup_point_geojson.sql` (run them via the SQL Editor, same manual step as `0001`/`0002`, before the dependent reads will work against real data). Remaining: Phase 7 (cross-cutting hardening — masked calling, push notifications, running the above migrations) and Phase 8 (testing), per `docs/build-plan.md`.
