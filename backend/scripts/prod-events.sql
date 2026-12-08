-- Product events (roadmap #2): how often each paywall gate shows, per week,
-- and how many distinct accounts hit it. Read-only. Run against prod:
--
--   ssh root@45.76.44.34 "docker exec -i dian-dian-postgres-1 sh -c 'PGPASSWORD=\$POSTGRES_PASSWORD psql -U postgres -d dian_dian -h localhost'" < backend/scripts/prod-events.sql
--
-- Same exclusions as prod-stats.sql (test accounts, demo, internal @mydiandian.app, VIP).
-- Names: paywall.tracker_limit (the + button at 3 trackers), paywall.locked_tracker
-- (a locked 4th+ tracker opened), paywall.themes / cursor / export / stats /
-- global_stats / no_ads (a premium feature tapped), paywall.list_upgrade /
-- settings_upgrade (the voluntary upgrade buttons). Since chantier 2 the name
-- says the paywall itself showed (one screen per wall), and the purchase
-- journey follows: paywall.<wall>.pick.<plan> (another formula chosen),
-- purchase.<wall>.<plan>.start, then .done | .cancel | .pending | .owned |
-- .error (plan: monthly, yearly, lifetime). A trial is not told apart from a
-- paid start here: read trial starts in subscription_events. The other names
-- (purchase.with_account, restore.*, premium.*, after_purchase.*, offer.*,
-- invitation.*, tracker_created.*, tracker.order_answered.*, and since
-- chantier 4 app.open — once a day per device — and reminder.*, since chantier 8
-- tip.shown / done / dismissed.<tip>[.notebook], since chantier 5 lot 2
-- stats.opened.<free|premium>, stats.form_answered and
-- stats.safety_net.<daily|occasional>) are listed in docs/REGISTRE.md, fiche 7.

\pset format aligned
SET default_transaction_read_only = on;

\echo === Événements par semaine, 16 dernières : occurrences et comptes distincts ===
SELECT date_trunc('week', e.created_at)::date AS semaine,
       e.name,
       count(*)                 AS occurrences,
       count(DISTINCT e.user_id) AS comptes
FROM events e JOIN users u ON u.id = e.user_id
WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@mydiandian.app')
  AND e.created_at >= date_trunc('week', now()) - interval '15 weeks'
GROUP BY 1, 2
ORDER BY 1, 2;

\echo === Total par événement (13 mois gardés au plus : le mois en cours et les 12 précédents) ===
SELECT e.name, count(*) AS occurrences, count(DISTINCT e.user_id) AS comptes
FROM events e JOIN users u ON u.id = e.user_id
WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@mydiandian.app')
GROUP BY 1 ORDER BY 2 DESC;

\echo === Par plateforme et version, 8 dernières semaines (vide = app 1.4.0 ou plus ancienne) ===
SELECT coalesce(e.platform, '-')    AS plateforme,
       coalesce(e.app_version, '-') AS version,
       e.name,
       count(*)                     AS occurrences,
       count(DISTINCT e.user_id)    AS comptes
FROM events e JOIN users u ON u.id = e.user_id
WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@mydiandian.app')
  AND e.created_at >= date_trunc('week', now()) - interval '7 weeks'
GROUP BY 1, 2, 3
ORDER BY 1, 2, 4 DESC;

\echo === Parcours d'achat par mur et plateforme, 90 derniers jours (chantier 2) : affiché → formule choisie → achat lancé → issue ===
-- Only the apps that send their version (this release on): an older app's
-- paywall.<wall> meant the gate before the paywall, not the paywall itself.
WITH steps AS (
  SELECT split_part(e.name, '.', 2) AS mur, e.platform, e.user_id,
         CASE WHEN e.name ~ '^paywall\.[a-z_]+$' THEN 'shown'
              WHEN e.name ~ '^paywall\.[a-z_]+\.pick\.[a-z]+$' THEN 'pick'
              WHEN e.name ~ '^purchase\.[a-z_]+\.[a-z]+\.[a-z]+$' THEN split_part(e.name, '.', 4) END AS step
  FROM events e JOIN users u ON u.id = e.user_id
  WHERE NOT (coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@mydiandian.app')
    AND e.created_at >= now() - interval '90 days'
    AND e.app_version IS NOT NULL
)
SELECT mur, platform,
       count(*) FILTER (WHERE step = 'shown')   AS affiche,
       count(DISTINCT user_id) FILTER (WHERE step = 'shown') AS comptes_affiche,
       count(*) FILTER (WHERE step = 'pick')    AS formule_choisie,
       count(*) FILTER (WHERE step = 'start')   AS achat_lance,
       count(*) FILTER (WHERE step = 'done')    AS achete,
       count(DISTINCT user_id) FILTER (WHERE step = 'done') AS comptes_achete,
       count(*) FILTER (WHERE step = 'cancel')  AS annule,
       count(*) FILTER (WHERE step = 'pending') AS en_attente,
       count(*) FILTER (WHERE step = 'owned')   AS deja_achete,
       count(*) FILTER (WHERE step = 'error')   AS erreur
FROM steps WHERE step IS NOT NULL
GROUP BY mur, platform ORDER BY affiche DESC;

