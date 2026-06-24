# WendMe — Functional Specification

WendMe is a trusted, hyper-local carpooling app for colleagues. Membership is restricted to people whose work email matches a recognised company domain, so every rider and driver is a verified colleague — never the general public. The app is cross-platform, built with Flutter.

## 1. Goals

1. Allow users to register and be validated via their company email domain, so only trusted, known colleagues can join — never the general public.
2. Support two roles per user — **Driver** and **Passenger** — switchable at any time; most members use both depending on the day.
3. Let a driver publish a ride from a source to a destination (typically home ↔ workplace), visible only to verified colleagues from the same organisation, and start/track that ride live.
4. Let a passenger enter an origin/destination and be matched against active drivers travelling the same route.
5. Notify matched driver and passenger so they can agree on pickup time/place and coordinate directly.
6. When multiple drivers match a passenger's route, rank/select by proximity and minimal added distance/detour for both parties.
7. Make pickup-point and timing logic robust enough that driver and passenger reliably connect at the agreed point and time.
8. Use Google Maps APIs extensively for geocoding, routing, distance/ETA, and live location.
9. Provide a proper user-management module covering authentication and company-email verification.
10. Provide an admin module per organisation for member management and site/usage statistics.
11. Provide Help & FAQ, Privacy, and Security information.

## 2. User roles

- **Member (Driver and/or Passenger)** — a verified employee of a registered organisation. Can switch between "driving mode" and "passenger mode" freely; both roles share one profile, rating, and ride history.
- **Org Admin** — a member with elevated access to their organisation's admin console (member management, usage stats). The first member to register from a new domain automatically becomes that organisation's initial Org Admin (see §3) and can later promote other members to Org Admin.
- **Platform Admin** is out of scope for v1. There is no cross-org dashboard; abuse/support escalations are handled operationally (direct backend access) by the WendMe team, not through a built UI. Revisit only if/when multiple organisations need centrally managed oversight.

## 3. Onboarding & authentication

Flow: **Splash → Work-email sign-in → OTP verification → Role/mode select → Home**.

- **Splash**: brand intro, single CTA to get started or sign in.
- **Sign in**: user enters their work email. The email domain is checked against a registry of recognised organisations:
  - If the domain is recognised, show a confirmation card (e.g. "Northwind Logistics — recognised, 412 colleagues already on WendMe") before sending the code.
  - If the domain is **not** recognised, the user is offered **self-serve organisation creation**: they verify their own email via OTP as normal, and on success a new organisation record is created for that domain with this user as its initial Org Admin. The org is active immediately — no manual platform-side review gates a brand-new org. This keeps the funnel frictionless (no sales/ops bottleneck) while still requiring real email ownership.
  - Individual members can still be placed in a **"Pending domain check"** status by their Org Admin (shown in the admin console, §8) for edge cases — e.g. an email that matches the domain loosely (alias, contractor sub-address) and warrants manual confirmation before that member can publish or join rides. This is an org-level moderation control, not a platform gate.
- **OTP verification**: 6-digit code sent to the work email, entered as a 6-box OTP input, with resend cooldown (~24s in mockup). Copy reassures the user the email is only used for verification and never shared with other riders. **All OTPs in WendMe are sent by email only** — there is no SMS/phone-based OTP anywhere in the app (sign-in, password/session recovery, or any other verification step all go through the verified work email).
- **Phone number** is collected separately (e.g. during profile setup, optional or required per organisation policy) and is used **exclusively to enable in-app masked calling** (§7) between a matched driver and passenger. It is never used for authentication or OTP delivery, and — consistent with the masked-calling design — is never shown directly to the other party.
- **Role/mode select**: after verification, user picks **"I'm driving"** or **"I need a ride"** for the current session. This is a per-session mode toggle, not a permanent account role — it can be changed later from Home or Profile ("Driving mode" toggle).
- Auth and verification are session-aware: the home screen recognises returning members directly via a persisted session/refresh token; re-verification via OTP (always by email) is only required if the session token has expired or been revoked (e.g. after a long period of inactivity or a manual sign-out).

## 4. Driver flow — offer a ride

