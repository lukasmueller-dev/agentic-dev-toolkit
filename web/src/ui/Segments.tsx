import type { ReactNode } from "react";
import { cn } from "./cn";

/** A segmented control: a 1 px line track with 2 px padding. The pressed item is bg-hover and semibold. One item is always pressed. */
export function Segments<K extends string>({ label, items, value, onChange }: { label: string; items: { key: K; label: ReactNode; count?: ReactNode }[]; value: K; onChange: (key: K) => void }) {
  return (
    <div role="group" aria-label={label} className="box-border flex gap-0.5 rounded-sm border border-line p-0.5">
      {items.map((s) => (
        <button
          key={s.key}
          type="button"
          aria-pressed={s.key === value}
          onClick={() => onChange(s.key)}
          className={cn(
            "flex h-7 min-w-0 flex-1 cursor-pointer items-center justify-center gap-1.5 rounded-sm border-0 px-2 text-[13px] max-lg:h-11",
            s.key === value ? "bg-hover font-semibold text-ink" : "bg-transparent text-muted hover:text-ink",
          )}
        >
          {s.label}
          {s.count !== undefined && <span className="text-[12px] font-normal text-muted tabular-nums">{s.count}</span>}
        </button>
      ))}
    </div>
  );
}
