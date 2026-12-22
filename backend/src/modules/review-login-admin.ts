import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { z } from 'zod';
import type { AppContext } from '../types.js';
import { REVIEW_PARTNER_PHONE, REVIEW_PHONE, REVIEW_SOLO_PHONE } from '../review-account.js';
import { reviewLoginEnabled } from '../review-login.js';

const saveSchema = z.object({
  enabled: z.boolean(),
}).strict();

export function registerReviewLoginAdmin(
  app: FastifyInstance,
  context: AppContext,
  adminAuth: { preHandler: (request: FastifyRequest, reply: FastifyReply) => Promise<void> },
) {
  app.get('/api/admin/review-login', adminAuth, async () => ({
    enabled: await reviewLoginEnabled(context.db),
    phone: `${REVIEW_PHONE}、${REVIEW_PARTNER_PHONE}、${REVIEW_SOLO_PHONE}`,
  }));

  app.post('/api/admin/review-login', adminAuth, async (request) => {
    const input = saveSchema.parse(request.body);
    await context.db.query(
      `insert into review_login(id, enabled, updated_at)
       values (true, $1, now())
       on conflict (id) do update
       set enabled = excluded.enabled, updated_at = now()`,
      [input.enabled],
    );
    return { enabled: input.enabled, phone: `${REVIEW_PHONE}、${REVIEW_PARTNER_PHONE}、${REVIEW_SOLO_PHONE}` };
  });
}
