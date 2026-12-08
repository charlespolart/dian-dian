import { Router } from 'express';
import { z } from 'zod';
import { text } from '../lib/textLength.js';
import { db } from '../db/index.js';
import { pages, cells, legends, users } from '../db/schema.js';
import { requireAuth } from '../middleware/auth.js';
import { validate } from '../middleware/validate.js';
import { broadcast, notifySync } from '../lib/ws.js';
import { eq, and, asc, count, inArray } from 'drizzle-orm';
import { isUnlimited, maxFreeTrackers } from '../lib/premium.js';
import { nextRev, trace } from '../lib/revs.js';
import { applyRecognition } from '../lib/recognize.js';
import { loggableError } from '../lib/pgError.js';

const router = Router();
router.use(requireAuth);

// Get all pages for user
router.get('/', async (req, res) => {
  try {
    const result = await db.select()
      .from(pages)
      .where(eq(pages.userId, req.userId!))
      .orderBy(asc(pages.position));
    res.json(result.map(p => ({ ...p, palette: p.palette ? JSON.parse(p.palette) : null })));
  } catch (err) {
    console.error('Get pages error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

const legendInputSchema = z.object({
  color: z.string().regex(/^#[0-9A-Fa-f]{6}$/),
  label: text({ min: 1, max: 30 }),
});

const createPageSchema = z.object({
  title: text({ min: 1, max: 35 }).default('New Tracker'),
  // Omitted by the 1.4.0 first-tracker flow when `replaces` is set: the new
  // page then takes the replaced page's position.
  position: z.number().int().min(0).optional(),
  // Optional: only sent by legacy clients (≤ 1.1.0). The field is kept on the
  // table but new clients ignore it.
  year: z.number().int().min(2000).max(2100).optional(),
  // 1.4.0 first-tracker flow: legends created with the page, in one
  // transaction, positions = array index.
  legends: z.array(legendInputSchema).max(12).default([]),
  // 1.4.0: an empty page of the caller (no legend, no cell) deleted in the
  // same transaction — a dormant account's "My Tracker" is reused, not doubled.
  replaces: z.guid().optional(),
  // 1.4.0: idempotency key; the same key on a retry returns the page
  // already created (200) instead of a twin.
  clientId: z.guid().optional(),
});
type CreatePageBody = z.infer<typeof createPageSchema>;

// Create page (+ its legends, − an empty page it replaces)
router.post('/', validate(createPageSchema), async (req, res) => {
  try {
    const userId = req.userId!;
    const { title, position, year, legends: legendInputs, replaces, clientId } = req.body as CreatePageBody;

    if (clientId) {
      const [existing] = await db.select().from(pages)
        .where(and(eq(pages.userId, userId), eq(pages.clientId, clientId)))
        .limit(1);
      if (existing) {
        const existingLegends = await db.select().from(legends)
          .where(eq(legends.pageId, existing.id)).orderBy(asc(legends.position));
        res.status(200).json({
          ...existing,
          palette: existing.palette ? JSON.parse(existing.palette) : null,
          legends: existingLegends,
          replaced: null,
        });
        return;
      }
    }
    const unlimited = await isUnlimited(userId);

    const result = await db.transaction(async (tx) => {
      let replaced: string | null = null;
      let resolvedPosition = position ?? 0;
      if (replaces) {
        // Row lock: a legend/cell insert on this page takes FOR KEY SHARE on
        // it, which waits on this FOR UPDATE, so the emptiness check and
        // the delete below are atomic.
        const [old] = await tx.select({ id: pages.id, position: pages.position })
          .from(pages)
          .where(and(eq(pages.id, replaces), eq(pages.userId, userId)))
          .limit(1)
          .for('update');
        if (!old) return { status: 404 as const, error: 'Page not found' };
        const [legendRow] = await tx.select({ id: legends.id })
          .from(legends).where(eq(legends.pageId, replaces)).limit(1);
        const [cellRow] = await tx.select({ pageId: cells.pageId })
          .from(cells).where(eq(cells.pageId, replaces)).limit(1);
        if (legendRow || cellRow) return { status: 409 as const, error: 'Page is not empty' };
        await tx.delete(pages).where(eq(pages.id, replaces));
        await trace(tx, [{ userId, kind: 'page', key: old.id, pageId: old.id, rev: await nextRev(tx, userId) }]);
        replaced = old.id;
        if (position === undefined) resolvedPosition = old.position;
      }
      // Free limit, enforced here too (the app gates the + button, but a
      // stale premium flag or a modified client would get past it). Counted
      // after the replace, which keeps the count unchanged.
      if (!unlimited) {
        const [{ n }] = await tx.select({ n: count() }).from(pages).where(eq(pages.userId, userId));
        if (Number(n) >= maxFreeTrackers) {
          return { status: 403 as const, error: `Free accounts are limited to ${maxFreeTrackers} trackers` };
        }
      }
      const rev = await nextRev(tx, userId);
      const [page] = await tx.insert(pages)
        .values({
          userId, title, position: resolvedPosition, clientId: clientId ?? null,
          ...(year !== undefined ? { year } : {}),
          rev, editRev: rev, contentRev: rev,
        })
        .returning();
      let created = legendInputs.length === 0
        ? []
        : await tx.insert(legends)
            .values(legendInputs.map((l, i) => ({ pageId: page.id, color: l.color, label: l.label, position: i, rev, editRev: rev })))
            .returning();
      // An app 1.4.0's first tracker, made from one of its templates: recognised
      // now, so that its answer and the other phones carry its settings (chantier 5).
      if (created.length > 0 && await applyRecognition(tx, userId, page.id)) {
        const [again] = await tx.select().from(pages).where(eq(pages.id, page.id));
        created = await tx.select().from(legends).where(eq(legends.pageId, page.id)).orderBy(asc(legends.position));
        return { status: 201 as const, page: again, legends: created, replaced };
      }
      return { status: 201 as const, page, legends: created, replaced };
    });

    if (result.status !== 201) {
      res.status(result.status).json({ error: result.error });
      return;
    }
    const body = {
      ...result.page,
      palette: result.page.palette ? JSON.parse(result.page.palette) : null,
      legends: result.legends,
      replaced: result.replaced,
    };
    // Other devices of the account: drop the replaced page, then add the new
    // one with its legends. Apps ≤ 1.3.0 ignore the `legends` key of
    // page:created, so each legend is also sent as legend:created (1.4.0
    // dedupes by id).
    if (result.replaced) broadcast(userId, 'page:deleted', { id: result.replaced });
    broadcast(userId, 'page:created', body);
    for (const legend of result.legends) broadcast(userId, 'legend:created', legend);
    notifySync(userId);
    res.status(201).json(body);
  } catch (err) {
    console.error('Create page error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Which trackers stay open on a free account over the limit: the user's
// choice (≤ maxFreeTrackers), stored on the pages so every device agrees.
// An empty list clears the choice (the app falls back to the most active).
const keepSchema = z.object({
  ids: z.array(z.guid()).max(maxFreeTrackers),
});

router.put('/keep', validate(keepSchema), async (req, res) => {
  try {
    const userId = req.userId!;
    const { ids } = req.body as { ids: string[] };
    await db.transaction(async (tx) => {
      const rev = await nextRev(tx, userId);
      await tx.update(pages).set({ keepFree: false }).where(eq(pages.userId, userId));
      if (ids.length > 0) {
        await tx.update(pages).set({ keepFree: true })
          .where(and(eq(pages.userId, userId), inArray(pages.id, ids)));
      }
      // The choice of the open trackers is one element, numbered on the account.
      await tx.update(users).set({ keepFreeRev: rev }).where(eq(users.id, userId));
    });
    broadcast(userId, 'pages:kept', { ids });
    notifySync(userId);
    res.json({ ok: true });
  } catch (err) {
    console.error('Keep pages error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

const reorderPagesSchema = z.object({
  ids: z.array(z.guid()).max(500),
});

// Reorder pages in one request + one transaction. The pre-1.3.0 client sent
// a PATCH per page (still supported below).
router.put('/reorder', validate(reorderPagesSchema), async (req, res) => {
  try {
    const { ids } = req.body as { ids: string[] };
    await db.transaction(async (tx) => {
      const rev = await nextRev(tx, req.userId!);
      for (let i = 0; i < ids.length; i++) {
        // Scoped to the caller's pages so foreign ids are no-ops.
        await tx.update(pages)
          .set({ position: i })
          .where(and(eq(pages.id, ids[i]), eq(pages.userId, req.userId!)));
      }
      // The order of the trackers is one element, numbered on the account.
      await tx.update(users).set({ pagesOrderRev: rev }).where(eq(users.id, req.userId!));
    });
    broadcast(req.userId!, 'pages:reordered', { ids });
    notifySync(req.userId!);
    res.json({ ok: true });
  } catch (err) {
    console.error('Reorder pages error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

const paletteSchema = z.array(
  z.array(z.string().regex(/^#[0-9A-Fa-f]{6}$/)).length(6)
).min(1).max(7);

const updatePageSchema = z.object({
  title: text({ min: 1, max: 35 }).optional(),
  position: z.number().int().min(0).optional(),
  palette: paletteSchema.nullable().optional(),
});

// Update page
router.patch('/:id', validate(updatePageSchema), async (req, res) => {
  try {
    const body = { ...req.body };
    if (body.palette !== undefined) {
      body.palette = body.palette === null ? null : JSON.stringify(body.palette);
    }
    const page = await db.transaction(async (tx) => {
      const rev = await nextRev(tx, req.userId!);
      // A name or a palette is an edit of the tracker; a position (apps before
      // 1.3.0 reorder one tracker at a time) is a change of the order.
      const edits = body.title !== undefined || body.palette !== undefined;
      const [row] = await tx.update(pages)
        .set({ ...body, rev, ...(edits ? { editRev: rev, contentRev: rev } : {}) })
        .where(and(eq(pages.id, String(req.params.id)), eq(pages.userId, req.userId!)))
        .returning();
      if (row && body.position !== undefined) {
        await tx.update(users).set({ pagesOrderRev: rev }).where(eq(users.id, req.userId!));
      }
      return row;
    });
    if (!page) { res.status(404).json({ error: 'Page not found' }); return; }
    const parsed = { ...page, palette: page.palette ? JSON.parse(page.palette) : null };
    broadcast(req.userId!, 'page:updated', parsed);
    notifySync(req.userId!);
    res.json(parsed);
  } catch (err) {
    console.error('Update page error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Delete page
router.delete('/:id', async (req, res) => {
  try {
    const page = await db.transaction(async (tx) => {
      const [row] = await tx.delete(pages)
        .where(and(eq(pages.id, String(req.params.id)), eq(pages.userId, req.userId!)))
        .returning({ id: pages.id });
      if (row) await trace(tx, [{ userId: req.userId!, kind: 'page', key: row.id, pageId: row.id, rev: await nextRev(tx, req.userId!) }]);
      return row;
    });
    if (!page) { res.status(404).json({ error: 'Page not found' }); return; }
    broadcast(req.userId!, 'page:deleted', { id: page.id });
    notifySync(req.userId!);
    res.json({ ok: true });
  } catch (err) {
    console.error('Delete page error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

export default router;
