import { passwordSchema } from './policy';

/**
 * Temporary passwords issued by an administrator (Add user, Reset password; SECURITY_DESIGN §3, OPEN_DECISIONS #190).
 * 16 characters drawn uniformly (rejection sampling over WebCrypto, never Math.random) from 53 unambiguous letters and
 * digits (no 0/O, 1/l/I, 5/S, 2/Z), shown in four groups of four: about 91 bits of entropy. Every password also meets
 * the account policy (lower case, capital, digit), so Supabase Auth and the local stand-in accept it.
 *
 * The value is returned once to the administrator's screen and sent once to the identity provider. It is never stored
 * in our database, never written to a log and never put in a URL.
 */
export const TEMP_PASSWORD_ALPHABET = 'abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRTUVWXY346789';
export const TEMP_PASSWORD_LENGTH = 16;
export const TEMP_PASSWORD_GROUP = 4;

/** Bits of entropy of one generated password (the grouping hyphens add none). */
export const TEMP_PASSWORD_BITS = TEMP_PASSWORD_LENGTH * Math.log2(TEMP_PASSWORD_ALPHABET.length);

type RandomFill = (bytes: Uint8Array) => void;
const webCrypto: RandomFill = (bytes) => {
  crypto.getRandomValues(bytes);
};

/** Uniform random characters: bytes at or above the largest multiple of the alphabet size are discarded (no modulo bias). */
function randomChars(count: number, fill: RandomFill): string {
  const n = TEMP_PASSWORD_ALPHABET.length;
  const limit = 256 - (256 % n);
  let out = '';
  const buf = new Uint8Array(count * 2);
  while (out.length < count) {
    fill(buf);
    for (const b of buf) {
      if (b < limit && out.length < count) out += TEMP_PASSWORD_ALPHABET[b % n];
    }
  }
  return out;
}

export function generateTemporaryPassword(fill: RandomFill = webCrypto): string {
  for (let attempt = 0; attempt < 100; attempt += 1) {
    const raw = randomChars(TEMP_PASSWORD_LENGTH, fill);
    const grouped = raw.match(new RegExp(`.{${TEMP_PASSWORD_GROUP}}`, 'g'))!.join('-');
    if (passwordSchema.safeParse(grouped).success) return grouped;
  }
  throw new Error('temporary password: random source is not usable');
}
