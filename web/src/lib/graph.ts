import type { Badge } from "@/lib/view";

// The desk's pipeline graph without the DOM: homes, the force step, fit and zoom. Graph.tsx draws it.

export const GAP = 14;
export const BOX_W = 124;
export const BOX_H = 88;
export const OPEN_W = 248;
export const LINK_Y = 44; // a link leaves and enters a box this far below its top edge
export const PAD_TOP = 32;
export const PAD_BOTTOM = 60;
export const K_MIN = 0.35;
export const K_MAX = 1.6;

/** A box: its place, its velocity, its size and its home. */
export type Node = { x: number; y: number; vx: number; vy: number; w: number; h: number; hx: number; hy: number };
/** The view: zoom k, then the row's offset in the band. */
export type View = { k: number; x: number; y: number };

/** The home x of each box: one row, left to right, GAP apart. */
export function homes(widths: number[]): number[] {
  let x = 0;
  return widths.map((w) => {
    const at = x;
    x += w + GAP;
    return at;
  });
}

/** The row's width and height at rest. */
export function rowSize(boxes: { w: number; h: number }[]) {
  return { w: boxes.reduce((s, b) => s + b.w, 0) + GAP * Math.max(0, boxes.length - 1), h: Math.max(0, ...boxes.map((b) => b.h)) };
}

export const clampK = (k: number) => Math.min(K_MAX, Math.max(K_MIN, k));

/** The band's height: the top pad, the tallest box, the bottom pad. */
export const bandHeight = (rowH: number) => PAD_TOP + rowH + PAD_BOTTOM;

/** The view that fits the row in the band, with a zoom of 1 or less. It centres the row horizontally, and vertically between the pads. */
export function fit(bandW: number, bandH: number, row: { w: number; h: number }): View {
  const k = clampK(Math.min(1, (bandW - 40) / row.w, (bandH - 40) / row.h));
  return { k, x: (bandW - row.w * k) / 2, y: PAD_TOP + Math.max(0, (bandH - PAD_TOP - PAD_BOTTOM - row.h * k) / 2) };
}

/** Zooms by FACTOR about the band point (px, py); k stays between K_MIN and K_MAX. */
export function zoomAt(v: View, factor: number, px: number, py: number): View {
  const k = clampK(v.k * factor);
  const f = k / v.k;
  return { k, x: px - (px - v.x) * f, y: py - (py - v.y) * f };
}

/** The view panned so box N lies 20 px or more inside the band, or the same view if the box is already there. A box taller than the band gets its top edge 20 px in. */
export function reveal(v: View, n: Node, bandW: number, bandH: number): View {
  const left = v.x + n.x * v.k;
  const top = v.y + n.y * v.k;
  // Use 19.5 because a rounding error can put a fitted edge box just under 20 px in, and a pan would then end the fit.
  const shift = (lo: number, size: number, band: number) => (lo < 19.5 ? 20 - lo : lo + size > band - 19.5 ? Math.max(band - 20 - lo - size, 20 - lo) : 0);
  const dx = shift(left, n.w * v.k, bandW);
  const dy = shift(top, n.h * v.k, bandH);
  return dx || dy ? { ...v, x: v.x + dx, y: v.y + dy } : v;
}

/** The zoom factor of a wheel event. A trackpad pinch comes as a wheel event with ctrlKey and a deltaY under 50, so it gets a larger rate. Ctrl and a mouse wheel notch (deltaY about 100) keep the wheel rate. */
export const wheelFactor = (deltaY: number, ctrlKey = false) => Math.exp(-deltaY * (ctrlKey && Math.abs(deltaY) < 50 ? 0.01 : 0.0015));

/** The heat after one frame: it moves 3.5 % of the way to TARGET. */
export const cool = (a: number, target: number) => a + (target - a) * 0.035;

const placed = (n: Node) => Math.abs(n.x - n.hx) < 0.5 && Math.abs(n.y - n.hy) < 0.5;

/** True when the heat is below 0.004 and each box is at its home. The loop then stops. */
export const settled = (nodes: Node[], a: number) => a < 0.004 && nodes.every(placed);

/** Puts each box at its home, at rest. */
export function snap(nodes: Node[]) {
  for (const n of nodes) Object.assign(n, { x: n.hx, y: n.hy, vx: 0, vy: 0 });
}

