import { useEffect, useRef } from "react";
import { Button } from "@/components/ui/button";

/** A small dialog that names what an action hits: Enter confirms, Esc cancels. */
export function Confirm({ text, verb, onConfirm, onClose }: { text: string; verb: string; onConfirm: () => void; onClose: () => void }) {
  const ref = useRef<HTMLDialogElement>(null);
  const yes = useRef<HTMLButtonElement>(null);
  useEffect(() => {
    ref.current?.showModal();
    yes.current?.focus(); // showModal focuses Cancel, the first button: Enter must confirm
  }, []);
  return (
    <dialog
      ref={ref}
      onClose={onClose}
      aria-label={verb}
      className="m-auto w-[min(420px,calc(100vw-32px))] rounded-sm border border-line-strong bg-ground p-5 text-ink backdrop:bg-ink/20"
    >
      <form
        method="dialog"
        onSubmit={() => onConfirm()}
        className="flex flex-col gap-4"
      >
        <p className="m-0">{text}</p>
        <div className="flex justify-end gap-2">
          <Button type="button" variant="outline" size="sm" onClick={() => ref.current?.close()}>
            Cancel
          </Button>
          <Button ref={yes} type="submit" variant="danger" size="sm">
            {verb}
          </Button>
        </div>
      </form>
    </dialog>
  );
}
