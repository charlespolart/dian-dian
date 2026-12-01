ALTER TABLE "subscriptions" ADD COLUMN "previous_user_id" uuid;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "held_since" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "changed_by" text;