import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import { z } from 'zod';
import { badRequest, unauthorized } from '../errors.js';
import type { AppContext } from '../types.js';

const saveSchema = z.object({
  privacyUrl: z.string().trim().max(500).default(''),
  termsUrl: z.string().trim().max(500).default(''),
}).strict();

export type LegalLinks = {
  privacyUrl: string;
  termsUrl: string;
};

function defaultLinks(context: AppContext): LegalLinks {
  const base = context.config.publicBaseUrl;
  return {
    privacyUrl: `${base}/legal/privacy`,
    termsUrl: `${base}/legal/terms`,
  };
}

function acceptableUrl(value: string) {
  if (!value) return true;
  try {
    const url = new URL(value);
    return url.protocol === 'https:' || url.protocol === 'http:';
  } catch {
    return false;
  }
}

export async function resolveLegalLinks(context: AppContext): Promise<LegalLinks> {
  const defaults = defaultLinks(context);
  const result = await context.db.query<{ privacyUrl: string; termsUrl: string }>(
    `select privacy_url as "privacyUrl", terms_url as "termsUrl" from legal_links where id = true`,
  );
  const row = result.rows[0];
  return {
    privacyUrl: row?.privacyUrl || defaults.privacyUrl,
    termsUrl: row?.termsUrl || defaults.termsUrl,
  };
}

function adminId(request: FastifyRequest) {
  const admin = request.adminUser;
  if (!admin) throw unauthorized();
  return admin.id;
}

export function registerLegalLinks(
  app: FastifyInstance,
  context: AppContext,
  adminAuth: { preHandler: (request: FastifyRequest, reply: FastifyReply) => Promise<void> },
) {
  app.get('/api/legal-links', {
    config: { rateLimit: { max: 60, timeWindow: '1 minute' } },
  }, async () => resolveLegalLinks(context));

  app.get('/api/admin/legal-links', adminAuth, async (request) => {
    adminId(request);
    const defaults = defaultLinks(context);
    const stored = await context.db.query<{ privacyUrl: string; termsUrl: string }>(
      `select privacy_url as "privacyUrl", terms_url as "termsUrl" from legal_links where id = true`,
    );
    const row = stored.rows[0];
    return {
      privacyUrl: row?.privacyUrl || defaults.privacyUrl,
      termsUrl: row?.termsUrl || defaults.termsUrl,
    };
  });

  app.post('/api/admin/legal-links', adminAuth, async (request) => {
    const admin = adminId(request);
    const input = saveSchema.parse(request.body);
    if (!acceptableUrl(input.privacyUrl) || !acceptableUrl(input.termsUrl)) {
      throw badRequest('LEGAL_URL_INVALID', '请填写 http 或 https 开头的完整链接');
    }
    await context.db.query(
      `insert into legal_links(id, privacy_url, terms_url)
       values (true, $1, $2)
       on conflict (id) do update
       set privacy_url = excluded.privacy_url,
           terms_url = excluded.terms_url,
           updated_at = now()`,
      [input.privacyUrl, input.termsUrl],
    );
    await context.db.query(
      `insert into admin_audit_logs(admin_user_id, action, target_type, target_id, summary)
       values ($1, 'legal_links.update', 'legal_links', 'legal', $2)`,
      [admin, '更新隐私政策和用户协议地址'],
    );
    return resolveLegalLinks(context);
  });
}
