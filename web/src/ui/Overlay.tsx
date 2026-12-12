import { useEffect, useRef, type ReactNode, type RefObject } from "react";
import { Icon } from "./Icon";

// Ink with alpha: a ring, then the drop shadow. Only this window and the open graph box have a shadow.
const SHADOW = "lg:shadow-[0_0_0_1px_color-mix(in_srgb,var(--color-ink)_8%,transparent),0_24px_64px_-12px_color-mix(in_srgb,var(--color-ink)_35%,transparent)]";

/** A modal window: the TITLE, a muted SUB line, the Esc × button (only × on a phone), then the sections, which scroll. On a phone it fills the screen. It renders CHILDREN only while open. Esc, the button and a click on the backdrop close it. The focus goes back to OPENER, else to where it was before the window opened. */
export function Overlay(props: { open: boolean; onClose: () => void; title: string; sub?: ReactNode; opener?: RefObject<HTMLElement | null>; children: ReactNode }) {
  const { open, onClose, title, sub, opener, children } = props;
  const dialog = useRef<HTMLDialogElement>(null);
  const back = useRef<HTMLElement | null>(null); // the focus before the window opened; trap: Safari does not focus a clicked button, so pass OPENER
  const down = useRef<EventTarget | null>(null); // where the last press started
  useEffect(() => {
    const d = dialog.current!;
    if (open && !d.open) {
      back.current = document.activeElement as HTMLElement | null;
      d.showModal();
    }
    if (!open && d.open) d.close();
  }, [open]);
  return (
    <dialog
      ref={dialog}
      aria-label={title}
      onClose={() => {
        onClose();
        (opener?.current ?? back.current)?.focus();
      }}
      // The content fills the dialog, so a click that targets the dialog is on the backdrop.
      // A drag from the content to the backdrop also targets the dialog, so close only if the press started there too.
      onPointerDown={(e) => (down.current = e.target)}
      onClick={(e) => e.target === e.currentTarget && down.current === e.currentTarget && e.currentTarget.close()}
      className={`m-auto flex-col overflow-hidden rounded-sm border-0 bg-white p-0 text-[14px] leading-[22px] text-ink backdrop:bg-ink/32 open:flex lg:mt-[72px] lg:mb-auto lg:max-h-[calc(100dvh-144px)] lg:w-[760px] lg:max-w-[calc(100%-48px)] max-lg:size-full max-lg:max-h-none max-lg:max-w-none max-lg:rounded-none ${SHADOW}`}
    >
      <header className="flex flex-none items-center gap-2.5 border-b border-line py-3 pr-3 pl-5 max-lg:pl-[18px]">
        <h2 className="m-0 flex-none text-[15px] leading-6 font-semibold">{title}</h2>
        {sub && <span className="min-w-0 truncate text-muted">{sub}</span>}
        <button
          type="button"
          aria-label="Close"
          onClick={() => dialog.current!.close()}
          className="ml-auto flex h-7 flex-none cursor-pointer items-center justify-center gap-1.5 rounded-sm border border-line-strong bg-ground px-2 font-mono text-[11px] font-semibold text-muted hover:border-edge max-lg:min-h-11 max-lg:min-w-11"
        >
          <span className="max-lg:hidden">Esc</span>
          <Icon name="x" size={12} className="max-lg:size-4" />
        </button>
      </header>
      {open && <div className="flex min-h-0 flex-1 flex-col gap-6 overflow-y-auto px-5 pt-5 pb-6 max-lg:px-[18px]">{children}</div>}
    </dialog>
  );
}

/** A section of the window: a mono upper-case label over the body. */
export function OverlaySection({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section aria-label={title} className="flex flex-col gap-2.5">
      <h3 className="m-0 font-mono text-label font-semibold text-muted uppercase">{title}</h3>
      {children}
    </section>
  );
}
