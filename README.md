# Expense Tracker

Personal expense tracker: **SwiftUI** iOS app + **Vapor** backend, sharing request/response types through a
local Swift package.

> Status: **Day 1** of 2 — backend complete, iOS foundation + auth + offline-first list. See [Roadmap](#roadmap).

## Repository layout

```
ExpenseTracker.xcworkspace        Open this in Xcode (iOS app + backend + shared package)
├── Packages/ExpenseTrackerShared Shared DTOs, validation rules, ISO-8601 coding (Foundation only)
├── Backend/                      Vapor 4 + Fluent + SQLite + JWT
├── iOS/                          SwiftUI app (MVVM + Clean Architecture), project.yml for XcodeGen
└── scripts/seed.sh               Demo user + sample expenses via the REST API
```

## Requirements

- Xcode 15.2+ (iOS 17 SDK), Swift 5.9+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

## Run it

**1. Backend**

```bash
cd Backend
swift run App serve --hostname 0.0.0.0 --port 8080
# health check: curl http://localhost:8080/health
```

SQLite is created next to where you run it (`expense-tracker.sqlite`) and migrations + the predefined
categories are applied on start. Optional env vars: `JWT_SECRET`, `DATABASE_PATH`, `PORT`.

**2. Demo data (optional)**

```bash
./scripts/seed.sh        # creates demo@example.com / password123 with sample expenses
```

**3. iOS app**

```bash
cd iOS && xcodegen generate     # creates ExpenseTracker.xcodeproj from project.yml
open ../ExpenseTracker.xcworkspace
```

Run the `ExpenseTracker` scheme on a simulator. The API URL defaults to `http://localhost:8080`
(`API_BASE_URL` in `iOS/Config/Info-Extra.plist`, or as an environment variable in the Xcode scheme).
On a physical device use your Mac's LAN IP instead.

## Tests

```bash
(cd Packages/ExpenseTrackerShared && swift test)   # validation rules, query encoding
(cd Backend && swift test)                         # auth, categories, expenses, delta sync
```

iOS unit tests: run the `ExpenseTrackerTests` scheme (⌘U) — filter/sort logic, use cases, auth view model.

## API

| Method | Path | Notes |
|---|---|---|
| POST | `/auth/register`, `/auth/login` | Returns `{ token, user }` (JWT, 7 days) |
| GET | `/me` | Validate the stored token |
| GET | `/categories` | Predefined + the user's own |
| POST / PUT / DELETE | `/categories[/:id]` | Custom categories; delete needs `?reassignTo=` if in use |
| GET | `/expenses` | `from,to,categoryIds,minAmount,maxAmount,q,sort,updatedSince,includeDeleted` |
| POST | `/expenses` | Client-generated UUID; re-sending the same id updates (idempotent) |
| PUT / DELETE | `/expenses/:id` | DELETE is a soft delete (tombstone) so other devices can sync it |

Errors always look like `{ "error": true, "reason": "…" }`.

## Architecture

```
Presentation (SwiftUI views, @Observable view models)
      │ calls
Domain (entities, use cases, repository protocols, filter/sort logic)   ← no UI, no network, no DB
      ▲ implemented by
Data (repositories, SwiftData LocalStore actor, API endpoints, mappers)
      │ uses
Core (URLSession API client, Keychain token store, formatters)
```

- **Shared package** is the single source of truth for the wire format *and* the validation rules, so the app gives
  instant feedback with exactly the rules the server enforces.
- **Composition root**: `AppContainer` is the only place that knows concrete types.
- **Offline-first**: the UI reads only from SwiftData. Writes are stored locally with a sync status and uploaded
  by `sync()`; remote changes arrive via delta sync (`updatedSince`) including tombstones.
  Conflict policy: **last-write-wins** on `updatedAt`.
- **Security**: bcrypt password hashes, JWT bearer auth, token stored in the Keychain, every query scoped to the
  authenticated user, logout wipes local data.

## Decisions & trade-offs

- **VND is stored as `Int64`** (no minor unit) — never floating point.
- **Client-generated UUIDs** so offline creation can never collide and retries are idempotent.
- **SQLite** keeps the backend zero-setup; swapping to Postgres only changes `configure.swift` and the driver.
- Future-dated expenses are allowed up to one year ahead (planned spending); earlier than 2000 is rejected.
- Search is case/diacritic-insensitive on the client (`pho` finds `Phở`); on the server it uses SQLite `LIKE`.

## Roadmap

- [x] Backend: auth, categories, expenses, filter/sort/search, delta sync, tests
- [x] iOS: project structure, networking, Keychain, login/register, offline-first list, sort, search, delete
- [ ] Day 2: add/edit form, category picker + custom categories, MapKit location picker, category/date/amount
      filters, sync triggers (reachability), iPad layout, more tests, demo video/screenshots

## Known limitations (Day 1)

- No add/edit screen yet (use `scripts/seed.sh`); sync runs on launch and pull-to-refresh.
- Token refresh is not implemented — after 7 days the user is signed out and signs in again.
- Pending uploads that the server rejects (4xx) stay queued; a "failed" state is planned.
