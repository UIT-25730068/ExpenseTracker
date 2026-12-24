# Testing

## Automated

| Suite | Command | Covers |
|---|---|---|
| Shared package | `cd Packages/ExpenseTrackerShared && swift test` | validation rules, query encoding, default category ids |
| Backend | `cd Backend && swift test` | auth, categories (reassign-on-delete), expense CRUD, filtering, delta sync, isolation between users |
| iOS | Xcode: scheme `ExpenseTrackerTests`, ⌘U | amount parsing, date presets, filter/sort, use cases, form + list view models, offline repositories on an in-memory SwiftData store with a stubbed server, `SyncEngine` (coalescing, connectivity, back-off state) |

## Manual checklist

Run with the backend up (`./scripts/seed.sh` for sample data).

**Devices / layouts**

- [ ] iPhone SE (small screen), iPhone 15/16 Pro Max (large), portrait and landscape
- [ ] iPad (split view: list + details side by side), portrait and landscape
- [ ] Dark mode (`scripts/demo.sh dark`) and the largest Dynamic Type size (Settings → Accessibility)

**Offline behaviour** (turn Wi-Fi off on the Mac, or stop the backend)

- [ ] Banner shows "Offline — showing saved data"; the list still works
- [ ] Add an expense and a new category while offline → rows show the "waiting to sync" icon
- [ ] Turn the network back on → banner disappears, icons vanish, data appears on the server
- [ ] Delete an expense offline → it disappears immediately; after reconnecting it is gone on the server

**Validation / edge cases**

- [ ] Empty title, zero amount, over-long notes, date > 1 year ahead → inline errors
- [ ] Duplicate category name (any case) → rejected
- [ ] Delete a category that has expenses → asked where to move them
- [ ] Cancel a dirty form → "Discard changes?" confirmation
- [ ] Wrong password, short password, duplicate email → clear messages
- [ ] Expire the session (restart the backend with a different `JWT_SECRET`) → signed out with no crash

**Location**

- [ ] Search a place, tap the map to drop a pin, "current location" (allow and deny permission)
- [ ] Add an expense with a location offline (pin gets a generic name, address filled in later is not required)
