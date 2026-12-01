CREATE TABLE "purchase_offers" (
	"user_id" uuid NOT NULL,
	"origin_user_id" uuid NOT NULL,
	"made_at" timestamp with time zone DEFAULT now() NOT NULL,
	"declined_at" timestamp with time zone,
	"origin_attached_at" timestamp with time zone,
	CONSTRAINT "purchase_offers_user_id_origin_user_id_pk" PRIMARY KEY("user_id","origin_user_id")
);
--> statement-breakpoint
ALTER TABLE "purchase_offers" ADD CONSTRAINT "purchase_offers_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "purchase_offers_origin_idx" ON "purchase_offers" USING btree ("origin_user_id");