# Expense Tracker

Personal expense tracker: **SwiftUI** iOS app + **Vapor** backend, sharing request/response types and validation
rules through a local Swift package. Works **offline-first**.

## Demo

[▶ Watch the demo video](docs/demo.mp4)

| Sign in | Expenses | Add expense | Location |
|:--:|:--:|:--:|:--:|
| <img src="docs/screenshots/login.png" width="180"> | <img src="docs/screenshots/list.png" width="180"> | <img src="docs/screenshots/form.png" width="180"> | <img src="docs/screenshots/location.png" width="180"> |

| Categories | Filters | Offline | Dark mode |
|:--:|:--:|:--:|:--:|
| <img src="docs/screenshots/categories.png" width="180"> | <img src="docs/screenshots/filters.png" width="180"> | <img src="docs/screenshots/offline.png" width="180"> | <img src="docs/screenshots/dark.png" width="180"> |

**iPad (split view)**

<img src="docs/screenshots/ipad.png" width="520">

## Features

- Email/password registration and login (bcrypt + JWT, token kept in the Keychain)
- Add, edit and delete expenses: title, amount (VND), date, category, location (MapKit), notes
- Predefined categories + **custom categories** (name, SF Symbol, color); deleting a category in use asks where its expenses should go
- List grouped per day with daily subtotals and a total; **sort** (date, amount, title), **search** (title / notes / place, diacritic-insensitive), **filter** (categories, period presets or custom range, amount range)
- **Offline support**: everything works without a connection; changes are queued and synced when the network is back
- iPhone and iPad (split view), portrait and landscape, Dark Mode, Dynamic Type
- Validation with inline messages; every failure path has user-facing feedback

## Repository layout

```
ExpenseTracker.xcworkspace        Open this in Xcode (iOS app + backend + shared package)
├── Packages/ExpenseTrackerShared Shared DTOs, validation rules, ISO-8601 coding (Foundation only)
├── Backend/                      Vapor 4 + Fluent + SQLite + JWT
├── iOS/                          SwiftUI app (MVVM + Clean Architecture), project.yml for XcodeGen
├── scripts/                      seed.sh (demo data), demo.sh (screenshots / screen recording)
└── docs/                         TESTING.md, screenshots
```

## Requirements

- Xcode 16+ (iOS 17 SDK), Swift 5.9+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) only if you change `iOS/project.yml` (the generated project is committed)

## Run it

**1. Backend**

```bash
cd Backend
swift run App serve --hostname 0.0.0.0 --port 8080
# health check: curl http://localhost:8080/health
```

SQLite is created next to where you run it (`expense-tracker.sqlite`); migrations and the predefined categories are
applied on start. Optional env vars: `JWT_SECRET`, `DATABASE_PATH`, `PORT`.

**2. Demo data (optional)**

```bash
./scripts/seed.sh        # creates demo@example.com / password123 with sample expenses
```

**3. iOS app**

```bash
open ExpenseTracker.xcworkspace   # run the ExpenseTracker scheme on an iOS 17+ simulator
```

The API URL defaults to `http://localhost:8080` (`API_BASE_URL` in `iOS/Config/Info-Extra.plist`, or an environment
variable in the Xcode scheme). On a physical device use your Mac's LAN IP.

> If you ran an older build of the app, delete it from the simulator first (the local database schema changed).

## Tests

```bash
(cd Packages/ExpenseTrackerShared && swift test)
(cd Backend && swift test)
# iOS: scheme ExpenseTrackerTests (⌘U)
```

See [docs/TESTING.md](docs/TESTING.md) for what is covered and the manual device/offline checklist.

## API

| Method | Path | Notes |
|---|---|---|
| POST | `/auth/register`, `/auth/login` | Returns `{ token, user }` (JWT, 7 days) |
| GET | `/me` | Validate the stored token |
| GET | `/categories` | Predefined + the user's own |
| POST / PUT / DELETE | `/categories[/:id]` | POST is idempotent on the client-generated id; DELETE needs `?reassignTo=` if the category is in use |
| GET | `/expenses` | `from,to,categoryIds,minAmount,maxAmount,q,sort,updatedSince,includeDeleted` |
| POST | `/expenses` | Client-generated UUID; re-sending the same id updates (idempotent) |
| PUT / DELETE | `/expenses/:id` | DELETE is a soft delete (tombstone) so other devices can sync it |

