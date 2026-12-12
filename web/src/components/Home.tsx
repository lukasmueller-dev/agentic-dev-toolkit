import type { State } from "@/api";
import { cellTitle, deskRepos, heat, HEAT_MAX, heatShade, hhmm, homePipeline, MARK, repoName, rowLine, stageIcon, stageKeys } from "@/lib/view";
import { cn, EntityHeader, Icon, Mark } from "@/ui";

// Section heads are mono upper-case labels, as in JobView.
const LABEL = "m-0 font-mono text-label font-semibold text-muted uppercase";
const BOX_MIN = 104;
const LINK = 24;

/** Returns the color of a heat cell. It is the `soft` color for no job, and otherwise the `ink` color mixed into `soft` by the percent that `heatShade` returns. */
const fill = (jobs: number) => (heatShade(jobs) ? `color-mix(in srgb, var(--color-ink) ${heatShade(jobs)}%, var(--color-soft))` : "var(--color-soft)");

/** Desk Home with no job open shows the pipeline of the jobs in the Open filter, a box per stage with a mark per job, then the heat strip of the last 24 h. HOVER is the job under the pointer or focus, in the list or on a mark. */
export function Home({ state, now, hover, onHover, onPick }: { state: State; now: number; hover: string | null; onHover: (id: string | null) => void; onPick: (id: string) => void }) {
  const boxes = homePipeline(state);
  const repos = deskRepos(state, "open").length;
  const hovered = state.jobs.find((j) => j.id === hover);
  const has = hovered && stageKeys(state, hovered);
  const h = heat(state, now);
  const most = Math.round(Math.max(...h.cells.map((c) => c.jobs)) * 10) / 10;
  return (
    <section aria-label="All jobs" className="mx-auto box-border flex w-full max-w-[1680px] flex-col gap-7 px-12 pt-7 pb-14 text-[15px] leading-6">
      <EntityHeader over={`${repos} ${repos === 1 ? "repo" : "repos"}`} title="All jobs" />
      <section aria-label="Pipeline" className="flex flex-col gap-3">
        <h2 className={LABEL}>Pipeline</h2>
        {!boxes.length ? (
          <p className="m-0 text-muted">No job yet.</p>
        ) : (
          <div className="graph-ground -mx-12 overflow-x-auto border-y border-line px-12 py-8" style={{ backgroundSize: "16px 16px" }}>
            <ol className="m-0 flex list-none p-0" style={{ gap: LINK, minWidth: boxes.length * (BOX_MIN + LINK) - LINK }}>
              {boxes.map((b, i) => (
                <li key={b.key} data-box={b.key} className="relative min-w-0 flex-1">
                  {i > 0 && (
                    <svg aria-hidden="true" width={LINK} height="2" className="absolute top-1/2 -translate-y-1/2" style={{ left: -LINK }}>
                      <line x1="0" y1="1" x2={LINK} y2="1" data-link={b.flow ? "flow" : "strong"} className={cn("graph-link stroke-2", b.flow ? "graph-link-flow" : "graph-link-strong")} />
                    </svg>
                  )}
                  <div className={cn("graph-box h-[150px] gap-1 px-3 pt-3 pb-2.5 hover:border-line-strong", !b.marks.length && "graph-box-quiet", has && !has.includes(b.key) && "graph-box-dashed")}>
                    <Icon name={stageIcon(b.key)} size={16} />
                    <span className="truncate font-semibold">{b.name}</span>
                    <span className={cn("text-[44px] leading-[44px] tabular-nums", b.marks.length ? "font-semibold" : "font-normal")}>{b.marks.length}</span>
                    <ul className="-m-1 flex min-h-0 list-none flex-wrap content-start gap-1 overflow-y-auto p-1">
                      {b.marks.map((m) => {
                        const text = `${m.job.title} · ${repoName(m.job.repo)} · ${rowLine(state, m.job, now)}`;
                        return (
                          <li key={m.job.id} className="flex">
                            <button
                              type="button"
                              data-job={m.job.id}
                              title={text}
                              aria-label={text}
                              onClick={() => onPick(m.job.id)}
                              onPointerEnter={() => onHover(m.job.id)}
                              onPointerLeave={() => onHover(null)}
                              className={cn("flex cursor-pointer rounded-full border-0 bg-transparent p-0", m.job.id === hover && "shadow-[0_0_0_1px_var(--color-ground),0_0_0_3px_var(--color-ink)]")}
                            >
                              <Mark kind={MARK[m.badge]} size={14} />
                            </button>
                          </li>
                        );
                      })}
                    </ul>
                  </div>
                </li>
              ))}
            </ol>
          </div>
        )}
      </section>
      <section aria-label="Jobs running, last 24 h" className="flex flex-col gap-3">
        <div className="flex items-center gap-4">
          <h2 className={LABEL}>Jobs running, last 24 h</h2>
          <div data-testid="legend" className="ml-auto flex items-center gap-1.5 text-[12px] leading-4 text-muted">
            0
            <span className="flex h-3 gap-0.5 overflow-hidden rounded-sm">
              {[0, 0.25, 0.5, 0.75, 1].map((f) => (
                <span key={f} className="w-3" style={{ background: fill(f * HEAT_MAX) }} />
              ))}
            </span>
            {HEAT_MAX} jobs
            <Mark kind="done" size={8} className="ml-3" />
            PR merged
          </div>
        </div>
        <div className="flex flex-col gap-1.5">
          <div role="img" aria-label={`Average running jobs per 30 min, last 24 h; the most: ${most}`} className="flex h-9 gap-0.5 overflow-hidden rounded-sm">
            {h.cells.map((c, i) => (
              <span key={i} title={cellTitle(c)} className="flex-1" style={{ background: fill(c.jobs) }} />
            ))}
          </div>
          <div className="relative h-2">
            {h.merges.map((m, i) => (
              <span key={i} title={`PR merged at ${hhmm(m.at)}`} className="absolute top-0 flex -translate-x-1/2" style={{ left: `${m.x * 100}%` }}>
                <Mark kind="done" size={8} label={`PR merged at ${hhmm(m.at)}`} />
              </span>
            ))}
          </div>
          <div className="relative h-4 font-mono text-[11px] leading-4 text-muted">
            {h.ticks.map((t) => (
              <span key={t.text} className="absolute top-0 -translate-x-1/2" style={{ left: `${t.x * 100}%` }}>
                {t.text}
              </span>
            ))}
            <span className="absolute top-0 right-0">now</span>
          </div>
        </div>
      </section>
    </section>
  );
}
