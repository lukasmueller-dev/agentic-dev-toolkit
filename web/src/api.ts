import { useQuery } from "@tanstack/react-query";
import { useEffect, useState } from "react";

// The `vibe queue state` document: docs/queue-state.schema.json. The page only reads: bin/vibe-web has no write route.
export type NeedKind = "line" | "failed" | "merge" | "conflict";
export type Need = { kind: NeedKind; id: string; text: string; options: string[] };
/** A needs-you line without options: no answer, no merge block. */
export type Note = { id: string; text: string };
export type JobState = "staged" | "queued" | "running" | "done" | "blocked" | "failed" | "skipped" | "merged" | "closed";
export type Step = { name: string; state: "todo" | "running" | "done" | "failed"; text: string; dir: string | null; cmd: string; role: "fix" | "check" | null };
export type Source = { kind: "fix" | "repair" | "retry" | "report" | "recurring"; ref: string };
export type Merge = { mode: "auto" | "manual"; blocks: string[]; order: number | null; conflicts: string[] };
export type Job = {
  id: string;
  repo: string;
  branch: string;
  state: JobState;
  title: string;
  context: string;
  source: Source | null;
  pr: string | null;
  steps: Step[];
  group: string | null;
  kind: "chain" | null;
  started_at: number | null;
  ended_at: number | null;
  merged_at: number | null;
  archived: boolean;
  merge: Merge;
  wait: string | null;
  waits_for: "slot" | "merge" | null;
};
export type Recurring = {
  repo: string;
  job: string;
  schedule: string | null;
  day: string | null;
  output: string;
  last_run: string | null;
  next_run: string | null;
  state: "due" | "not due" | "queued" | "invalid";
};
export type Babysit = { url: string; state: "busy" | "idle" | "gone" | "unknown" };
export type State = {
  paused: boolean;
  limit: number | null;
  machines: { name: string; busy: number }[];
  needs_you: Need[];
  notes: Note[];
  groups: unknown[];
  jobs: Job[];
  recurring: Recurring[];
  babysit: Babysit | null;
};
/** The jobs' Claude login (claude/vibe-login.sh); a field the CLI does not report is null. */
export type Login = { loggedIn: boolean; method: "token" | "login"; email: string | null; org: string | null; plan: string | null; expires: string | null };
export type Settings = { commit: string; toolkit: string[]; servers: string[]; conf: string; login?: Login | null };

async function get<T>(url: string): Promise<T> {
  const answer = await fetch(url, { cache: "no-store" });
  if (!answer.ok) throw new Error(`${url}: HTTP ${answer.status}`);
  return answer.json() as Promise<T>;
}

// Relative URLs: the page is /dev/, the API /dev/api/.
export function useQueueState() {
  return useQuery({ queryKey: ["state"], queryFn: () => get<State>("api/state"), refetchInterval: 3000 });
}

export function useSettings() {
  return useQuery({ queryKey: ["settings"], queryFn: () => get<Settings>("api/settings"), refetchInterval: 60000 });
}

/** A job file as text (bin/vibe-web FILES); null when absent. */
export function useJobFile(dir: string | null, name: string, live = false) {
  return useQuery({
    queryKey: ["file", dir, name],
    enabled: dir !== null,
    refetchInterval: live ? 3000 : false,
    queryFn: async () => {
      const answer = await fetch(`api/job/${dir}/${name}`, { cache: "no-store" });
      return answer.ok ? answer.text() : null;
    },
  });
}

/** The live log of a running job: one line per SSE event, at most 200. */
export function useLogStream(id: string | null) {
  const [lines, setLines] = useState<string[]>([]);
  useEffect(() => {
    setLines([]);
    if (!id) return;
    let source: EventSource;
    let retry: ReturnType<typeof setTimeout> | undefined;
    const open = () => {
      source = new EventSource(`api/job/${id}/log/stream`);
      source.onopen = () => setLines([]); // a reconnect replays the last 30 lines
      source.onmessage = (e) => setLines((old) => [...old, JSON.parse(e.data) as string].slice(-200));
      source.addEventListener("end", () => source.close());
      // A 404 (a new review dir has no log yet) closes the source for good: open it again.
      source.onerror = () => {
        if (source.readyState === EventSource.CLOSED) retry = setTimeout(open, 3000);
      };
    };
    open();
    return () => {
      clearTimeout(retry);
      source.close();
    };
  }, [id]);
  return lines;
}
