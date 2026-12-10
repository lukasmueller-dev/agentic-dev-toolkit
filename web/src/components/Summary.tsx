import type { State } from "@/api";
import { cn } from "@/lib/utils";
import { summary } from "@/lib/view";

/** The summary band: five counts, then the next recurring run at the right, or why there is none. On a phone the cells wrap. */
export function Summary({ state, now }: { state: State; now: number }) {
  const s = summary(state, now);
  const cells: [number, string][] = [
    [s.needs, "Need you"],
    [s.run, "Running"],
    [s.wait, "Waiting"],
    [s.merged, "PRs merged today"],
    [s.failed, "Failed today"],
  ];
  const cell = "flex flex-col pt-2.5 pb-[11px] lg:px-7 max-lg:pr-5";
  return (
    <section aria-label="Summary" className="flex-none border-b border-line bg-white max-lg:rounded-[10px] max-lg:border max-lg:shadow-card">
      <div className="mx-auto box-border flex w-full max-w-[1680px] flex-wrap px-12 max-lg:px-3.5 xl:flex-nowrap">
        {cells.map(([n, label], i) => (
          <div key={label} className={cn(cell, "min-w-24 xl:flex-none", i === 0 ? "lg:pl-0" : "lg:border-l lg:border-line")}>
            <span className="text-[20px] leading-[26px] font-bold tabular-nums">{n}</span>
            <span className="text-[12px] leading-4 text-muted">{label}</span>
          </div>
        ))}
        {/* Below 1280 px the run takes its own row; from 1280 px it stays on the row and a long value truncates. */}
        <div className={cn(cell, "basis-full border-t border-line lg:px-0 xl:ml-auto xl:min-w-0 xl:basis-auto xl:border-t-0 xl:border-l xl:pl-7")}>
          <span className="truncate leading-[26px] font-semibold" title={s.next}>
            {s.next}
          </span>
          <span className="truncate text-[12px] leading-4 text-muted">{s.nextLabel}</span>
        </div>
      </div>
    </section>
  );
}
