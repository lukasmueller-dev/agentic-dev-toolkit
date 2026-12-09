import { useState, type ReactNode } from "react";
import { useSettings, type State } from "@/api";
import { Action } from "@/components/Action";

function Line({ name, text, children }: { name: ReactNode; text?: ReactNode; children?: ReactNode }) {
  return (
    <div className="flex flex-wrap items-start justify-between gap-4 border-t border-line py-3 first:border-t-0">
      <div className="flex min-w-0 flex-col">
        <span className="font-semibold">{name}</span>
        {text && <span className="text-muted">{text}</span>}
      </div>
      <div className="flex flex-wrap items-start gap-2">{children}</div>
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

/** Queue, Toolkit, Rescue and Session servers. */
export function Settings({ state, login }: { state: State; login: string | null }) {
  const settings = useSettings().data;
  const [set, setSet] = useState("");
  const on = login !== null;
  const toolkit = settings?.commit
    ? `At ${settings.commit}${settings.toolkit.length ? `: ${settings.toolkit.join("; ")}` : ", up to date with origin"}.`
    : undefined;
  return (
    <div className="flex max-w-3xl flex-col gap-10">
      <h1 className="m-0 text-2xl font-semibold">Settings</h1>
      <Group title="Queue">
        <Line name="Claude usage limit" text={state.limit ? `Reached: resets ${new Date(state.limit * 1000).toLocaleString()}.` : "None now."}>
          {on && state.limit && (
            <Action verb="unlimit" body={{}}>
              Clear
            </Action>
          )}
        </Line>
        <Line name="Other setting" text={`A key=value line in ${settings?.conf ?? "~/.config/vibe"}/queue.conf.`}>
          {on && (
            <>
              <input
                aria-label="Setting"
                placeholder="key=value"
                value={set}
                onChange={(e) => setSet(e.target.value)}
                className="h-8 rounded-sm border border-line-strong bg-white px-2 font-mono text-[13px] text-ink"
              />
              <Action verb="conf" body={{ set }} onDone={() => setSet("")}>
                Set
              </Action>
            </>
          )}
        </Line>
      </Group>
      <Group title="Toolkit">
        <Line name="Update" text={`${toolkit ? `${toolkit} ` : ""}Pull main, install, doctor; restart what changed.`}>
          {on && (
            <Action verb="update-toolkit" body={{}}>
              Update toolkit
            </Action>
          )}
        </Line>
      </Group>
      <Group title="Rescue">
        <Line name="Queue runner" text="The vibe-queue service.">
          {on && (
            <Action verb="restart" body={{}} variant="danger" confirm="Restart the queue runner (vibe-queue)? Running jobs keep running.">
              Restart queue runner
            </Action>
          )}
        </Line>
      </Group>
      <Group title="Session servers">
        {settings?.servers.map((s) => (
          <Line key={s} name={<code className="font-mono">{s}</code>}>
            {on && (
              <>
                <Action verb="server-restart" body={{ server: s }}>
                  Restart
                </Action>
                <Action verb="server-remove" body={{ server: s }} variant="danger" confirm={`Remove the session server claude-rc@${s}?`}>
                  Remove
                </Action>
              </>
            )}
          </Line>
        ))}
        {settings && settings.servers.length === 0 && <p className="m-0 py-3 text-muted">No claude-rc@ unit file.</p>}
      </Group>
    </div>
  );
}
