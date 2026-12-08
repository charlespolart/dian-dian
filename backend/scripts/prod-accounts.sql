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
-- (« Reprendre mon Premium », lot 4), and for lot 5 (the key that follows,
-- the copy that comes back): account.found_by_key.device / .synced
-- (« Les retrouver ici »: an invisible account reopened by a key found in
-- the keychain — this device's entry, or the one Apple synchronizes),
-- account.keys_merged (two invisible accounts joined by the key),
-- account.created.copy (an account made of a phone's copy that came without
-- its key, or by « Continuer sans compte avec les trackers de cet
-- appareil »), account.copy.returned (an account erased by the server that
-- came back from its phone's copy), account.copy.refused_deleted (a copy of
-- data deleted on request: never revived — counted when the phone asks
-- what became of the account, or sends the copy), account.copy.replayed (a
-- join that left at least one tracker of a copy to the phone's replay: a
-- copy that went back to its original).
-- Lot 6 (the Android restore key, case 89): account.restore_key.made (a
-- session of an Android whose phone made its key), account.restored.attached
-- / .invisible (a session opened on a new Android by the key Google
-- carried), account.restore.refused.forgotten (the key's session was
-- closed: the spec's rule), .invalid (a signature, an origin or a challenge
-- refused: a setting to look at), .not_here (an account without an
-- identity on a phone that holds neither its copy nor its mark) and
-- .invisible_off (an account without an identity while
-- RESTORE_KEYS_INVISIBLE=off: answered as « not here », open points).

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

\echo === La clé et la copie (lot 5), 8 dernières semaines ===
\echo retrouves_* : comptes rouverts par une clé du trousseau, à rapporter aux comptes invisibles créés (la part retrouvée sur un autre appareil ou après une réinstallation).
SELECT sum(count) FILTER (WHERE kind = 'account.created.invisible') AS invisibles_crees,
       sum(count) FILTER (WHERE kind = 'account.found_by_key.device') AS retrouves_cle_appareil,
       sum(count) FILTER (WHERE kind = 'account.found_by_key.synced') AS retrouves_cle_synchronisee,
       sum(count) FILTER (WHERE kind = 'account.keys_merged') AS reunis_par_la_cle,
       sum(count) FILTER (WHERE kind = 'account.created.copy') AS nes_d_une_copie,
       sum(count) FILTER (WHERE kind = 'account.copy.returned') AS effaces_revenus,
       sum(count) FILTER (WHERE kind = 'account.copy.refused_deleted') AS copies_refusees_supprime,
       sum(count) FILTER (WHERE kind = 'account.copy.replayed') AS copies_revenues_a_l_original
FROM sync_stats
WHERE week >= (date_trunc('week', now()) - interval '7 weeks')::date;

\echo === La clé de restauration Android (lot 6), 8 dernières semaines ===
\echo rouverts_* : sessions ouvertes sur un nouvel Android par la clé que Google a portée. refus_oublie : la session de la clé avait été fermée (voulu). refus_invalide : une signature, une origine ou un défi refusés, à regarder (ANDROID_CERT_SHA256, RESTORE_KEY_RP_ID). refus_absent : un compte sans identité, sur un téléphone qui n a ni sa copie ni sa marque. refus_sans_compte_coupe : un compte sans identité pendant que RESTORE_KEYS_INVISIBLE=off (répondu « pas ici »).
SELECT sum(count) FILTER (WHERE kind = 'account.restore_key.made') AS cles_creees,
       sum(count) FILTER (WHERE kind = 'account.restored.attached') AS rouverts_avec_compte,
       sum(count) FILTER (WHERE kind = 'account.restored.invisible') AS rouverts_sans_compte,
       sum(count) FILTER (WHERE kind = 'account.restore.refused.forgotten') AS refus_oublie,
       sum(count) FILTER (WHERE kind = 'account.restore.refused.invalid') AS refus_invalide,
       sum(count) FILTER (WHERE kind = 'account.restore.refused.not_here') AS refus_absent,
       sum(count) FILTER (WHERE kind = 'account.restore.refused.invisible_off') AS refus_sans_compte_coupe
FROM sync_stats
WHERE week >= (date_trunc('week', now()) - interval '7 weeks')::date;
