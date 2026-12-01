-- Accounts (chantier 9, lot 3), per week: invisible accounts created, accounts
-- created with an identity, sign-ins by code, invisible accounts that got an
-- identity later (by its age then, and whether it had bought), accounts
-- joined, merged or replaced (case 77), deleted on request, and codes sent
-- but never typed. Counts only, no account (table sync_stats, kinds
-- account.*). Read-only. Run against prod:
--
--   ssh root@45.76.44.34 "docker exec -i dian-dian-postgres-1 sh -c 'PGPASSWORD=\$POSTGRES_PASSWORD psql -U postgres -d dian_dian -h localhost'" < backend/scripts/prod-accounts.sql
--
-- Kinds: account.created.invisible / .code / .apple / .google,
-- account.signin.code, account.attached_later.<age>.<paid|free> and
-- account.joined.<age>.<paid|free> (age d0, d1_2, d3_6, d7_29, d30plus days
-- since the invisible account was created), account.merged,
-- account.replaced, account.deleted, account.codes_never_entered (counted
-- at the purge, one row per address: addresses per day, not single codes),
-- account.purged.12m / .30d (invisible accounts erased after 12 months
-- without the app, or 30 days without a point: lot 4), account.taken_back
-- (« Reprendre mon Premium », lot 4).

\pset format aligned
SET default_transaction_read_only = on;

\echo === Par semaine, 16 dernières ===
SELECT week AS semaine, kind, count
FROM sync_stats
WHERE kind LIKE 'account.%'
  AND week >= (date_trunc('week', now()) - interval '15 weeks')::date
ORDER BY week, kind;

\echo === Comptes invisibles attachés ensuite, 8 dernières semaines : après combien de jours, avant ou après un achat ===
SELECT split_part(kind, '.', 2) AS comment, split_part(kind, '.', 3) AS age, split_part(kind, '.', 4) AS achat, sum(count) AS nombre
FROM sync_stats
WHERE (kind LIKE 'account.attached_later.%' OR kind LIKE 'account.joined.%')
  AND week >= (date_trunc('week', now()) - interval '7 weeks')::date
GROUP BY 1, 2, 3
ORDER BY 1, 2, 3;

\echo === Part des comptes invisibles créés qui ont pris une identité, 8 dernières semaines ===
SELECT sum(count) FILTER (WHERE kind = 'account.created.invisible') AS invisibles_crees,
       sum(count) FILTER (WHERE kind LIKE 'account.attached_later.%' OR kind LIKE 'account.joined.%') AS identite_ensuite
FROM sync_stats
WHERE week >= (date_trunc('week', now()) - interval '7 weeks')::date;
