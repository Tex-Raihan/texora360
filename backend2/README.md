# backend2

Go (Gin + GORM + PostgreSQL) API for Texora360. This README covers the
**email one-time-code (OTP) sign-in**; the rest of the API is documented in
`docs/` and the `endpoint_test/*.http` files.

## Email OTP sign-in

A user who already has an account can sign in with a six-digit code sent to
their mailbox instead of their password. A successful code also marks the
account's email as verified.

```
client                         backend2                          mailbox
  | POST /auth/request-otp ------> | normalize email, rate-limit
  |                                | account exists? -> issue code (HMAC stored)
  | <---- 202 (same body always)   | ---- code by SMTP, off the request path --> |
  |                                |
  | POST /auth/verify-otp -------> | reserve attempt, compare HMAC, consume once,
  |                                | mark email verified  (ONE transaction)
  | <---- 200 {token, refreshToken, role, ...}   (same shape as /login)
  | GET /me  (Authorization: Bearer <token>)  -> existing protected endpoint
```

### What it does and does not do

| | |
|---|---|
| Codes | 6 digits from `crypto/rand`, leading zeros kept |
| Storage | table `email_otps`; only `HMAC-SHA256(OTP_HMAC_SECRET, email ‖ 0x00 ‖ code)` is stored, never the code |
| Lifetime | 5 minutes |
| Guesses | 5 per code. An attempt is reserved by one atomic `UPDATE` *before* the comparison, so parallel guesses cannot exceed 5 |
| Single use | one conditional `UPDATE … WHERE consumed_at IS NULL`; with N concurrent requests exactly one succeeds |
| New code | invalidates the previous one (partial unique index: one live code per email) |
| Resend cooldown | 60 s per email (in memory, same answer whether or not the account exists; the database enforces it too) |
| Rate limits | request: 10 / 10 min per IP, 5 / hour per email. verify: 30 / 10 min per IP, 10 / 10 min per email. `429` + `Retry-After` |
| Enumeration | `request-otp` answers `202` with the same body for unknown emails and sends nothing; `verify-otp` says "invalid code" for an unknown email |
| Accounts | **never created here.** Accounts come from `/register` or the supplier sign-up. Unknown emails get no code |
| JWT | issued only after the code is consumed **and** the account update committed |

Because the code replaces the password, **mailbox access = account access.**
Anyone who can read the mailbox can sign in, ADMIN accounts included. Decide
whether that is acceptable for privileged roles before enabling it in
production (the endpoints stay off until `OTP_HMAC_SECRET` is set).

### Files

```
models/email_otp.go                    EmailOTP model (table email_otps)
migrations/0044_email_otps.{up,down}.sql
internal/platform/otp/                 Service: Issue / Verify / Invalidate (no HTTP)
internal/platform/ratelimit/           in-memory sliding-window limiter
controllers/otp_controller.go          RequestOTP, VerifyOTP handlers
utils/mailer.go                        SendLoginOtpEmail (existing SMTP sender)
routes/routes.go, main.go              route + startup wiring (initOTP)
```

## Setup

### Prerequisites

Go 1.26+, PostgreSQL, an SMTP account.

### 1. Configure

```powershell
Copy-Item .env.example .env
```

Fill in `.env`. Generate **each** secret separately (they must differ):

```powershell
# PowerShell 7
[Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(48))
```
```bash
openssl rand -base64 48
```

Put one in `JWT_SECRET`, another in `OTP_HMAC_SECRET` (min. 32 bytes; the
server refuses to start if it is set but too short, or equal to `JWT_SECRET`).

> Names differ from a generic OTP spec because they follow this project:
> `API_PORT` (= APP_PORT), `DB_HOST/PORT/USER/PASS/NAME` (= DATABASE_URL),
> `SMTP_PASS` (= SMTP_PASSWORD).

### 2. Gmail App Password

1. Turn on 2-Step Verification: Google Account → Security.
2. Google Account → Security → **App passwords** → create one (e.g. "Texora360").
3. Copy the 16-character password into `SMTP_PASS`. Set `SMTP_EMAIL` to the
   Gmail address, `SMTP_HOST=smtp.gmail.com`, `SMTP_PORT=587`.

