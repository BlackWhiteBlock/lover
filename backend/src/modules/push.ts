import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import type { AppContext, AuthHandler } from '../types.js';

const deviceSchema = z.object({
  registrationId: z.string().trim().min(1).max(128),
  platform: z.enum(['android', 'harmony', 'ios']),
}).strict();

const removeSchema = z.object({
  registrationId: z.string().trim().min(1).max(128),
}).strict();

export function registerPush(app: FastifyInstance, context: AppContext, auth: AuthHandler) {
  const { db } = context;

  app.put('/api/push/device', { preHandler: auth }, async (request) => {
    const input = deviceSchema.parse(request.body);
    await db.query(
      `insert into push_devices (registration_id, user_id, platform, updated_at)
       values ($1, $2, $3, now())
       on conflict (registration_id) do update
         set user_id = excluded.user_id,
             platform = excluded.platform,
             updated_at = now()`,
      [input.registrationId, request.user.id, input.platform],
    );
    return { ok: true };
  });

  app.post('/api/push/device/unregister', { preHandler: auth }, async (request) => {
    const input = removeSchema.parse(request.body ?? {});
    await db.query(
      `delete from push_devices
       where registration_id = $1 and user_id = $2`,
      [input.registrationId, request.user.id],
    );
    return { ok: true };
  });
}
