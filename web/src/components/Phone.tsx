import { useEffect, useRef, useState, type ReactNode } from "react";
import type { State } from "@/api";
import type { Filter } from "@/lib/view";
import { JobView } from "@/components/JobView";
import { JobList } from "@/components/JobList";

/** The phone's Home: the list screen, or one job's screen on its own history entry; back closes the job screen. TOP: the list screen's title row and counts. */
export function Phone({ state, top, updated, filter, onFilter }: { state: State; top: ReactNode; updated: number; filter: Filter; onFilter: (f: Filter) => void }) {
  // The open job follows the history entry. Back, forward and a reload open or close it.
  const [open, setOpen] = useState<string | null>(() => history.state?.job ?? null);
  const job = state.jobs.find((j) => j.id === open);
  const last = useRef<string | null>(null);
  const live = useRef(false);
  useEffect(() => {
    live.current = true;
    const on = () => setOpen(history.state?.job ?? null);
    addEventListener("popstate", on);
    return () => {
      live.current = false;
      removeEventListener("popstate", on);
      // When the page gets wide with a job open, drop its entry. The timeout skips StrictMode's remount.
      setTimeout(() => {
        if (!live.current && history.state?.job) history.back();
      });
    };
  }, []);
  useEffect(() => {
    if (open && !job && history.state?.job === open) history.back(); // Drop the entry of a job that left the state.
  }, [open, job]);
  const id = job?.id;
  useEffect(() => {
    if (id) {
      if (history.state?.job !== id) history.pushState({ job: id }, "");
      last.current = id;
      scrollTo(0, 0);
      document.querySelector<HTMLElement>("main h1")?.focus();
    } else if (last.current) {
      document.querySelector<HTMLElement>(`[data-job="${CSS.escape(last.current)}"]`)?.focus(); // the focus goes back to the row that opened the job
      last.current = null;
    }
  }, [id]);
  return (
    <>
      <div hidden={!!job} className="flex flex-1 flex-col gap-4">
        {top}
        <JobList phone state={state} current={id} onPick={setOpen} filter={filter} onFilter={onFilter} updated={updated} />
      </div>
      {job && (
        <main>
          <JobView key={job.id} job={job} state={state} now={Date.now() / 1000} onOpen={setOpen} phone />
        </main>
      )}
    </>
  );
}
