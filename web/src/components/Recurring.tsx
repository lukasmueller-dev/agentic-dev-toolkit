import type { Recurring as Row } from "@/api";
import { repoName } from "@/lib/view";
import { cn, TitleRow } from "@/ui";

const when = (r: Row) => (r.schedule ? `${r.schedule}${r.day ? ` · ${r.day}` : ""}` : "–");
const LABEL = "font-mono text-label font-semibold text-muted uppercase";
const H1 = "m-0 text-[26px] leading-8 font-semibold tracking-[-0.02em]";
const td = "border-t border-line px-4 py-2 align-top";
// An invalid row is ink and semibold. It has no state colour.
const state = (r: Row) => (r.state === "invalid" ? "font-semibold text-ink" : "text-muted");

/** The recurring jobs of each opted-in repo: schedule, last and next run, state. The desk: one table, a group row per repo. A phone: the title row, the NEXT run line, then a flat list per repo. */
export function Recurring({ rows, phone, next }: { rows: Row[]; phone: boolean; next?: string }) {
  const repos = [...new Set(rows.map((r) => r.repo))];
  const empty = repos.length === 0 && <p className="m-0 text-muted">No repo has a .vibe-jobs/ file.</p>;
  if (phone) {
    return (
      <div className="flex flex-col">
        <TitleRow title="Recurring" />
        {repos.length > 0 && next && (
          <p title={next} className="m-0 truncate text-[13px] leading-5 text-muted">
            {next}
          </p>
        )}
        {/* A hairline between the groups; no box around the rows. */}
        <div className="mt-5 flex flex-col divide-y divide-line">
          {empty}
          {repos.map((repo) => (
            <section key={repo} aria-label={repoName(repo)} className="flex flex-col py-3 first:pt-0">
              <h2 className={cn("m-0 py-1", LABEL)} title={repo}>
                {repoName(repo)}
              </h2>
              {rows
                .filter((r) => r.repo === repo)
                .map((r) => (
                  <div key={r.job} className="flex min-h-11 items-center gap-4 py-1.5">
                    <span className="flex min-w-0 flex-1 flex-col">
                      <span className="truncate leading-5">{r.job}</span>
                      <span className="truncate text-[12px] leading-[18px] text-muted">{when(r)}</span>
                    </span>
                    <span className="flex flex-none flex-col items-end">
                      <span className="leading-5 tabular-nums">{r.next_run ?? "–"}</span>
                      <span className={cn("text-[12px] leading-[18px]", state(r))}>{r.state}</span>
                    </span>
                  </div>
                ))}
            </section>
          ))}
        </div>
      </div>
    );
  }
  return (
    <div className="flex flex-col gap-6">
      <h1 className={H1}>Recurring jobs</h1>
      {empty}
      {repos.length > 0 && (
        <div className="overflow-x-auto rounded-sm border border-line bg-white">
          <table className="w-full border-collapse">
            <thead>
              <tr>
                {["Job", "Schedule", "Last run", "Next run", "State"].map((h) => (
                  <th key={h} className={cn("px-4 py-2 text-left", LABEL)}>
                    {h}
                  </th>
                ))}
              </tr>
            </thead>
            {repos.map((repo) => (
              <tbody key={repo} aria-label={repoName(repo)}>
                <tr>
                  <th colSpan={5} scope="colgroup" title={repo} className={cn("border-t border-line bg-soft px-4 py-1.5 text-left", LABEL)}>
                    {repoName(repo)}
                  </th>
                </tr>
                {rows
                  .filter((r) => r.repo === repo)
                  .map((r) => (
                    <tr key={r.job}>
                      <td className={td}>{r.job}</td>
                      <td className={td}>{when(r)}</td>
                      <td className={td}>{r.last_run ?? "never"}</td>
                      <td className={td}>{r.next_run ?? "–"}</td>
                      <td className={cn(td, state(r))}>{r.state}</td>
                    </tr>
                  ))}
              </tbody>
            ))}
          </table>
        </div>
      )}
    </div>
  );
}
