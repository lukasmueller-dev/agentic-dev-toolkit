import type { ReactNode } from "react";
import { useSettings, type Login, type State } from "@/api";
import { cn, TitleRow } from "@/ui";

/** A key/value line: the NAME at the left, the muted TEXT beside it. With no TEXT, the NAME takes the full row. */
function Line({ name, text }: { name: ReactNode; text?: ReactNode }) {
  return (
    <div className="grid min-w-0 grid-cols-[140px_minmax(0,1fr)] gap-x-4 py-1.5 max-lg:min-h-11 max-lg:grid-cols-[104px_minmax(0,1fr)] max-lg:items-center">
      <span className={cn("font-semibold", !text && "col-span-2")}>{name}</span>
      {text && <span className="text-muted">{text}</span>}
    </div>
  );
}

/** A mono upper-case label over its lines. Settings draws a hairline between the groups. */
function Group({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section aria-label={title} className="flex flex-col gap-1 py-5 first:pt-0">
      <h2 className="m-0 py-1 section-label">{title}</h2>
      {children}
    </section>
  );
}

/** Returns the jobs' login as the method followed by each field the CLI reports, or "Unknown." when there is no login. */
function loginText(l: Login | null) {
  if (!l) return "Unknown.";
  const parts = [l.method === "token" ? "Token file" : "Stored login", !l.loggedIn && "not logged in", l.email, l.org, l.plan && `plan ${l.plan}`, l.expires && `expires ${l.expires.slice(0, 10)}`];
  return `${parts.filter(Boolean).join(" · ")}.`;
}

/** Read-only view of Queue, Toolkit and Session servers, with no box. A session changes them with `vibe queue conf` or `agentic-dev update`. With PHONE, the title is a TitleRow; on the desk it is a plain h1. */
export function Settings({ state, phone }: { state: State; phone: boolean }) {
  const settings = useSettings().data;
  const toolkit = settings?.commit
    ? `At ${settings.commit}${settings.toolkit.length ? `: ${settings.toolkit.join("; ")}` : ", up to date with origin"}.`
    : undefined;
  return (
    <div className="flex max-w-3xl flex-col gap-8 max-lg:gap-5">
      {phone ? <TitleRow title="Settings" /> : <h1 className="m-0 text-[26px] leading-8 font-semibold tracking-[-0.02em]">Settings</h1>}
      <div className="flex flex-col divide-y divide-line">
        <Group title="Queue">
          <Line name="Claude limit" text={state.limit ? `Usage limit or API error: no start before ${new Date(state.limit * 1000).toLocaleString()}.` : "None now."} />
          <Line name="Claude login" text={settings && loginText(settings.login ?? null)} />
          <Line name="Config" text={`Key=value lines in ${settings?.conf ?? "~/.config/vibe"}/queue.conf.`} />
        </Group>
        <Group title="Toolkit">
          <Line name="Version" text={toolkit} />
        </Group>
        <Group title="Session servers">
          {settings?.servers.map((s) => <Line key={s} name={<code className="font-mono">{s}</code>} />)}
          {settings && settings.servers.length === 0 && <p className="m-0 py-1.5 text-muted">No claude-rc@ unit file.</p>}
        </Group>
      </div>
    </div>
  );
}
