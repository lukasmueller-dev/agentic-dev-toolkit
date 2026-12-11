import { describe, expect, it } from "vitest";
import { bandHeight, BOX_H, BOX_W, cool, fit, homes, K_MAX, K_MIN, linkKind, linkPath, OPEN_W, reveal, rowSize, settled, snap, step, wheelFactor, zoomAt, type Node } from "@/lib/graph";

/** Boxes at their homes, at rest; box OPEN is open and H high. */
function row(n: number, open = -1, h = BOX_H): Node[] {
  const ws = Array.from({ length: n }, (_, i) => (i === open ? OPEN_W : BOX_W));
  return homes(ws).map((hx, i) => ({ x: hx, y: 0, vx: 0, vy: 0, w: ws[i], h: i === open ? h : BOX_H, hx, hy: 0 }));
}

/** Runs the loop as Graph.tsx does, one step a frame, with the heat moving to 0, or to 0.3 while a box is held. It stops when the boxes settle or after MAX frames, and returns the frame count. */
function run(nodes: Node[], a: number, held = -1, open = -1, max = 2000) {
  let frames = 0;
  while (frames < max && !(held < 0 && settled(nodes, a))) {
    a = cool(a, held < 0 ? 0 : 0.3);
    step(nodes, a, held, open);
    frames++;
  }
  return frames;
}

describe("homes", () => {
  it("puts the boxes in one row, 14 px apart, with the open box twice as wide", () => {
    expect(homes([BOX_W, BOX_W, OPEN_W, BOX_W])).toEqual([0, 138, 276, 538]);
    expect(rowSize(row(7, 3, 300))).toEqual({ w: 6 * 124 + 248 + 6 * 14, h: 300 });
    expect(bandHeight(88)).toBe(32 + 88 + 60);
  });
});

describe("fit", () => {
  it("keeps k 1 when the row fits, and centres the row below the top pad", () => {
    const r = rowSize(row(7, 3));
    expect(fit(1123, bandHeight(r.h), r)).toEqual({ k: 1, x: (1123 - r.w) / 2, y: 32 });
  });

  it("shrinks a row wider than the band, 20 px from each edge", () => {
    const r = rowSize(row(7, 3));
    const v = fit(744, bandHeight(r.h), r);
    expect(v.k).toBeCloseTo(704 / r.w);
    expect(v.x).toBeCloseTo(20);
  });

  it("keeps k at 0.35 or more", () => {
    expect(fit(200, 180, rowSize(row(7))).k).toBe(K_MIN);
  });
});

describe("zoom", () => {
  it("keeps the point under the pointer still", () => {
    const v = zoomAt({ k: 1, x: 10, y: 32 }, 1.25, 300, 100);
    expect(v.k).toBe(1.25);
    expect((300 - v.x) / v.k).toBeCloseTo(290);
    expect((100 - v.y) / v.k).toBeCloseTo(68);
  });

  it("keeps k in 0.35–1.6", () => {
    let v = { k: 1, x: 0, y: 0 };
    for (let i = 0; i < 20; i++) v = zoomAt(v, 1.25, 0, 0);
    expect(v.k).toBe(K_MAX);
    for (let i = 0; i < 20; i++) v = zoomAt(v, 0.8, 0, 0);
    expect(v.k).toBe(K_MIN);
  });

  it("pans a box outside the band 20 px inside it, and leaves a box inside alone", () => {
    const [n] = row(1);
    const v = { k: 2, x: -400, y: 32 };
    expect(reveal({ k: 1, x: -400, y: 150 }, n, 800, 200)).toEqual({ k: 1, x: 20, y: 92 }); // the box is left of the band, and its bottom edge is 58 px below the 20 px bottom margin
    expect(reveal(v, n, 800, 200)).toEqual({ k: 2, x: 20, y: 20 }); // the box is 176 px high, taller than the band between its margins, so its top edge goes 20 px in
    expect(reveal({ k: 1, x: 100, y: 32 }, n, 800, 200)).toEqual({ k: 1, x: 100, y: 32 });
  });

  it("leaves a fitted view alone for each box, at each band width", () => {
    for (let w = 300; w < 760; w++) {
      const nodes = row(5);
      const v = fit(w, bandHeight(BOX_H), rowSize(nodes));
      nodes.forEach((n) => expect(reveal(v, n, w, bandHeight(BOX_H))).toBe(v));
    }
  });

  it("zooms in on a wheel up and out on a wheel down", () => {
    expect(wheelFactor(-100)).toBeCloseTo(Math.exp(0.15));
    expect(wheelFactor(100)).toBeLessThan(1);
  });

  it("zooms a trackpad pinch 2x for a total deltaY of -69 in small steps, and Ctrl with a wheel notch at the wheel rate", () => {
    expect(wheelFactor(-3, true) ** 23).toBeCloseTo(2, 1);
    expect(wheelFactor(-100, true)).toBeCloseTo(Math.exp(0.15));
  });
});

