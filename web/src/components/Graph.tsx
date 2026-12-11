import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState, type ReactNode } from "react";
import { Badge, badgeWord, Line } from "@/components/Icon";
import { bandHeight, BOX_H, BOX_W, cool, fit, homes, linkKind, linkPath, OPEN_W, reveal, rowSize, settled, snap, step, wheelFactor, zoomAt, type Node, type View } from "@/lib/graph";
import { cn } from "@/lib/utils";
import type { Stage } from "@/lib/view";

const REDUCED = "(prefers-reduced-motion: reduce)";
const ZOOM_BTN = "h-7 min-w-7 cursor-pointer rounded-sm border border-line-strong bg-ground px-2 font-mono text-[12px] font-semibold text-ink hover:border-edge";
const LINK: Record<ReturnType<typeof linkKind>, string> = { flow: "stroke-ink [stroke-dasharray:3_5] animate-flow", muted: "stroke-muted", strong: "stroke-line-strong" };
const FADE = "transition-[opacity,border-color,box-shadow] duration-[120ms] ease-out motion-reduce:transition-none";

/** A box's three lines: icon and name; the state dot, then the label, or the state word if there is no label; the note. An open box truncates no text, and its line 3 shows the state word if it has a label and no note. */
function Lines({ s, open }: { s: Stage; open: boolean }) {
  const third = open && !s.note && s.label ? badgeWord(s.state) : s.note;
  return (
    <>
      <span className="flex min-w-0 items-center gap-1.5">
        <Line name={s.key} size={14} className="flex-none" />
        <span className={cn("font-semibold", !open && "truncate")}>{s.name}</span>
      </span>
      <span className="flex min-w-0 items-center gap-1.5">
        <Badge state={s.state} size={12} />
        <span className={cn(!open && "truncate")}>{s.label || badgeWord(s.state)}</span>
      </span>
      <span className={cn("text-[12px] leading-4 text-muted tabular-nums", !open && "line-clamp-2")}>{third}</span>
    </>
  );
}

