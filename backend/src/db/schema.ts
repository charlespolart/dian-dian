import { sql } from 'drizzle-orm';
import { pgTable, uuid, text, smallint, integer, bigint, boolean, timestamp, date, doublePrecision, jsonb, primaryKey, index, uniqueIndex, check } from 'drizzle-orm/pg-core';

/**
 * A version number taken from the account's counter (`users.rev`, see
 * lib/revs.ts). 0 for what predates the counter: a full copy sends it anyway.
 */
const revColumn = (name: string) => bigint(name, { mode: 'number' }).notNull().default(0);

export const users = pgTable('users', {
  id: uuid('id').defaultRandom().primaryKey(),
  // Null for an invisible account (chantier 9): no identity yet. Unique all
  // the same (PostgreSQL admits several NULLs).
  email: text('email').unique(),
  // Null for users who only sign in via OAuth — their identity comes from oauth_accounts.
  passwordHash: text('password_hash'),
  emailVerified: boolean('email_verified').notNull().default(false),
  vip: boolean('vip').notNull().default(false),
  theme: text('theme').notNull().default('defaultTheme'),
  language: text('language'),
  cursorId: text('cursor_id').notNull().default('cat'),
  cursorEnabled: boolean('cursor_enabled').notNull().default(false),
  // The person objected to product events (docs/REGISTRE.md, fiche 7): the
  // server writes none for this account. Set by hand, on request; no route
  // shows it or changes it.
  eventsOptOut: boolean('events_opt_out').notNull().default(false),
  // The invitation to create an account shown to an invisible account
  // (chantier 9, lot 3, case 11): the highest threshold shown, 0, 3 or 7
  // coloured days; each shown once, whatever the device.
  invitationsShown: smallint('invitations_shown').notNull().default(0),
  // The occasional Premium pop-up (chantier 6, lib/upsell.ts): the triggers
  // shown (`year_end_2027` with its year), when the last one was, the
  // refusals in a row and when the last was. On the account, not in the
  // events: an account that objected to the events still stops after its
  // refusals, and a stop is never undone by the events' purge.
  upsellShown: text('upsell_shown').array().notNull().default(sql`'{}'::text[]`),
  upsellLastAt: timestamp('upsell_last_at', { withTimezone: true }),
  upsellRefusals: smallint('upsell_refusals').notNull().default(0),
  upsellRefusedAt: timestamp('upsell_refused_at', { withTimezone: true }),
  // The person asked not to be offered Premium any more (« Demandes des
  // personnes »): set by hand, never undone by UPSELL_REFUSALS_SINCE.
  upsellOff: boolean('upsell_off').notNull().default(false),
  // The account's version counter, raised by every write of its data (one
  // transaction at a time: the update locks the row). Elements without a row
  // of their own keep their number here: the order of the trackers, the
  // choice of the open ones, and each setting (offline sync, chantier 10).
  rev: revColumn('rev'),
  pagesOrderRev: revColumn('pages_order_rev'),
  keepFreeRev: revColumn('keep_free_rev'),
  themeRev: revColumn('theme_rev'),
  languageRev: revColumn('language_rev'),
  cursorRev: revColumn('cursor_rev'),
  // The highest number among the deletion traces purged after 24 months: a
  // phone whose last sync is older gets the full copy (it may have missed one).
  syncFloorRev: revColumn('sync_floor_rev'),
  // The last time the app spoke to the server for this account (renewal,
  // key, sync read; at most hourly): the automatic erasures of invisible
  // accounts count from it (chantier 9, cases 61 and 62).
  lastSeenAt: timestamp('last_seen_at', { withTimezone: true }).defaultNow().notNull(),
  // An account made from a phone's copy while the account that copy came
  // from still existed (chantier 9, lot 5, cases 85 and 55): that account.
  // No foreign key — it may be absorbed later (followed through
  // deleted_accounts.merged_into) or go. Null once this one has an identity.
  copyOf: uuid('copy_of'),
  // When the password was last set, changed or removed (chantier 9, lot 2):
  // undoing an address change removes a password set since (case 77).
  passwordChangedAt: timestamp('password_changed_at', { withTimezone: true }),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  // Addresses compare without case (chantier 9, lot 2); no uniqueness here:
  // accounts of today could differ only by case.
  index('users_email_lower_idx').on(sql`lower(${t.email})`),
]);

