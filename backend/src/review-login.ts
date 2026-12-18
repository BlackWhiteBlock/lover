import type { Database } from './db.js';
import { isFixedCodePhone } from './review-account.js';

export async function reviewLoginEnabled(db: Database): Promise<boolean> {
  const result = await db.query<{ enabled: boolean }>(
    `select enabled from review_login where id = true`,
  );
  return result.rows[0]?.enabled === true;
}

export async function reviewBypassActive(db: Database, phone: string): Promise<boolean> {
  if (!isFixedCodePhone(phone)) return false;
  return reviewLoginEnabled(db);
}
