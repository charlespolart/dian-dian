CREATE TABLE "account_notices" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"user_id" uuid NOT NULL,
	"rev" integer NOT NULL,
	"kind" text NOT NULL,
	"count" integer DEFAULT 0 NOT NULL,
	"origin_session_id" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "deleted_accounts" ADD COLUMN "merged_into" uuid;--> statement-breakpoint
ALTER TABLE "account_notices" ADD CONSTRAINT "account_notices_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "account_notices_user_rev_idx" ON "account_notices" USING btree ("user_id","rev");--> statement-breakpoint
CREATE INDEX "account_notices_created_at_idx" ON "account_notices" USING btree ("created_at");--> statement-breakpoint
CREATE INDEX "deleted_accounts_merged_into_idx" ON "deleted_accounts" USING btree ("merged_into");