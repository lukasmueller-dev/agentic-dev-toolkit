import type { ReactNode } from "react";

/** The first row of a phone tab screen, 44 px high: a 22 px semibold TITLE at the left, the CHIPS at the right. */
export function TitleRow({ title, chips }: { title: ReactNode; chips?: ReactNode }) {
  return (
    <div className="flex min-h-11 flex-none items-center gap-3">
      <h1 className="m-0 min-w-0 flex-1 truncate text-[22px] leading-7 font-semibold tracking-[-0.02em]">{title}</h1>
      {chips && <div className="flex flex-none items-center gap-2">{chips}</div>}
    </div>
  );
}