The mailer (`gomail`) uses STARTTLS on 587 and **refuses to send the
credentials over an unencrypted connection**. Any SMTP provider works the same
way (this repo's current `.env` points at Office 365).

### 3. Database

Migrations run automatically on boot (`config.ConnectDB` → `migrate.Up`),
including `0044_email_otps`. Nothing to run by hand.

### 4. Run

```powershell
go run .          # serves on :$API_PORT, API under /api/v0.1
```

If `OTP_HMAC_SECRET` is empty the log says
`email code sign-in is disabled` and both OTP endpoints return `503`.

## API

Base: `http://localhost:8080/api/v0.1` · errors: `{"error":{"code","message"}}`

### POST `/auth/request-otp`

```json
{"email": "user@example.com"}
```

`202 Accepted` — always the same body for a valid address:

```json
{"message": "If an account exists for this email, a verification code has been sent"}
```

| Status | `error.code` | When |
|---|---|---|
| 400 | `invalid_email` / `invalid_body` | not a single plain address / not JSON |
| 429 | `rate_limited` | cooldown or rate limit (`Retry-After` seconds) |
| 503 | `service_unavailable` | database failure |
| 503 | `otp_unavailable` | `OTP_HMAC_SECRET` not set |

If the email cannot be delivered the code is invalidated (the failure is
logged server-side; the caller still gets `202`, so this cannot be used to
probe accounts).

### POST `/auth/verify-otp`

```json
{"email": "user@example.com", "otp": "123456"}
```

`200 OK` — same body as `/login`:

```json
{"message":"Login successful","token":"<jwt>","refreshToken":"<opaque>","role":"Merchandiser",
 "userId":"…","name":"Alice","permissions":["…"]}
```

| Status | `error.code` | When |
|---|---|---|
| 400 | `invalid_code` | wrong, unknown, already used, or not 6 digits |
| 400 | `code_expired` | older than 5 minutes |
| 429 | `too_many_attempts` | 5 wrong guesses used up — request a new code |
| 429 | `rate_limited` | per-IP / per-email limit |
| 503 | `service_unavailable` | database failure |

### GET `/me` (existing)

Send `Authorization: Bearer <token>`. Signature, expiry and HMAC-only signing
are validated by `authz.AuthMiddleware` / `authn.TokenIssuer`; `401` otherwise.

### Examples

```powershell
$base = "http://localhost:8080/api/v0.1"
Invoke-RestMethod -Method Post "$base/auth/request-otp" -ContentType application/json `
  -Body (@{ email = "user@example.com" } | ConvertTo-Json)

$login = Invoke-RestMethod -Method Post "$base/auth/verify-otp" -ContentType application/json `
  -Body (@{ email = "user@example.com"; otp = "123456" } | ConvertTo-Json)

Invoke-RestMethod "$base/me" -Headers @{ Authorization = "Bearer $($login.token)" }
```

```bash
curl -s -X POST localhost:8080/api/v0.1/auth/request-otp \
  -H 'Content-Type: application/json' -d '{"email":"user@example.com"}'
curl -s -X POST localhost:8080/api/v0.1/auth/verify-otp \
  -H 'Content-Type: application/json' -d '{"email":"user@example.com","otp":"123456"}'
```

## Tests

No Gmail credentials needed: SMTP is replaced by a recorder, the database is
in-memory SQLite.

```powershell
gofmt -l <the files you changed>
go vet ./...
go test ./...
go test ./controllers -run TestOTP -v        # HTTP flow
go test ./internal/platform/otp ./internal/platform/ratelimit
```

Covered: request/verify success, wrong code, expiry (fake clock), five failed
attempts, reuse after success, **concurrent verification (exactly one wins)**,
resend cooldown and invalidation of the older code, email normalization,
per-IP and per-email limits, delivery failure invalidating the code, database
failure (`503`), invalid / expired / wrongly-signed JWT on `/me`, and
"OTP not configured".

The concurrency test runs on one SQLite connection (statements interleave,
transactions serialize); on PostgreSQL the guarantee rests on the single
conditional `UPDATE`, which is atomic per statement. The migration SQL itself
is not exercised by the test suite (tests `AutoMigrate` the model) — run the
server against a real PostgreSQL once to apply `0044`.

## Troubleshooting

| Symptom | Cause |
|---|---|
| `503 otp_unavailable` | `OTP_HMAC_SECRET` unset (see startup log) |
| server exits: `OTP_HMAC_SECRET must differ from JWT_SECRET` / `unusable` | equal to the JWT secret, or < 32 bytes |
| `202` but no email | check server log for `otp: delivery to … failed`; Gmail needs an **App Password** (535 = wrong password), `SMTP_EMAIL` must be the account owner |
| `429 rate_limited` immediately | cooldown (60 s) or the per-IP limit; behind a proxy set `TRUSTED_PROXIES` or everyone shares one IP |
| every protected route works without a token | `AUTH_DISABLED=true` in `.env` (dev switch: every caller is ADMIN) |
| `/me` 401 right after verify | `JWT_SECRET` changed between issue and use, or token older than `AccessTokenTTL` (3 days) |

## Limitations

- **Gmail SMTP**: personal accounts are capped (~500 messages/day), delivery
  is not guaranteed, and the *From* address is forced to the account. Use a
  transactional provider (SES, Postmark, SendGrid…) for production volume.
- **Rate limiter is per process.** With several instances the limits multiply;
  add a shared limiter (Redis / reverse proxy). The per-code attempt cap and
  cooldown are enforced in the database and hold across instances.
- **JWT sessions** are stateless: an access token cannot be revoked before it
  expires (3 days). The refresh token is revocable. The token's identity is in
  the `uid`/`uuid` claims; the registered `sub` claim is not set or checked.
  Tokens are returned in the JSON body, as `/login` does. `verify-otp` also
  sets the same `jwt_token` cookie as `/login`: it is `HttpOnly` but **not
  `Secure`** and its domain is hard-coded to `localhost` (controllers/auth.go),
  so it needs changing before serving over HTTPS on a real domain.
- The older **supplier sign-up OTP** (`/supplier/*`) is a separate mechanism
  (unkeyed SHA-256, 10-minute expiry, stored on `users`). It was left as is;
  it could be moved onto this service.

## Production checklist

- [ ] `.env` is **not tracked by git**; secrets come from the environment or a secret manager
- [ ] `AUTH_DISABLED` is `false`/absent
- [ ] `JWT_SECRET` and `OTP_HMAC_SECRET` are random, ≥ 32 bytes, different from each other
- [ ] Any credential that was ever committed is **rotated** (git history keeps it)
- [ ] HTTPS only (terminate TLS at the proxy); set `TRUSTED_PROXIES`
- [ ] `CORS_ALLOWED_ORIGINS` lists exact frontend origins only
- [ ] SMTP uses a dedicated sender account / provider; SPF + DKIM configured
- [ ] `/auth/*` also rate-limited at the proxy; alerts on 429 / delivery failures
- [ ] Decision made on OTP sign-in for privileged roles (mailbox = password)
