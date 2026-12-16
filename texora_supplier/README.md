# texora_supplier

The Texora 360 external supplier app: landing page, sign-up and email
verification, onboarding (General and Commercial Information) and the
supplier portal (dashboard, bidding, Supplier Details). It is deployed apart
from the staff app (`../texora360`) and talks to the same backend2.

## Shared code

The app imports texora360's theme, widgets, models and API client
(`package:texora360/...`) through a path dependency in `pubspec.yaml`. Build it
from a checkout of the whole repository, so `../texora360` and
`../texora_equation` are present.

## Run locally

```sh
flutter pub get
flutter run -d chrome --web-port 8090
```

- `.env` sets `API_BASE_URL` (backend2, e.g. `http://localhost:8080/api/v0.1`).
- The static sign-in page (`lib/auth/supplier_login.html`) uses
  `web/auth/auth.js`, which defaults to the staging API. Point it at another
  backend once with `?api=<base>` on the login page (it is remembered).

## Deploy

```sh
flutter build web --release
```

Serve `build/web/` at the root of its own address. Routes are hash-based
(`/index.html#/supplier/...`). Signed-out visitors are sent to
`/assets/lib/auth/supplier_login.html`.

backend2 needs two settings for this app's address:

- `SUPPLIER_WEB_URL`: the app's base URL, used in the approval email's sign-in
  link (falls back to `WEB_URL`, the staff app).
- `CORS_ALLOWED_ORIGINS`: add the app's origin.
