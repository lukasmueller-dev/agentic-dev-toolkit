import { useEffect, useState } from "react";

// The `max-lg:` classes use the same breakpoint, below 1024 px. Change both together.
const PHONE = "(max-width: 1023px)";

/** True when the viewport is 1023 px wide or less, which is the phone layout. */
export function usePhone() {
  const [phone, setPhone] = useState(() => matchMedia(PHONE).matches);
  useEffect(() => {
    const m = matchMedia(PHONE);
    const on = () => setPhone(m.matches);
    m.addEventListener("change", on);
    return () => m.removeEventListener("change", on);
  }, []);
  return phone;
}
