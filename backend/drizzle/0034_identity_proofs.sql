CREATE TABLE "identity_proofs" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"token_hash" text NOT NULL,
	"from_user_id" uuid NOT NULL,
	"session_id" uuid,
	"request_id" uuid,
	"kind" text NOT NULL,
	"address" text,
	"subject" text,
	"provider_email" text,
	"target_user_id" uuid,
	"password_notice" boolean DEFAULT false NOT NULL,
	"key_hash" text,
	"result" jsonb,
	"expires_at" timestamp with time zone NOT NULL,
	"used_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "identity_proofs_token_hash_unique" UNIQUE("token_hash")
);
--> statement-breakpoint
CREATE INDEX "identity_proofs_expires_at_idx" ON "identity_proofs" USING btree ("expires_at");--> statement-breakpoint
CREATE INDEX "identity_proofs_from_request_idx" ON "identity_proofs" USING btree ("from_user_id","request_id");