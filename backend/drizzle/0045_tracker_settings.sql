CREATE TABLE "server_jobs" (
	"name" text PRIMARY KEY NOT NULL,
	"started_at" timestamp with time zone DEFAULT now() NOT NULL,
	"done_at" timestamp with time zone
);
--> statement-breakpoint
ALTER TABLE "legends" ADD COLUMN "in_scale" boolean DEFAULT true NOT NULL;--> statement-breakpoint
ALTER TABLE "legends" ADD COLUMN "nothing" boolean DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE "legends" ADD COLUMN "template_slot" integer;--> statement-breakpoint
ALTER TABLE "pages" ADD COLUMN "cadence" text;--> statement-breakpoint
ALTER TABLE "pages" ADD COLUMN "scale" boolean;--> statement-breakpoint
ALTER TABLE "pages" ADD COLUMN "reminder" text DEFAULT 'evening' NOT NULL;--> statement-breakpoint
ALTER TABLE "pages" ADD COLUMN "template" text;--> statement-breakpoint
ALTER TABLE "pages" ADD COLUMN "template_form" text;--> statement-breakpoint
ALTER TABLE "pages" ADD COLUMN "estimate" boolean DEFAULT false NOT NULL;--> statement-breakpoint
ALTER TABLE "pages" ADD COLUMN "fill_confirmed_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "pages" ADD CONSTRAINT "pages_cadence_check" CHECK ("pages"."cadence" IS NULL OR "pages"."cadence" IN ('daily', 'occasional'));--> statement-breakpoint
ALTER TABLE "pages" ADD CONSTRAINT "pages_reminder_check" CHECK ("pages"."reminder" IN ('none', 'morning', 'evening'));--> statement-breakpoint
ALTER TABLE "pages" ADD CONSTRAINT "pages_template_form_check" CHECK ("pages"."template_form" IS NULL OR "pages"."template_form" IN ('new', 'old'));