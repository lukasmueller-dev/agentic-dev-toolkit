import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useState } from "react";

// The `vibe queue state` document: docs/queue-state.schema.json.
export type NeedKind = "line" | "failed" | "merge" | "conflict";
export type Need = { kind: NeedKind; id: string; text: string; options: string[] };
export type JobState = "staged" | "queued" | "running" | "gpu" | "done" | "blocked" | "failed" | "skipped" | "merged" | "closed";
export type Step = { name: string; state: "todo" | "running" | "done" | "failed"; text: string; dir: string | null };
export type Merge = { mode: "auto" | "manual"; blocks: string[]; order: number | null; conflicts: string[] };
export type Job = {
  id: string;
  repo: string;
  branch: string;
  state: JobState;
  title: string;
  context: string;
  pr: string | null;
  steps: Step[];
  group: string | null;
  kind: "chain" | null;
  started_at: number | null;
  ended_at: number | null;
  merged_at: number | null;
  merge: Merge;
  link: string | null;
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
export type State = {
  paused: boolean;
  limit: number | null;
  last_visit: number | null;
  machines: { name: string; busy: number }[];
  needs_you: Need[];
  groups: unknown[];
  jobs: Job[];
  recurring: Recurring[];
};
export type Settings = { commit: string; toolkit: string[]; servers: string[]; conf: string };

/** The POST routes of bin/vibe-web and their bodies. */
export type Bodies = {
  pause: object;
  resume: object;
  conf: { set: string };
  unlimit: object;
  restart: object;
  "update-toolkit": object;
  start: { id: string };
  merge: { pr: string };
  retry: { id: string; note?: string };
  choose: { id: string; line: string; option?: string };
  cancel: { id: string };
  stop: { id: string };
  archive: { id: string };
  run: { repo: string; job: string };
  "server-restart": { server: string };
  "server-remove": { server: string };
};

async function get<T>(url: string): Promise<T> {
  const answer = await fetch(url, { cache: "no-store" });
  if (!answer.ok) throw new Error(`${url}: HTTP ${answer.status}`);
  return answer.json() as Promise<T>;
}

// Relative URLs: the page is /queue/, the API /queue/api/.
export function useQueueState() {
  return useQuery({ queryKey: ["state"], queryFn: () => get<State>("api/state"), refetchInterval: 3000, refetchIntervalInBackground: true });
}

export function useSettings() {
  return useQuery({ queryKey: ["settings"], queryFn: () => get<Settings>("api/settings"), refetchInterval: 60000 });
}

/** The tailnet login when it is the queue's web_login; null: no buttons. */
export function useLogin() {
  const q = useQuery({ queryKey: ["whoami"], queryFn: () => get<{ login?: string }>("api/whoami"), retry: false, staleTime: Infinity });
  return q.data?.login ?? null;
}

/** A job file as text (bin/vibe-web FILES); null when absent. */
export function useJobFile(dir: string | null, name: string) {
  return useQuery({
    queryKey: ["file", dir, name],
    enabled: dir !== null,
    queryFn: async () => {
      const answer = await fetch(`api/job/${dir}/${name}`, { cache: "no-store" });
      return answer.ok ? answer.text() : null;
    },
  });
}

async function post(verb: string, body: object) {
  const answer = await fetch(`api/${verb}`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
  const out = (await answer.json().catch(() => ({}))) as { code?: number; out?: string; error?: string };
  if (!answer.ok) throw new Error(out.error ?? `HTTP ${answer.status}`);
  if (out.code) throw new Error(out.out?.trim() || `exit ${out.code}`);
  return out.out ?? "";
}

/** POST api/<verb>, once per body in order; a non-zero exit of its command throws its output. */
export function useAction() {
  const client = useQueryClient();
  return useMutation({
    mutationFn: async ({ verb, body }: { verb: keyof Bodies; body: object | object[] }) => {
      let out = "";
      for (const b of Array.isArray(body) ? body : [body]) out += await post(verb, b);
      return out;
    },
    onSettled: () => client.invalidateQueries(),
  });
}

/** The live log of a running job: one line per SSE event, at most 200. */
export function useLogStream(id: string | null) {
  const [lines, setLines] = useState<string[]>([]);
  useEffect(() => {
    setLines([]);
    if (!id) return;
    const source = new EventSource(`api/job/${id}/log/stream`);
    source.onopen = () => setLines([]); // a reconnect replays the last 30 lines
    source.onmessage = (e) => setLines((old) => [...old, JSON.parse(e.data) as string].slice(-200));
    source.addEventListener("end", () => source.close());
    return () => source.close();
  }, [id]);
  return lines;
}

/** POST api/seen now; keepalive: it still goes out while the tab closes. */
export function sendSeen() {
  return fetch("api/seen", { method: "POST", headers: { "Content-Type": "application/json" }, body: "{}", keepalive: true }).catch(() => undefined);
}
