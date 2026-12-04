ALTER TABLE "pages" ADD COLUMN "origin_id" uuid;--> statement-breakpoint
ALTER TABLE "users" ADD COLUMN "copy_of" uuid;