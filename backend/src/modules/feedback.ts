import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { z } from 'zod';
import { badRequest, unauthorized } from '../errors.js';
import type { AppContext } from '../types.js';

const submitSchema = z.object({
  name: z.string().optional(),
  contact: z.string().optional(),
  message: z.string().optional(),
  source: z.enum(['app', 'website']).optional(),
}).strict();

const listQuery = z.object({
  q: z.string().trim().max(100).optional(),
}).strict();

type TicketRow = {
  id: string;
  name: string;
  contact: string;
  message: string;
  source: string;
  createdAt: Date | string;
};

function text(value: string | undefined) {
  return (value ?? '').trim();
}

function likePattern(value: string) {
  return `%${value.replace(/[\\%_]/g, (char) => `\\${char}`)}%`;
}

function present(row: TicketRow) {
  return {
    id: row.id,
    name: row.name,
    contact: row.contact,
    message: row.message,
    source: row.source === 'app' ? 'app' : 'website',
    createdAt: row.createdAt instanceof Date ? row.createdAt.toISOString() : row.createdAt,
  };
}

export function registerFeedback(
  app: FastifyInstance,
  context: AppContext,
  adminAuth: { preHandler: (request: FastifyRequest, reply: FastifyReply) => Promise<void> },
) {
  app.post('/api/feedback', {
    config: { rateLimit: { max: 8, timeWindow: '10 minutes' } },
  }, async (request, reply) => {
    const input = submitSchema.parse(request.body ?? {});
    const name = text(input.name);
    const contact = text(input.contact);
    const message = text(input.message);
    const source = input.source ?? 'website';
    if (name.length > 40) throw badRequest('FEEDBACK_NAME_TOO_LONG', '称呼不能超过 40 个字');
    if (!contact) throw badRequest('FEEDBACK_CONTACT_REQUIRED', '请填写邮箱或手机');
    if (contact.length > 80) throw badRequest('FEEDBACK_CONTACT_TOO_LONG', '邮箱或手机不能超过 80 个字');
    if (!message) throw badRequest('FEEDBACK_MESSAGE_REQUIRED', '请写下想说的话');
    if (message.length > 1000) throw badRequest('FEEDBACK_MESSAGE_TOO_LONG', '想说的话不能超过 1000 个字');
    await context.db.query(
      `insert into feedback_tickets(name, contact, message, source) values ($1, $2, $3, $4)`,
      [name, contact, message, source],
    );
    return reply.code(201).send({ ok: true });
  });

  app.get('/api/admin/feedback', adminAuth, async (request) => {
    if (!request.adminUser) throw unauthorized();
    const query = listQuery.parse(request.query);
    const keyword = query.q?.trim() ?? '';
    const result = await context.db.query<TicketRow>(
      `select id, name, contact, message, source, created_at as "createdAt"
       from feedback_tickets
       where ($1::text = '' or name ilike $2 escape '\\' or contact ilike $2 escape '\\' or message ilike $2 escape '\\')
       order by created_at desc
       limit 200`,
      [keyword, keyword ? likePattern(keyword) : ''],
    );
    return { items: result.rows.map(present) };
  });
}
