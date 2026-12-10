import { Router } from 'express';
import { z } from 'zod';
import { text } from '../lib/textLength.js';
import { db } from '../db/index.js';
import { legends, pages } from '../db/schema.js';
import { requireAuth } from '../middleware/auth.js';
import { validate } from '../middleware/validate.js';
import { broadcast, notifySync } from '../lib/ws.js';
import { nextRev, touchPageContent, trace } from '../lib/revs.js';
import { clearLegendDays } from '../lib/legendDays.js';
import { eq, and, asc } from 'drizzle-orm';
import { loggableError } from '../lib/pgError.js';

const router = Router();
router.use(requireAuth);

// Get legends for a page
router.get('/:pageId', async (req, res) => {
  try {
    const [page] = await db.select({ id: pages.id })
      .from(pages)
      .where(and(eq(pages.id, String(req.params.pageId)), eq(pages.userId, req.userId!)))
      .limit(1);
    if (!page) { res.status(404).json({ error: 'Page not found' }); return; }

    const result = await db.select()
      .from(legends)
      .where(eq(legends.pageId, String(req.params.pageId)))
      .orderBy(asc(legends.position));
    res.json(result);
  } catch (err) {
    console.error('Get legends error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

const createLegendSchema = z.object({
  color: z.string().regex(/^#[0-9A-Fa-f]{6}$/),
  label: text({ min: 1, max: 30 }),
  position: z.number().int().min(0).default(0),
});

// Create legend
router.post('/:pageId', validate(createLegendSchema), async (req, res) => {
  try {
    const [page] = await db.select({ id: pages.id })
      .from(pages)
      .where(and(eq(pages.id, String(req.params.pageId)), eq(pages.userId, req.userId!)))
      .limit(1);
    if (!page) { res.status(404).json({ error: 'Page not found' }); return; }

    // Max 12 legends per page
    const existing = await db.select({ id: legends.id })
      .from(legends)
      .where(eq(legends.pageId, String(req.params.pageId)));
    if (existing.length >= 12) { res.status(400).json({ error: 'Maximum 12 legends per page' }); return; }

    const pageId = String(req.params.pageId);
    const legend = await db.transaction(async (tx) => {
      const rev = await nextRev(tx, req.userId!);
      const [row] = await tx.insert(legends)
        .values({ pageId, ...req.body, rev, editRev: rev })
        .returning();
      await touchPageContent(tx, pageId, rev);
      return row;
    });

    broadcast(req.userId!, 'legend:created', legend);
    notifySync(req.userId!);
    res.status(201).json(legend);
  } catch (err) {
    console.error('Create legend error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

const reorderSchema = z.object({
  ids: z.array(z.guid()),
});

// Reorder legends
router.put('/:pageId/reorder', validate(reorderSchema), async (req, res) => {
  try {
    const pageId = String(req.params.pageId);

    // Ownership: the page must belong to the caller.
    const [page] = await db.select({ id: pages.id })
      .from(pages)
      .where(and(eq(pages.id, pageId), eq(pages.userId, req.userId!)))
      .limit(1);
    if (!page) { res.status(404).json({ error: 'Page not found' }); return; }

    const { ids } = req.body;
    // Constrain each update to a legend on THIS page, so foreign ids are no-ops.
    // The order of a tracker's legends is one element, numbered on the tracker.
    await db.transaction(async (tx) => {
      const rev = await nextRev(tx, req.userId!);
      for (let i = 0; i < ids.length; i++) {
        await tx.update(legends).set({ position: i })
          .where(and(eq(legends.id, ids[i]), eq(legends.pageId, pageId)));
      }
      await tx.update(pages).set({ legendsOrderRev: rev }).where(eq(pages.id, pageId));
      await touchPageContent(tx, pageId, rev);
    });
    broadcast(req.userId!, 'legends:reordered', { pageId, ids });
    notifySync(req.userId!);
    res.json({ ok: true });
  } catch (err) {
    console.error('Reorder legends error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Recolor legends
const recolorLegendSchema = z.object({
  colorMap: z.record(z.string().regex(/^#[0-9A-Fa-f]{6}$/), z.string().regex(/^#[0-9A-Fa-f]{6}$/)),
});

router.patch('/:pageId/recolor', validate(recolorLegendSchema), async (req, res) => {
  try {
    const pageId = String(req.params.pageId);
    const [page] = await db.select({ id: pages.id })
      .from(pages)
      .where(and(eq(pages.id, pageId), eq(pages.userId, req.userId!)))
      .limit(1);
    if (!page) { res.status(404).json({ error: 'Page not found' }); return; }

    const { colorMap } = req.body;
    await db.transaction(async (tx) => {
      const rev = await nextRev(tx, req.userId!);
      for (const [oldColor, newColor] of Object.entries(colorMap)) {
        await tx.update(legends)
          .set({ color: newColor as string, rev, editRev: rev })
          .where(and(eq(legends.pageId, pageId), eq(legends.color, oldColor)));
      }
      await touchPageContent(tx, pageId, rev);
    });

    broadcast(req.userId!, 'legends:recolored', { pageId, colorMap });
    notifySync(req.userId!);
    res.json({ ok: true });
  } catch (err) {
    console.error('Recolor legends error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Update legend (label/color)
const updateLegendSchema = z.object({
  label: text({ min: 1, max: 30 }).optional(),
  color: z.string().regex(/^#[0-9A-Fa-f]{6}$/).optional(),
});

router.patch('/:id', validate(updateLegendSchema), async (req, res) => {
  try {
    const [legend] = await db.select({ id: legends.id, pageId: legends.pageId })
      .from(legends)
      .where(eq(legends.id, String(req.params.id)))
      .limit(1);
    if (!legend) { res.status(404).json({ error: 'Legend not found' }); return; }

    const [page] = await db.select({ id: pages.id })
      .from(pages)
      .where(and(eq(pages.id, legend.pageId), eq(pages.userId, req.userId!)))
      .limit(1);
    if (!page) { res.status(403).json({ error: 'Unauthorized' }); return; }

    const updated = await db.transaction(async (tx) => {
      const rev = await nextRev(tx, req.userId!);
      const [row] = await tx.update(legends)
        .set({ ...req.body, rev, editRev: rev })
        .where(eq(legends.id, String(req.params.id)))
        .returning();
      await touchPageContent(tx, legend.pageId, rev);
      return row;
    });

    broadcast(req.userId!, 'legend:updated', updated);
    notifySync(req.userId!);
    res.json(updated);
  } catch (err) {
    console.error('Update legend error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Delete legend
router.delete('/:id', async (req, res) => {
  try {
    const [legend] = await db.select({ id: legends.id, pageId: legends.pageId, color: legends.color })
      .from(legends)
      .where(eq(legends.id, String(req.params.id)))
      .limit(1);
    if (!legend) { res.status(404).json({ error: 'Legend not found' }); return; }

    // Verify ownership
    const [page] = await db.select({ id: pages.id })
      .from(pages)
      .where(and(eq(pages.id, legend.pageId), eq(pages.userId, req.userId!)))
      .limit(1);
    if (!page) { res.status(403).json({ error: 'Unauthorized' }); return; }

    const days = await db.transaction(async (tx) => {
      const rev = await nextRev(tx, req.userId!);
      await tx.delete(legends).where(eq(legends.id, String(req.params.id)));
      // Its days go with it, as by sync.
      const gone = await clearLegendDays(tx, req.userId!, legend.pageId, legend.id, legend.color, rev);
      // The rhythm's subject it was (stats lot 2): back to the default, as by sync.
      await tx.update(pages).set({ rhythmLegendId: null }).where(and(eq(pages.id, legend.pageId), eq(pages.rhythmLegendId, String(req.params.id))));
      await trace(tx, [{ userId: req.userId!, kind: 'legend', key: String(req.params.id), pageId: legend.pageId, rev }]);
      await touchPageContent(tx, legend.pageId, rev);
      return gone;
    });
    broadcast(req.userId!, 'legend:deleted', { id: String(req.params.id), pageId: legend.pageId });
    for (const c of days) broadcast(req.userId!, 'cell:deleted', { pageId: legend.pageId, ...c });
    notifySync(req.userId!);
    res.json({ ok: true });
  } catch (err) {
    console.error('Delete legend error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

export default router;
