import { appendFileSync, existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

/**
 * LOCAL ONLY mail outbox: messages that a real provider would send (invitation links, password-reset links) are
 * appended to `<dataDir>/mail-outbox.jsonl` and logged to the dev console. Nothing leaves the machine.
 */
export interface OutboxMessage {
  at: string;
  to: string;
  kind: 'invitation' | 'password_reset';
  subject: string;
  link: string;
}

export function outboxFile(dataDir: string): string {
  return join(dataDir, 'mail-outbox.jsonl');
}

export function sendLocalMail(dataDir: string, message: Omit<OutboxMessage, 'at'>): void {
  const entry: OutboxMessage = { at: new Date().toISOString(), ...message };
  appendFileSync(outboxFile(dataDir), `${JSON.stringify(entry)}\n`);
  console.info(`[local-mail] ${entry.kind} to ${entry.to}: ${entry.link}`);
}

export function readOutbox(dataDir: string): OutboxMessage[] {
  const file = outboxFile(dataDir);
  if (!existsSync(file)) return [];
  return readFileSync(file, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l) as OutboxMessage);
}
