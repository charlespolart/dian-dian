-- An invisible account may have several keys (chantier 9, lot 5): the
-- primary key goes from the account to the account and the key's hash.
-- drizzle-kit cannot name the old constraint; `account_keys_pkey` is the
-- name PostgreSQL gave it in 0028 (a column-level PRIMARY KEY).
ALTER TABLE "account_keys" DROP CONSTRAINT "account_keys_pkey";--> statement-breakpoint
ALTER TABLE "account_keys" ADD CONSTRAINT "account_keys_user_id_key_hash_pk" PRIMARY KEY("user_id","key_hash");
