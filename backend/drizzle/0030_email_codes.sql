CREATE TABLE "email_codes" (
	"address" text PRIMARY KEY NOT NULL,
	"code_digest" text NOT NULL,
	"attempts" integer DEFAULT 0 NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"sent_at" timestamp with time zone DEFAULT now() NOT NULL,
	"window_start" timestamp with time zone DEFAULT now() NOT NULL,
	"window_sends" integer DEFAULT 0 NOT NULL,
	"day_start" timestamp with time zone DEFAULT now() NOT NULL,
	"day_sends" integer DEFAULT 0 NOT NULL,
	"used_at" timestamp with time zone,
	"request_id" uuid,
	"user_id" uuid,
	"session_id" uuid,
	"created" boolean,
	"password_notice" boolean
);
--> statement-breakpoint
ALTER TABLE "email_codes" ADD CONSTRAINT "email_codes_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "email_codes_sent_at_idx" ON "email_codes" USING btree ("sent_at");