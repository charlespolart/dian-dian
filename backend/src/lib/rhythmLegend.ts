/**
 * The rhythm's chosen subject (`pages.rhythm_legend_id`, chantier 5, lot 2):
 * a legend of its own tracker, or null for the default subject.
 */

/** [id] when it is one of the tracker's legends, else null (the default). */
export function ownSubject(id: string | null | undefined, legendIds: readonly string[]): string | null {
  return id != null && legendIds.includes(id) ? id : null;
}

/**
 * A copy whose legends got new ids (a twin settled by a join, a purchase's
 * take-back): the subject is the legend at the same place.
 */
export function legendAtSamePlace(
  id: string | null,
  from: readonly { id: string; position: number }[],
  to: readonly { id: string; position: number }[],
): string | null {
  if (id === null) return null;
  const place = from.find((l) => l.id === id)?.position;
  if (place === undefined) return null;
  return to.find((l) => l.position === place)?.id ?? null;
}
