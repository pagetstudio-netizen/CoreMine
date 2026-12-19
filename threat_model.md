# Threat Model

## Project Overview

CoreMine is a Flutter web application served by Node.js, with an Express API,
PostgreSQL, phone-and-password authentication, admin operations, and PPay
payment callbacks. The browser is an untrusted client; balances, payment state,
roles, and transaction decisions must be enforced by the API.

## Assets

- **Accounts and sessions** — phone numbers, password hashes, access tokens, and
  refresh sessions can enable account takeover if exposed.
- **User and transaction records** — profile details, balances, deposits,
  withdrawals, referrals, and country/payment information are private and
  financially sensitive.
- **Admin authority** — role changes, balance adjustments, transaction
  approvals, and country/payment configuration can affect every user.
- **Provider credentials and callbacks** — PPay private credentials and signed
  payment notifications can authorize or report money movement.
- **Database and signing secrets** — compromise can expose or alter all stored
  application data and invalidate authentication.

## Trust Boundaries

- **Browser to API** — all request fields and identifiers are attacker
  controlled. Authentication, validation, ownership, and transaction rules
  must be enforced server-side.
- **API to PostgreSQL** — API code has broad database access; every value must
  be bound as a parameter, and identifiers must come from fixed allowlists.
- **User to administrator** — admin RPCs require server-side membership in
  `balance_admins`; sensitive actions also require a short-lived admin access
  grant tied to the current session.
- **API to PPay** — requests use server-held credentials; callbacks must have a
  valid provider signature and match the expected merchant order, country, and
  amount.
- **Retained Supabase code** — it is not the active database path today. If
  Supabase is reconnected later, its public client key is safe only alongside
  the existing row-level security policies and security-boundary tests.
- **Reverse proxy to Node.js** — IP-based controls rely on the configured
  `TRUST_PROXY_HOPS`; deployments must set this to match their proxy chain and
  must not expose the Node listener around that proxy.

## Scan Anchors

- Production API entry: `artifacts/api-server/src/app.ts`; static Node server:
  `artifacts/core-mine/server.js`; route boundaries:
  `routes/auth.ts`, `routes/rest.ts`, `routes/rpc.ts`, and `routes/ppay.ts`.
- Highest-risk business logic: `lib/rpc-admin.ts`, `lib/rpc-wallet.ts`,
  `lib/ppay.ts`, and `middlewares/auth.ts`.
- Public reads and health checks are separate from authenticated REST/RPC
  actions; PPay callbacks are public endpoints protected by signature checks.
- `artifacts/core-mine/flutter-scripts/serve_web.py` is a legacy/dev preview
  server. Production web serving uses the Node.js artifact server.

## Threat Categories

### Spoofing

Stolen or forged sessions could impersonate a user, and forged payment
callbacks could falsify provider status. The API must validate signed,
unexpired sessions against active database sessions and banned-account state.
PPay callbacks must verify provider signatures before changing transaction
status. PPay currently requires its legacy MD5-based keyed signature; keep that
algorithm isolated to this integration, compare signatures in constant time,
and use HTTPS. Passwords must remain hashed and private credentials must
remain outside client code.

### Tampering

Clients must not choose their own balances, transaction outcomes, or
administrator roles. Direct table writes are disabled; financial mutations
must use validated server RPCs and database transactions. Provider callback
updates must match the stored merchant reference, country, and amount.

### Repudiation

Sensitive administrator actions must record the actor, target, action, and
time in the admin audit log. Logs must not contain passwords, tokens, private
keys, or raw payment credentials.

### Information Disclosure

Authenticated reads must be scoped to the current account unless the request
passes the administrator boundary. Private referral-network data must not be
available through generic REST reads. SQL errors and stack traces must not be
returned to clients. Network traffic must use HTTPS; true end-to-end
encryption is not possible for fields the API must inspect to process
transactions.

### Denial of Service

API requests must have per-IP limits, tighter authentication limits, and
per-account limits for authenticated users, with request bodies capped. The
current rate limiter is process-local; deployments with multiple API
instances need a shared limiter store to enforce a global quota. IP blocking
can also affect unrelated users behind a shared network, so operators must
consider that impact before blocking.

### Elevation of Privilege

Users must not be able to change their own role through profile or REST
requests. Generic REST writes remain disabled; admin role changes require an
existing admin membership, an access-code grant, a fixed role allowlist, and
cannot remove the final administrator or change the acting administrator's
own role. All SQL values must be parameterized, and dynamic identifiers must
come only from fixed allowlists.