1. From Home, driver taps **"Offer a ride"**.
2. Enters/edits **From** and **To** addresses (defaults to home → workplace, prefillable from a saved "usual route").
3. Sets **Departure time** and **Seats open** (capacity).
4. App calls Google Maps Directions API to compute the route, shown on a map preview with distance and ETA (e.g. "via ORR · 18.2 km · 22 min").
5. Driver taps **Publish ride** → ride status becomes **live**, visible to other verified members of the same organisation whose passenger search overlaps this route.
6. **Live ride screen**: full-bleed map with the driver's live position, current pickup target highlighted, and a list of matched passengers with their pickup time and added detour (e.g. "+4 min"). Driver can open chat/navigation per passenger, or **End ride**.
7. Ride identifiers are shown to the driver (e.g. `RIDE #NW-2241`) for support/traceability.

## 5. Passenger flow — find a ride

1. From Home, passenger taps **"Find a ride"** (or uses the **"Find today's ride"** shortcut on a recognised usual route).
2. Enters/confirms **origin** and **destination** (origin defaults to a saved address like "Home").
3. Chooses **when**: Now / a specific time (e.g. 8:40 AM) / Later.
4. Reassurance copy confirms only colleagues from the same organisation will see the request.
5. Taps **Search trusted drivers** → **Searching/matching screen**: animated radar-style map while the backend compares active drivers on overlapping routes.
6. **Match found screen**: shows the best-ranked driver (name, verification badge, rating, org, tenure, vehicle make/model/colour, plate number), the **suggested pickup point** with walking distance/time (e.g. "3 min walk · 220 m"), and trip stats: total trip time, passenger's walk distance, and driver's added detour.
7. Passenger taps **Request to join**, sending a request to the driver with the proposed pickup point, time, and distance/detour stats. The match is **not** auto-confirmed — the driver must explicitly accept (or decline/counter-propose) before the ride is locked in.

## 6. Matching & pickup-point logic

### 6.1 Candidate eligibility

A driver's ride is an eligible candidate for a passenger's search only if **all** of the following hold:

- The ride status is **Live** (published and not yet ended/cancelled, see §6.4) and has at least one open seat.
- Driver and passenger belong to the **same organisation**.
- The passenger's origin and destination both lie within a configurable corridor distance (e.g. 1 km, tunable) of the driver's route polyline — i.e. genuine route overlap, not just same general direction.
- The pickup point's ETA falls within the passenger's requested time window: exactly matching for "Now" (within a few minutes), or within a configurable tolerance (e.g. ±10 min) of a specific requested time. "Later" requests are matched against any driver departing within the rest of that day.

### 6.2 Candidate pickup point

For each eligible driver, the candidate pickup point is the point on the driver's route polyline that **minimizes the passenger's walking distance** to it, subject to a maximum walking distance cap (e.g. 600 m) — if no point on the route falls within that cap, the driver is not a candidate. The driver's **detour** is the extra distance/time to route via that pickup point versus their direct route, computed via the Google Maps Directions API.

### 6.3 Ranking formula

Each eligible candidate gets a single combined score, lower is better:

```
score = (passenger_walk_minutes * W_walk) + (driver_detour_minutes * W_detour) + (time_window_deviation_minutes * W_time)
```

