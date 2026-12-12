import { useState, type ComponentProps, type ReactNode } from "react";
import { cn } from "./cn";

type RowProps = { mark: ReactNode; title: ReactNode; word?: ReactNode; sub?: ReactNode; current?: boolean; hover?: boolean; onClick?: () => void; children?: ReactNode } & Omit<ComponentProps<"button">, "title" | "onClick" | "children">;

/** A two-line list row: mark, title and state word, then a small second line. The current row is grey. HOVER gives the row the same grey as a pointer on it. A click on the current row folds and unfolds its children if it has any, and otherwise calls ONCLICK. A click on another row calls ONCLICK. */
export function Row({ mark, title, word, sub, current = false, hover = false, onClick, children, ...props }: RowProps) {
  const [open, setOpen] = useState(true);
  const fold = current && children != null && children !== false;
  return (
    <>
      <button
        type="button"
        {...props}
        aria-current={current ? "page" : undefined}
        aria-expanded={fold ? open : undefined}
        onClick={() => (fold ? setOpen(!open) : onClick?.())}
        className={cn(
          "box-border grid w-full cursor-pointer grid-cols-[14px_minmax(0,1fr)_auto] items-center gap-x-2.5 rounded-sm border-0 px-2 py-[7px] text-left text-ink max-lg:min-h-11",
          current || hover ? "bg-hover" : "bg-transparent hover:bg-hover",
        )}
      >
        <span className="grid place-items-center">{mark}</span>
        <span className={cn("truncate leading-5", current && "font-semibold")}>{title}</span>
        <span className="text-[12px] text-muted">{word}</span>
        {sub && <span className="col-start-2 col-end-4 truncate text-[12px] leading-[18px] text-muted tabular-nums">{sub}</span>}
      </button>
      {open && children != null && children !== false && <div className="flex flex-col gap-0.5 pl-6">{children}</div>}
    </>
  );
}

/** A group label, mono upper case with COUNT at the right, then a NOTE line and the rows. A click on the label folds the rows. */
export function RowGroup({ label, title, count, note, children }: { label: string; title?: string; count?: ReactNode; note?: ReactNode; children: ReactNode }) {
  const [open, setOpen] = useState(true);
  return (
    <section aria-label={label} className="flex flex-col gap-0.5">
      <button
        type="button"
        title={title}
        aria-expanded={open}
        onClick={() => setOpen(!open)}
        className="flex h-7 cursor-pointer items-center justify-between gap-2 rounded-sm border-0 bg-transparent px-2 font-mono text-label font-semibold text-muted uppercase hover:text-ink max-lg:min-h-11"
      >
        <span className="truncate">{label}</span>
        {count !== undefined && <span className="tabular-nums">{count}</span>}
      </button>
      {note && <span className="px-2 pb-1 text-[12px] leading-[18px] text-muted">{note}</span>}
      {open && children}
    </section>
  );
}
