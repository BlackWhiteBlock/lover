import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import type { AppContext, AuthHandler } from '../types.js';
import { conflict } from '../errors.js';
import { createStorageProvider } from '../storage/provider.js';

const deleteSchema = z.object({
  confirm: z.literal(true),
}).strict();

/** 注销账号。还在一段关系里时不删除，避免把对方的关系状态拆坏。 */
export function registerAccount(app: FastifyInstance, context: AppContext, auth: AuthHandler) {
  app.post('/api/account/deletion', { preHandler: auth }, async (request) => {
    deleteSchema.parse(request.body ?? {});
    const userId = request.user.id;
    const active = await context.db.query(
      `select 1 from couple_links
       where status = 'active' and (user_a_id = $1 or user_b_id = $1)
       limit 1`,
      [userId],
    );
    if (active.rowCount) throw conflict('STILL_LINKED', '请先解除关系，再注销账号');

    const keys = await context.db.transaction(async (client) => {
      const owned = await client.query<{ objectKey: string }>(
        `select object_key as "objectKey" from media_assets where owner_id = $1`,
        [userId],
      );
      const personal = await client.query<{ personalSpaceId: string | null }>(
        `select personal_space_id as "personalSpaceId" from users where id = $1`,
        [userId],
      );
      const personalSpaceId = personal.rows[0]?.personalSpaceId ?? null;

      await client.query(
        `delete from outing_invites where initiator_id = $1 or recipient_id = $1`,
        [userId],
      );
      await client.query(
        `delete from unbinding_requests where requested_by = $1 or confirmed_by = $1`,
        [userId],
      );
      await client.query(`delete from media_items where uploader_id = $1`, [userId]);
      await client.query(
        `delete from media_item_assets
         where asset_id in (select id from media_assets where owner_id = $1)
            or thumbnail_asset_id in (select id from media_assets where owner_id = $1)`,
        [userId],
      );
      await client.query(
        `delete from media_items m
         where not exists (select 1 from media_item_assets a where a.media_item_id = m.id)`,
      );
      await client.query(`delete from letters where sender_id = $1`, [userId]);
      await client.query(`delete from anniversaries where created_by = $1`, [userId]);
      await client.query(
        `update anniversaries set cover_asset_id = null
         where cover_asset_id in (select id from media_assets where owner_id = $1)`,
        [userId],
      );
      await client.query(
        `update users
         set avatar_asset_id = null,
             couple_cover_asset_id = null,
             personal_space_id = null,
             updated_at = now()
         where id = $1
            or avatar_asset_id in (select id from media_assets where owner_id = $1)
            or couple_cover_asset_id in (select id from media_assets where owner_id = $1)`,
        [userId],
      );
      await client.query(`delete from media_assets where owner_id = $1`, [userId]);
      await client.query(`delete from couple_members where user_id = $1`, [userId]);
      await client.query(
        `delete from couple_links where user_a_id = $1 or user_b_id = $1`,
        [userId],
      );
      if (personalSpaceId) {
        await client.query(
          `delete from couple_spaces
           where id = $1 and kind = 'personal'
             and not exists (select 1 from couple_members m where m.space_id = couple_spaces.id)
             and not exists (select 1 from media_assets a where a.space_id = couple_spaces.id)
             and not exists (select 1 from media_items i where i.space_id = couple_spaces.id)
             and not exists (select 1 from letters l where l.space_id = couple_spaces.id)
             and not exists (select 1 from anniversaries n where n.space_id = couple_spaces.id)`,
          [personalSpaceId],
        );
      }
      await client.query(`delete from users where id = $1`, [userId]);
      return owned.rows.map((row) => row.objectKey);
    });

    const storage = createStorageProvider(context.config);
    await Promise.all(keys.map((key) => storage.deleteObject(key).catch((error) => {
      request.log.warn({ err: error, objectKey: key }, 'account deletion storage delete failed');
    })));
    return { ok: true };
  });
}
