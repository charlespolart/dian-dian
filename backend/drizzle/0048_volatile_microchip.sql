ALTER TABLE "users" ADD COLUMN "upsell_shown" text[] DEFAULT '{}'::text[] NOT NULL;--> statement-breakpoint
ALTER TABLE "users" ADD COLUMN "upsell_last_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "users" ADD COLUMN "upsell_refusals" smallint DEFAULT 0 NOT NULL;--> statement-breakpoint
ALTER TABLE "users" ADD COLUMN "upsell_refused_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "users" ADD COLUMN "upsell_off" boolean DEFAULT false NOT NULL;