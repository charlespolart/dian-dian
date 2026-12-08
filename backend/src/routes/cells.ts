import { Router } from 'express';
import { z } from 'zod';
import { text } from '../lib/textLength.js';
import { db } from '../db/index.js';
import { cells, pages } from '../db/schema.js';
import { requireAuth } from '../middleware/auth.js';
import { validate } from '../middleware/validate.js';
import { broadcast, notifySync } from '../lib/ws.js';
import { eq, and } from 'drizzle-orm';
import { daysInMonth } from '../lib/dates.js';
import { lockedPageIds } from '../lib/premium.js';
import { cellKey, nextRev, touchPageContent, trace } from '../lib/revs.js';
import { loggableError } from '../lib/pgError.js';

const router = Router();
router.use(requireAuth);

// A tracker the free tier shows closed is also closed to writes here (the
// app computes the same set); apps ≤ 1.3.0 that still open it see their
// taps reverted. Reads stay open: nothing is ever hidden or deleted.
async function lockedByFreeTier(userId: string, pageId: string, res: import('express').Response): Promise<boolean> {
  if (!(await lockedPageIds(userId)).has(pageId)) return false;
  res.status(403).json({ error: 'Tracker locked by the free tier' });
  return true;
}

// Legacy clients (≤ 1.1.0) don't send a year — we fall back to the page's
// own pages.year so their stored data continues to render correctly. New
// clients always send year explicitly.
function pickYear(input: unknown, pageYear: number): number {
  if (typeof input === 'number' && Number.isInteger(input)) return input;
  if (typeof input === 'string') {
    const n = parseInt(input, 10);
    if (!Number.isNaN(n)) return n;
  }
  return pageYear;
}

