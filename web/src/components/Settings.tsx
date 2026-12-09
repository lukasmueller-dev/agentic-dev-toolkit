import type { ReactNode } from "react";
import { useSettings, type State } from "@/api";

function Line({ name, text }: { name: ReactNode; text?: ReactNode }) {
  return (
    <div className="flex min-w-0 flex-col border-t border-line py-3 first:border-t-0">
      <span className="font-semibold">{name}</span>
      {text && <span className="text-muted">{text}</span>}
    </div>
  );
}

function Group({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section aria-label={title} className="flex flex-col gap-1">
      <h2 className="m-0 font-mono text-label font-semibold text-muted uppercase">{title}</h2>
      <div className="flex flex-col">{children}</div>
    </section>
  );
}

/** Queue, Toolkit and Session servers, read-only: a session changes them (`vibe queue conf`, `vibe update-toolkit`). */
export function Settings({ state }: { state: State }) {
  const settings = useSettings().data;
  const toolkit = settings?.commit
    ? `At ${settings.commit}${settings.toolkit.length ? `: ${settings.toolkit.join("; ")}` : ", up to date with origin"}.`
    : undefined;
  return (
    <div className="flex max-w-3xl flex-col gap-10">
      <h1 className="m-0 text-2xl font-semibold">Settings</h1>
      <Group title="Queue">
        <Line name="Claude usage limit" text={state.limit ? `Reached: resets ${new Date(state.limit * 1000).toLocaleString()}.` : "None now."} />
        <Line name="Config" text={`Key=value lines in ${settings?.conf ?? "~/.config/vibe"}/queue.conf.`} />
      </Group>
      <Group title="Toolkit">
        <Line name="Version" text={toolkit} />
      </Group>
      <Group title="Session servers">
        {settings?.servers.map((s) => <Line key={s} name={<code className="font-mono">{s}</code>} />)}
        {settings && settings.servers.length === 0 && <p className="m-0 py-3 text-muted">No claude-rc@ unit file.</p>}
      </Group>
    </div>
  );
}
