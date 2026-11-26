/**
 * Database errors reduced to what a user may be told (GOVERNMENT_COMPLIANCE §3: no SQL or stack traces reach
 * the user). SQLSTATEs from RLS, constraints and the guard triggers of the migrations.
 */
export type AppErrorCode = 'forbidden' | 'conflict' | 'invalid' | 'not_found' | 'expired' | 'unavailable';

export function classifyDbError(code: string | undefined, message = ''): AppErrorCode {
  if (/expired/i.test(message)) return 'expired';
  switch (code) {
    case '42501': return 'forbidden';      // RLS / privilege / guard trigger
    case '23505': return 'conflict';       // unique violation (e.g. one pending invitation per email)
    case '23514':                          // check constraint / trigger validation
    case '23503':                          // foreign key
    case '22023':                          // invalid parameter (trigger rules)
    case '22P02': return 'invalid';        // invalid text representation (e.g. uuid)
    case 'P0002': return 'not_found';
    default: return 'unavailable';
  }
}
