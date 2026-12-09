import { useState, type ReactNode } from "react";
import { useAction, type Bodies } from "@/api";
import { Confirm } from "@/components/Confirm";
import { Button } from "@/components/ui/button";

type Props<V extends keyof Bodies> = {
  verb: V;
  body: Bodies[V] | Bodies[V][];
  children: ReactNode;
  /** The dialog text: only Drop, Restart queue runner and Remove ask first. */
  confirm?: string;
  variant?: "default" | "outline" | "danger" | "ghost";
  onDone?: () => void;
};

/** One button, one POST api/<verb>; a failure shows the command's output below it. */
export function Action<V extends keyof Bodies>({ verb, body, children, confirm, variant = "outline", onDone }: Props<V>) {
  const action = useAction();
  const [asking, setAsking] = useState(false);
  const run = () => action.mutate({ verb, body }, { onSuccess: () => onDone?.() });
  return (
    <span className="inline-flex flex-col gap-1">
      <Button variant={variant} size="sm" disabled={action.isPending} onClick={() => (confirm ? setAsking(true) : run())}>
        {children}
      </Button>
      {asking && confirm && (
        <Confirm text={confirm} verb={String(children)} onConfirm={run} onClose={() => setAsking(false)} />
      )}
      {action.error && (
        <span role="alert" className="max-w-80 font-mono text-xs whitespace-pre-wrap text-danger">
          {action.error.message}
        </span>
      )}
    </span>
  );
}
