ALTER TABLE "sessions" ADD COLUMN "device" text;--> statement-breakpoint
ALTER TABLE "sessions" ADD COLUMN "last_seen_at" timestamp with time zone DEFAULT now() NOT NULL;--> statement-breakpoint
-- Written by hand: a session that existed before this column was last seen
-- when it was made — for the sessions of migration 0026, when their device
-- last renewed its token — not at the deploy, or « Mes appareils » would
-- read « ouvert aujourd'hui » for every one of them.
UPDATE "sessions" SET "last_seen_at" = "created_at";
