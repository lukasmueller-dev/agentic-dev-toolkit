import type { State } from "@/api";
import { cn } from "@/lib/utils";
import { summary } from "@/lib/view";

/** The phone's summary band: four counts, then the next recurring run, or why there is none. The cells wrap. */
export function Summary({ state, now }: { state: State; now: number }) {
  const s = summary(state, now);
  const cells: [number, string][] = [
    [s.needs, "Need you"],
    [s.run, "Running"],
    [s.wait, "Waiting"],
    [s.merged, "PRs merged today"],
  ];
  const cell = "flex flex-col pt-2.5 pr-5 pb-[11px]";
  return (
    <section aria-label="Summary" className="flex-none rounded-[10px] border border-line bg-white shadow-card">
      <div className="box-border flex w-full flex-wrap px-3.5">
        {cells.map(([n, label]) => (
          <div key={label} className={cn(cell, "min-w-24")}>
            <span className="text-[20px] leading-[26px] font-bold tabular-nums">{n}</span>
            <span className="text-[12px] leading-4 text-muted">{label}</span>
          </div>
        ))}
        <div className={cn(cell, "min-w-0 basis-full border-t border-line")}>
          <span className="truncate leading-[26px] font-semibold" title={s.next}>
            {s.next}
          </span>
          <span className="truncate text-[12px] leading-4 text-muted">{s.nextLabel}</span>
        </div>
      </div>
    </section>
  );
}