/** Moves two overlapping boxes 12 px apart. Boxes side by side move sideways, others move up or down. A fixed box does not move. Two boxes that sit side by side in the wrong order pass through each other, so a dragged box can get back to its place. */
function part(p: Node, q: Node, pFixed: boolean, qFixed: boolean) {
  if (pFixed && qFixed) return;
  const ox = Math.min(p.x + p.w + 12 - q.x, q.x + q.w + 12 - p.x);
  const oy = Math.min(p.y + p.h + 12 - q.y, q.y + q.h + 12 - p.y);
  if (ox <= 0 || oy <= 0) return;
  const dx = q.x + q.w / 2 - (p.x + p.w / 2);
  const dy = q.y - p.y; // Compare top edges, not centres, because a tall open box and its neighbour line up at the top.
  const [axis, o, d] = Math.abs(dx) / (p.w + q.w) >= Math.abs(dy) / (p.h + q.h) ? (["x", ox, dx] as const) : (["y", oy, dy] as const);
  if (axis === "x" && d >= 0 !== q.hx >= p.hx) return;
  const sign = d >= 0 ? -1 : 1; // p moves away from q
  const pShare = pFixed ? 0 : qFixed ? 1 : 0.5;
  p[axis] += sign * o * pShare;
  q[axis] -= sign * o * (1 - pShare);
}

/** One frame of the forces at heat A. HELD and OPEN are box indexes, or -1. The held box stays where the pointer put it. Changes NODES in place. */
export function step(nodes: Node[], a: number, held: number, open: number) {
  // link: a spring joins neighbours. Its rest length is the distance between their homes.
  for (let i = 0; i + 1 < nodes.length; i++) {
    const p = nodes[i];
    const q = nodes[i + 1];
    const dx = q.x - p.x;
    const dy = q.y - p.y;
    const d = Math.hypot(dx, dy) || 1;
    const f = (((d - Math.hypot(q.hx - p.hx, q.hy - p.hy)) / d) * 0.16 * a) / 2;
    p.vx += dx * f;
    p.vy += dy * f;
    q.vx -= dx * f;
    q.vy -= dy * f;
  }
  // repel: box centres nearer than 340 px
  for (let i = 0; i < nodes.length; i++) {
    for (let j = i + 1; j < nodes.length; j++) {
      const p = nodes[i];
      const q = nodes[j];
      const dx = q.x + q.w / 2 - (p.x + p.w / 2);
      const dy = q.y + q.h / 2 - (p.y + p.h / 2);
      const d2 = dx * dx + dy * dy;
      if (d2 >= 340 * 340) continue;
      const d = Math.sqrt(d2) || 1;
      const f = (420 * a) / (d2 + 100);
      p.vx -= (dx / d) * f;
      p.vy -= (dy / d) * f;
      q.vx += (dx / d) * f;
      q.vy += (dy / d) * f;
    }
  }
  // Move each box toward its home row, then its home column. With no box held, y also moves straight to hy, so a dragged box moves back.
  nodes.forEach((n, i) => {
    if (i === held) {
      n.vx = n.vy = 0; // The pointer moves this box, so it gets no velocity for the release.
      return;
    }
    n.vy += (n.hy - n.y) * 0.05 * a;
    n.vx *= 0.6;
    n.vy *= 0.6;
    n.x += n.vx + (n.hx - n.x) * 0.12;
    n.y += n.vy + (held < 0 ? (n.hy - n.y) * 0.12 : 0);
  });
  // Push overlapping boxes apart in 3 passes.
  for (let pass = 0; pass < 3; pass++) {
    for (let i = 0; i < nodes.length; i++) {
      for (let j = i + 1; j < nodes.length; j++) part(nodes[i], nodes[j], i === held || i === open, j === held || j === open);
    }
  }
}

/** A cubic link from P's right edge to Q's left edge, LINK_Y below each top edge; straight when both rest in the row. */
export function linkPath(p: Node, q: Node) {
  const x1 = p.x + p.w;
  const y1 = p.y + LINK_Y;
  const x2 = q.x;
  const y2 = q.y + LINK_Y;
  const c = Math.abs(x2 - x1) / 2;
  return `M${x1},${y1} C${x1 + c},${y1} ${x2 - c},${y2} ${x2},${y2}`;
}

/** A link from a done box to a running box is "flow", between two done boxes "muted", else "strong". */
export const linkKind = (from: Badge, to: Badge) => (from === "done" && to === "run" ? "flow" : from === "done" && to === "done" ? "muted" : "strong");