// The key of an invisible account (chantier 9): a 32-byte secret made by
// the phone, which reopens the account's session. Only its SHA-256 is kept;
// it goes when the account gets an identity or is deleted.
// An account may have several (lot 5): two invisible accounts joined by the
// key leave the one that stays the keys of the one that went.
export const accountKeys = pgTable('account_keys', {
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  keyHash: text('key_hash').notNull(),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  primaryKey({ columns: [t.userId, t.keyHash] }),
]);

// What the server remembers of an account that is gone (chantier 9): its id
// and why, nothing else, 24 months — a key or a phone's copy that comes back
// is told the account was deleted instead of bringing it back to life.
// 'deleted' (asked for), 'joined' or 'merged' (absorbed, lot 3), 'purged'
// (an invisible account erased after 12 months, or 30 days without a point: lot 4).
export const deletedAccounts = pgTable('deleted_accounts', {
  userId: uuid('user_id').primaryKey(),
  reason: text('reason').notNull(), // 'deleted' | 'joined' | 'merged' | 'purged' | 'keys_merged'
  // An account absorbed by another (chantier 9, lot 3): that one. No foreign
  // key — it may itself be absorbed later, and its row is then flattened.
  mergedInto: uuid('merged_into'),
  at: timestamp('at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  index('deleted_accounts_at_idx').on(t.at),
  index('deleted_accounts_merged_into_idx').on(t.mergedInto),
]);

// Offers to take back trackers by the purchase (chantier 9, lot 4, cases 37
// to 41): [userId] holds, or held, a purchase that the invisible account
// [originUserId] carried, and may copy its trackers. Kept when declined (the
// settings line, case 39) and after the purchase ends; it follows the
// account it was made to when that account is attached or absorbed (a join
// moves it). No foreign key to the origin: when the origin gets an identity
// the offer says so once (`origin_attached_at`); when it is deleted or
// erased the offer goes with it.
export const purchaseOffers = pgTable('purchase_offers', {
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  originUserId: uuid('origin_user_id').notNull(),
  madeAt: timestamp('made_at', { withTimezone: true }).defaultNow().notNull(),
  declinedAt: timestamp('declined_at', { withTimezone: true }),
  originAttachedAt: timestamp('origin_attached_at', { withTimezone: true }),
}, (t) => [
  primaryKey({ columns: [t.userId, t.originUserId] }),
  index('purchase_offers_origin_idx').on(t.originUserId),
]);

// What happened to an account from another device, for its other phones to
// say once (chantier 9, lot 3: « 2 trackers ont été ajoutés à votre compte
// depuis un autre appareil »). GET /api/sync gives the notices above the
// number a phone last saw, except to the session that caused them; kept 90 days.
export const accountNotices = pgTable('account_notices', {
  id: uuid('id').defaultRandom().primaryKey(),
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  rev: integer('rev').notNull(),
  kind: text('kind').notNull(), // 'trackers_added', 'premium_moved', 'premium_ended', 'purchase_taken'
  count: integer('count').notNull().default(0),
  // What a notice of lot 4 says besides its kind: `premium_moved {to, store,
  // canTakeBack}`, `premium_ended {at, refunded}`, `purchase_taken {store}`.
  data: jsonb('data'),
  originSessionId: uuid('origin_session_id'),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  index('account_notices_user_rev_idx').on(t.userId, t.rev),
  index('account_notices_created_at_idx').on(t.createdAt),
]);

// Links a user to an OAuth provider's stable user id ("subject"). A single user
// row can have multiple oauth_accounts rows (e.g. both Apple and Google linked).
export const oauthAccounts = pgTable('oauth_accounts', {
  provider: text('provider').notNull(), // 'apple' | 'google'
  subject: text('subject').notNull(),
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  primaryKey({ columns: [t.provider, t.subject] }),
  index('oauth_accounts_user_id_idx').on(t.userId),
]);

// One e-mail code per address (chantier 9, lot 2: sign-in, account creation,
// « mot de passe oublié »). The code is kept as an HMAC (lib/codeDigest.ts),
// 10 minutes, 5 tries. After use, the request that used it and what it
// opened, so that the same request, its answer lost, gets the same answer
// (case 22). The address's send counters live here: 15 a quarter of an hour,
// 30 a day (the limits per address and network are in index.ts).
// The row goes 24 hours after its last send.
export const emailCodes = pgTable('email_codes', {
  address: text('address').primaryKey(), // normalized (lib/emailAddress.ts)
  codeDigest: text('code_digest').notNull(),
  attempts: integer('attempts').notNull().default(0),
  expiresAt: timestamp('expires_at', { withTimezone: true }).notNull(),
  // The code before, valid to its own expiry: a new send (perhaps someone
  // else's) never spoils the code being typed.
  prevCodeDigest: text('prev_code_digest'),
  prevExpiresAt: timestamp('prev_expires_at', { withTimezone: true }),
  sentAt: timestamp('sent_at', { withTimezone: true }).defaultNow().notNull(),
  windowStart: timestamp('window_start', { withTimezone: true }).defaultNow().notNull(),
  windowSends: integer('window_sends').notNull().default(0),
  dayStart: timestamp('day_start', { withTimezone: true }).defaultNow().notNull(),
  daySends: integer('day_sends').notNull().default(0),
  usedAt: timestamp('used_at', { withTimezone: true }),
  requestId: uuid('request_id'),
  userId: uuid('user_id').references(() => users.id, { onDelete: 'cascade' }),
  sessionId: uuid('session_id'),
  created: boolean('created'),
  passwordNotice: boolean('password_notice'),
}, (t) => [
  index('email_codes_sent_at_idx').on(t.sentAt),
]);

// A proof of an identity made from an invisible account (chantier 9, lot 3):
// a code to an address, or Apple or Google. Its token (only the hash kept,
// 15 minutes) attaches that identity, or joins the account it leads to
// (`target_user_id`), once. Bound to the invisible account and its session;
// kept an hour past its expiry for a replayed join (case 22), with the key's
// hash and the result. No foreign key: the invisible account may be gone.
export const identityProofs = pgTable('identity_proofs', {
  id: uuid('id').defaultRandom().primaryKey(),
  tokenHash: text('token_hash').notNull().unique(),
  fromUserId: uuid('from_user_id').notNull(),
  sessionId: uuid('session_id'),
  requestId: uuid('request_id'),
  kind: text('kind').notNull(), // 'email' | 'apple' | 'google'
  address: text('address'),
  subject: text('subject'),
  providerEmail: text('provider_email'), // the provider's verified, free address, kept on attach
  targetUserId: uuid('target_user_id'),
  passwordNotice: boolean('password_notice').notNull().default(false),
  keyHash: text('key_hash'),
  result: jsonb('result'),
  expiresAt: timestamp('expires_at', { withTimezone: true }).notNull(),
  usedAt: timestamp('used_at', { withTimezone: true }),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  index('identity_proofs_expires_at_idx').on(t.expiresAt),
  index('identity_proofs_from_request_idx').on(t.fromUserId, t.requestId),
]);

// An address changed (chantier 9, lot 2, case 77): the old, proved address
// received a link that undoes it for 7 days — the old address back, the
// identities and the password added since removed, every session closed.
// Only the link's hash is kept. While a row waits, its old address is held:
// no one else gets it. The row goes at its expiry.
export const emailChanges = pgTable('email_changes', {
  id: uuid('id').defaultRandom().primaryKey(),
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  oldEmail: text('old_email').notNull(),
  newEmail: text('new_email').notNull(),
  tokenHash: text('token_hash').notNull(),
  expiresAt: timestamp('expires_at', { withTimezone: true }).notNull(),
  usedAt: timestamp('used_at', { withTimezone: true }),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  index('email_changes_user_id_idx').on(t.userId),
  index('email_changes_old_email_idx').on(t.oldEmail),
]);

// Failed sign-ins by password, per address — whether it has an account or
// not, so that the limit tells nothing (chantier 9, lot 2, case 76; CNIL
// 2022-100, §43): after 5, a wait that doubles from one minute to two
// hours. A success, or 24 hours without a failure, starts it again.
export const loginFailures = pgTable('login_failures', {
  address: text('address').primaryKey(), // normalized
  failures: integer('failures').notNull().default(0),
  lastFailedAt: timestamp('last_failed_at', { withTimezone: true }).defaultNow().notNull(),
});

// A session: one phone signed in to an account, from its sign-in to its
// sign-out (chantier 9). Its refresh tokens follow one another under it;
// its access tokens name it (`sid`), and every request checks it still
// exists. Closing it deletes it, with its tokens.
export const sessions = pgTable('sessions', {
  id: uuid('id').defaultRandom().primaryKey(),
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  // The last time this session proved the account's address (chantier 9,
  // lot 2): a code, the password, or Apple or Google. Setting a password, or
  // changing the address, asks for a recent one (10 minutes).
  provedAt: timestamp('proved_at', { withTimezone: true }),
  provedBy: text('proved_by'), // 'code' | 'password' | 'provider'
  // What the phone says it is (lib/device.ts; null for an app that names
  // nothing, 1.4.0) and the last time this session spoke to the server, at
  // most hourly: « Mes appareils » (chantier 9, lot 5, case 79).
  device: text('device'),
  lastSeenAt: timestamp('last_seen_at', { withTimezone: true }).defaultNow().notNull(),
  // The number of the request that opened this session by a restore key
  // (chantier 9, lot 6): the same request asked again — its answer was lost
  // — replaces this session instead of leaving it open beside the new one.
  restoreRequest: uuid('restore_request'),
}, (t) => [
  index('sessions_user_id_idx').on(t.userId),
]);

// The Android restore key (chantier 9, lot 6, case 89): Google Play services
// make a key pair on the phone and carry it to the person's next Android;
// the server keeps its public half, for the session of the phone that made
// it. Whatever closes that session deletes its row here by the constraint:
// the key then opens nothing, even already carried to another phone. Opening
// by the key makes a new session; this one, and its key, stay as they were.
// The same key may be registered by another session of the same account
// (should Android hand a second phone the key it restored): it opens while
// one of them lives. A session that makes a key again keeps the ones before
// (the three newest): one made without the backup follows a direct transfer
// only, and Google may already have carried it to the next phone — it must
// not die because the old phone made another (final review of lot 6, I1).
export const restoreKeys = pgTable('restore_keys', {
  sessionId: uuid('session_id').notNull().references(() => sessions.id, { onDelete: 'cascade' }),
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  credId: text('cred_id').notNull(), // the credential id, base64url: random, chosen by the phone
  publicKey: text('public_key').notNull(), // COSE, base64url
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  primaryKey({ columns: [t.sessionId, t.credId] }),
  index('restore_keys_cred_id_idx').on(t.credId),
  // The account's deletion, a join and the purges go through this constraint.
  index('restore_keys_user_id_idx').on(t.userId),
]);

// The challenges the server gave to be signed with a restore key: 32 random
// bytes, 5 minutes, deleted when used. One asked by a session (to make its
// key) serves that session only; one asked without a session (to open by a
// key) serves no session's creation.
export const restoreChallenges = pgTable('restore_challenges', {
  challenge: text('challenge').primaryKey(),
  sessionId: uuid('session_id'),
  expiresAt: timestamp('expires_at', { withTimezone: true }).notNull(),
}, (t) => [
  index('restore_challenges_expires_at_idx').on(t.expiresAt),
]);

export const refreshTokens = pgTable('refresh_tokens', {
  id: uuid('id').defaultRandom().primaryKey(),
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  sessionId: uuid('session_id').notNull().references(() => sessions.id, { onDelete: 'cascade' }),
  tokenHash: text('token_hash').notNull(),
  expiresAt: timestamp('expires_at', { withTimezone: true }).notNull(),
  // The token that replaced this one at its last renewal. This one stays
  // good while its successor has never been used: a renewal whose answer was
  // lost can be made again (offline sync, chantier 10).
  replacedById: uuid('replaced_by_id'),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  index('refresh_tokens_token_hash_idx').on(t.tokenHash),
  index('refresh_tokens_expires_at_idx').on(t.expiresAt),
  index('refresh_tokens_session_id_idx').on(t.sessionId),
]);

export const subscriptions = pgTable('subscriptions', {
  id: uuid('id').defaultRandom().primaryKey(),
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  store: text('store').notNull(), // 'apple' or 'google'
  productId: text('product_id').notNull(),
  originalTransactionId: text('original_transaction_id').notNull().unique(),
  expiresAt: timestamp('expires_at', { withTimezone: true }),
  active: boolean('active').notNull().default(true),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  // Chantier 9, lot 4 (lib/purchases.ts). The store id of the latest
  // transaction, from each event and from RevenueCat: what RevenueCat's
  // objects show, and how a row is found from them.
  latestTransactionId: text('latest_transaction_id'),
  // RevenueCat's own id of the subscription or purchase, the same for all
  // its periods: one row per purchase. Learnt from RevenueCat.
  rcId: text('rc_id').unique(),
  // 'purchased', or 'family_shared' (Apple's Family Sharing: never offers
  // trackers back, never counted twice).
  ownership: text('ownership').notNull().default('purchased'),
  // The account it was bought under (case 44, « Reprendre mon Premium »),
  // and the session that first reported it. No foreign key: the account may
  // be absorbed or attached since, and the row says what happened then.
  boughtBy: uuid('bought_by'),
  boughtSessionId: uuid('bought_session_id'),
  // When it stopped giving Premium (an expiration, a refund): the 12 months
  // of an invisible account that carried it count from the later of this
  // and its last contact (case 61).
  endedAt: timestamp('ended_at', { withTimezone: true }),
  // The account that held it before the present one, and since when the
  // present one holds it (review of lot 4, minor 4): a restore that comes
  // just after the TRANSFER webhook moved it still says where it was (case
  // 34). No foreign key: that account may be gone.
  previousUserId: uuid('previous_user_id'),
  heldSince: timestamp('held_since', { withTimezone: true }),
  // What changed the row last: 'webhook', 'reconcile' or 'join' (the
  // purchase script's check of webhook events not kept reads only the
  // webhook's changes).
  changedBy: text('changed_by'),
}, (t) => [
  index('subscriptions_user_id_idx').on(t.userId),
  index('subscriptions_latest_transaction_id_idx').on(t.latestTransactionId),
]);

// The invisible accounts that carried a purchase (chantier 9, lot 4): the
// trackers of such an account can be taken back by whoever holds the
// purchase now (cases 37 to 41), and it is never erased while the purchase
// runs (case 61). A row goes when its account gets an identity or is
// deleted. It outlives the purchase's row (deleted with the account that
// held it last): the purchase's ids stay here, and the row is linked again
// when the purchase comes back.
export const purchaseCarriers = pgTable('purchase_carriers', {
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  originalTransactionId: text('original_transaction_id').notNull(),
  subscriptionId: uuid('subscription_id').references(() => subscriptions.id, { onDelete: 'set null' }),
  rcId: text('rc_id'),
  since: timestamp('since', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  primaryKey({ columns: [t.userId, t.originalTransactionId] }),
  index('purchase_carriers_subscription_id_idx').on(t.subscriptionId),
  index('purchase_carriers_rc_id_idx').on(t.rcId),
  index('purchase_carriers_original_idx').on(t.originalTransactionId),
]);

export const pages = pgTable('pages', {
  id: uuid('id').defaultRandom().primaryKey(),
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  title: text('title').notNull().default('New Tracker'),
  // Legacy: pre-multi-year clients (≤ 1.1.0) read this to filter the page
  // list and pick which year of cells to fetch. New clients (≥ 1.2.0) ignore
  // it and rely on cells.year. Drop after 1.1.0 adoption is negligible.
  year: integer('year').notNull().default(new Date().getFullYear()),
  position: integer('position').notNull().default(0),
  palette: text('palette'),
  // Free tier: the user's choice of which trackers stay open once the
  // account is over the free limit (1.2.0). None chosen = the app keeps
  // the most active ones.
  keepFree: boolean('keep_free').notNull().default(false),
  // Idempotency key the app sets when creating its first tracker (1.4.0):
  // a retry after a lost response finds the page instead of making a twin.
  clientId: text('client_id'),
  // In an account made from a copy (users.copy_of): the tracker of the
  // original this one is a copy of. A return to the original leaves such
  // trackers to the phone's replay instead of adding them twice (lot 5).
  // No foreign key; null once the tracker joins another account.
  originId: uuid('origin_id'),
  // rev: last change of the row, whatever the cause (what sync sends).
  // editRev: last direct edit of the tracker itself (its name, its palette),
  // what the offline rule compares. contentRev: last change of anything in
  // it (days, legends, their order, its name): a deletion that waited is
  // compared with it. legendsOrderRev: the order of its legends.
  rev: revColumn('rev'),
  editRev: revColumn('edit_rev'),
  contentRev: revColumn('content_rev'),
  legendsOrderRev: revColumn('legends_order_rev'),
  // Its settings (chantier 5; spec 2026-11-24-stats-design.md « Données et
  // serveur »). cadence: how it is coloured — 'daily' (an empty day is not
  // noted yet) or 'occasional' (nothing that day); null = never asked,
  // counted as daily. scale: its colours go from more to less (the first in
  // the legend is the highest level); null = never asked, counted as kinds.
  // reminder: 'none', 'morning' or 'evening'. template: the template it was
  // made from, never erased; template_form: which legend of it ('new', or
  // 'old' — app 1.4.0's). estimate: the next time is estimated (occasional
  // trackers). fill_confirmed_at: its cadence was confirmed after its
  // creation (the safety net of lot 2 then never asks).
  cadence: text('cadence'),
  scale: boolean('scale'),
  reminder: text('reminder').notNull().default('evening'),
  template: text('template'),
  templateForm: text('template_form'),
  estimate: boolean('estimate').notNull().default(false),
  fillConfirmedAt: timestamp('fill_confirmed_at', { withTimezone: true }),
  // A Cycle tracker: when the person consented to keeping its health data
  // (open points, 2026-12-08; register, fiche 3). Null for every other.
  healthConsentAt: timestamp('health_consent_at', { withTimezone: true }),
  // The rhythm's chosen subject (chantier 5, lot 2): one of its legends;
  // null = the default subject. Emptied when that legend is deleted.
  rhythmLegendId: uuid('rhythm_legend_id'),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  index('pages_user_id_idx').on(t.userId),
  uniqueIndex('pages_user_client_id_idx').on(t.userId, t.clientId),
  check('pages_cadence_check', sql`${t.cadence} IS NULL OR ${t.cadence} IN ('daily', 'occasional')`),
  check('pages_reminder_check', sql`${t.reminder} IN ('none', 'morning', 'evening')`),
  check('pages_template_form_check', sql`${t.templateForm} IS NULL OR ${t.templateForm} IN ('new', 'old')`),
]);

export const cells = pgTable('cells', {
  pageId: uuid('page_id').notNull().references(() => pages.id, { onDelete: 'cascade' }),
  year: smallint('year').notNull(),
  month: smallint('month').notNull(),
  day: smallint('day').notNull(),
  color: text('color').notNull(),
  comment: text('comment'),
  // Set once at the first write (1.2.0, backfilled from updated_at);
  // the upsert never touches it. Activation stats read it.
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
  updatedAt: timestamp('updated_at', { withTimezone: true }).defaultNow().notNull(),
  // rev: last change (a legend recoloured elsewhere changes it); editRev:
  // last direct edit of the day, what the offline rule compares.
  rev: revColumn('rev'),
  editRev: revColumn('edit_rev'),
}, (t) => [
  primaryKey({ columns: [t.pageId, t.year, t.month, t.day] }),
  // What changed in a tracker since a number (GET /api/sync?since=N).
  index('cells_page_rev_idx').on(t.pageId, t.rev),
]);

export const legends = pgTable('legends', {
  id: uuid('id').defaultRandom().primaryKey(),
  pageId: uuid('page_id').notNull().references(() => pages.id, { onDelete: 'cascade' }),
  color: text('color').notNull(),
  label: text('label').notNull(),
  position: integer('position').notNull().default(0),
  // Its settings (chantier 5): in_scale false = apart, never in a level
  // (Repos, Malade); nothing = the « nothing » colour of a template (Rien,
  // 0 €), at most one per tracker; template_slot = its place in the form of
  // the template its tracker was made from (the shape is recognised by it).
  inScale: boolean('in_scale').notNull().default(true),
  nothing: boolean('nothing').notNull().default(false),
  templateSlot: integer('template_slot'),
  rev: revColumn('rev'),
  editRev: revColumn('edit_rev'),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  index('legends_page_id_idx').on(t.pageId),
]);

// A job the server runs once at startup (chantier 5: recognising the
// trackers that existed before their settings): started_at bounds what it
// touches, done_at says it ran to the end.
export const serverJobs = pgTable('server_jobs', {
  name: text('name').primaryKey(),
  startedAt: timestamp('started_at', { withTimezone: true }).defaultNow().notNull(),
  doneAt: timestamp('done_at', { withTimezone: true }),
});

// What was deleted, and under which number: a phone that comes back learns
// it (sync), and a change that waited for something deleted since is set
// aside ("the server wins"). Kept 24 months (lib/retention.ts), as long as
// the account document keeps the memory of deleted accounts. `key`: the id
// of a tracker or a legend, `pageId:yyyy-mm-dd` for a day (lib/revs.ts).
export const deletions = pgTable('deletions', {
  id: uuid('id').defaultRandom().primaryKey(),
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  kind: text('kind').notNull(), // 'page' | 'legend' | 'cell'
  key: text('key').notNull(),
  pageId: uuid('page_id'),
  rev: revColumn('rev'),
  deletedAt: timestamp('deleted_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  index('deletions_user_rev_idx').on(t.userId, t.rev),
  index('deletions_user_kind_key_idx').on(t.userId, t.kind, t.key),
]);

// Product events reported by the app (roadmap #2): one row per paywall gate
// shown, e.g. `paywall.tracker_limit`. A counter, not analytics: name +
// account + time, no payload. Read by scripts/prod-events.sql.
export const events = pgTable('events', {
  id: uuid('id').defaultRandom().primaryKey(),
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  name: text('name').notNull(),
  // Where the event comes from, so the iOS and Android funnels can be told
  // apart: `ios` | `android` | `web`, and the app's `X.Y.Z`. Null for apps
  // ≤ 1.4.0, which send the name alone.
  platform: text('platform'),
  appVersion: text('app_version'),
  // The day the event is about, when it is not the day it arrived: the
  // phone's calendar day of a `widget.colored` (a day coloured from a
  // widget, sent at the next opening). Null for every other event.
  day: date('day', { mode: 'string' }),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  index('events_name_created_at_idx').on(t.name, t.createdAt),
]);

// Every RevenueCat webhook event as it arrived, next to `subscriptions`
// (the current state). What the state alone cannot tell: whether a period
// was a trial, what was paid and in which currency, why and when a
// subscription was cancelled, and whether the purchase was a sandbox one.
// The columns are the fields scripts/prod-purchases.sql reads; `payload` is
// the rest of the event for whatever else is needed later, without any field
// that says who it is about (see lib/rcEvent.ts). `user_id` is null when the event names no account we know (an
// anonymous RevenueCat id, a deleted account, a test event).
export const subscriptionEvents = pgTable('subscription_events', {
  id: uuid('id').defaultRandom().primaryKey(),
  // RevenueCat's own event id: a retried delivery reuses it.
  rcEventId: text('rc_event_id').notNull().unique(),
  userId: uuid('user_id').references(() => users.id, { onDelete: 'cascade' }),
  type: text('type').notNull(),
  environment: text('environment'), // 'PRODUCTION' | 'SANDBOX'
  store: text('store'),
  productId: text('product_id'),
  periodType: text('period_type'), // 'TRIAL' | 'INTRO' | 'NORMAL' | …
  priceUsd: doublePrecision('price_usd'),
  priceLocal: doublePrecision('price_local'),
  currency: text('currency'),
  countryCode: text('country_code'),
  cancelReason: text('cancel_reason'),
  expirationReason: text('expiration_reason'),
  isTrialConversion: boolean('is_trial_conversion'),
  originalTransactionId: text('original_transaction_id'),
  eventAt: timestamp('event_at', { withTimezone: true }).notNull(),
  purchasedAt: timestamp('purchased_at', { withTimezone: true }),
  expiresAt: timestamp('expires_at', { withTimezone: true }),
  payload: jsonb('payload').notNull(),
  receivedAt: timestamp('received_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  index('subscription_events_user_id_idx').on(t.userId),
  index('subscription_events_type_event_at_idx').on(t.type, t.eventAt),
]);

export type NewSubscriptionEvent = typeof subscriptionEvents.$inferInsert;

// The changes a phone sent (offline sync) and what was answered, by the id
// the phone gave them: a change sent again — its answer lost on the way —
// gets the same answer and is never applied twice. Kept 90 days
// (lib/retention.ts); a change sent later than that is judged like any other
// that waited. No content beyond the answer.
export const syncMutations = pgTable('sync_mutations', {
  id: uuid('id').notNull(),
  userId: uuid('user_id').notNull().references(() => users.id, { onDelete: 'cascade' }),
  result: jsonb('result').notNull(),
  createdAt: timestamp('created_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  // Per account: an id another account happens to use is not this one's.
  primaryKey({ columns: [t.userId, t.id] }),
  index('sync_mutations_created_at_idx').on(t.createdAt),
]);

// What offline sync is like, per week (spec, "Mesure"): syncs that sent
// changes which waited, how many such changes, how many were set aside and
// why. Counts only: no account, no device. Read by scripts/prod-sync.sql.
export const syncStats = pgTable('sync_stats', {
  week: date('week').notNull(),
  kind: text('kind').notNull(),
  count: integer('count').notNull().default(0),
}, (t) => [
  primaryKey({ columns: [t.week, t.kind] }),
]);

// Sessions ended by the server, by the hash of their refresh token, and why:
// a phone that presents one is told the reason instead of a bare refusal
// ("account_deleted" makes it erase its copy, H24; anything else keeps it).
// Kept as long as a session lasts (548 days, lib/retention.ts); only a hash,
// linked to no account.
export const endedSessions = pgTable('ended_sessions', {
  tokenHash: text('token_hash').primaryKey(),
  // 'account_deleted' | 'password_changed' | 'session_revoked' | 'identity_added' | 'joined' | 'merged' | 'purged' | 'keys_merged'
  reason: text('reason').notNull(),
  // The session the token belonged to: a request with its access token
  // learns why it is refused (chantier 9). Null for rows written before.
  sessionId: uuid('session_id'),
  endedAt: timestamp('ended_at', { withTimezone: true }).defaultNow().notNull(),
}, (t) => [
  index('ended_sessions_ended_at_idx').on(t.endedAt),
  index('ended_sessions_session_id_idx').on(t.sessionId),
]);
