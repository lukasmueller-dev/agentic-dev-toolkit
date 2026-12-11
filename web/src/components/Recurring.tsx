import type { Recurring as Row } from "@/api";
import { repoName } from "@/lib/view";

const when = (r: Row) => (r.schedule ? `${r.schedule}${r.day ? ` · ${r.day}` : ""}` : "–");
const th = "px-4 py-2 text-left font-mono text-label font-semibold text-muted uppercase";
const td = "border-t border-line px-4 py-2 align-top";
const CARD = "rounded-[10px] border border-line bg-white shadow-card";

/** The recurring jobs of each opted-in repo: schedule, last and next run, state; a phone: a list per repo. */
export function Recurring({ rows, phone }: { rows: Row[]; phone: boolean }) {
  const repos = [...new Set(rows.map((r) => r.repo))];
  if (phone) {
    return (
      <div className="flex flex-col gap-5">
        <h1 className="m-0 pt-4 text-[32px] leading-[38px] font-semibold">Recurring</h1>
        {repos.length === 0 && <p className="m-0 text-[17px] text-muted">No repo has a .vibe-jobs/ file.</p>}
        {repos.map((repo) => (
          <section key={repo} aria-label={repoName(repo)} className="flex flex-col gap-2">
            <h2 className="m-0 font-mono text-label font-semibold text-muted uppercase" title={repo}>
              {repoName(repo)}
            </h2>
            <div className={CARD}>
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
                      <span className={r.state === "invalid" ? "text-danger" : "text-muted"}>{r.state}</span>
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
    <div className="flex flex-col gap-8">
      <h1 className="m-0 text-2xl font-semibold">Recurring jobs</h1>
      {repos.length === 0 && <p className="m-0 text-muted">No repo has a .vibe-jobs/ file.</p>}
      {repos.map((repo) => (
        <section key={repo} aria-label={repoName(repo)} className="flex flex-col gap-2">
          <h2 className="m-0 font-mono text-[13px] font-semibold" title={repo}>
            {repoName(repo)}
          </h2>
          <div className={`${CARD} overflow-x-auto`}>
            <table className="w-full border-collapse">
              <thead>
                <tr>
                  <th className={th}>Job</th>
                  <th className={th}>Schedule</th>
                  <th className={th}>Last run</th>
                  <th className={th}>Next run</th>
                  <th className={th}>State</th>
                </tr>
              </thead>
              <tbody>
                {rows
                  .filter((r) => r.repo === repo)
                  .map((r) => (
                    <tr key={r.job}>
                      <td className={td}>{r.job}</td>
                      <td className={td}>{when(r)}</td>
                      <td className={td}>{r.last_run ?? "never"}</td>
                      <td className={td}>{r.next_run ?? "–"}</td>
                      <td className={r.state === "invalid" ? `${td} text-danger` : td}>{r.state}</td>
                    </tr>
                  ))}
              </tbody>
            </table>
          </div>
        </section>
      ))}
    </div>
  );
}
