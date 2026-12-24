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
- **Offline support**: after the first sign-in everything works without a connection except registration/login and deleting a category; changes are queued and synced when the network is back
- iPhone and iPad (split view), portrait and landscape, Dark Mode, Dynamic Type
- Validation with inline field errors, alerts for failed actions and a status banner for sync problems

## Assignment coverage

| Requirement | Where |
|---|---|
| Email/password registration & login | `AuthController` (bcrypt + JWT), Keychain token store, `AuthView` |
| Add expenses (title, date, amount, category, location, notes) with validation and edge cases | `ExpenseFormView`, shared `ValidationRules` (identical rules on client and server) |
| Predefined categories, choose one, create custom ones | `DefaultCategories`, `CategoryPickerView`, `NewCategoryView` |
| Listing with sort, filter, edit and delete | `ExpenseListView`, `FilterView`, swipe actions, detail view |
| Modern, responsive UI | iPad split view, portrait/landscape, Dark Mode, Dynamic Type |
| Testing and graceful error handling | `docs/TESTING.md`, unit tests in three suites, inline errors, alerts, sync banner |
| README: setup, architecture, demo | this file |
| Backend of my choice, run locally | Vapor + SQLite, no deployment needed (see [Run it](#run-it)) |

## Repository layout

```
ExpenseTracker.xcworkspace        Open this in Xcode (iOS app + backend + shared package)
├── Packages/ExpenseTrackerShared Shared DTOs, validation rules, ISO-8601 coding (Foundation only)
├── Backend/                      Vapor 4 + Fluent + SQLite + JWT
├── iOS/                          SwiftUI app (MVVM + Clean Architecture), project.yml for XcodeGen
├── scripts/                      seed.sh (demo data), demo.sh (screenshots / screen recording)
└── docs/                         TESTING.md, screenshots, demo video
```

## Where to look first

- `iOS/ExpenseTracker/Data/Sync/SyncEngine.swift`: offline sync (coalescing, connectivity triggers, back-off)
- `iOS/ExpenseTracker/Data/Repositories/ExpenseRepositoryImpl.swift`: write queue and upload failure classification
- `Packages/ExpenseTrackerShared/Sources/ExpenseTrackerShared/Validation.swift`: rules shared by client and server
- `Backend/Sources/App/Controllers/ExpenseController.swift`: filtering, idempotent create, soft delete, delta sync
- `iOS/ExpenseTrackerTests/ExpenseRepositoryTests.swift`: offline behaviour tested on an in-memory SwiftData store

## Requirements

- macOS 13+ with Xcode 16 (the app targets iOS 17), Swift 5.9+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) only if you change `iOS/project.yml` (the generated project is committed)

## Run it

**1. Backend**

```bash
cd Backend
swift run App serve --hostname 0.0.0.0 --port 8080
# health check: curl http://localhost:8080/health
```

The first run downloads and compiles the dependencies, which takes a few minutes (about 4 on my machine).
SQLite is created next to where you run it (`expense-tracker.sqlite`); migrations and the predefined categories are
applied on start. Optional env vars: `JWT_SECRET`, `DATABASE_PATH`, `PORT`. The default `JWT_SECRET` is for local
development only; the server refuses to start in production without one.

**2. Demo data (optional)**

```bash
./scripts/seed.sh        # creates demo@example.com / password123 with sample expenses
```

**3. iOS app**

```bash
open ExpenseTracker.xcworkspace   # run the ExpenseTracker scheme on an iOS 17+ simulator
```

Sign in with `demo@example.com` / `password123` (after `seed.sh`), or register a new account.

The API URL defaults to `http://localhost:8080` (`API_BASE_URL` in `iOS/Config/Info-Extra.plist`, or an environment
variable in the Xcode scheme). On a physical device use your Mac's LAN IP instead.

**Troubleshooting**

- *The app cannot reach the server*: make sure the backend is running and `curl http://localhost:8080/health` works.
- *Port 8080 is in use*: start the backend with another `--port` and change `API_BASE_URL` accordingly.
- *The app crashes at launch after switching between builds*: delete the app from the simulator (the local database
  schema is not migrated across incompatible versions).

## Tests

```bash
(cd Packages/ExpenseTrackerShared && swift test)
(cd Backend && swift test)
# iOS: scheme ExpenseTrackerTests (⌘U)
```

See [docs/TESTING.md](docs/TESTING.md) for what is covered and the manual device/offline checklist.

All suites pass on Xcode 16.1.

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
- No CI yet, and the project has only been built and run on macOS.

## What I'd do next

- Token refresh and a password reset flow
- Pagination / windowed loading for very large histories
- Rename custom categories in the UI (the API already supports it)
- Surface sync conflicts to the user instead of resolving them silently
- GitHub Actions running the shared, backend and iOS test suites
