/**
 * The two-phone cases of the offline sync (chantier 10, spec
 * docs/superpowers/specs/2026-11-26-offline-sync-design.md, H17 to H29),
 * end to end against a RUNNING backend (default http://localhost:3001).
 *
 * Each "phone" below keeps a copy and a queue by the rules of the app's
 * copy (flutter_app/lib/data/local_store.dart and sync_engine.dart): the
 * numbers a change carries, the merge of changes to one element, the read
 * of what changed before sending what waited, the recolour of what waits.
 * App 1.4.0 is simulated by the routes it uses today. Every scenario checks
 * what the spec says, then that both phones end with the server's copy.
 *
 * Registers two throwaway accounts and deletes them at the end.
 * Run: cd backend && npx tsx scripts/sync-scenarios.ts
 */
import 'dotenv/config';
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';

const BASE = process.env.SMOKE_BASE ?? 'http://localhost:3001';

// eslint-disable-next-line @typescript-eslint/no-explicit-any
type Json = any;

async function http(method: string, path: string, token: string | null, body?: unknown): Promise<{ status: number; json: Json }> {
  const res = await fetch(`${BASE}${path}`, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let json: Json = null;
  try { json = JSON.parse(text); } catch { /* non-JSON body */ }
  return { status: res.status, json };
}

/**
 * The account the phones share: an invisible one (chantier 9; since lot 2
 * no account is created by address and password). Its first phone creates
 * it, the others open it with its key: each its own session.
 */
interface Account { id: string; key: string }
const newAccount = (): Account => ({ id: randomUUID(), key: randomBytes(32).toString('base64url') });
const someNet = () => `10.${Math.floor(Math.random() * 250)}.${Math.floor(Math.random() * 250)}.${Math.floor(Math.random() * 250)}`;

async function openWith(path: string, account: Account, expected: number): Promise<string> {
  const res = await fetch(`${BASE}${path}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': someNet() },
    body: JSON.stringify(account),
  });
  const json = await res.json() as Json;
  assert.equal(res.status, expected, `${path}: ${JSON.stringify(json)}`);
  return json.accessToken as string;
}

const register = (account: Account) => openWith('/api/auth/invisible', account, 201);
const login = (account: Account) => openWith('/api/auth/key', account, 200);

const two = (n: number) => String(n).padStart(2, '0');
const cellKey = (pageId: string, y: number, m: number, d: number) => `${pageId}:${y}-${two(m)}-${two(d)}`;

interface Page { title: string; position: number; palette: Json; keepFree: boolean; editRev: number; contentRev: number; legendsOrderRev: number }
interface Legend { pageId: string; color: string; label: string; position: number; editRev: number }
interface Cell { color: string | null; comment: string | null; editRev: number; rev: number; clearedBy?: string }
interface Queued { id: string; kind: string; element: string; pageId: string | null; base: number | null; data: Json; waited: boolean; sent: boolean }

/** A phone: its copy of the account, its queue, what it was told. */
class Phone {
  offline = false;
  rev = 0;
  needsFull = true;
  pages = new Map<string, Page>();
  legends = new Map<string, Legend>();
  cells = new Map<string, Cell>();
  settings = new Map<string, { value: Json; rev: number }>();
  pagesOrderRev = 0;
  keepFreeRev = 0;
  queue: Queued[] = [];
  outcomes: Json[] = [];

  constructor(readonly name: string, readonly token: string) {}

  // --- writing on the phone ------------------------------------------------

  /** A gesture: written on the phone with its entry in the queue; sent at once online. */
  async change(kind: string, data: Json): Promise<Queued> {
    const q = this.record(kind, data);
    if (!this.offline) await this.sync();
    return q;
  }

  record(kind: string, data: Json): Queued {
    const element = this.elementOf(kind, data);
    const pageId = kind.startsWith('cell.') || kind === 'legend.create' || kind === 'legends.reorder'
      ? data.pageId as string
      : kind.startsWith('page.') ? data.id as string
      : kind === 'legend.update' || kind === 'legend.delete' ? this.legends.get(data.id)?.pageId ?? null : null;
    const base = this.baseOf(kind, data);
    const id = randomUUID();
    this.applyLocal(kind, data, id);
    if (kind === 'page.delete' && this.queue.some((q) => q.kind === 'page.create' && q.pageId === pageId && !q.sent)) {
      // The server never knew this tracker: nothing of it leaves (C1).
      this.queue = this.queue.filter((q) => q.pageId !== pageId || q.sent);
      return { id: randomUUID(), kind, element, pageId, base, data, waited: this.offline, sent: false };
    }
    const last = [...this.queue].reverse().find((q) => q.element === element && !q.sent);
    // A day emptied by a legend deletion still queued: a change made after it
    // never merges into one made before it, which would leave first and be
    // taken by the deletion (review of the simulator pass).
    const clearedBy = kind.startsWith('cell.') ? this.cells.get(cellKey(data.pageId, data.year, data.month, data.day))?.clearedBy : undefined;
    const across = last !== undefined && clearedBy !== undefined && this.queue.indexOf(last) < this.queue.findIndex((q) => q.id === clearedBy);
    if (last && !across && Phone.merges(last.kind, kind)) {
      last.data = kind.endsWith('.update') ? { ...last.data, ...data } : data;
      last.kind = kind;
      last.waited = last.waited || this.offline;
      if (['pages.reorder', 'pages.keep', 'legends.reorder'].includes(kind)) {
        // An order or a choice moves after what was created since (I5).
        this.queue = this.queue.filter((q) => q !== last);
        this.queue.push(last);
      }
      return last; // the first base stays (H28)
    }
    const q: Queued = { id, kind, element, pageId, base, data, waited: this.offline, sent: false };
    this.queue.push(q);
    return q;
  }

  static merges(earlier: string, later: string): boolean {
    const days = new Set(['cell.set', 'cell.clear']);
    if (days.has(earlier) && days.has(later)) return true;
    if (earlier !== later) return false;
    return !['page.create', 'legend.create', 'page.delete', 'legend.delete'].includes(later);
  }

  elementOf(kind: string, d: Json): string {
    if (kind.startsWith('cell.')) return `cell:${cellKey(d.pageId, d.year, d.month, d.day)}`;
    if (kind === 'page.delete') return `page-delete:${d.id}`;
    if (kind.startsWith('page.')) return `page:${d.id}`;
    if (kind === 'pages.reorder') return 'pages-order';
    if (kind === 'pages.keep') return 'pages-keep';
    if (kind.startsWith('legend.')) return `legend:${d.id}`;
    if (kind === 'legends.reorder') return `legends-order:${d.pageId}`;
    if (kind === 'setting.set') return `setting:${d.key}`;
    throw new Error(`unknown kind ${kind}`);
  }

  baseOf(kind: string, d: Json): number | null {
    switch (kind) {
      case 'cell.set': case 'cell.clear': return this.cells.get(cellKey(d.pageId, d.year, d.month, d.day))?.editRev ?? null; // never seen: no number (I2)
      case 'page.update': return this.pages.get(d.id)?.editRev ?? null;
      case 'page.delete': return this.pages.get(d.id)?.contentRev ?? null;
      case 'pages.reorder': return this.pagesOrderRev;
      case 'pages.keep': return this.keepFreeRev;
      case 'legend.update': return this.legends.get(d.id)?.editRev ?? null;
      // A legend's deletion takes its days: compared with its tracker's content (H21).
      case 'legend.delete': { const l = this.legends.get(d.id); return l ? this.pages.get(l.pageId)?.contentRev ?? null : null; }
      case 'legends.reorder': return this.pages.get(d.pageId)?.legendsOrderRev ?? null;
      case 'setting.set': return this.settings.get(d.key)?.rev ?? 0;
      default: return null; // creations
    }
  }

  applyLocal(kind: string, d: Json, id = '') {
    switch (kind) {
      case 'cell.set': {
        const key = cellKey(d.pageId, d.year, d.month, d.day);
        const known = this.cells.get(key);
        this.cells.set(key, { color: d.color, comment: d.comment ?? null, editRev: known?.editRev ?? 0, rev: known?.rev ?? 0, clearedBy: known?.clearedBy });
        break;
      }
      case 'cell.clear': {
        const cell = this.cells.get(cellKey(d.pageId, d.year, d.month, d.day));
        if (cell) { cell.color = null; cell.comment = null; }
        break;
      }
      case 'page.create':
        this.pages.set(d.id, { title: d.title, position: this.pages.size, palette: d.palette ?? null, keepFree: false, editRev: 0, contentRev: 0, legendsOrderRev: 0 });
        for (const [i, l] of (d.legends ?? []).entries()) this.legends.set(l.id, { pageId: d.id, color: l.color, label: l.label, position: i, editRev: 0 });
        break;
      case 'page.update': {
        const p = this.pages.get(d.id);
        if (p && d.title !== undefined) p.title = d.title;
        if (p && d.palette !== undefined) p.palette = d.palette;
        break;
      }
      case 'page.delete': this.dropPage(d.id); break;
      case 'pages.reorder': this.order(this.pages, d.ids); break;
      case 'pages.keep': for (const [id, p] of this.pages) p.keepFree = d.ids.includes(id); break;
      case 'legend.create': this.legends.set(d.id, { pageId: d.pageId, color: d.color, label: d.label, position: this.legendsOf(d.pageId).length, editRev: 0 }); break;
      case 'legend.update': {
        const l = this.legends.get(d.id);
        if (!l) break;
        if (d.color !== undefined && d.color !== l.color) this.recolorWaiting(l.pageId, l.color, d.color);
        if (d.label !== undefined) l.label = d.label;
        if (d.color !== undefined) l.color = d.color;
        break;
      }
      case 'legend.delete': {
        // Its days go with it, unless another legend has the colour (as the app does it).
        const l = this.legends.get(d.id);
        this.legends.delete(d.id);
        if (l && !this.legendsOf(l.pageId).some(([, o]) => o.color.toUpperCase() === l.color.toUpperCase())) {
          // Marked with the deletion: they take its number once it is applied.
          for (const [key, c] of this.cells) {
            if (key.startsWith(`${l.pageId}:`) && c.color?.toUpperCase() === l.color.toUpperCase()) { c.color = null; c.comment = null; c.clearedBy = id; }
          }
        }
        break;
      }
      case 'legends.reorder': this.order(new Map(this.legendsOf(d.pageId)), d.ids); break;
      case 'setting.set': this.settings.set(d.key, { value: d.value, rev: this.settings.get(d.key)?.rev ?? 0 }); break;
    }
  }

  legendsOf(pageId: string): [string, Legend][] {
    return [...this.legends].filter(([, l]) => l.pageId === pageId).sort((a, b) => a[1].position - b[1].position);
  }

  order<T extends { position: number }>(items: Map<string, T>, ids: string[]) {
    let i = 0;
    for (const id of ids) { const x = items.get(id); if (x) x.position = i++; }
    for (const [id, x] of [...items].sort((a, b) => a[1].position - b[1].position)) if (!ids.includes(id)) x.position = i++;
  }

  dropPage(id: string) {
    this.pages.delete(id);
    for (const [lid, l] of this.legends) if (l.pageId === id) this.legends.delete(lid);
    for (const key of this.cells.keys()) if (key.startsWith(`${id}:`)) this.cells.delete(key);
  }

  /** A legend deleted elsewhere: its days go (as the server did it), and the
   * days coloured in it while offline are not sent — refused and told, never
   * a dot no legend explains. A colour another legend has keeps them. */
  dropLegend(id: string): string[] {
    const l = this.legends.get(id);
    this.legends.delete(id);
    if (!l || this.legendsOf(l.pageId).some(([, o]) => o.color.toUpperCase() === l.color.toUpperCase())) return [];
    const same = (color: string | null | undefined) => color?.toUpperCase() === l.color.toUpperCase();
    const dropped: string[] = [];
    for (const q of [...this.queue]) {
      if (q.kind !== 'cell.set' || q.sent || q.pageId !== l.pageId || !same(q.data.color)) continue;
      this.queue = this.queue.filter((x) => x !== q);
      this.outcomes.push({ kind: q.kind, data: q.data, status: 'rejected', reason: 'color_gone' });
      dropped.push(q.element);
    }
    for (const [key, c] of this.cells) if (key.startsWith(`${l.pageId}:`) && same(c.color)) { c.color = null; c.comment = null; }
    return dropped;
  }

  recolorDays(pageId: string, from: string, to: string) {
    for (const [key, c] of this.cells) if (key.startsWith(`${pageId}:`) && c.color === from) c.color = to;
  }

  /** The days and the queued days of a legend recoloured take its new colour (H29, I5). */
  recolorWaiting(pageId: string, from: string, to: string) {
    this.recolorDays(pageId, from, to);
    for (const q of this.queue) if (q.kind === 'cell.set' && q.pageId === pageId && q.data.color === from) q.data = { ...q.data, color: to };
  }

  // --- syncing -------------------------------------------------------------

  /** Offline: what is queued has waited. Online: read first if something
   * waited (H29), send the queue in order, read what changed. [loseAnswer]:
   * the server applies the first batch but its answer never arrives. */
  async sync({ loseAnswer = false } = {}) {
    if (this.offline) {
      for (const q of this.queue) q.waited = true;
      return;
    }
    if (this.queue.some((q) => q.waited)) await this.pull();
    while (this.queue.length > 0) {
      // A batch stops before a second change of one element: it leaves once
      // the first one's answer has given it its number (H28).
      // ... and before a legend change of a tracker created earlier in it, or a
      // tracker deletion after changes inside that tracker (C1).
      const provided = new Set<string>();
      const batch: Queued[] = [];
      for (const q of this.queue.slice(0, 100)) {
        // ... and a legend deletion after changes inside its tracker, and a day
        // change after a legend deletion of its tracker (the day may be one it
        // emptied: it takes the deletion's number first).
        const needs = [
          q.element,
          ...((q.kind === 'page.delete' || q.kind === 'legend.delete') && q.pageId ? [`in:${q.pageId}`] : []),
          ...(q.kind.startsWith('cell.') && q.pageId ? [`legend-days:${q.pageId}`] : []),
        ];
        if (needs.some((n) => provided.has(n))) break;
        batch.push(q);
        provided.add(q.element);
        if (q.pageId) provided.add(`in:${q.pageId}`);
        if (q.kind === 'legend.delete' && q.pageId) provided.add(`legend-days:${q.pageId}`);
        if (q.kind === 'page.create') for (const l of q.data.legends ?? []) provided.add(`legend:${l.id}`);
      }
      for (const q of batch) q.sent = true;
      const res = await http('POST', '/api/sync/mutations', this.token, {
        mutations: batch.map((q) => ({ id: q.id, kind: q.kind, waited: q.waited, base: q.base, data: q.data })),
      });
      assert.equal(res.status, 200, `${this.name} send: ${JSON.stringify(res.json)}`);
      if (loseAnswer) {
        // As the engine does on a failed send: everything still queued has waited.
        for (const q of this.queue) q.waited = true;
        return;
      }
      this.settle(res.json.results);
    }
    await this.pull();
  }

  settle(results: Json[]) {
    for (const r of results) {
      const i = this.queue.findIndex((q) => q.id === r.id);
      if (i < 0) continue;
      const m = this.queue[i];
      this.queue.splice(i, 1);
      if (r.status === 'applied') {
        const element = r.revs?.element as number | undefined;
        const content = r.revs?.content as number | undefined;
        if (element !== undefined) {
          for (const q of this.queue.slice(i)) if (q.element === m.element) q.base = element;
          this.setNumber(m, element);
          if (m.kind === 'page.create') {
            for (const l of m.data.legends ?? []) {
              const local = this.legends.get(l.id);
              if (local) local.editRev = element;
              for (const q of this.queue.slice(i)) if (q.element === `legend:${l.id}`) q.base = element;
            }
          }
        }
        if (m.kind === 'legend.delete' && element !== undefined) {
          // The days it emptied take its number, and so do the changes queued for them (H28).
          for (const [key, c] of this.cells) {
            if (c.clearedBy !== m.id) continue;
            c.editRev = element; c.rev = element; c.clearedBy = undefined;
            for (const q of this.queue.slice(i)) if (q.element === `cell:${key}`) q.base = element;
          }
        }
        if (content !== undefined && m.pageId) {
          for (const q of this.queue.slice(i)) if ((q.kind === 'page.delete' || q.kind === 'legend.delete') && q.pageId === m.pageId) q.base = content;
          const p = this.pages.get(m.pageId);
          if (p) p.contentRev = content;
        }
        continue;
      }
      this.outcomes.push({ kind: m.kind, data: m.data, status: r.status, current: r.current, reason: r.reason });
      this.needsFull = true; // set aside or refused: the full copy puts the phone right
      for (const c of this.cells.values()) if (c.clearedBy === m.id) c.clearedBy = undefined;
      if (r.status === 'rejected') continue;
      const legendOnly = m.kind === 'legend.update' || m.kind === 'legend.delete';
      if (r.status === 'deleted' && m.pageId && !legendOnly) {
        const later = this.queue.slice(i).filter((q) => q.pageId === m.pageId);
        for (const d of later) this.outcomes.push({ kind: d.kind, data: d.data, status: 'deleted' });
        this.queue = this.queue.filter((q) => !later.includes(q));
      }
    }
  }

  setNumber(m: Queued, rev: number) {
    const d = m.data;
    switch (m.kind) {
      case 'cell.set': case 'cell.clear': { const c = this.cells.get(cellKey(d.pageId, d.year, d.month, d.day)); if (c) { c.editRev = rev; c.rev = rev; } break; }
      case 'page.create': case 'page.update': { const p = this.pages.get(d.id); if (p) p.editRev = rev; break; }
      case 'legend.create': case 'legend.update': { const l = this.legends.get(d.id); if (l) l.editRev = rev; break; }
      case 'pages.reorder': this.pagesOrderRev = rev; break;
      case 'pages.keep': this.keepFreeRev = rev; break;
      case 'legends.reorder': { const p = this.pages.get(d.pageId); if (p) p.legendsOrderRev = rev; break; }
      case 'setting.set': { const s = this.settings.get(d.key); if (s) s.rev = rev; break; }
    }
  }

  async pull() {
    const res = await http('GET', `/api/sync?since=${this.needsFull ? 0 : this.rev}`, this.token);
    assert.equal(res.status, 200, `${this.name} pull: ${JSON.stringify(res.json)}`);
    this.applyServer(res.json);
  }

  applyServer(d: Json) {
    const waiting = new Set(this.queue.map((q) => q.element));
    const deleting = new Set(this.queue.filter((q) => q.kind === 'page.delete').map((q) => q.pageId));
    const creating = new Set(this.queue.filter((q) => q.kind === 'page.create').map((q) => q.pageId));
    const creatingLegends = new Set(this.queue.filter((q) => q.kind === 'legend.create').map((q) => q.data.id));
    // A legend deleted elsewhere first: the days waiting in its colour are
    // dropped, and their traces then clear them like any other day.
    const drop = (id: string) => { for (const key of this.dropLegend(id)) if (!this.queue.some((q) => q.element === key)) waiting.delete(key); };
    for (const t of d.deletions) if (t.kind === 'legend' && !waiting.has(`legend:${t.key}`)) drop(t.key);
    if (d.full) {
      const serverPages = new Set(d.pages.map((p: Json) => p.id));
      for (const id of [...this.pages.keys()]) if (!serverPages.has(id) && !creating.has(id)) this.dropPage(id);
      const serverLegends = new Set(d.legends.map((l: Json) => l.id));
      for (const [id, l] of [...this.legends]) {
        if (!serverLegends.has(id) && !creatingLegends.has(id) && !creating.has(l.pageId) && !waiting.has(`legend:${id}`)) drop(id);
      }
      const serverCells = new Set(Object.entries(d.cells as Record<string, Json[]>).flatMap(([pageId, rows]) => rows.map((c) => cellKey(pageId, c[0], c[1], c[2]))));
      for (const key of [...this.cells.keys()]) {
        if (!serverCells.has(key) && !waiting.has(`cell:${key}`) && !creating.has(key.split(':')[0])) this.cells.delete(key);
      }
    }
    for (const p of d.pages) {
      if (deleting.has(p.id)) continue;
      const mine = waiting.has(`page:${p.id}`);
      const local = this.pages.get(p.id);
      const next: Page = local ?? { title: p.title, position: p.position, palette: p.palette, keepFree: false, editRev: p.editRev, contentRev: 0, legendsOrderRev: 0 };
      if (!mine) { next.title = p.title; next.palette = p.palette; next.editRev = p.editRev; }
      if (!waiting.has('pages-order') || !local) next.position = p.position;
      if (!waiting.has('pages-keep')) next.keepFree = p.keepFree === true;
      next.contentRev = p.contentRev;
      next.legendsOrderRev = p.legendsOrderRev;
      this.pages.set(p.id, next);
    }
    for (const l of d.legends) {
      if (deleting.has(l.pageId) || waiting.has(`legend:${l.id}`)) continue;
      const local = this.legends.get(l.id);
      // A legend recoloured elsewhere recolours what waits (H29).
      if (local && local.color !== l.color) {
        this.recolorWaiting(l.pageId, local.color, l.color);
      }
      this.legends.set(l.id, {
        pageId: l.pageId, color: l.color, label: l.label, editRev: l.editRev,
        position: waiting.has(`legends-order:${l.pageId}`) && local ? local.position : l.position,
      });
    }
    for (const [pageId, rows] of Object.entries(d.cells as Record<string, Json[]>)) {
      if (deleting.has(pageId)) continue;
      for (const c of rows) {
        const key = cellKey(pageId, c[0], c[1], c[2]);
        if (waiting.has(`cell:${key}`)) continue;
        this.cells.set(key, { color: c[3], comment: c[4], editRev: c[6], rev: c[5] });
      }
    }
    for (const t of d.deletions) {
      if (t.kind === 'page' && !creating.has(t.key)) this.dropPage(t.key);
      if (t.kind === 'cell' && !waiting.has(`cell:${t.key}`) && (this.cells.get(t.key)?.rev ?? 0) < t.rev) {
        // Only a trace newer than the day the phone has clears it (C2).
        this.cells.set(t.key, { color: null, comment: null, editRev: t.rev, rev: t.rev });
      }
    }
    if (d.pagesOrder && !waiting.has('pages-order')) { this.order(this.pages, d.pagesOrder.ids); this.pagesOrderRev = d.pagesOrder.rev; }
    if (d.keepFree && !waiting.has('pages-keep')) {
      for (const [id, p] of this.pages) p.keepFree = d.keepFree.ids.includes(id);
      this.keepFreeRev = d.keepFree.rev;
    }
    for (const [pageId, o] of Object.entries(d.legendsOrder as Record<string, Json>)) {
      if (!waiting.has(`legends-order:${pageId}`)) {
        this.order(new Map(this.legendsOf(pageId)), o.ids);
        const p = this.pages.get(pageId);
        if (p) p.legendsOrderRev = o.rev;
      }
    }
    for (const [key, s] of Object.entries(d.settings as Record<string, Json>)) {
      if (!waiting.has(`setting:${key}`)) this.settings.set(key, { value: s.value, rev: s.rev });
    }
    this.rev = d.rev;
    this.needsFull = false;
  }

  /** What the screens show, comparable between phones. */
  view() {
    return {
      pages: [...this.pages].sort((a, b) => a[1].position - b[1].position || a[0].localeCompare(b[0]))
        .map(([id, p]) => ({ id, title: p.title, palette: p.palette, keepFree: p.keepFree })),
      legends: [...this.legends].sort((a, b) => a[1].pageId.localeCompare(b[1].pageId) || a[1].position - b[1].position)
        .map(([id, l]) => ({ id, pageId: l.pageId, color: l.color, label: l.label })),
      cells: [...this.cells].filter(([, c]) => c.color !== null).sort((a, b) => a[0].localeCompare(b[0]))
        .map(([key, c]) => [key, c.color, c.comment]),
      settings: Object.fromEntries([...this.settings].sort((a, b) => a[0].localeCompare(b[0])).map(([k, s]) => [k, s.value])),
    };
  }

  takeOutcomes(): Json[] {
    const told = this.outcomes;
    this.outcomes = [];
    return told;
  }
}

/** Both phones back online, queues sent: the same copy as the server's. */
async function converge(...phones: Phone[]) {
  for (const p of phones) { p.offline = false; await p.sync(); }
  for (const p of phones) await p.sync(); // what the others sent last
  const server = new Phone('server', phones[0].token);
  await server.pull();
  for (const p of phones) {
    assert.equal(p.queue.length, 0, `${p.name}: nothing left in the queue`);
    assert.deepEqual(p.view(), server.view(), `${p.name} ends with the server's copy`);
  }
}

const Y = new Date().getFullYear();
const day = (pageId: string, d: number, color: string, comment: string | null = null) => ({ pageId, year: Y, month: 1, day: d, color, comment });

async function newTracker(phone: Phone, title: string, legends: { color: string; label: string }[] = []) {
  const id = randomUUID();
  await phone.change('page.create', { id, title, legends: legends.map((l) => ({ id: randomUUID(), ...l })) });
  return id;
}

async function cleanup(a: Phone, b: Phone) {
  await converge(a, b);
  for (const id of [...a.pages.keys()]) await a.change('page.delete', { id });
  await converge(a, b);
  a.takeOutcomes();
  b.takeOutcomes();
}

async function main() {
  const health = await http('GET', '/api/health', null);
  assert.equal(health.status, 200, 'the server runs');

  const account = newAccount();
  const a = new Phone('A', await register(account));
  const b = new Phone('B', await login(account));
  const old = await login(account); // app 1.4.0, today's routes
  await converge(a, b);
  const results: string[] = [];
  const ok = (name: string) => { results.push(name); console.log(`  ✓ ${name}`); };

  // H17: a day coloured offline, changed elsewhere meanwhile: the server's stays, mine is given back.
  {
    const t = await newTracker(b, 'Humeur');
    await converge(a, b);
    a.offline = true;
    await a.change('cell.set', day(t, 12, '#8CE99A', 'bonne journée'));
    await b.change('cell.set', day(t, 12, '#FFEC99'));
    await converge(a, b);
    const told = a.takeOutcomes();
    assert.equal(told.length, 1);
    assert.equal(told[0].status, 'changed');
    assert.deepEqual(told[0].current, { color: '#FFEC99', comment: null }, 'the version kept');
    assert.deepEqual(told[0].data.color, '#8CE99A', 'and mine, to do again');
    assert.equal(a.cells.get(cellKey(t, Y, 1, 12))?.color, '#FFEC99');
    await cleanup(a, b);
    ok('H17 a day changed elsewhere: the server\'s version stays, mine is told');
  }

  // H18: other days than those changed elsewhere: nothing is lost on either side.
  {
    const t = await newTracker(b, 'Humeur');
    await converge(a, b);
    a.offline = true;
    await a.change('cell.set', day(t, 1, '#8CE99A'));
    await a.change('cell.set', day(t, 2, '#8CE99A'));
    await b.change('cell.set', day(t, 3, '#FFEC99'));
    await converge(a, b);
    assert.deepEqual(a.takeOutcomes(), [], 'no conflict');
    assert.deepEqual([1, 2, 3].map((d) => a.cells.get(cellKey(t, Y, 1, d))?.color), ['#8CE99A', '#8CE99A', '#FFEC99']);
    await cleanup(a, b);
    ok('H18 different days: everything is kept, element by element');
  }

  // H19: both offline on the same day: the first back wins, the second is told.
  {
    const t = await newTracker(b, 'Humeur');
    await converge(a, b);
    a.offline = true;
    b.offline = true;
    await a.change('cell.set', day(t, 4, '#C92A2A'));
    await b.change('cell.set', day(t, 4, '#1864AB'));
    a.offline = false;
    await a.sync();
    assert.deepEqual(a.takeOutcomes(), [], 'the first back sends its version');
    b.offline = false;
    await b.sync();
    const told = b.takeOutcomes();
    assert.equal(told.length, 1);
    assert.equal(told[0].status, 'changed');
    await converge(a, b);
    assert.equal(b.cells.get(cellKey(t, Y, 1, 4))?.color, '#C92A2A');
    await cleanup(a, b);
    ok('H19 both offline on one day: the first back stays, the second is told');
  }

  // H20: days coloured offline in a tracker deleted elsewhere: gone everywhere, told once.
  {
    const t = await newTracker(b, 'Sport');
    await converge(a, b);
    a.offline = true;
    for (const d of [5, 6, 7]) await a.change('cell.set', day(t, d, '#2B8A3E'));
    await b.change('page.delete', { id: t });
    await converge(a, b);
    const told = a.takeOutcomes();
    assert.equal(told.length, 3);
    assert.ok(told.every((o) => o.status === 'deleted'));
    assert.equal(a.pages.has(t), false, 'the tracker is gone');
    assert.equal([...a.cells.keys()].some((k) => k.startsWith(t)), false, 'with its days');
    await cleanup(a, b);
    ok('H20 a tracker deleted elsewhere: the days coloured offline in it are told as not kept');
  }

  // H21: a deletion made offline of a tracker changed elsewhere is not applied.
  {
    const t = await newTracker(b, 'Sport');
    await converge(a, b);
    a.offline = true;
    await a.change('page.delete', { id: t });
    await b.change('cell.set', day(t, 8, '#2B8A3E'));
    await converge(a, b);
    const told = a.takeOutcomes();
    assert.deepEqual(told.map((o) => [o.kind, o.status]), [['page.delete', 'changed']]);
    assert.equal(a.pages.get(t)?.title, 'Sport', 'the tracker is back on the phone');
    assert.equal(a.cells.get(cellKey(t, Y, 1, 8))?.color, '#2B8A3E', 'with what the other phone added');
    await cleanup(a, b);
    ok('H21 a deletion made offline: not applied when the tracker changed elsewhere');
  }

  // H22: a name, a legend, an order, a setting changed both offline and elsewhere: the server's stays.
  {
    const t = await newTracker(b, 'Forme', [{ color: '#FFEC99', label: 'Bon' }]);
    const t2 = await newTracker(b, 'Lecture');
    await converge(a, b);
    const legendId = [...a.legends.keys()][0];
    a.offline = true;
    await a.change('page.update', { id: t, title: 'Fitness' });
    await a.change('legend.update', { id: legendId, label: 'Très bien' });
    await a.change('pages.reorder', { ids: [t2, t] });
    await a.change('setting.set', { key: 'theme', value: 'ocean' });
    await b.change('page.update', { id: t, title: 'Santé' });
    await b.change('legend.update', { id: legendId, label: 'Bien' });
    await b.change('pages.reorder', { ids: [t, t2] });
    await b.change('setting.set', { key: 'theme', value: 'sakura' });
    await converge(a, b);
    const told = a.takeOutcomes();
    assert.deepEqual(told.map((o) => [o.kind, o.status]), [
      ['page.update', 'changed'], ['legend.update', 'changed'], ['pages.reorder', 'changed'], ['setting.set', 'changed'],
    ]);
    assert.deepEqual(told[0].current, { title: 'Santé' }, '« Ce tracker s\'appelle « Santé » »');
    assert.equal(a.pages.get(t)?.title, 'Santé');
    assert.equal(a.legends.get(legendId)?.label, 'Bien');
    assert.deepEqual(a.view().pages.map((p) => p.id), [t, t2]);
    assert.equal(a.settings.get('theme')?.value, 'sakura');
    await cleanup(a, b);
    ok('H22 a name, a legend, an order, a setting: the version made elsewhere stays, each is told');
  }

  // H26: the other phone runs app 1.4.0: its changes count like any other device's.
  {
    const t = await newTracker(b, 'Humeur');
    await converge(a, b);
    a.offline = true;
    await a.change('cell.set', day(t, 9, '#8CE99A'));
    await a.change('page.update', { id: t, title: 'Mood' });
    const put = await http('PUT', `/api/cells/${t}`, old, { year: Y, month: 1, day: 9, color: '#E599F7' });
    assert.equal(put.status, 200, `1.4.0 colours a day: ${JSON.stringify(put.json)}`);
    const rename = await http('PATCH', `/api/pages/${t}`, old, { title: 'Humeur du jour' });
    assert.equal(rename.status, 200);
    await converge(a, b);
    assert.deepEqual(a.takeOutcomes().map((o) => [o.kind, o.status]), [['cell.set', 'changed'], ['page.update', 'changed']]);
    assert.equal(a.cells.get(cellKey(t, Y, 1, 9))?.color, '#E599F7');
    assert.equal(a.pages.get(t)?.title, 'Humeur du jour');
    const legacy = await http('GET', `/api/cells/${t}?year=${Y}`, old);
    assert.deepEqual(legacy.json.map((c: Json) => [c.day, c.color]), [[9, '#E599F7']], '1.4.0 sees the same');
    await cleanup(a, b);
    ok('H26 an app 1.4.0 elsewhere: its changes win over what waited');
  }

  // H27: two phones online on the same day: the last writer wins, no message.
  {
    const t = await newTracker(b, 'Humeur');
    await converge(a, b);
    await a.change('cell.set', day(t, 10, '#C92A2A'));
    await b.change('cell.set', day(t, 10, '#1864AB'));
    await converge(a, b);
    assert.deepEqual([...a.takeOutcomes(), ...b.takeOutcomes()], []);
    assert.equal(a.cells.get(cellKey(t, Y, 1, 10))?.color, '#1864AB');
    await cleanup(a, b);
    ok('H27 two phones online: the last writer wins, without a message');
  }

  // H28: the same day changed three times offline leaves once; an answer lost does not set the next aside.
  {
    const t = await newTracker(b, 'Humeur');
    await converge(a, b);
    a.offline = true;
    await a.change('cell.set', day(t, 11, '#C92A2A'));
    await a.change('cell.set', day(t, 11, '#1864AB'));
    await a.change('cell.set', day(t, 11, '#2B8A3E', 'final'));
    assert.equal(a.queue.length, 1, 'one change: the last state, with the first base');
    a.offline = false;
    await a.sync();
    assert.deepEqual(a.takeOutcomes(), []);
    // A change sent, its answer lost; the next one of that day must not lose to it.
    a.record('cell.set', day(t, 11, '#E599F7'));
    await a.sync({ loseAnswer: true });
    a.offline = true;
    await a.change('cell.set', day(t, 11, '#F08C00', 'after'));
    assert.equal(a.queue.length, 2, 'the sent one is not merged with the next');
    await converge(a, b);
    assert.deepEqual(a.takeOutcomes(), [], 'my own change never counts as made elsewhere');
    assert.deepEqual([a.cells.get(cellKey(t, Y, 1, 11))?.color, a.cells.get(cellKey(t, Y, 1, 11))?.comment], ['#F08C00', 'after']);
    await cleanup(a, b);
    ok('H28 one element changed several times offline, and a lost answer: nothing set aside');
  }

  // H29: a legend recoloured elsewhere: what I did offline on its days is kept, in the new colour.
  {
    const t = await newTracker(b, 'Humeur', [{ color: '#FFEC99', label: 'Bien' }]);
    const legendId = [...b.legends.keys()].find((id) => b.legends.get(id)!.pageId === t)!;
    await b.change('cell.set', day(t, 13, '#FFEC99'));
    await converge(a, b);
    a.offline = true;
    await a.change('cell.set', day(t, 13, '#FFEC99', 'un commentaire'));
    await a.change('cell.set', day(t, 14, '#FFEC99'));
    await b.change('legend.update', { id: legendId, color: '#74C0FC' });
    await converge(a, b);
    assert.deepEqual(a.takeOutcomes(), [], 'a recolour changes no day');
    assert.deepEqual([13, 14].map((d) => [a.cells.get(cellKey(t, Y, 1, d))?.color, a.cells.get(cellKey(t, Y, 1, d))?.comment]), [
      ['#74C0FC', 'un commentaire'],
      ['#74C0FC', null],
    ], 'kept, in the new colour');
    await cleanup(a, b);
    ok('H29 a legend recoloured elsewhere: the days changed offline are kept, in the new colour');
  }

  // C1 (a): a tracker created offline then deleted offline: nothing of it reaches the server.
  {
    await converge(a, b);
    a.offline = true;
    const t = await newTracker(a, 'Brouillon', [{ color: '#FFEC99', label: 'Oui' }]);
    await a.change('cell.set', day(t, 1, '#FFEC99'));
    await a.change('page.delete', { id: t });
    assert.equal(a.queue.length, 0, 'nothing to send');
    await converge(a, b);
    assert.deepEqual([...a.takeOutcomes(), ...b.takeOutcomes()], []);
    assert.equal(b.pages.has(t), false);
    await cleanup(a, b);
    ok('C1 a tracker created then deleted offline: never sent, no message');
  }

  // C1 (b): a day coloured then the tracker deleted, offline: the deletion is applied, not "changed elsewhere".
  {
    const t = await newTracker(b, 'Sport');
    await converge(a, b);
    a.offline = true;
    await a.change('cell.set', day(t, 2, '#2B8A3E'));
    await a.change('page.delete', { id: t });
    await converge(a, b);
    assert.deepEqual(a.takeOutcomes(), [], 'my own day is not a change made elsewhere');
    assert.equal(b.pages.has(t), false, 'deleted everywhere');
    await cleanup(a, b);
    ok('C1 a day coloured then its tracker deleted offline: the deletion holds');
  }

  // C1 (c): the first tracker made offline with its legends, then a legend renamed and recoloured offline.
  {
    await converge(a, b);
    a.offline = true;
    const t = await newTracker(a, 'Humeur', [{ color: '#FFEC99', label: 'Bien' }, { color: '#FFD43B', label: 'Super' }]);
    const legendId = [...a.legends].find(([, l]) => l.pageId === t && l.label === 'Bien')![0];
    await a.change('cell.set', day(t, 3, '#FFEC99'));
    await a.change('legend.update', { id: legendId, label: 'Très bien' });
    await a.change('legend.update', { id: legendId, color: '#8CE99A' });
    await converge(a, b);
    assert.deepEqual(a.takeOutcomes(), [], 'its legends are mine: no conflict');
    assert.deepEqual([b.legends.get(legendId)?.label, b.legends.get(legendId)?.color], ['Très bien', '#8CE99A']);
    assert.equal(b.cells.get(cellKey(t, Y, 1, 3))?.color, '#8CE99A', 'the day in the legend\'s colour');
    await cleanup(a, b);
    ok('C1 legends of a tracker created offline, edited offline: kept, no message');
  }

  // C2: a day cleared then coloured again elsewhere arrives coloured.
  {
    const t = await newTracker(b, 'Humeur');
    await b.change('cell.set', day(t, 4, '#FFEC99'));
    await converge(a, b);
    await b.change('cell.clear', { pageId: t, year: Y, month: 1, day: 4 });
    await b.change('cell.set', day(t, 4, '#74C0FC'));
    await a.sync();
    assert.equal(a.cells.get(cellKey(t, Y, 1, 4))?.color, '#74C0FC', 'not left empty by the older trace');
    await cleanup(a, b);
    ok('C2 a day cleared then coloured again elsewhere: the phone shows it coloured');
  }

  // I5: a legend recoloured twice offline with a day coloured in between: the day ends in the last colour.
  {
    const t = await newTracker(b, 'Humeur', [{ color: '#FFEC99', label: 'Bien' }]);
    await converge(a, b);
    const legendId = [...a.legends].find(([, l]) => l.pageId === t)![0];
    a.offline = true;
    await a.change('legend.update', { id: legendId, color: '#FFD43B' });
    await a.change('cell.set', day(t, 5, '#FFD43B'));
    await a.change('legend.update', { id: legendId, color: '#8CE99A' });
    await converge(a, b);
    assert.deepEqual(a.takeOutcomes(), []);
    assert.equal(b.cells.get(cellKey(t, Y, 1, 5))?.color, '#8CE99A', 'never a colour no legend has');
    await cleanup(a, b);
    ok('I5 a legend recoloured twice offline: its days follow it');
  }

  // LD1: a legend deleted (« Supprimer cette légende et tous les points associés ? »): its days go with
  // it, on the other phone too; a colour another legend shares keeps its days; app 1.4.0's route the same.
  {
    const t = await newTracker(b, 'Migraine', [{ color: '#E8456B', label: 'Forte' }, { color: '#FF9EB8', label: 'Faible' }]);
    const [forte, faible] = b.legendsOf(t).map(([id]) => id);
    await b.change('cell.set', day(t, 3, '#E8456B', 'la nuit'));
    await b.change('cell.set', day(t, 4, '#E8456B'));
    await b.change('cell.set', day(t, 5, '#FF9EB8'));
    await b.change('cell.set', { ...day(t, 6, '#E8456B'), year: Y - 1 });
    await converge(a, b);
    await a.change('legend.delete', { id: forte });
    await converge(a, b);
    assert.deepEqual([...b.cells].filter(([, c]) => c.color !== null).map(([key, c]) => [key, c.color]),
      [[cellKey(t, Y, 1, 5), '#FF9EB8']], 'its days, every year, gone on the other phone; the others kept');
    // Two identical colours (made before the editor forbade them): the days are the other one's too.
    const u = await newTracker(b, 'Sport', [{ color: '#51CF66', label: 'Course' }, { color: '#51CF66', label: 'Marche' }]);
    await b.change('cell.set', day(u, 7, '#51CF66'));
    await converge(a, b);
    await a.change('legend.delete', { id: a.legendsOf(u)[0][0] });
    await converge(a, b);
    assert.equal(b.cells.get(cellKey(u, Y, 1, 7))?.color, '#51CF66', 'a colour another legend has keeps its days');
    // App 1.4.0 deletes by its route: the same.
    assert.equal((await http('DELETE', `/api/legends/${faible}`, old)).status, 200);
    await converge(a, b);
    assert.equal(a.cells.get(cellKey(t, Y, 1, 5))?.color ?? null, null, "the 1.4.0 route takes the legend's days too");
    await cleanup(a, b);
    ok('LD1 a legend deleted: its days go with it, everywhere; a colour another legend has keeps them');
  }

  // LD2: a legend deleted offline, then one of its days coloured again on the same phone: its own
  // deletion is never a change made elsewhere (review of the simulator pass, important 1).
  {
    const t = await newTracker(b, 'Migraine', [{ color: '#E8456B', label: 'Forte' }, { color: '#FF9EB8', label: 'Faible' }]);
    await b.change('cell.set', day(t, 3, '#E8456B'));
    await b.change('cell.set', day(t, 4, '#E8456B'));
    await converge(a, b);
    const [forte] = a.legendsOf(t).map(([id]) => id);
    a.offline = true;
    await a.change('legend.delete', { id: forte });
    await a.change('cell.set', day(t, 3, '#FF9EB8'));
    await converge(a, b);
    assert.deepEqual(a.takeOutcomes(), [], 'no « changed elsewhere »: the day was emptied by this phone');
    assert.equal(b.cells.get(cellKey(t, Y, 1, 3))?.color, '#FF9EB8', 'the day coloured again, on the other phone');
    assert.equal(b.cells.get(cellKey(t, Y, 1, 4))?.color ?? null, null, 'the other day of the legend gone');
    await cleanup(a, b);
    ok('LD2 a legend deleted offline, one of its days coloured again: no conflict, the new colour kept');
  }

  // LD3: a legend deleted offline while its tracker changed elsewhere: the deletion waits for the
  // person (set aside, told), as a tracker's does (H21) — the days coloured elsewhere are not lost.
  {
    const t = await newTracker(b, 'Migraine', [{ color: '#E8456B', label: 'Forte' }, { color: '#FF9EB8', label: 'Faible' }]);
    await b.change('cell.set', day(t, 3, '#E8456B'));
    await converge(a, b);
    const [forte] = a.legendsOf(t).map(([id]) => id);
    a.offline = true;
    await a.change('legend.delete', { id: forte });
    await b.change('cell.set', day(t, 9, '#E8456B', 'coloured elsewhere meanwhile'));
    await converge(a, b);
    assert.deepEqual(a.takeOutcomes().map((o) => [o.kind, o.status]), [['legend.delete', 'changed']]);
    assert.equal(a.cells.get(cellKey(t, Y, 1, 9))?.color, '#E8456B', 'the day coloured elsewhere kept');
    assert.equal(a.cells.get(cellKey(t, Y, 1, 3))?.color, '#E8456B', 'the legend and its days back on the phone');
    assert.ok(a.legends.has(forte));
    await cleanup(a, b);
    ok('LD3 a legend deleted offline while its tracker changed elsewhere: set aside and told');
  }

  // LD4: a day coloured offline in a colour deleted elsewhere meanwhile: refused and told, never a
  // dot whose colour no legend has.
  {
    const t = await newTracker(b, 'Migraine', [{ color: '#E8456B', label: 'Forte' }, { color: '#FF9EB8', label: 'Faible' }]);
    await converge(a, b);
    const [forte] = a.legendsOf(t).map(([id]) => id);
    b.offline = true;
    await b.change('cell.set', day(t, 12, '#E8456B'));
    await a.change('legend.delete', { id: forte });
    await converge(a, b);
    assert.deepEqual(b.takeOutcomes().map((o) => [o.kind, o.status, o.reason]), [['cell.set', 'rejected', 'color_gone']]);
    assert.equal(a.cells.get(cellKey(t, Y, 1, 12))?.color ?? null, null);
    assert.equal(b.cells.get(cellKey(t, Y, 1, 12))?.color ?? null, null, 'the full copy puts the phone right');
    await cleanup(a, b);
    ok('LD4 a day coloured offline in a colour deleted elsewhere: refused and told');
  }

  // LD5: offline, a day coloured, its legend deleted, a legend made again in the same colour, the day
  // coloured in it: the day is kept (the later change never leaves before the deletion).
  {
    const t = await newTracker(b, 'Migraine', [{ color: '#E8456B', label: 'Forte' }]);
    await converge(a, b);
    const [forte] = a.legendsOf(t).map(([id]) => id);
    a.offline = true;
    await a.change('cell.set', day(t, 15, '#E8456B'));
    await a.change('legend.delete', { id: forte });
    await a.change('legend.create', { id: randomUUID(), pageId: t, color: '#E8456B', label: 'Très forte' });
    await a.change('cell.set', day(t, 15, '#E8456B', 'again'));
    await converge(a, b);
    assert.deepEqual(a.takeOutcomes(), []);
    assert.deepEqual([b.cells.get(cellKey(t, Y, 1, 15))?.color, b.cells.get(cellKey(t, Y, 1, 15))?.comment], ['#E8456B', 'again']);
    await cleanup(a, b);
    ok('LD5 a legend deleted then made again in its colour offline: the day coloured in it is kept');
  }

  // H23: two trackers created offline on two phones go over the free limit: both kept.
  {
    const second = newAccount();
    const c = new Phone('C', await register(second));
    const d = new Phone('D', await login(second));
    await newTracker(c, 'Un');
    await newTracker(c, 'Deux');
    await converge(c, d);
    c.offline = true;
    d.offline = true;
    await newTracker(c, 'Trois');
    await newTracker(d, 'Quatre');
    await converge(c, d);
    assert.deepEqual([...c.takeOutcomes(), ...d.takeOutcomes()], [], 'a creation is never in conflict');
    assert.equal(c.pages.size, 4, 'both kept: nothing is erased');
    assert.equal([...c.pages.values()].some((p) => p.keepFree), false, 'the choice is the user\'s (the keep screen opens)');
    const fifth = await c.change('page.create', { id: randomUUID(), title: 'Cinq' });
    assert.deepEqual(c.takeOutcomes().map((o) => [o.kind, o.status, o.reason]), [['page.create', 'rejected', 'tracker_limit']], 'online, the limit holds');
    assert.ok(fifth);
    await converge(c, d);
    assert.equal((await http('DELETE', '/api/auth/account', c.token)).status, 200);
    ok('H23 two trackers created offline over the free limit: both kept, the limit holds online');
  }

  // H25: a phone of an invisible account offline, the account joined from its other phone: what it had
  // queued goes to the account that absorbed it, judged on the same numbers (chantier 9, lot 3).
  {
    const subject = `scenario-${Date.now()}`;
    const appleToken = `test:apple:${subject}:${subject}@example.com:true`;
    const signIn = () => http('POST', '/api/auth/oauth', null, { provider: 'apple', identityToken: appleToken });
    const target = await signIn();
    if (target.status !== 200 && target.status !== 201) {
      console.log('  - H25 join skipped (the server has no test tokens: OAUTH_TEST_TOKENS)');
    } else {
      const invisible = newAccount();
      const e = new Phone('E', await register(invisible));
      const f = new Phone('F', await login(invisible));
      const t = await newTracker(e, 'Course', [{ color: '#8CE99A', label: 'Oui' }]);
      await e.change('cell.set', day(t, 1, '#8CE99A'));
      await converge(e, f);
      e.offline = true;
      await e.change('cell.set', day(t, 1, '#FFEC99', 'changé hors ligne')); // a day it knew, by its number
      await e.change('cell.set', day(t, 2, '#8CE99A')); // a new day

      const proof = await http('POST', '/api/auth/identity/prove', f.token, { provider: 'apple', identityToken: appleToken, requestId: randomUUID() });
      assert.equal(proof.json.exists, true, JSON.stringify(proof.json));
      const joined = await http('POST', '/api/auth/join', f.token, { token: proof.json.token, requestId: randomUUID(), key: invisible.key });
      assert.equal(joined.status, 200, JSON.stringify(joined.json));
      assert.equal(joined.json.added, 1);

      // E comes back: its account says `joined`, it opens the account that absorbed it and sends its queue there.
      assert.equal((await http('GET', '/api/auth/me', e.token)).json.code, 'joined');
      const absorbedBy = (await signIn()).json.accessToken as string;
      assert.deepEqual((await http('POST', '/api/auth/absorbed', absorbedBy, { ids: [invisible.id] })).json.ids, [invisible.id]);
      const back = new Phone('E→', absorbedBy);
      back.queue = e.queue;
      const y = new Phone('Y', joined.json.accessToken);
      await converge(back, y);
      assert.deepEqual(back.takeOutcomes(), [], 'nothing set aside: the numbers were kept');
      assert.deepEqual([1, 2].map((d) => y.cells.get(cellKey(t, Y, 1, d))?.color), ['#FFEC99', '#8CE99A']);
      assert.equal(y.cells.get(cellKey(t, Y, 1, 1))?.comment, 'changé hors ligne');
      assert.equal((await http('DELETE', '/api/auth/account', y.token)).status, 200);
      ok('H25 an account joined from another phone: what waited under it reaches the account that stays');
    }
  }

  // Premium lost, then taken back, while a phone writes (chantier 9, lot 4): the server decides
  // from RevenueCat (its stub here); what waited is judged as ever, the free limit holds online.
  {
    const rc = async (change: Json) => assert.equal((await http('POST', '/api/test/revenuecat', null, change)).status, 200, 'the server runs with REVENUECAT_STUB=on');
    const owner = newAccount();
    const p1 = new Phone('P1', await register(owner));
    const p2 = new Phone('P2', await login(owner));
    const lifetime = [{ rcId: `scen-${owner.id}`, kind: 'purchase', store: 'app_store', storeIds: [`scen-${owner.id}`], product: 'premium_lifetime' }];
    await rc({ customers: { [owner.id]: lifetime } });
    assert.equal((await http('POST', '/api/purchase/verify', p1.token, { path: 'purchase' })).json.premium, true);
    for (const title of ['Un', 'Deux', 'Trois', 'Quatre']) await newTracker(p1, title);
    assert.deepEqual(p1.takeOutcomes(), [], 'Premium: four trackers');
    await converge(p1, p2);
    p2.offline = true;
    const fourth = [...p2.pages.keys()][3];
    await p2.change('cell.set', day(fourth, 3, '#8CE99A'));
    await newTracker(p2, 'Cinq');

    // Restored on another phone: this account loses Premium, and its phones are told why.
    const elsewhere = newAccount();
    const other = await register(elsewhere);
    await rc({ customers: { [owner.id]: [], [elsewhere.id]: lifetime } });
    assert.equal((await http('POST', '/api/purchase/verify', other, { path: 'restore' })).json.premium, true);
    const read = (await http('GET', `/api/sync?since=${p1.rev}`, p1.token)).json;
    assert.deepEqual([read.premium, read.notices.map((n: Json) => n.kind)], [false, ['premium_moved']]);
    await p1.change('page.create', { id: randomUUID(), title: 'Six' });
    assert.deepEqual(p1.takeOutcomes().map((o) => [o.kind, o.status, o.reason]), [['page.create', 'rejected', 'tracker_limit']], 'online, the free limit holds');

    // The phone that wrote offline comes back: what waited is applied, nothing is lost.
    await converge(p1, p2);
    assert.deepEqual(p2.takeOutcomes(), [], 'what waited is never refused for the limit');
    assert.equal(p2.pages.size, 5);
    assert.equal(p2.cells.get(cellKey(fourth, Y, 1, 3))?.color, '#8CE99A');

    // Taken back: Premium again, the sixth tracker goes through.
    await rc({ customers: { [elsewhere.id]: [], [owner.id]: lifetime } });
    const back = (await http('POST', '/api/purchase/verify', p1.token, { path: 'restore' })).json;
    assert.deepEqual([back.premium, back.found.map((f: Json) => f.cameFrom)], [true, ['invisible']]);
    await p1.change('page.create', { id: randomUUID(), title: 'Six' });
    assert.deepEqual(p1.takeOutcomes(), []);
    await converge(p1, p2);
    assert.equal(p1.pages.size, 6);
    assert.equal((await http('DELETE', '/api/auth/account', p1.token)).status, 200);
    assert.equal((await http('DELETE', '/api/auth/account', other)).status, 200);
    await rc({ reset: true });
    ok('L4 Premium lost then taken back while a phone writes: what waited stays, the limit holds online, Premium returns');
  }

  // K1 (chantier 9, lot 5): two invisible accounts joined by the key while a phone of the one that
  // goes is offline: it reopens with the only key it has, lands on the account that stays, its queue with it.
  {
    const mine = newAccount();
    const found = newAccount();
    const e = new Phone('E', await register(mine));
    const f = new Phone('F', await login(mine));
    const g = new Phone('G', await register(found));
    const t = await newTracker(e, 'Sport', [{ color: '#8CE99A', label: 'Oui' }]);
    await e.change('cell.set', day(t, 1, '#8CE99A'));
    const other = await newTracker(g, 'Lecture');
    await g.change('cell.set', day(other, 1, '#8CE99A'));
    await converge(e, f);
    e.offline = true;
    await e.change('cell.set', day(t, 1, '#FFEC99', 'changé hors ligne')); // a day it knew, by its number
    await e.change('cell.set', day(t, 2, '#8CE99A')); // a new day

    // F found the other account's key (the keychain): its own account goes into that one.
    const joined = await http('POST', '/api/auth/keys/join', null, { from: mine, into: found, requestId: randomUUID() });
    assert.equal(joined.status, 200, JSON.stringify(joined.json));
    assert.equal(joined.json.added, 1);
    assert.equal((await http('GET', '/api/auth/me', e.token)).json.code, 'keys_merged');
    assert.equal((await http('GET', '/api/auth/me', f.token)).json.code, 'keys_merged');
    const reopened = await http('POST', '/api/auth/key', null, mine);
    assert.deepEqual([reopened.status, reopened.json.userId, reopened.json.moved], [200, found.id, true]);
    assert.deepEqual((await http('POST', '/api/auth/absorbed', reopened.json.accessToken, { ids: [mine.id] })).json.ids, [mine.id]);
    const back = new Phone('E→', reopened.json.accessToken);
    back.queue = e.queue;
    await converge(back, g);
    assert.deepEqual(back.takeOutcomes(), [], 'nothing set aside: the numbers were kept');
    assert.deepEqual([1, 2].map((d) => g.cells.get(cellKey(t, Y, 1, d))?.color), ['#FFEC99', '#8CE99A']);
    assert.equal(g.cells.get(cellKey(t, Y, 1, 1))?.comment, 'changé hors ligne');
    assert.equal(g.pages.size, 2);
    assert.equal((await http('DELETE', '/api/auth/account', g.token)).status, 200);
    ok('K1 two invisible accounts joined by the key: a phone of the one that went goes on with its own key, its queue with it');
  }

  // K2 (chantier 9, lot 5, case 55): an invisible account open on two devices. One gives it an identity;
  // the other goes on apart with the trackers of that device, then signs in to the account after all:
  // its copy returns to its original — what it did apart is replayed there, nothing is doubled.
  {
    const subject = `scenario-k2-${Date.now()}`;
    const appleToken = `test:apple:${subject}:${subject}@example.com:true`;
    const invisible = newAccount();
    const e = new Phone('E', await register(invisible));
    const f = new Phone('F', await login(invisible));
    const proof = await http('POST', '/api/auth/identity/prove', f.token, { provider: 'apple', identityToken: appleToken, requestId: randomUUID() });
    if (proof.status !== 200) {
      console.log('  - K2 skipped (the server has no test tokens: OAUTH_TEST_TOKENS)');
      assert.equal((await http('DELETE', '/api/auth/account', e.token)).status, 200);
    } else {
      const t = await newTracker(e, 'Sport', [{ color: '#8CE99A', label: 'Oui' }]);
      await e.change('cell.set', day(t, 1, '#8CE99A'));
      await converge(e, f);
      assert.equal(proof.json.exists, false);
      assert.equal((await http('POST', '/api/auth/attach', f.token, { token: proof.json.token })).status, 200);

      // E learns it. Its copy is an account's now: not made an account unasked — and made one when asked.
      assert.equal((await http('GET', '/api/auth/me', e.token)).json.code, 'identity_added');
      assert.deepEqual((await http('POST', '/api/auth/copy/status', null, { id: invisible.id })).json, { state: 'attached' });
      const apart = newAccount();
      const page = randomUUID();
      const copy = { ...apart, origin: invisible.id, pages: [{ id: page, origin: t, title: 'Sport', legends: [{ id: randomUUID(), color: '#8CE99A', label: 'Oui' }], cells: [[Y, 1, 1, '#8CE99A', null]] }] };
      assert.equal((await http('POST', '/api/auth/copy', null, copy)).json.code, 'attached');
      const made = await http('POST', '/api/auth/copy', null, { ...copy, asked: true });
      assert.deepEqual([made.status, made.json.copyOf, made.json.provisional], [201, invisible.id, false], JSON.stringify(made.json));

      // Each goes on apart.
      const own = new Phone('E′', made.json.accessToken);
      await own.sync();
      await own.change('cell.set', day(page, 2, '#8CE99A'));
      await f.change('cell.set', day(t, 3, '#8CE99A'));

      // E signs in to the account after all: its copy of Sport is left to its replay, nothing is added.
      const again = await http('POST', '/api/auth/identity/prove', own.token, { provider: 'apple', identityToken: appleToken, requestId: randomUUID() });
      assert.equal(again.json.exists, true, JSON.stringify(again.json));
      const preview = await http('POST', '/api/auth/join/preview', own.token, { token: again.json.token, copy: true });
      assert.deepEqual([preview.json.replayed, preview.json.added, preview.json.identical], [1, 0, 0], JSON.stringify(preview.json));
      const joined = await http('POST', '/api/auth/join', own.token, { token: again.json.token, requestId: randomUUID(), key: apart.key, copy: true });
      assert.deepEqual([joined.status, joined.json.added], [200, 0], JSON.stringify(joined.json));
      // What it did apart goes to the original's tracker, as a change that waited (the app writes it on
      // the original's copy before the join).
      const back = new Phone('E→', joined.json.accessToken);
      await back.sync();
      back.offline = true;
      await back.change('cell.set', day(t, 2, '#8CE99A'));
      back.offline = false;
      await converge(back, f);
      assert.deepEqual(back.takeOutcomes(), [], 'nothing set aside');
      assert.equal(f.pages.size, 1, 'no second Sport');
      assert.deepEqual([1, 2, 3].map((d) => f.cells.get(cellKey(t, Y, 1, d))?.color), ['#8CE99A', '#8CE99A', '#8CE99A']);
      assert.equal((await http('DELETE', '/api/auth/account', f.token)).status, 200);
      ok('K2 an invisible account on two devices: one creates the account, the other goes on apart then signs in — nothing doubled');
    }
  }

  assert.equal((await http('DELETE', '/api/auth/account', a.token)).status, 200);
  console.log(`\n${results.length} scenarios passed.`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
