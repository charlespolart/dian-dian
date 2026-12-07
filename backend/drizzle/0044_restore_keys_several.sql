-- Written by hand: drizzle-kit cannot name the primary key it replaces. Migration
-- 0043 declared it inline (`"session_id" uuid PRIMARY KEY`), which PostgreSQL
-- names `restore_keys_pkey`. A session keeps the restore keys it made before
-- (chantier 9, lot 6, final review, I1): the key is (session, credential).
ALTER TABLE "restore_keys" DROP CONSTRAINT "restore_keys_pkey";--> statement-breakpoint
ALTER TABLE "restore_keys" ADD CONSTRAINT "restore_keys_session_id_cred_id_pk" PRIMARY KEY("session_id","cred_id");--> statement-breakpoint
CREATE INDEX "restore_keys_user_id_idx" ON "restore_keys" USING btree ("user_id");