import type { ReactNode } from 'react';
import { SectionMessages } from '@/components/client-messages';

/** The change-password form is a client component: send it the users.change messages (OPEN_DECISIONS #166). */
export default function Layout({ children }: { children: ReactNode }) {
  return <SectionMessages section="password">{children}</SectionMessages>;
}
