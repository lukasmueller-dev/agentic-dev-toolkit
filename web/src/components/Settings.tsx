import type { ReactNode } from "react";
import { useSettings, type State } from "@/api";

function Line({ name, text }: { name: ReactNode; text?: ReactNode }) {
  return (
    <div className="flex min-w-0 flex-col border-t border-line py-3 first:border-t-0 max-lg:min-h-11 max-lg:px-3.5">
      <span className="font-semibold max-lg:text-[17px] max-lg:leading-6">{name}</span>
      {text && <span className="text-muted max-lg:text-[15px] max-lg:leading-[21px]">{text}</span>}
    </div>
  );
}

function Group({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section aria-label={title} className="flex flex-col gap-1 max-lg:gap-2">
      <h2 className="m-0 font-mono text-label font-semibold text-muted uppercase">{title}</h2>
      <div className="flex flex-col max-lg:rounded-sm max-lg:border max-lg:border-line max-lg:bg-white">{children}</div>
    </section>
  );
}

/** Read-only view of Queue, Toolkit and Session servers. A session changes them with `vibe queue conf` or `agentic-dev update`. */
export function Settings({ state }: { state: State }) {
  const settings = useSettings().data;
  const toolkit = settings?.commit
    ? `At ${settings.commit}${settings.toolkit.length ? `: ${settings.toolkit.join("; ")}` : ", up to date with origin"}.`
    : undefined;
  return (
    <div className="flex max-w-3xl flex-col gap-10 max-lg:gap-5">
      <h1 className="m-0 text-2xl font-semibold max-lg:pt-4 max-lg:text-[32px] max-lg:leading-[38px]">Settings</h1>
      <Group title="Queue">
        <Line name="Claude limit" text={state.limit ? `Usage limit or API error: no start before ${new Date(state.limit * 1000).toLocaleString()}.` : "None now."} />
        <Line name="Config" text={`Key=value lines in ${settings?.conf ?? "~/.config/vibe"}/queue.conf.`} />
      </Group>
      <Group title="Toolkit">
        <Line name="Version" text={toolkit} />
      </Group>
      <Group title="Session servers">
        {settings?.servers.map((s) => <Line key={s} name={<code className="font-mono">{s}</code>} />)}
        {settings && settings.servers.length === 0 && <p className="m-0 py-3 text-muted max-lg:px-3.5">No claude-rc@ unit file.</p>}
      </Group>
    </div>
  );
}
