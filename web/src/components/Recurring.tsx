import type { Recurring as Row } from "@/api";
import { repoName } from "@/lib/view";
import { cn } from "@/ui";

const when = (r: Row) => (r.schedule ? `${r.schedule}${r.day ? ` · ${r.day}` : ""}` : "–");
const LABEL = "font-mono text-label font-semibold text-muted uppercase";
const H1 = "m-0 text-[26px] leading-8 font-semibold tracking-[-0.02em] max-lg:text-[22px] max-lg:leading-7";
const td = "border-t border-line px-4 py-2 align-top";
// An invalid row is ink and semibold. It has no state colour.
const state = (r: Row) => (r.state === "invalid" ? "font-semibold text-ink" : "text-muted");

/** The recurring jobs of each opted-in repo: schedule, last and next run, state. The desk: one table, a group row per repo. A phone: a list per repo. */
export function Recurring({ rows, phone }: { rows: Row[]; phone: boolean }) {
  const repos = [...new Set(rows.map((r) => r.repo))];
  const empty = repos.length === 0 && <p className="m-0 text-muted">No repo has a .vibe-jobs/ file.</p>;
  if (phone) {
    return (
      <div className="flex flex-col gap-5">
        <h1 className={H1}>Recurring</h1>
        {empty}
        {repos.map((repo) => (
          <section key={repo} aria-label={repoName(repo)} className="flex flex-col gap-2">
            <h2 className={cn("m-0", LABEL)} title={repo}>
              {repoName(repo)}
            </h2>
            <div className="rounded-sm border border-line bg-white">
              {rows
                .filter((r) => r.repo === repo)
                .map((r) => (
                  <div key={r.job} className="flex min-h-[62px] items-center gap-4 border-t border-line px-3.5 py-2.5 first:border-t-0">
                    <span className="flex min-w-0 flex-1 flex-col">
                      <span className="truncate text-[17px] leading-6">{r.job}</span>
                      <span className="truncate text-[15px] leading-[21px] text-muted">{when(r)}</span>
                    </span>
                    <span className="flex flex-none flex-col items-end text-[15px] leading-[21px]">
                      <span>{r.next_run ?? "–"}</span>
                      <span className={state(r)}>{r.state}</span>
                    </span>
                  </div>
                ))}
            </div>
          </section>
        ))}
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
