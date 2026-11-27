import type { ReactNode } from 'react';
import { SectionMessages } from '@/components/client-messages';

/** Sends this section's client components only the messages they use (OPEN_DECISIONS #166). Access is checked by each page. */
export default function Layout({ children }: { children: ReactNode }) {
  return <SectionMessages section="schemes">{children}</SectionMessages>;
}
