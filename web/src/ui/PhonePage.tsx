import type { ReactNode } from "react";

/** A phone screen: one column with 20 px sides inside the safe areas at the top, left and right, then the TAB BAR. */
export function PhonePage({ tabBar, children }: { tabBar: ReactNode; children: ReactNode }) {
  return (
    <div className="box-border flex min-h-dvh flex-col pt-[env(safe-area-inset-top)] pr-[calc(20px+env(safe-area-inset-right))] pl-[calc(20px+env(safe-area-inset-left))]">
      {children}
      {tabBar}
    </div>
  );
}