describe("the forces", () => {
  it("leave a row at rest unmoved, and stop at once", () => {
    const nodes = row(5);
    expect(settled(nodes, 0)).toBe(true);
    expect(run(nodes, 0)).toBe(0);
  });

  it("move the heat 3.5 % a frame to its target", () => {
    expect(cool(0.5, 0)).toBeCloseTo(0.5 * 0.965);
    expect(cool(0, 0.3)).toBeCloseTo(0.0105);
  });

  it("glide each box to its new home after an open; the open box pushes its neighbour away at once", () => {
    const nodes = row(5);
    homes([BOX_W, BOX_W, OPEN_W, BOX_W, BOX_W]).forEach((hx, i) => Object.assign(nodes[i], { hx, w: i === 2 ? OPEN_W : BOX_W }));
    let gap = Infinity;
    let frames = 0;
    for (let a = 0.5; frames < 2000 && !settled(nodes, a); frames++) {
      a = cool(a, 0);
      step(nodes, a, -1, 2);
      gap = Math.min(gap, nodes[3].x - (nodes[2].x + nodes[2].w));
    }
    expect(frames).toBeLessThan(2000);
    expect(gap).toBeGreaterThan(-2); // the 3 overlap passes leave about 1 px of overlap; with no pass, box 3 lies under the open box
    nodes.forEach((n) => expect(Math.abs(n.x - n.hx)).toBeLessThan(0.5));
  });

  it("push the neighbour of a box that opens tall at once sideways, not out of the row", () => {
    const nodes = row(5);
    homes([BOX_W, BOX_W, OPEN_W, BOX_W, BOX_W]).forEach((hx, i) => Object.assign(nodes[i], { hx, w: i === 2 ? OPEN_W : BOX_W, h: i === 2 ? 321 : BOX_H }));
    step(nodes, 0.5, -1, 2);
    nodes.forEach((n) => expect(Math.abs(n.y)).toBeLessThan(1));
    expect(nodes[3].x - (nodes[2].x + OPEN_W)).toBeGreaterThan(-2); // the overlap passes push it right of the open box
  });

  it("let the neighbours follow a held box, and float it back on release", () => {
    const nodes = row(5);
    nodes[2].y = 120; // the pointer holds box 2 at 120 px below its home
    for (let i = 0; i < 120; i++) step(nodes, 0.3, 2, -1);
    expect(nodes[2].y).toBe(120);
    expect(nodes[1].y).toBeGreaterThan(10);
    expect(nodes[3].y).toBeGreaterThan(10);
    expect(nodes[0].y).toBeLessThan(nodes[1].y);
    expect(run(nodes, 0.3)).toBeLessThan(2000);
    nodes.forEach((n) => expect(Math.abs(n.y)).toBeLessThan(0.5));
  });

  it("keep no speed in a held box: a release after a long still hold does not throw it past its home", () => {
    const nodes = row(5);
    nodes[2].y = 150;
    for (let i = 0, a = 0.3; i < 600; i++) step(nodes, (a = cool(a, 0.3)), 2, -1);
    expect([nodes[2].vx, nodes[2].vy]).toEqual([0, 0]);
    let low = Infinity;
    for (let a = 0.3, f = 0; f < 2000 && !settled(nodes, a); f++) {
      step(nodes, (a = cool(a, 0)), -1, -1);
      low = Math.min(low, nodes[2].y);
    }
    expect(low).toBeGreaterThan(-10);
    nodes.forEach((n) => expect(Math.abs(n.y)).toBeLessThan(0.5));
  });

  it("bring a box pulled past its neighbour back to its place in the row", () => {
    const nodes = row(5);
    nodes[0].x = 500; // the Agent box is released right of the /code-review and /unslop boxes
    expect(run(nodes, 0.3)).toBeLessThan(2000);
    nodes.forEach((n) => expect(Math.abs(n.x - n.hx)).toBeLessThan(0.5));
  });

  it("never move a held or an open box to part an overlap", () => {
    const nodes = row(3, 1);
    nodes[0].x = nodes[1].x - 20; // box 0 lies over the open box 1
    step(nodes, 0, -1, 1);
    expect(nodes[1].x).toBe(nodes[1].hx);
    expect(nodes[0].x + nodes[0].w + 12).toBeLessThanOrEqual(nodes[1].x + 1e-9);
  });

  it("snap puts each box at home", () => {
    const nodes = row(3);
    nodes[1].y = 40;
    snap(nodes);
    expect(settled(nodes, 0)).toBe(true);
  });
});

describe("links", () => {
  it("run from the right edge to the left edge, 44 px below the top edges, straight at rest", () => {
    const [p, q] = row(2);
    expect(linkPath(p, q)).toBe("M124,44 C131,44 131,44 138,44");
  });

  it("flow from done to running, are muted between done boxes, else line-strong", () => {
    expect(linkKind("done", "run")).toBe("flow");
    expect(linkKind("done", "done")).toBe("muted");
    expect(linkKind("run", "todo")).toBe("strong");
    expect(linkKind("done", "skip")).toBe("strong");
  });
});
