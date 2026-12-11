import type { ReactNode } from "react";

/** The 56 px header bar: a BRAND cell as wide as the Sidebar, the TABS, a MIDDLE part and the ACTIONS. INSET: the distance from the Sidebar's edge to the first tab's text, a CSS length. The brand cell shrinks to its text, so the bar fits a narrow screen. */
export function Bar({ brand, tabs, middle, actions, inset = "12px" }: { brand: ReactNode; tabs?: ReactNode; middle?: ReactNode; actions?: ReactNode; inset?: string }) {
  return (
    <header className="box-border flex h-14 flex-none items-center border-b border-line bg-ground pr-4 whitespace-nowrap">
      {/* 280 px is the Sidebar; 12 px is a tab's padding. */}
      <div className="box-border pl-5" style={{ width: `calc(280px + ${inset} - 12px)` }}>
        {brand}
      </div>
      {tabs}
      <div className="flex flex-1 items-center">{middle}</div>
      {actions && (
        <>
          <span aria-hidden="true" className="mr-4 ml-5 h-5 w-px flex-none bg-line" />
          <div className="flex flex-none items-center gap-2">{actions}</div>
        </>
      )}
    </header>
  );
}
