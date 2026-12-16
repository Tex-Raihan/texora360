-- 0044_email_otps: backs the email one-time-code login
-- (internal/platform/otp, controllers/otp_controller.go). Only a keyed hash of
-- each code is stored. The partial unique index allows at most one unconsumed
-- code per email, which is what makes "issue a new code" race-safe.

CREATE TABLE IF NOT EXISTS public.email_otps (
    id          bigserial PRIMARY KEY,
    email       varchar(254) NOT NULL,
    code_hash   varchar(64)  NOT NULL,
    expires_at  timestamp with time zone NOT NULL,
    attempts    integer      NOT NULL DEFAULT 0,
    consumed_at timestamp with time zone,
    created_at  timestamp with time zone NOT NULL DEFAULT now(),
    CONSTRAINT email_otps_attempts_nonnegative CHECK (attempts >= 0)
);

CREATE UNIQUE INDEX IF NOT EXISTS ux_email_otps_active
    ON public.email_otps (email) WHERE consumed_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_email_otps_email_created
    ON public.email_otps (email, created_at);
CREATE INDEX IF NOT EXISTS idx_email_otps_expires_at
    ON public.email_otps (expires_at);
