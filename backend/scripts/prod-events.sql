-- Product events (roadmap #2): how often each paywall gate shows, per week,
-- and how many distinct accounts hit it. Read-only. Run against prod:
--
--   ssh root@45.76.44.34 "docker exec -i dian-dian-postgres-1 sh -c 'PGPASSWORD=\$POSTGRES_PASSWORD psql -U postgres -d dian_dian -h localhost'" < backend/scripts/prod-events.sql
--
-- Same exclusions as prod-stats.sql (test accounts, demo, internal @diandiantracker.com, VIP).
-- Names: paywall.tracker_limit (the + button at 3 trackers), paywall.locked_tracker
-- (a locked 4th+ tracker opened), paywall.themes / cursor / export / stats /
-- global_stats / no_ads (a premium feature tapped; no_ads: app 1.4.0 and before only,
-- no ads since 2.0.0), paywall.list_upgrade /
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
-- stats.safety_net.<daily|occasional>, since chantier 6 the Premium pop-up's
-- upsell.<trigger>.shown | tapped | dismissed and its walls upsell_<reason>,
-- since chantier 12 widget.installed.<kind> — the kinds on the home screen,
-- once a day per device — and widget.opened.<kind>, and since its lot 2
-- widget.colored — one per day coloured from a widget, sent at the next
-- opening, that day in events.day, and since app 2.0.0
-- stats_summary.opened.<free|premium> — « Mes stats », the list's summary;
-- paywall.global_stats then comes from its « Voir toutes mes stats » only)
-- are listed in docs/REGISTRE.md, fiche 7.

\pset format aligned
-- Days, weeks and the widget days' midnight in UTC, whatever the session's
-- time zone (final review of chantier 12, lot 2).
SET TIME ZONE 'UTC';
SET default_transaction_read_only = on;

\echo === Événements par semaine, 16 dernières : occurrences et comptes distincts ===
SELECT date_trunc('week', e.created_at)::date AS semaine,
       e.name,
       count(*)                 AS occurrences,
       count(DISTINCT e.user_id) AS comptes
FROM events e JOIN users u ON u.id = e.user_id
WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@diandiantracker.com')
  AND e.created_at >= date_trunc('week', now()) - interval '15 weeks'
GROUP BY 1, 2
ORDER BY 1, 2;

\echo === Total par événement (13 mois gardés au plus : le mois en cours et les 12 précédents) ===
SELECT e.name, count(*) AS occurrences, count(DISTINCT e.user_id) AS comptes
FROM events e JOIN users u ON u.id = e.user_id
WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@diandiantracker.com')
GROUP BY 1 ORDER BY 2 DESC;

\echo === Par plateforme et version, 8 dernières semaines (vide = app 1.4.0 ou plus ancienne) ===
SELECT coalesce(e.platform, '-')    AS plateforme,
       coalesce(e.app_version, '-') AS version,
       e.name,
       count(*)                     AS occurrences,
       count(DISTINCT e.user_id)    AS comptes
FROM events e JOIN users u ON u.id = e.user_id
WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@diandiantracker.com')
  AND e.created_at >= date_trunc('week', now()) - interval '7 weeks'
GROUP BY 1, 2, 3
ORDER BY 1, 2, 4 DESC;