/** The desk's pipeline: a band with a dot grid, one box per stage in one row, links between neighbours. One box is open and shows BODY, its evidence. Pan and zoom move the view. A drag moves a box, and the forces bring the box back. */
export function Graph({ list, open, onToggle, body }: { list: Stage[]; open: string | null; onToggle: (key: string) => void; body: (s: Stage) => ReactNode }) {
  const band = useRef<HTMLDivElement>(null);
  const [size, setSize] = useState<{ w: number; h: Record<string, number> }>({ w: 0, h: {} });
  const [view, setView] = useState<View>({ k: 1, x: 0, y: 32 });
  const fitted = useRef(true); // the view keeps the fit until a zoom or a pan
  const [, setFrame] = useState(0);
  const [hover, setHover] = useState<string | null>(null);
  const nodes = useRef(new Map<string, Node>());
  const heat = useRef(0);
  const held = useRef<string | null>(null);
  const raf = useRef(0);
  const reduced = useRef(matchMedia(REDUCED).matches);
  const drag = useRef<{ key: string | null; sx: number; sy: number; x0: number; y0: number; moved: boolean } | null>(null);
  const dragged = useRef(false); // true just after a drag, so that its click does not toggle the box

  // The box widths set the homes. The observer measures the open box's height.
  const ws = list.map((s) => (s.key === open ? OPEN_W : BOX_W));
  const hs = list.map((s) => (s.key === open ? (size.h[s.key] ?? BOX_H) : BOX_H));
  const hx = homes(ws);
  const map = nodes.current;
  for (const key of [...map.keys()]) if (!list.some((s) => s.key === key)) map.delete(key);
  const order = list.map((s, i) => {
    let n = map.get(s.key);
    if (!n) map.set(s.key, (n = { x: hx[i], y: 0, vx: 0, vy: 0, w: 0, h: 0, hx: 0, hy: 0 }));
    return Object.assign(n, { w: ws[i], h: hs[i], hx: hx[i], hy: 0 });
  });
  if (reduced.current && !held.current) snap(order); // With reduced motion, move the boxes to their homes with no animation.
  const row = rowSize(order);
  // When the open box changes, the band keeps its old height until the new box shows its evidence. A band that shrinks for a moment moves the page up.
  const floor = useRef(0); // the old band height; 0 is none
  const last = useRef({ open, height: 0 });
  if (open !== last.current.open) floor.current = open && last.current.open ? Math.max(floor.current, last.current.height) : 0;
  const height = Math.max(bandHeight(row.h), floor.current);
  last.current = { open, height };
  const latest = useRef({ order, open, list });
  latest.current = { order, open, list };

  const tick = () => {
    const { order: ns, open: o, list: l } = latest.current;
    heat.current = cool(heat.current, held.current ? 0.3 : 0);
    step(ns, heat.current, l.findIndex((s) => s.key === held.current), l.findIndex((s) => s.key === o));
    const done = !held.current && settled(ns, heat.current);
    if (done) snap(ns);
    raf.current = done ? 0 : requestAnimationFrame(tick);
    setFrame((f) => f + 1);
  };
  const run = () => {
    if (!raf.current && !reduced.current) raf.current = requestAnimationFrame(tick);
  };
  // Animate the boxes to the new homes after a box opens or closes, or after a new stage appears.
  useEffect(() => {
    if (!settled(order, heat.current)) run();
  });
  useEffect(() => () => cancelAnimationFrame(raf.current), []);

  // One observer measures the band's width and each box's height. The band drops the old height when the open box shows its evidence.
  const remeasure = () => {
    const el = band.current;
    if (!el) return;
    const box = el.querySelector(`[data-box="${latest.current.open}"] > :first-child`);
    if (floor.current && box?.querySelector('[aria-expanded="true"]') && !box.querySelector("[data-loading]")) {
      floor.current = 0;
      setFrame((f) => f + 1);
    }
    const h: Record<string, number> = {};
    el.querySelectorAll<HTMLElement>("[data-box] > :first-child").forEach((b) => (h[b.parentElement!.dataset.box!] = b.offsetHeight));
    setSize((old) => (old.w === el.clientWidth && JSON.stringify(old.h) === JSON.stringify(h) ? old : { w: el.clientWidth, h }));
  };
  const observer = useRef<ResizeObserver | null>(null);
  if (!observer.current && typeof ResizeObserver !== "undefined") observer.current = new ResizeObserver(() => remeasure());
  // Measure before the paint while the band keeps the old height. With cached evidence, the band then gets its new height at once.
  useLayoutEffect(() => {
    if (floor.current) remeasure();
  });
  useEffect(() => () => observer.current?.disconnect(), []);
  const measure = useCallback((el: HTMLElement | null) => {
    if (!el || !observer.current) return;
    observer.current.observe(el);
    return () => observer.current?.unobserve(el);
  }, []);

  const bandRef = useCallback(
    (el: HTMLDivElement | null) => {
      band.current = el;
      return measure(el);
    },
    [measure],
  );

  useLayoutEffect(() => {
    if (fitted.current && size.w) setView(fit(size.w, height, row));
  }, [size.w, height, row.w, row.h]);

  // The wheel zooms about the pointer, and the page does not scroll. The graph leaves a wheel event to the evidence if the evidence can scroll, or if the wheel moves sideways. Then a wide log line or table can scroll. The graph always takes a pinch (ctrlKey). If it did not, the browser would zoom the page.
  useEffect(() => {
    const el = band.current!;
    const onWheel = (e: WheelEvent) => {
      const ev = (e.target as Element).closest("[data-evidence]");
      if (ev && !e.ctrlKey && (ev.scrollHeight > ev.clientHeight || Math.abs(e.deltaX) > Math.abs(e.deltaY))) return;
      e.preventDefault();
      if (Math.abs(e.deltaX) >= Math.abs(e.deltaY)) return; // a mostly sideways swipe does not zoom, so the view keeps its fit
      const r = el.getBoundingClientRect();
      fitted.current = false;
      setView((v) => zoomAt(v, wheelFactor(e.deltaY, e.ctrlKey), e.clientX - r.left, e.clientY - r.top));
    };
    el.addEventListener("wheel", onWheel, { passive: false });
    return () => el.removeEventListener("wheel", onWheel);
  }, []);

  const zoom = (f: number) => {
    fitted.current = false;
    setView((v) => zoomAt(v, f, size.w / 2, height / 2));
  };

  // Keyboard focus on a box outside the view pans to it, because the band clips and the browser cannot scroll to it.
  const focus = (e: React.FocusEvent, key: string) => {
    const n = map.get(key);
    if (!n || !size.w || !(e.target as Element).matches(":focus-visible")) return;
    const v = reveal(view, n, size.w, height);
    if (v === view) return;
    fitted.current = false;
    setView(v);
  };

  const toggle = (key: string) => {
    if (dragged.current) return;
    heat.current = Math.max(heat.current, 0.5);
    onToggle(key);
  };

  const down = (e: React.PointerEvent) => {
    const t = e.target as Element;
    if (e.button !== 0 || t.closest("[data-evidence], [data-zoom]")) return;
    const key = t.closest<HTMLElement>("[data-box]")?.dataset.box ?? null;
    const n = key ? map.get(key)! : null;
    drag.current = { key, sx: e.clientX, sy: e.clientY, x0: n ? n.x : view.x, y0: n ? n.y : view.y, moved: false };
    dragged.current = false;
  };
  const move = (e: React.PointerEvent) => {
    // Set the hover from pointer moves on the band, because a box that opens or closes swaps the element under the pointer, and its leave event never fires.
    const over = (e.target as Element).closest<HTMLElement>("[data-box]")?.dataset.box ?? null;
    if (!drag.current && over !== hover) setHover(over);
    const d = drag.current;
    if (!d) return;
    if (!(e.buttons & 1)) return up(); // released outside the band before the capture
    const dx = e.clientX - d.sx;
    const dy = e.clientY - d.sy;
    if (!d.moved) {
      if (Math.hypot(dx, dy) <= 4) return; // a press with no drag is the click
      d.moved = true;
      band.current!.setPointerCapture(e.pointerId);
      if (d.key) {
        held.current = d.key;
        heat.current = Math.max(heat.current, 0.3);
        run();
      }
    }
    if (!d.key) {
      fitted.current = false;
      setView((v) => ({ ...v, x: d.x0 + dx, y: d.y0 + dy }));
      return;
    }
    Object.assign(map.get(d.key)!, { x: d.x0 + dx / view.k, y: d.y0 + dy / view.k, vx: 0, vy: 0 });
    setFrame((f) => f + 1);
  };
  const up = () => {
    const d = drag.current;
    drag.current = null;
    if (!d?.moved) return;
    dragged.current = true;
    setTimeout(() => (dragged.current = false));
    if (d.key) {
      held.current = null;
      heat.current = Math.max(heat.current, 0.3);
      run();
    }
    setFrame((f) => f + 1); // render to reset the grabbing cursor; with reduced motion, this render also puts a dragged box back
  };

  // The evidence renders again only when a box opens or a poll changes the stages, not once per frame, because Markdown parses on each render.
  const evidence = useMemo(() => {
    const s = list.find((x) => x.key === open);
    return s && body(s);
  }, [list, open, body]);

  const joined = (i: number) => {
    const h = list.findIndex((s) => s.key === hover);
    return h < 0 || Math.abs(i - h) <= 1;
  };

  return (
    <div
      ref={bandRef}
      role="region"
      aria-label="Graph of the pipeline"
      onPointerDown={down}
      onPointerMove={move}
      onPointerUp={up}
      onPointerCancel={up}
      onPointerLeave={() => setHover(null)}
      className={cn("relative -mx-12 touch-none overflow-clip border-y border-line bg-soft select-none", drag.current?.moved ? "cursor-grabbing" : "cursor-grab")}
      style={{
        height,
        backgroundImage: "radial-gradient(var(--color-line) 1px, transparent 1px)",
        backgroundSize: `${16 * view.k}px ${16 * view.k}px`,
        backgroundPosition: `${view.x}px ${view.y}px`,
      }}
    >
      <div className="absolute top-0 left-0 origin-top-left" style={{ transform: `translate(${view.x}px, ${view.y}px) scale(${view.k})` }}>
        <svg aria-hidden="true" width="1" height="1" className="absolute top-0 left-0 overflow-visible">
          {order.slice(1).map((q, i) => (
            <path
              key={list[i].key}
              data-link={linkKind(list[i].state, list[i + 1].state)}
              d={linkPath(order[i], q)}
              fill="none"
              strokeWidth={1.5}
              className={cn(LINK[linkKind(list[i].state, list[i + 1].state)], FADE, hover && !(joined(i) && joined(i + 1)) && "opacity-30")}
            />
          ))}
        </svg>
        <ol className="m-0 list-none p-0">
          {list.map((s, i) => {
            const n = order[i];
            const isOpen = s.key === open;
            return (
              <li
                key={s.key}
                data-box={s.key}
                onFocus={(e) => focus(e, s.key)}
                className={cn("absolute top-0 left-0", FADE, !joined(i) && "opacity-30", isOpen ? "z-10" : held.current === s.key ? "z-20" : "z-0")}
                style={{ transform: `translate(${n.x}px, ${n.y}px)` }}
              >
                {/* Use one container and one button for both states, because a swap of elements drops the keyboard focus. */}
                <div
                  ref={measure}
                  className={cn(
                    "box-border flex flex-col rounded-[6px] border text-[13px] leading-[18px] text-ink",
                    FADE,
                    isOpen
                      ? "min-h-[88px] w-[248px] border-accent bg-white px-2.5 pt-[7px] pb-2.5 shadow-[0_0_0_1px_var(--color-accent),0_6px_18px_color-mix(in_srgb,var(--color-ink)_10%,transparent)]"
                      : "h-[88px] w-[124px] border-line-strong bg-ground hover:border-ink",
                    !isOpen && ["todo", "wait", "skip"].includes(s.state) && "text-muted",
                    !isOpen && s.state === "skip" && "border-dashed bg-transparent",
                  )}
                >
                  <button
                    type="button"
                    aria-expanded={isOpen}
                    title={isOpen ? "Close the box" : [s.name, s.label, s.note].filter(Boolean).join(" · ")}
                    onClick={() => toggle(s.key)}
                    className={cn("m-0 flex min-h-0 cursor-pointer flex-col gap-0.5 rounded-[5px] border-0 bg-transparent text-left text-inherit", isOpen ? "p-0 [overflow-wrap:anywhere]" : "h-full w-full px-2.5 pt-[7px] pb-2")}
                  >
                    <Lines s={s} open={isOpen} />
                  </button>
                  {isOpen && (
                    <section aria-label="Stage" data-evidence className="mt-1.5 max-h-60 cursor-auto overflow-y-auto overscroll-contain border-t border-line pt-2 text-[12px] leading-[17px] text-quote select-text">
                      {evidence}
                    </section>
                  )}
                </div>
              </li>
            );
          })}
        </ol>
      </div>
      <div data-zoom className="absolute bottom-3.5 left-12 flex gap-0.5">
        <button type="button" aria-label="Zoom in" onClick={() => zoom(1.25)} className={ZOOM_BTN}>
          +
        </button>
        <button type="button" aria-label="Zoom out" onClick={() => zoom(0.8)} className={ZOOM_BTN}>
          −
        </button>
        <button
          type="button"
          aria-label="Fit the graph"
          onClick={() => {
            fitted.current = true;
            setView(fit(size.w, height, row));
          }}
          className={ZOOM_BTN}
        >
          Fit
        </button>
      </div>
    </div>
  );
}
