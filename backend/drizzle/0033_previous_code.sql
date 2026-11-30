ALTER TABLE "email_codes" ADD COLUMN "prev_code_digest" text;--> statement-breakpoint
ALTER TABLE "email_codes" ADD COLUMN "prev_expires_at" timestamp with time zone;