\echo === Parcours d’achat par mur et plateforme, 90 derniers jours (chantier 2) : affiché → formule choisie → achat lancé → issue ===
-- Only the apps that send their version (this release on): an older app's
-- paywall.<wall> meant the gate before the paywall, not the paywall itself.
WITH steps AS (
  SELECT split_part(e.name, '.', 2) AS mur, e.platform, e.user_id,
         CASE WHEN e.name ~ '^paywall\.[a-z_]+$' THEN 'shown'
              WHEN e.name ~ '^paywall\.[a-z_]+\.pick\.[a-z]+$' THEN 'pick'
              WHEN e.name ~ '^purchase\.[a-z_]+\.[a-z]+\.[a-z]+$' THEN split_part(e.name, '.', 4) END AS step
  FROM events e JOIN users u ON u.id = e.user_id
  WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@diandiantracker.com')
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

\echo === Pop-up Premium par raison et plateforme, 90 derniers jours (chantier 6) : montrée → touchée / plus tard → achat sur son mur ===
-- A trigger (trackers, stats_ready, link_found, year_end_<year>) opens the
-- paywall of its own wall (upsell_trackers, upsell_stats_ready,
-- upsell_link_found, upsell_year_end): the purchases read there are the
-- pop-up's. A trial is not told apart from a paid start (subscription_events).
WITH pop AS (
  SELECT split_part(e.name, '.', 2) AS raison, e.platform,
         count(*) FILTER (WHERE split_part(e.name, '.', 3) = 'shown')                    AS montree,
         count(DISTINCT e.user_id) FILTER (WHERE split_part(e.name, '.', 3) = 'shown')   AS comptes,
         count(*) FILTER (WHERE split_part(e.name, '.', 3) = 'tapped')                   AS touchee,
         count(*) FILTER (WHERE split_part(e.name, '.', 3) = 'dismissed')                AS plus_tard
  FROM events e JOIN users u ON u.id = e.user_id
  WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@diandiantracker.com')
    AND e.created_at >= now() - interval '90 days'
    AND e.name ~ '^upsell\.[a-z0-9_]+\.(shown|tapped|dismissed)$'
  GROUP BY 1, 2),
walls AS (
  SELECT split_part(e.name, '.', 2) AS mur, e.platform,
         count(*) FILTER (WHERE split_part(e.name, '.', 4) = 'start')                    AS achat_lance,
         count(*) FILTER (WHERE split_part(e.name, '.', 4) = 'done')                     AS achete,
         count(DISTINCT e.user_id) FILTER (WHERE split_part(e.name, '.', 4) = 'done')    AS comptes_achete
  FROM events e JOIN users u ON u.id = e.user_id
  WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@diandiantracker.com')
    AND e.created_at >= now() - interval '90 days'
    AND e.name ~ '^purchase\.upsell_[a-z_]+\.[a-z]+\.[a-z]+$'
  GROUP BY 1, 2)
SELECT pop.raison, pop.platform, pop.montree, pop.comptes, pop.touchee, pop.plus_tard,
       coalesce(walls.achat_lance, 0) AS achat_lance, coalesce(walls.achete, 0) AS achete, coalesce(walls.comptes_achete, 0) AS comptes_achete
FROM pop LEFT JOIN walls
  ON walls.mur = 'upsell_' || regexp_replace(pop.raison, '_[0-9]+$', '') AND walls.platform IS NOT DISTINCT FROM pop.platform
ORDER BY pop.montree DESC;

\echo === Pop-up Premium : part des comptes qui colorient un jour dans les 7 jours qui suivent le jour de sa première apparition, contre les 7 jours qui le précèdent, et leurs jours d’activité moyens (Cycle exclu) ===
-- Each account counted once per trigger, from its first shown. The day it
-- showed is in neither window: the pop-up comes seconds after a cell of today
-- was written, so it would fill « before » and « after » with that session.
-- Only the pop-ups whose 7 days after are over (shown more than 8 days ago).
-- A day coloured then cleared is not seen (its cell is gone): both are a floor.
-- Days are the database's days (UTC on the server).
WITH shown AS (
  SELECT e.user_id, split_part(e.name, '.', 2) AS raison, min(e.created_at) AS at
  FROM events e JOIN users u ON u.id = e.user_id
  WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@diandiantracker.com')
    AND e.name ~ '^upsell\.[a-z0-9_]+\.shown$'
  GROUP BY 1, 2),
around AS (
  SELECT s.raison,
         (SELECT count(DISTINCT date_trunc('day', c.updated_at)) FROM cells c JOIN pages p ON p.id = c.page_id
           WHERE p.user_id = s.user_id AND p.template IS DISTINCT FROM 'cycle'
             AND c.updated_at >= date_trunc('day', s.at) - interval '7 days' AND c.updated_at < date_trunc('day', s.at)) AS avant,
         (SELECT count(DISTINCT date_trunc('day', c.updated_at)) FROM cells c JOIN pages p ON p.id = c.page_id
           WHERE p.user_id = s.user_id AND p.template IS DISTINCT FROM 'cycle'
             AND c.updated_at >= date_trunc('day', s.at) + interval '1 day' AND c.updated_at < date_trunc('day', s.at) + interval '8 days') AS apres
  FROM shown s
  WHERE s.at < now() - interval '8 days')
SELECT raison, count(*) AS comptes,
       round(100.0 * count(*) FILTER (WHERE avant > 0) / count(*), 1) AS pct_7j_avant,
       round(100.0 * count(*) FILTER (WHERE apres > 0) / count(*), 1) AS pct_7j_apres,
       round(avg(avant), 2) AS jours_actifs_avant,
       round(avg(apres), 2) AS jours_actifs_apres
FROM around GROUP BY raison ORDER BY comptes DESC;

\echo === Widgets (chantier 12) par semaine, 16 dernières : comptes qui en ont posé, ouvertures de l’app par un widget ===
-- kind: today, trackers, month, year, lock, color. iOS says which kinds are placed,
-- not how many of each: comptes_avec counts accounts, never widgets.
SELECT date_trunc('week', e.created_at)::date AS semaine,
       split_part(e.name, '.', 3)                                                AS sorte,
       count(DISTINCT e.user_id) FILTER (WHERE split_part(e.name, '.', 2) = 'installed') AS comptes_avec,
       count(*) FILTER (WHERE split_part(e.name, '.', 2) = 'opened')                    AS ouvertures,
       count(DISTINCT e.user_id) FILTER (WHERE split_part(e.name, '.', 2) = 'opened')   AS comptes_ouvrant
FROM events e JOIN users u ON u.id = e.user_id
WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@diandiantracker.com')
  AND e.name ~ '^widget\.(installed|opened)\.[a-z]+$'
  AND e.created_at >= date_trunc('week', now()) - interval '15 weeks'
GROUP BY 1, 2
ORDER BY 1, 2;

\echo === Retour à J7 et J30, avec ou sans widget (spec des widgets, « Mesure ») ===
-- Each account's day 0: its first app.open from an app that has the widgets
-- (the lowest version that ever reported one). Back at J7: an app.open in the
-- days 7 to 13 after, or a day coloured from a widget then (widget.colored,
-- by its day: someone who colours from the home screen is back even if the
-- app opens once a week — lot 2); at J30: in the days 30 to 36. Only the
-- accounts whose window is over. « avec » = a widget reported at least once, whenever: the
-- people who place one are not a random draw — a difference here is a hint,
-- not a proof.
WITH since AS (
  SELECT min(string_to_array(app_version, '.')::int[]) AS v
  FROM events WHERE name LIKE 'widget.installed.%' AND app_version ~ '^\d+\.\d+\.\d+$'),
people AS (
  SELECT e.user_id,
         min(date_trunc('day', e.created_at)) AS day0
  FROM events e JOIN users u ON u.id = e.user_id, since
  WHERE NOT (u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@diandiantracker.com')
    AND e.name = 'app.open' AND e.app_version ~ '^\d+\.\d+\.\d+$'
    AND string_to_array(e.app_version, '.')::int[] >= since.v
  GROUP BY 1),
back AS (
  SELECT user_id, created_at AS at FROM events WHERE name = 'app.open'
  UNION ALL
  SELECT user_id, day::timestamptz AS at FROM events WHERE name = 'widget.colored' AND day IS NOT NULL),
marked AS (
  SELECT p.user_id, p.day0,
         EXISTS (SELECT 1 FROM events w WHERE w.user_id = p.user_id AND w.name LIKE 'widget.installed.%') AS widget,
         EXISTS (SELECT 1 FROM back a WHERE a.user_id = p.user_id
                  AND a.at >= p.day0 + interval '7 days' AND a.at < p.day0 + interval '14 days') AS back_j7,
         EXISTS (SELECT 1 FROM back a WHERE a.user_id = p.user_id
                  AND a.at >= p.day0 + interval '30 days' AND a.at < p.day0 + interval '37 days') AS back_j30
  FROM people p)
SELECT CASE WHEN widget THEN 'avec' ELSE 'sans' END AS widget,
       count(*) FILTER (WHERE day0 < now() - interval '14 days') AS comptes_j7,
       round(100.0 * count(*) FILTER (WHERE day0 < now() - interval '14 days' AND back_j7)
             / nullif(count(*) FILTER (WHERE day0 < now() - interval '14 days'), 0), 1) AS pct_j7,
       count(*) FILTER (WHERE day0 < now() - interval '37 days') AS comptes_j30,
       round(100.0 * count(*) FILTER (WHERE day0 < now() - interval '37 days' AND back_j30)
             / nullif(count(*) FILTER (WHERE day0 < now() - interval '37 days'), 0), 1) AS pct_j30
FROM marked GROUP BY 1 ORDER BY 1;

\echo === Le widget 5, « Colorier sans ouvrir » (chantier 12, lot 2), par semaine, 16 dernières ===
-- comptes_avec: accounts that have it on the home screen that week;
-- comptes_coloriant: accounts that coloured from a widget that week (by the
-- day coloured); jours_colories: those days, one per account and day.
WITH tests AS (
  SELECT id FROM users u
  WHERE u.vip OR coalesce(u.email, '') ILIKE '%@example.com' OR coalesce(u.email, '') ILIKE '%@overridedev.com' OR coalesce(u.email, '') = 'demo@diandian.app' OR coalesce(u.email, '') ILIKE '%@diandiantracker.com'),
placed AS (
  SELECT date_trunc('week', created_at)::date AS semaine, count(DISTINCT user_id) AS comptes_avec
  FROM events WHERE name = 'widget.installed.color' AND user_id NOT IN (SELECT id FROM tests)
    AND created_at >= date_trunc('week', now()) - interval '15 weeks'
  GROUP BY 1),
coloured AS (
  SELECT date_trunc('week', day)::date AS semaine, count(DISTINCT user_id) AS comptes_coloriant,
         count(DISTINCT (user_id, day)) AS jours_colories
  FROM events WHERE name = 'widget.colored' AND day IS NOT NULL AND user_id NOT IN (SELECT id FROM tests)
    AND day >= date_trunc('week', now()) - interval '15 weeks'
  GROUP BY 1)
SELECT coalesce(p.semaine, c.semaine) AS semaine, coalesce(comptes_avec, 0) AS comptes_avec,
       coalesce(comptes_coloriant, 0) AS comptes_coloriant, coalesce(jours_colories, 0) AS jours_colories
FROM placed p FULL JOIN coloured c ON c.semaine = p.semaine
ORDER BY 1;