Errors always look like `{ "error": true, "reason": "…" }`.

## Architecture

```
Presentation (SwiftUI views, @Observable view models)
      │ calls
Domain (entities, use cases, repository protocols, filter/sort/validation logic)   ← no UI, no network, no DB
      ▲ implemented by
Data (repositories, SwiftData LocalStore actor, SyncEngine, API endpoints, mappers)
      │ uses
Core (URLSession client, Keychain token store, connectivity monitor, MapKit helpers, formatters)
```

- **Shared package** is the single source of truth for the wire format *and* the validation rules, so the app gives
  instant feedback with exactly the rules the server enforces.
- **Composition root**: `AppContainer` is the only place that knows concrete types.
- **Security**: bcrypt password hashes, JWT bearer auth, token in the Keychain, every query scoped to the authenticated
  user, logout wipes local data.

### Offline-first sync

```
 UI ──reads──▶ SwiftData (LocalStore actor)
 UI ──writes─▶ LocalStore  (row marked pendingUpsert / pendingDelete)
                   │
        SyncEngine │  triggers: app launch · pull-to-refresh · foreground · after every write ·
                   │            connectivity regained (NWPathMonitor) · retry timer
                   ▼
        push categories → push expenses → pull deltas (updatedSince)
```

- **Coalescing**: concurrent requests join the run in progress and cause at most one follow-up pass.
- **Ordering**: categories are uploaded before expenses; an expense whose category is still pending waits.
- **Failure handling**: offline → wait for connectivity; 5xx → retry with back-off (5 s, 15 s, 45 s, 2 min);
  4xx → the row is marked *failed* with the server's message (shown in the list and detail, not retried until the user
  edits or deletes it).
- **Conflicts**: last-write-wins on `updatedAt`. A newer unsynced local edit survives an older remote change.
- **Deletes** are soft on the server (tombstones) and hidden immediately on the device; a 404 on delete counts as done.
- **Idempotency**: client-generated UUIDs + upsert-style POST, so retries after a lost response never duplicate rows.

## Decisions & trade-offs

- **VND is stored as `Int64`** (no minor unit), never floating point.
- **SQLite** keeps the backend zero-setup; swapping to Postgres only changes `configure.swift` and the driver.
- **SwiftData** (iOS 17+) behind an actor, so the UI never touches a store on the main thread; the domain layer only
  sees value types.
- Future-dated expenses are allowed up to one year ahead (planned spending); earlier than 2000 is rejected.
- Search is case/diacritic-insensitive on the client (`pho` finds `Phở`); on the server it uses SQLite `LIKE`.
- Custom categories can be created offline; **deleting** one needs a connection because expenses may have to move.
- `NavigationSplitView` gives the iPad layout and the iPhone stack from one implementation.

## Known limitations

- No token refresh: after 7 days the user is signed out and signs in again.
- No pagination: the full expense list is kept locally and filtered in memory (fine for personal use).
- Renaming a custom category is not in the UI yet (the API supports `PUT /categories/:id`).
- Conflict resolution is last-write-wins; there is no per-field merge.
- Only one currency (VND).

## Roadmap

- [x] Backend: auth, categories, expenses, filter/sort/search, delta sync, tests
- [x] iOS foundation: networking, Keychain, login/registration, offline-first list
- [x] Add/edit form with validation, category picker and custom categories, MapKit location picker
- [x] Filters (category, period, amount), per-day grouping with totals
- [x] Sync engine: connectivity monitoring, coalescing, back-off, failed-state handling
- [x] iPad split view, landscape, Dark Mode, Dynamic Type
- [x] Unit tests for domain logic, view models, repositories and sync engine
- [ ] Demo video and screenshots (`scripts/demo.sh`)