- Default weights: `W_walk = 1.0`, `W_detour = 1.0`, `W_time = 0.5` — passenger effort and driver detour are weighted equally; lateness/earliness relative to the requested time matters but less. These are tunable constants, not hardcoded forever — expose them as server-side config so they can be adjusted from real usage data without a release.
- Ties are broken by higher driver rating, then by earliest departure.
- The passenger sees the top-ranked match first (as in the prototype's "Best match · closest pickup"); the next-ranked candidates are surfaced if the top match is declined (see §7).
- If **zero** candidates are eligible, the passenger stays on the searching screen with an option to widen the time window or be notified when a match becomes available (background search), rather than a hard dead-end.

### 6.4 Ride status values

A ride (driver-published) moves through: **Draft** (being created, not yet published) → **Live** (published, visible to search, accepting requests) → **Full** (seats = 0; still visible to already-matched passengers, hidden from new searches) → **Completed** (driver reaches destination / ends the ride) → **Cancelled** (driver cancels before completion). A request/match between one driver and one passenger moves through: **Requested** → **Accepted** or **Declined** → (if accepted) **Confirmed** → **Completed** or **Cancelled** (cancelled by either party before the ride completes).

## 7. Coordination (post-match)

Matching requires **explicit confirmation from both parties**, not auto-confirm:

1. Passenger sends a **request** showing the proposed pickup point, pickup time, passenger walk distance, and driver detour.
2. Driver sees the incoming request with the same details and must **Accept** or **Decline** (a counter-proposal — e.g. a different pickup point/time — is a possible future enhancement, not in v1 unless specified otherwise).
3. Only once the driver accepts does the ride move to **locked in / confirmed** status and the Connect screen unlocks for both parties.
4. If the driver declines, the passenger returns to the match list / searching state to consider the next-ranked candidate.

Once confirmed:

- A **Connect screen** is shown to both parties with:
  - The other party's name, verification badge, and live ETA/status ("On the way · 4 min").
  - The **confirmed pickup point and time**, locked in.
  - A lightweight **in-app chat** for last-mile coordination (e.g. confirming vehicle description, clothing, exact spot).
  - A **timeline** of ride milestones: request accepted → driver en route to pickup → arrival at destination, each with timestamps (done/now/upcoming states).
- The call icon in the header initiates **in-app masked calling** (e.g. via a VoIP provider such as Twilio), using each member's stored phone number (§3) behind the scenes. Real phone numbers are never exchanged between members — phone is the one piece of contact info used solely for this purpose, never for OTP/login.

### 7.1 Cancellation & no-shows

- A passenger may cancel a **Confirmed** match at any time before the ride completes; this frees their seat, immediately notifies the driver, and the passenger's request returns to the searching state (re-matched against the next-ranked candidate if they choose to search again).
- A driver may cancel an individual confirmed passenger (e.g. plans changed) or **cancel the whole ride**; either action notifies all affected passengers immediately so they can re-search.
- No-shows (either party fails to appear at the pickup point) are handled via the existing **rating system** in v1 — the other party can leave a low rating and a free-text note; there is no automated penalty/suspension system yet. This is intentionally lightweight for v1 and can be hardened later if abuse patterns emerge.

## 8. Other modules

- **Home**: personalized greeting, a "usual ride" card with live status and one-tap search, quick actions for Offer/Find, and a list of currently active drivers nearby with distance and verification badges. The "usual route" is a **saved template** (from/to/time a member fills in once) used to prefill the Offer/Find forms — in v1 a driver still **manually publishes each day's ride** from that template; automatic recurring/scheduled publishing (e.g. "every weekday at 8:40") is a future enhancement, not v1.
- **Payments**: out of scope for v1. WendMe is a non-monetary, goodwill carpool between colleagues — no fare, cost-split, or in-app payment flow.
- **Notifications**: match found, ride-mate joined (with prompt to rate), and org-level updates (e.g. new verified colleagues). Tapping a notification deep-links to the relevant screen (e.g. connect).
- **Profile**: identity, rating, lifetime stats (rides shared, CO₂ saved, fuel saved), a "Driving mode" toggle, and links to Admin console (if org owner/admin), Help & FAQ, and Privacy & Security.
- **Admin console** (per organisation): verified member count and trend, rides-this-month and trend, currently-active members/drivers, match rate, a 7-day rides chart, and a member management list with status (Active / Pending domain check) and role.
- **Help & FAQ / Privacy & Security**: a "Verified-only community" explainer plus FAQ entries covering who can see rides (home address is never shown, only the agreed pickup point), how the closest driver is chosen, dual driver/passenger role switching, and what data is stored (work email, trip history, ratings; live location only during an active ride, deleted afterwards). Links out to a full Privacy Policy and Contact support.

## 9. Decisions log

For traceability, the following were originally open questions and have since been decided (dated so future revisits have context):

- **2026-06-24** — Matching requires explicit two-sided confirmation (§7), not auto-confirm.
- **2026-06-24** — Organisation provisioning is self-serve on first verified email from a new domain (§3); per-member "pending domain check" is a separate, org-level moderation control (§8).
- **2026-06-24** — Ranking formula defined as a weighted score over passenger walk time, driver detour time, and time-window deviation, with tunable server-side weights (§6.3).
- **2026-06-24** — Ride/match lifecycle and states enumerated (§6.4); cancellation/no-show handling is rating-based only for v1 (§7.1).
- **2026-06-24** — Recurring rides deferred: "usual route" is a prefill template, not an auto-scheduler (§8).
- **2026-06-24** — Payments are out of scope for v1 (§8).
- **2026-06-24** — No platform-wide admin role for v1; abuse/support handled operationally (§2).
- **2026-06-24** — In-connect calling is in-app/masked, not raw phone number exchange (§7).
- **2026-06-24** — Backend: Supabase (Postgres + PostGIS for matching, Realtime for chat/notifications/live ride). Maps: Google Maps (Directions/Places/Geocoding) integrated from the start, no mock-map phase. See `docs/build-plan.md` for the phased rollout and Phase 0 prerequisites.
