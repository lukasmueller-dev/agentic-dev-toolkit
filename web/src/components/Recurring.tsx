import type { Recurring as Row } from "@/api";
import { repoName } from "@/lib/view";

const th = "py-2 pr-6 text-left font-mono text-label font-semibold text-muted uppercase";
const td = "border-t border-line py-2 pr-6 align-top";

/** The recurring jobs of each opted-in repo: schedule, last and next run, state. */
export function Recurring({ rows }: { rows: Row[] }) {
  const repos = [...new Set(rows.map((r) => r.repo))];
  return (
    <div className="flex flex-col gap-8">
      <h1 className="m-0 text-2xl font-semibold">Recurring jobs</h1>
      {repos.length === 0 && <p className="m-0 text-muted">No repo has a .vibe-jobs/ file.</p>}
      {repos.map((repo) => (
        <section key={repo} aria-label={repoName(repo)} className="flex flex-col gap-2 overflow-x-auto">
          <h2 className="m-0 font-mono text-[13px] font-semibold" title={repo}>
            {repoName(repo)}
          </h2>
          <table className="border-collapse">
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
                    <td className={td}>{r.schedule ? `${r.schedule}${r.day ? ` · ${r.day}` : ""}` : "–"}</td>
                    <td className={td}>{r.last_run ?? "never"}</td>
                    <td className={td}>{r.next_run ?? "–"}</td>
                    <td className={r.state === "invalid" ? `${td} text-danger` : td}>{r.state}</td>
                  </tr>
                ))}
            </tbody>
          </table>
        </section>
      ))}
    </div>
  );
}
