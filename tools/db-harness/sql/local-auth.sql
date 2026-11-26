-- LOCAL DEVELOPMENT ONLY. Tables of the local stand-in for Supabase Auth (ADR-22), loaded by @serp/local-stack
-- after supabase-shim.sql, the migrations and the seeds. NEVER copy this into supabase/migrations: on Supabase,
-- GoTrue owns passwords, factors and sessions in its own auth schema.
-- Schema local_auth is not reachable by anon/authenticated/service_role; the stand-in uses it as the database
-- owner, the way GoTrue uses its own admin role.

create schema local_auth;
revoke all on schema local_auth from public;
comment on schema local_auth is 'LOCAL ONLY: stand-in for Supabase Auth internals (password hashes, TOTP factors, sessions, back-off, reset tokens). Never migrated.';

create table local_auth.credentials (
  user_id       uuid primary key references auth.users (id) on delete cascade,
  password_hash text not null,
  updated_at    timestamptz not null default now()
);
comment on table local_auth.credentials is 'LOCAL ONLY: scrypt password hash per account.';

create table local_auth.factors (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null references auth.users (id) on delete cascade,
  secret         text not null,
  status         text not null default 'unverified' check (status in ('unverified', 'verified')),
  last_used_step bigint,
  created_at     timestamptz not null default now(),
  verified_at    timestamptz
);
create index factors_user_idx on local_auth.factors (user_id);
comment on table local_auth.factors is 'LOCAL ONLY: TOTP factors (RFC 6238 secret, base32). last_used_step blocks code replay.';

create table local_auth.sessions (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users (id) on delete cascade,
  aal          text not null default 'aal1' check (aal in ('aal1', 'aal2')),
  created_at   timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  revoked_at   timestamptz
);
create index sessions_user_idx on local_auth.sessions (user_id);
comment on table local_auth.sessions is 'LOCAL ONLY: server-side sessions; the cookie holds only the HMAC-signed session id.';

create table local_auth.attempts (
  key          text primary key,
  failures     integer not null,
  window_start timestamptz not null,
  locked_until timestamptz
);
comment on table local_auth.attempts is 'LOCAL ONLY: failed sign-in / TOTP attempts per hashed key for the back-off (core.settings auth.signin.backoff).';

create table local_auth.reset_tokens (
  token_hash text primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  expires_at timestamptz not null,
  used_at    timestamptz
);
comment on table local_auth.reset_tokens is 'LOCAL ONLY: password-reset links (SHA-256 of the token).';
