/**
 * A legend deleted takes its days with it: the app asks « Supprimer cette
 * légende et tous les points associés ? ». Both ways of deleting one (the
 * sync's `legend.delete`, app 1.4.0's `DELETE /api/legends/:id`) do it here,
 * in their transaction, under their number.
 */
import { and, eq, ne, sql } from 'drizzle-orm';
import { cells, legends } from '../db/schema.js';
import { cellKey, trace, type Tx } from './revs.js';

/**
 * Clears the days of [pageId] in [color] (case aside, as the legends'
 * colours are compared), every year, traced under [rev] so
 * the other phones clear them too. A colour another legend of the tracker
 * has (two identical colours, made before the editor forbade them) keeps
 * its days: they are that legend's too. Returns the days that went, for
 * the `cell:deleted` app 1.4.0 listens to.
 */
export async function clearLegendDays(
  tx: Tx, userId: string, pageId: string, legendId: string, color: string, rev: number,
): Promise<{ year: number; month: number; day: number }[]> {
  const [shared] = await tx.select({ id: legends.id }).from(legends)
    .where(and(eq(legends.pageId, pageId), ne(legends.id, legendId), sql`lower(${legends.color}) = lower(${color})`))
    .limit(1);
  if (shared) return [];
  const gone = await tx.delete(cells)
    .where(and(eq(cells.pageId, pageId), sql`lower(${cells.color}) = lower(${color})`))
    .returning({ year: cells.year, month: cells.month, day: cells.day });
  if (gone.length > 0) await trace(tx, gone.map((c) => ({ userId, kind: 'cell' as const, key: cellKey(pageId, c.year, c.month, c.day), pageId, rev })));
  return gone;
}
