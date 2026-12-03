import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { z } from 'zod';
import { badRequest, conflict, notFound, unauthorized } from '../errors.js';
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

const statuses = ['unseen', 'seen', 'unhandled', 'handled', 'unreplied', 'replied'] as const;
type TicketStatus = (typeof statuses)[number];

const statusSchema = z.object({
  status: z.enum(statuses),
}).strict();

const idParams = z.object({ id: z.string().uuid() }).strict();

const ticketSelect = `id, name, contact, message, source, status, created_at as "createdAt"`;

/** 查看之后才能选择是否处理；已处理之后才能选择是否反馈。 */
const statusTransitions: Record<TicketStatus, readonly TicketStatus[]> = {
  unseen: ['seen'],
  seen: ['unhandled', 'handled'],
  unhandled: ['handled'],
  handled: ['unreplied', 'replied'],
  unreplied: ['replied'],
  replied: ['unreplied'],
};

type TicketRow = {
  id: string;
  name: string;
  contact: string;
  message: string;
  source: string;
  status: string;
  createdAt: Date | string;
};

function text(value: string | undefined) {
  return (value ?? '').trim();
}

function likePattern(value: string) {
  return `%${value.replace(/[\\%_]/g, (char) => `\\${char}`)}%`;
}

function ticketStatus(value: string): TicketStatus {
  return statuses.includes(value as TicketStatus) ? value as TicketStatus : 'unseen';
}

function assertStatusChange(from: TicketStatus, to: TicketStatus) {
  if (statusTransitions[from].includes(to)) return;
  if (from === 'unseen') throw conflict('FEEDBACK_STATUS', '请先标为已查看');
  if (to === 'unreplied' || to === 'replied') {
    throw conflict('FEEDBACK_STATUS', '请先标为已处理，再记录是否反馈');
  }
  throw conflict('FEEDBACK_STATUS', '这个状态不能这样改');
}

function present(row: TicketRow) {
  return {
    id: row.id,
    name: row.name,
    contact: row.contact,
    message: row.message,
    source: row.source === 'app' ? 'app' : 'website',
    status: ticketStatus(row.status),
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
      `select ${ticketSelect}
       from feedback_tickets
       where ($1::text = '' or name ilike $2 escape '\\' or contact ilike $2 escape '\\' or message ilike $2 escape '\\')
       order by created_at desc
       limit 200`,
      [keyword, keyword ? likePattern(keyword) : ''],
    );
    return { items: result.rows.map(present) };
  });

  app.post('/api/admin/feedback/:id/status', adminAuth, async (request) => {
    if (!request.adminUser) throw unauthorized();
    const { id } = idParams.parse(request.params);
    const input = statusSchema.parse(request.body);
    const current = await context.db.query<TicketRow>(
      `select ${ticketSelect} from feedback_tickets where id = $1`,
      [id],
    );
    const row = current.rows[0];
    if (!row) throw notFound('工单不存在');
    const from = ticketStatus(row.status);
    if (from !== input.status) assertStatusChange(from, input.status);
    const updated = await context.db.query<TicketRow>(
      `update feedback_tickets set status = $2 where id = $1 returning ${ticketSelect}`,
      [id, input.status],
    );
    const saved = updated.rows[0];
    if (!saved) throw notFound('工单不存在');
    return present(saved);
  });
}
