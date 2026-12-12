import type { ReactNode } from "react";
import type { State } from "@/api";
import { Summary } from "@/components/Summary";
import { badgeWord, deskRepos, filterCount, MARK, rowLine, type Filter } from "@/lib/view";
import { Mark, Row, RowGroup, Segments, Sidebar } from "@/ui";

const FILTERS: [Filter, string, string][] = [
  ["running", "Running", "No job runs."],
  ["open", "Open", "No open job."],
  ["archived", "Archived", "No archived job."],
];

/** The job list shows the filters Running, Open and Archived, a group per repo with its job rows, and the update time. On a phone it is the list screen, with the TOP row and the summary band. HOVER is the job under the pointer or focus. The list greys the row of the job that HOVER names. */
export function JobList(props: {
  state: State;
  current: string | undefined;
  onPick: (id: string) => void;
  filter: Filter;
  onFilter: (f: Filter) => void;
  top?: ReactNode;
  updated: number;
  phone?: boolean;
  hover?: string | null;
  onHover?: (id: string | null) => void;
}) {
  const { state, current, onPick, filter, phone = false } = props;
  const at = new Date(props.updated);
  const now = Date.now() / 1000;
  const repos = deskRepos(state, filter);
  const next = (words: string) => filter !== "archived" && words !== "none"; // show Next merge only if it names a PR, and not under Archived
  return (
    <Sidebar
      ariaLabel="Jobs by repo"
      label="Jobs"
      full={phone}
      head={
        phone && (
          <>
            {props.top}
            <Summary state={state} now={now} />
          </>
        )
      }
      filter={<Segments label="Filter" items={FILTERS.map(([key, label]) => ({ key, label, count: filterCount(state, key) }))} value={filter} onChange={props.onFilter} />}
      footer={`Read-only · updated ${String(at.getHours()).padStart(2, "0")}:${String(at.getMinutes()).padStart(2, "0")}`}
    >
      {repos.length === 0 && <p className="m-0 px-2 text-[13px] text-muted">{state.jobs.length ? FILTERS.find(([k]) => k === filter)![2] : "No job yet."}</p>}
      {repos.map((g) => (
        <RowGroup key={g.repo} label={g.name} title={g.repo} count={g.rows.length} note={next(g.next) && `Next merge: ${g.next}`}>
          {g.rows.map((r) => (
            <Row
              key={r.job.id}
              data-job={r.job.id}
              current={r.job.id === current}
              hover={r.job.id === props.hover}
              onClick={() => onPick(r.job.id)}
              onPointerEnter={() => props.onHover?.(r.job.id)}
              onPointerLeave={() => props.onHover?.(null)}
              onFocus={() => props.onHover?.(r.job.id)}
              onBlur={() => props.onHover?.(null)}
              mark={<Mark kind={MARK[r.badge]} label={badgeWord(r.badge)} />}
              title={r.job.title}
              word={r.word}
              sub={rowLine(state, r.job, now)}
            />
          ))}
        </RowGroup>
      ))}
    </Sidebar>
  );
}
