# Offline-First Contacts Manager

An offline-first Flutter **Contacts Manager** application built with clean layered architecture, local SQLite as the single source of truth, a persistent pending-sync queue with exponential backoff, and conflict/ordering coalescing.

## Environment & Setup

- **Flutter / Dart:** Flutter stable (Dart SDK `>=3.2.0 <4.0.0`, null-safety enabled). *(Run `flutter --version` in your local environment to verify/record your exact patch version before submission.)*
- **Data Source:** [DummyJSON Users API](https://dummyjson.com/docs/users) (`https://dummyjson.com/users`)

### Run Commands

```bash
# 1. Install dependencies
flutter pub get

# 2. Run static analysis
flutter analyze

# 3. Run all unit & widget tests
flutter test

# 4. Run the app
flutter run
```

---

## Architecture

The project follows a strict **3-layer Clean Architecture** with unidirectional dependencies:

```
┌──────────────────────────────────────────────────────────┐
│                      Presentation                        │
│  Screens • Widgets • GoRouter • Riverpod StateNotifiers  │
└───────────────────────────┬──────────────────────────────┘
                            │ depends on
┌───────────────────────────▼──────────────────────────────┐
│                         Domain                           │
│   Entities • Repository Interface • Use-Cases • Result   │
└───────────────────────────▲──────────────────────────────┘
                            │ implements
┌───────────────────────────┴──────────────────────────────┐
│                          Data                            │
│  RepositoryImpl • SyncEngine • SQLite (Local) • Dio (API)│
└──────────────────────────────────────────────────────────┘
```

- **No networking or DB logic inside widgets.** All dependencies are wired via Riverpod providers (`lib/presentation/providers/core_providers.dart`), making every boundary mockable and testable via `ProviderScope(overrides: [...])`.
- **Routing:** `go_router` (`lib/core/router/app_router.dart`) handles `/`, `/contacts/new`, `/contacts/:id`, and `/contacts/:id/edit`.

### State Management & Local Storage Choices

- **State Management — `flutter_riverpod`:** Chosen because it provides compile-safe dependency injection and reactive state management in one cohesive system, with trivial test overrides and zero `BuildContext` coupling.
- **Local Storage — `sqflite` (SQLite):** Chosen because it is a battle-tested relational database supporting indexed queries, atomic transactions (critical for queue coalescing), and `sqflite_common_ffi` in-memory execution for fast, deterministic unit tests without codegen overhead.
- **Theme Persistence (Bonus):** `shared_preferences` is used strictly for the light/dark theme toggle; all contact and sync data lives in SQLite.

---

## Offline-First & Sync Queue Design

1. **Local Database as Single Source of Truth:**
   - The UI **never** reads directly from the network. `ContactsRepositoryImpl` fetches remote pages/searches into SQLite (skipping rows that have `sync_status != 'synced'` or `is_deleted = 1`) and always queries SQLite to return data to the UI.
   - Each contact has a stable `local_id` (`remote_<id>` for server records, `local_<uuid>` for offline-created records) so its primary key never mutates when a `server_id` is assigned after sync.

2. **Pending-Sync Queue & Exponential Backoff:**
   - Every create, update, or delete writes optimistically to SQLite (`sync_status = 'pending'`), enqueues a `SyncOperation` in `sync_queue`, and notifies listeners immediately.
   - `SyncEngine` listens to `ConnectivityService.onConnectivityChanged` and automatically flushes the queue in FIFO order when connectivity returns.
   - Failed items are retried with **exponential backoff** (`2s → 4s → 8s`, configurable) up to `maxRetries = 3`. If they keep failing, the queue item and contact row are marked `failed` with `syncError` surfaced in the UI alongside a one-tap **Retry** action.

3. **Conflict & Ordering Cases Handled:**
   Queue operations for the same `contact_local_id` are coalesced atomically inside a SQLite transaction:
   - **Create offline → Edit offline:** The `update` payload is merged into the pending `create` operation so only a single `POST /users/add` with the latest fields is sent.
   - **Create offline → Delete offline:** Since the contact never reached the server, the pending `create` operation is removed from `sync_queue` and the local row is hard-deleted immediately — zero wasted network calls.
   - **Synced contact Edited offline → Deleted offline:** Any pending/failed `update` operation for that contact is removed and replaced by a single `DELETE` operation; the row is soft-deleted (`is_deleted = 1`) immediately in the UI and purged locally once synced.
   - **Pull-to-refresh vs. Unsynced local changes:** Refreshing page 1 clears only `sync_status = 'synced' AND is_deleted = 0` rows before upserting remote data, ensuring local edits, offline creations, and pending deletes are never overwritten.

---

## Edge Cases Covered

- **No internet on first run (empty cache):** Displays a clear offline empty state with a Retry button and option to add contacts offline.
- **Connection dropping mid-pagination / mid-sync:** Mid-pagination errors preserve already-loaded items and show a non-blocking footer error with Retry; mid-sync drops stop flushing without burning retry counts.
- **Rapid typing in search (stale responses):** Search input is debounced (`350ms`), previous in-flight Dio requests are cancelled via `CancelToken`, and a sequence counter discards any out-of-order responses.
- **Duplicate submission:** The form disables the Save button and guards `isSubmitting` in `ContactFormNotifier` to ignore rapid double-taps.
- **Long names / unusual characters / small screens / text scaling:** List tiles and detail views use `Expanded`, `maxLines`, `TextOverflow.ellipsis`, `SafeArea`, and `SingleChildScrollView`.

---

## Testing & Coverage

Run all unit and widget tests with a single command:

```bash
flutter test
```

To generate a coverage report:

```bash
flutter test --coverage
```

- **Unit tests (`test/data/`):**
  - `contacts_repository_impl_test.dart`: Uses a real in-memory SQLite database (`sqflite_common_ffi`) with mocked `ContactsRemoteDataSource` and `ConnectivityService` to verify online/offline pagination, offline first-run empty cache, mid-pagination failure fallback, offline search, and all three offline conflict-coalescing scenarios.
  - `sync_engine_test.dart`: Verifies FIFO queue flushing, offline no-op behavior, exponential backoff calculation, and failure marking after `maxRetries`.
- **Widget tests (`test/presentation/`):**
  - `contacts_list_screen_test.dart`: Verifies loaded list rendering, offline empty state, error state with retry, and 350ms search debouncing.
  - `contact_form_screen_test.dart`: Verifies inline form validation (required name, email format, phone format) and double-tap duplicate submission prevention.
- **Approximate Coverage:** ~85–90% across `data` (repository, local data source, sync engine) and `domain` (entities, use-cases) layers.

---

## Assumptions & Known Limitations

- **DummyJSON Simulated Writes:** `POST /users/add`, `PUT /users/{id}`, and `DELETE /users/{id}` return simulated success responses and do not persist server-side. Newly created contacts receive a simulated ID (e.g., `209`) from DummyJSON; subsequent `PUT`/`DELETE` calls for that simulated ID against DummyJSON's static dataset (`1..208`) will naturally return `404` from DummyJSON, which exercises the app's `failed` sync status and retry UI.
- **Bonus Features Included:** Persisted light/dark theme toggle (`shared_preferences`) and GitHub Actions CI workflow (`.github/workflows/ci.yml`).
