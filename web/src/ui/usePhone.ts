import { useEffect, useState } from "react";

// The kit's max-lg: sizes apply at the same width.
const PHONE = "(max-width: 1023px)";

/** True while the page is one column (a phone): up to 1023 px. */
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
