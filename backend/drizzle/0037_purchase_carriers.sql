CREATE TABLE "purchase_carriers" (
	"user_id" uuid NOT NULL,
	"original_transaction_id" text NOT NULL,
	"subscription_id" uuid,
	"rc_id" text,
	"since" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "purchase_carriers_user_id_original_transaction_id_pk" PRIMARY KEY("user_id","original_transaction_id")
);
--> statement-breakpoint
ALTER TABLE "account_notices" ADD COLUMN "data" jsonb;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "latest_transaction_id" text;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "rc_id" text;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "ownership" text DEFAULT 'purchased' NOT NULL;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "bought_by" uuid;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "bought_session_id" uuid;--> statement-breakpoint
ALTER TABLE "subscriptions" ADD COLUMN "ended_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "purchase_carriers" ADD CONSTRAINT "purchase_carriers_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "purchase_carriers" ADD CONSTRAINT "purchase_carriers_subscription_id_subscriptions_id_fk" FOREIGN KEY ("subscription_id") REFERENCES "public"."subscriptions"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "purchase_carriers_subscription_id_idx" ON "purchase_carriers" USING btree ("subscription_id");--> statement-breakpoint
CREATE INDEX "purchase_carriers_rc_id_idx" ON "purchase_carriers" USING btree ("rc_id");--> statement-breakpoint
CREATE INDEX "purchase_carriers_original_idx" ON "purchase_carriers" USING btree ("original_transaction_id");--> statement-breakpoint
CREATE INDEX "subscriptions_latest_transaction_id_idx" ON "subscriptions" USING btree ("latest_transaction_id");--> statement-breakpoint
ALTER TABLE "subscriptions" ADD CONSTRAINT "subscriptions_rc_id_unique" UNIQUE("rc_id");