// Get cells for a page. Filtered by year (defaults to the page's own year for
// legacy compat) unless `?all=true` is passed — used by global all-time stats.
router.get('/:pageId', async (req, res) => {
  try {
    const [page] = await db.select({ id: pages.id, year: pages.year })
      .from(pages)
      .where(and(eq(pages.id, String(req.params.pageId)), eq(pages.userId, req.userId!)))
      .limit(1);
    if (!page) { res.status(404).json({ error: 'Page not found' }); return; }

    const pageId = String(req.params.pageId);
    if (req.query.all === 'true') {
      const result = await db.select().from(cells).where(eq(cells.pageId, pageId));
      res.json(result);
      return;
    }

    const year = pickYear(req.query.year, page.year);
    const result = await db.select()
      .from(cells)
      .where(and(eq(cells.pageId, pageId), eq(cells.year, year)));
    res.json(result);
  } catch (err) {
    console.error('Get cells error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Months are 1-based (1 = January) everywhere: the app grid, the seed data
// and the stats all use 1..12. The original schema said 0..11, which made
// every December write fail validation with a 400.
const upsertCellSchema = z.object({
  year: z.number().int().min(2000).max(2100).optional(),
  month: z.number().int().min(1).max(12),
  day: z.number().int().min(1).max(31),
  color: z.string().regex(/^#[0-9A-Fa-f]{6}$/, 'Couleur hex invalide'),
  comment: text({ max: 200 }).nullable().optional(),
});

router.put('/:pageId', validate(upsertCellSchema), async (req, res) => {
  try {
    const pageId = String(req.params.pageId);
    const { month, day, color, comment } = req.body;

    const [page] = await db.select({ id: pages.id, year: pages.year })
      .from(pages)
      .where(and(eq(pages.id, pageId), eq(pages.userId, req.userId!)))
      .limit(1);
    if (!page) { res.status(404).json({ error: 'Page not found' }); return; }
    if (await lockedByFreeTier(req.userId!, pageId, res)) return;
    const year = pickYear(req.body.year, page.year);
    // Leap-aware day check needs the resolved year, so it lives here rather
    // than in the zod schema.
    if (day > daysInMonth(month, year)) {
      res.status(400).json({ error: 'Invalid day for month' });
      return;
    }

    // Numbered (lib/revs.ts): what this app writes counts as a change for
    // the offline rule of the newer apps.
    const cell = await db.transaction(async (tx) => {
      const rev = await nextRev(tx, req.userId!);
      const [row] = await tx.insert(cells)
        .values({ pageId, year, month, day, color, comment: comment ?? null, updatedAt: new Date(), rev, editRev: rev })
        .onConflictDoUpdate({
          target: [cells.pageId, cells.year, cells.month, cells.day],
          set: { color, comment: comment ?? null, updatedAt: new Date(), rev, editRev: rev },
        })
        .returning();
      await touchPageContent(tx, pageId, rev);
      return row;
    });

    broadcast(req.userId!, 'cell:updated', cell);
    notifySync(req.userId!);
    res.json(cell);
  } catch (err) {
    console.error('Upsert cell error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

const deleteCellSchema = z.object({
  year: z.number().int().min(2000).max(2100).optional(),
  month: z.number().int().min(1).max(12),
  day: z.number().int().min(1).max(31),
});

router.delete('/:pageId', validate(deleteCellSchema), async (req, res) => {
  try {
    const pageId = String(req.params.pageId);
    const { month, day } = req.body;

    const [page] = await db.select({ id: pages.id, year: pages.year })
      .from(pages)
      .where(and(eq(pages.id, pageId), eq(pages.userId, req.userId!)))
      .limit(1);
    if (!page) { res.status(404).json({ error: 'Page not found' }); return; }
    if (await lockedByFreeTier(req.userId!, pageId, res)) return;
    const year = pickYear(req.body.year, page.year);

    await db.transaction(async (tx) => {
      const gone = await tx.delete(cells)
        .where(and(
          eq(cells.pageId, pageId),
          eq(cells.year, year),
          eq(cells.month, month),
          eq(cells.day, day),
        ))
        .returning({ day: cells.day });
      if (gone.length === 0) return; // nothing was there: nothing changed
      const rev = await nextRev(tx, req.userId!);
      await trace(tx, [{ userId: req.userId!, kind: 'cell', key: cellKey(pageId, year, month, day), pageId, rev }]);
      await touchPageContent(tx, pageId, rev);
    });

    broadcast(req.userId!, 'cell:deleted', { pageId, year, month, day });
    notifySync(req.userId!);
    res.json({ ok: true });
  } catch (err) {
    console.error('Delete cell error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Recolor: rename one color → another across ALL years for this tracker.
// (Legend rename is conceptually global to the tracker, not year-specific.)
const recolorSchema = z.object({
  colorMap: z.record(z.string().regex(/^#[0-9A-Fa-f]{6}$/), z.string().regex(/^#[0-9A-Fa-f]{6}$/)),
});

router.patch('/:pageId/recolor', validate(recolorSchema), async (req, res) => {
  try {
    const pageId = String(req.params.pageId);
    const [page] = await db.select({ id: pages.id })
      .from(pages)
      .where(and(eq(pages.id, pageId), eq(pages.userId, req.userId!)))
      .limit(1);
    if (!page) { res.status(404).json({ error: 'Page not found' }); return; }
    if (await lockedByFreeTier(req.userId!, pageId, res)) return;

    const { colorMap } = req.body;
    // One transaction: a multi-color rename must not half-apply. An app
    // before chantier 10 recolours the days itself: each day it touches is
    // an edit of that day for the offline rule (the newer apps recolour
    // through the legend, which leaves the days' edit numbers alone).
    await db.transaction(async (tx) => {
      const rev = await nextRev(tx, req.userId!);
      for (const [oldColor, newColor] of Object.entries(colorMap)) {
        await tx.update(cells)
          .set({ color: newColor as string, updatedAt: new Date(), rev, editRev: rev })
          .where(and(eq(cells.pageId, pageId), eq(cells.color, oldColor)));
      }
      await touchPageContent(tx, pageId, rev);
    });

    broadcast(req.userId!, 'cells:recolored', { pageId, colorMap });
    notifySync(req.userId!);
    res.json({ ok: true });
  } catch (err) {
    console.error('Recolor cells error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Reset all cells for a page in a specific year (defaults to current year).
router.delete('/:pageId/all', async (req, res) => {
  try {
    const pageId = String(req.params.pageId);
    const [page] = await db.select({ id: pages.id, year: pages.year })
      .from(pages)
      .where(and(eq(pages.id, pageId), eq(pages.userId, req.userId!)))
      .limit(1);
    if (!page) { res.status(404).json({ error: 'Page not found' }); return; }
    if (await lockedByFreeTier(req.userId!, pageId, res)) return;

    const year = pickYear(req.body?.year ?? req.query.year, page.year);
    await db.transaction(async (tx) => {
      const gone = await tx.delete(cells)
        .where(and(eq(cells.pageId, pageId), eq(cells.year, year)))
        .returning({ month: cells.month, day: cells.day });
      if (gone.length === 0) return;
      const rev = await nextRev(tx, req.userId!);
      await trace(tx, gone.map((c) => ({ userId: req.userId!, kind: 'cell' as const, key: cellKey(pageId, year, c.month, c.day), pageId, rev })));
      await touchPageContent(tx, pageId, rev);
    });

    broadcast(req.userId!, 'cells:reset', { pageId, year });
    notifySync(req.userId!);
    res.json({ ok: true });
  } catch (err) {
    console.error('Reset cells error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

export default router;
