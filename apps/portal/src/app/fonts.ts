import { Anek_Telugu, Inter } from 'next/font/google';

// Self-hosted at build time by next/font (no runtime calls to Google; DESIGN_DIRECTION §4.1).
export const inter = Inter({ subsets: ['latin'], variable: '--font-inter', display: 'swap' });
export const anekTelugu = Anek_Telugu({ subsets: ['telugu', 'latin'], variable: '--font-anek-telugu', display: 'swap' });
