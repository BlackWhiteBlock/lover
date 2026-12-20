import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import type { AppContext, AuthHandler } from '../types.js';

const deviceSchema = z.object({
  registrationId: z.string().trim().min(1).max(1024),
  platform: z.enum(['android', 'harmony', 'ios']),
  vendor: z.enum(['apns', 'huawei', 'honor', 'xiaomi', 'oppo', 'vivo', 'harmony']),
  sandbox: z.boolean().optional(),
}).strict();

const removeSchema = z.object({
  registrationId: z.string().trim().min(1).max(1024),
}).strict();

export function registerPush(app: FastifyInstance, context: AppContext, auth: AuthHandler) {
  const { db } = context;

  app.put('/api/push/device', { preHandler: auth }, async (request) => {
    const input = deviceSchema.parse(request.body);
    const sandbox = input.sandbox ?? (input.vendor === 'apns' ? context.config.push.apns.useSandbox : false);
    await db.query(
      `insert into push_devices (registration_id, user_id, platform, vendor, sandbox, updated_at)
       values ($1, $2, $3, $4, $5, now())
       on conflict (registration_id) do update
         set user_id = excluded.user_id,
             platform = excluded.platform,
             vendor = excluded.vendor,
             sandbox = excluded.sandbox,
             updated_at = now()`,
      [input.registrationId, request.user.id, input.platform, input.vendor, sandbox],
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
