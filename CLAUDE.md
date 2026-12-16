# Texora360 v2: local development

Explain things to the user in simple Bangla.

## Safety rules (always apply)

1. **Never push anything to GitLab.** This repository's only remote is the
   user's private GitHub repository, `https://github.com/Tex-Raihan/texora360`.
   Do not add another remote. Ask the user before every push or merge.
2. **Never bring in the old history.** This repository started from a clean copy
   of the GitLab project, whose history contains real passwords and keys. The old
   folder `../texora360_v2` is a backup: do not change it, and never fetch, merge
   or copy `.env`, `.deploy` or key files from it.
3. **Local database and local API only.** Never connect to staging or
   production, and never add `.deploy` folders or `.deploy*.env` files.
4. **Run the API with `.local/backend.sh`,** not `go run .` inside `backend2/`:
   the script refuses to start unless the config points to the local database
   with email off.
5. **No real email, no shared Firebase key.** `SMTP_*` and `GEMINI_API_KEY` stay
   empty in `.local/backend2/.env`, and the Firebase key there is a dummy.
6. **Open the apps on `localhost` only.** On any other host name (a LAN IP, for
   example) both apps switch to the staging API. Never use `?api=<url>` on a
   login page: it is remembered in localStorage.
7. **Never print secrets, and never commit local config.** `.env` files and
   `.local/` are ignored by git; only `.env.example` files with empty values are
   tracked. Before every push run
   `gitleaks git . --redact=100 --no-banner`, and stop if it finds anything.
8. Ask before installing anything. Do not change features unless asked.

## Layout

| Path | What |
|---|---|
| `backend2/` | Go (Gin, GORM) API. Current backend |
| `texora360/` | Flutter staff app |
| `texora_supplier/` | Flutter supplier app; imports `../texora360` |
| `texora_equation/` | Shared Dart calculations; imported by `texora360` |
| `backend/` | Old backend. Not used locally |
| `.local/` | Local-only config, database, logs. Ignored by git |

`.local/` is not in git, so a fresh clone does not have it. It holds `db.sh`,
`backend.sh`, `pg_password`, `pgdata/`, `test_accounts.txt`, `logs/`, and
`backend2/` (safe `.env` plus dummy `firebase/serviceAccountKey.json`).

The two Flutter apps also need a `.env` file each (`texora360/.env` and
`texora_supplier/.env`), or they do not build. In a fresh clone copy
`.env.example` to `.env` and set `API_BASE_URL=http://localhost:8080/api/v0.1`; leave
`STAGING_API_BASE_URL` empty.

## Run

From the repository root, each long-running command in its own terminal:

```bash
.local/db.sh start      # PostgreSQL 18 on 127.0.0.1:5433, separate from the Mac's own server on 5432
.local/backend.sh       # builds and runs backend2 on :8080; migrations run on start
(cd texora360 && flutter run --no-pub -d web-server --web-hostname localhost --web-port 8081)
(cd texora_supplier && flutter run --no-pub -d web-server --web-hostname localhost --web-port 8082)
```

Then open in Chrome:

- Staff app: http://localhost:8081
- Supplier app: http://localhost:8082
- API: http://localhost:8080/api/v0.1

Logins are described in `.local/test_accounts.txt`.

Stop the database with `.local/db.sh stop`. Open a SQL prompt with
`.local/db.sh psql`.

Notes:

- `flutter run -d chrome` also works, but only with the Chrome window it opens.
  Opening the same URL in another browser can crash that `flutter run`.
- Run `flutter pub get` in an app after its dependencies change. With Flutter
  3.47 it rewrites `texora360/pubspec.lock`; restore it with
  `git checkout -- texora360/pubspec.lock`.
- Supplier sign-up saves the account but returns 503, because email is off. To
  use such an account, set `users.is_verified = true` in the local database.

## Demo data

```bash
.local/db.sh psql -v ON_ERROR_STOP=1 -f "$PWD/backend2/seed_demo_5.sql"
.local/db.sh psql -v ON_ERROR_STOP=1 -f "$PWD/backend2/seed_sourcing_demo.sql"
```

Run them in this order. `seed_demo_5.sql` deletes rows before inserting,
including all suppliers, buyers and orders. `seed_capacity_2025_2026.sql`
followed by `seed_demo_masterdata.sql` is an alternative dataset that replaces
this one; do not mix them.

To have lines to book on the Materials Booking page, run
`.local/seed_booking_demo.sql` the same way after the two above (local file, not
in git). It approves the demo POs, consumption and supplier prices, and deletes
every local booking first. It also approves the test supplier login's company and gives
it two items (the zipper and the woven label), so a booking made for them can be
confirmed or rejected in the supplier app's Order List, and then have its PI
sent from PI Submission. Uploading a PI document does not work locally, because
the Firebase key is a dummy. Staff enter a PI that came by email or from the
supplier's own ERP on PI Management > Add PI, with or without a booking. Audit,
then the CEO, approve or return PIs on PI Approvals; ADMIN can't.
`.local/seed_approvers.sql` makes a local login for each. To use one next to
another staff login, run a second staff app on port 8083.

## Checks

```bash
(cd backend2 && go vet ./... && SMTP_HOST= SMTP_PASS= SMTP_EMAIL= GEMINI_API_KEY= go test ./...)
(cd texora360 && flutter analyze --no-pub && flutter test --no-pub)
(cd texora_supplier && flutter analyze --no-pub && flutter test --no-pub)
```

Baseline on 2026-12-16: all three suites pass. `texora360` skips 4 tests on
purpose: the dashboard's three activity-row tests (the rows are switched off in
the app) and the overlapping live reloads in `live_board_test.dart` (a known
issue, described there).
