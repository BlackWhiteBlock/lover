import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import type { AppContext, AuthHandler } from '../types.js';
import { badRequest, conflict, forbidden, notFound } from '../errors.js';
import { canCompleteOuting, outingRole } from '../outing-rules.js';
import { readOutingPlaceImage, signOutingPlaceImage } from '../outing-place-image.js';
import { userCalendarDate } from '../domain.js';
import { getActiveCoupleLink, partnerIdFromLink, type CoupleLinkRow } from './spaces.js';
import { notifyUser } from '../push.js';
import { emitPartnerActivity } from './activity.js';
import { reverseGeocodeHere } from '../tianditu.js';

const idSchema = z.object({ id: z.string().uuid() }).strict();
const hereSchema = z.object({
  latitude: z.number().gte(-90).lte(90),
  longitude: z.number().gte(-180).lte(180),
}).strict();

const createSchema = z.object({
  placeId: z.string().uuid(),
  recordMemory: z.boolean().default(true),
  meetAt: z.string().min(1),
}).strict();

const favoriteSchema = z.object({
  placeId: z.string().uuid(),
}).strict();

function isUniqueViolation(error: unknown) {
  return typeof error === 'object' && error !== null && 'code' in error && error.code === '23505';
}

type PlaceRow = {
  id: string;
  city: string;
  name: string;
  blurb: string;
  note: string;
  area: string;
  address: string;
  category: string;
  latitude: number | null;
  longitude: number | null;
  imageKey: string | null;
  imageMime: string | null;
};

type InviteRow = {
  id: string;
  initiatorId: string;
  recipientId: string;
  status: string;
  mediaItemId: string | null;
  createdAt: Date;
  placeId: string;
  city: string;
  name: string;
  blurb: string;
  note: string;
  area: string;
  address: string;
  category: string;
  latitude: number | null;
  longitude: number | null;
  recordMemory: boolean;
  meetAt: Date | null;
  imageKey: string | null;
  imageMime: string | null;
};

function placePayload(row: { placeId?: string; id?: string; city: string; name: string; blurb: string; note?: string; area: string; address: string; category: string; latitude: number | null; longitude: number | null }, imageUrl: string | null) {
  return {
    id: row.placeId ?? row.id ?? '',
    city: row.city,
    name: row.name,
    blurb: row.blurb,
    note: row.note ?? '',
    area: row.area,
    address: row.address,
    category: row.category,
    latitude: row.latitude,
    longitude: row.longitude,
    imageUrl,
  };
}

function isoOrEmpty(value: Date | string | null | undefined) {
  if (value instanceof Date) return value.toISOString();
  return value ?? '';
}

function isoOrNull(value: Date | string | null | undefined) {
  if (value == null) return null;
  return isoOrEmpty(value) || null;
}

async function presentInvite(context: AppContext, row: InviteRow, userId: string) {
  return {
    id: row.id,
    status: row.status,
    role: outingRole(row.initiatorId, row.recipientId, userId),
    mediaItemId: row.mediaItemId,
    createdAt: row.createdAt instanceof Date ? row.createdAt.toISOString() : row.createdAt,
    meetAt: row.meetAt instanceof Date ? row.meetAt.toISOString() : row.meetAt ?? null,
    place: placePayload(row, await signOutingPlaceImage(context, {
      id: row.placeId,
      imageKey: row.imageKey,
      imageMime: row.imageMime,
    })),
  };
}

const placeImageColumns = `p.image_key as "imageKey", p.image_mime as "imageMime"`;

const inviteSelect = `
  select i.id, i.initiator_id as "initiatorId", i.recipient_id as "recipientId",
         i.status, i.media_item_id as "mediaItemId", i.created_at as "createdAt",
         i.record_memory as "recordMemory", i.meet_at as "meetAt",
         p.id as "placeId", p.city, p.name, p.blurb, p.note, p.area, p.address, p.category,
         p.latitude, p.longitude, ${placeImageColumns}
  from outing_invites i
  join outing_places p on p.id = i.place_id
  left join media_items m on m.id = i.media_item_id
`;

async function requireLink(context: AppContext, userId: string) {
  const link = await getActiveCoupleLink(context, userId);
  if (!link) throw forbidden('绑定另一半后才能一起去玩');
  return link;
}

function outingAlert(kind: 'invited' | 'accepted' | 'declined' | 'cancelled', placeName: string) {
  const place = placeName.trim() || '这个地方';
  if (kind === 'invited') return `对方邀请你去${place}`;
  if (kind === 'accepted') return `对方已经答应了你去${place}的约会邀请`;
  if (kind === 'declined') return `对方下次再说，先不去${place}了`;
  return `对方取消了去${place}的邀请`;
}

async function tellPartner(
  context: AppContext,
  actorId: string,
  actorNickname: string,
  link: CoupleLinkRow,
  inviteId: string,
  kind: 'invited' | 'accepted' | 'declined' | 'cancelled',
  placeName: string,
) {
  const title = outingAlert(kind, placeName);
  const type = kind === 'invited'
    ? 'outing_invited'
    : kind === 'accepted'
      ? 'outing_accepted'
      : kind === 'declined'
        ? 'outing_declined'
        : 'outing_cancelled';
  try {
    await emitPartnerActivity(context, {
      actorId,
      actorNickname,
      type,
      entityType: 'outing',
      entityId: inviteId,
      title,
      link,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : 'activity failed';
    console.error(`partner activity ${message}`);
  }
  await notifyUser(context, partnerIdFromLink(link, actorId), '去哪玩', title, 'outings');
}

async function invitePlaceName(context: AppContext, inviteId: string) {
  const row = await context.db.query<{ name: string }>(
    `select p.name
     from outing_invites i
     join outing_places p on p.id = i.place_id
     where i.id = $1`,
    [inviteId],
  );
  return row.rows[0]?.name ?? '';
}

export function registerOutings(app: FastifyInstance, context: AppContext, auth: AuthHandler) {
  const { db } = context;

  app.get('/api/outing-place-images/:id', async (request, reply) => {
    idSchema.parse(request.params);
    return readOutingPlaceImage(context, request, reply);
  });

  app.get('/api/outing-place-categories', { preHandler: auth }, async (request) => {
    await requireLink(context, request.user.id);
    const rows = await db.query<{ id: string; name: string; sortOrder: number }>(
      `select id, name, sort_order as "sortOrder"
       from outing_place_categories
       where active
       order by sort_order asc, name asc`,
    );
    return { items: rows.rows };
  });

  app.get('/api/outing-cities', { preHandler: auth }, async (request) => {
    await requireLink(context, request.user.id);
    const rows = await db.query<{ city: string }>(
      `select c.name as city
       from outing_cities c
       where exists (
         select 1 from outing_places p where p.city = c.name and p.active
       )
       order by c.sort_order asc, c.name asc`,
    );
    return { cities: rows.rows.map((row) => row.city) };
  });

  app.get('/api/outing-places', { preHandler: auth }, async (request) => {
    await requireLink(context, request.user.id);
    const result = await db.query<PlaceRow>(
      `select id, city, name, blurb, note, area, address, category, latitude, longitude,
              image_key as "imageKey", image_mime as "imageMime"
       from outing_places
       where active
       order by city, sort_order, name`,
    );
    const city = result.rows[0]?.city ?? '南京';
    const places = await Promise.all(result.rows.map(async (row) => (
      placePayload(row, await signOutingPlaceImage(context, row))
    )));
    return { city, places };
  });

  app.get('/api/outings/visited-places', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const rows = await db.query<{ placeId: string }>(
      `select distinct i.place_id as "placeId"
       from outing_invites i
       join media_items m on m.id = i.media_item_id
       where i.couple_link_id = $1
         and i.status = 'accepted'
         and m.origin = 'outing'
         and m.outing_completed_at is not null`,
      [link.id],
    );
    return { placeIds: rows.rows.map((row) => row.placeId) };
  });

  app.get('/api/outings/favorite-places', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const result = await db.query<PlaceRow>(
      `select p.id, p.city, p.name, p.blurb, p.note, p.area, p.address, p.category, p.latitude, p.longitude,
              p.image_key as "imageKey", p.image_mime as "imageMime"
       from outing_place_favorites f
       join outing_places p on p.id = f.place_id
       where f.couple_link_id = $1
       order by p.city asc, f.created_at desc`,
      [link.id],
    );
    const items = await Promise.all(result.rows.map(async (row) => (
      placePayload(row, await signOutingPlaceImage(context, row))
    )));
    return { items };
  });

  app.post('/api/outings/favorite-places', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const { placeId } = favoriteSchema.parse(request.body);
    const finished = await db.query(
      `select 1
       from outing_invites i
       join media_items m on m.id = i.media_item_id
       where i.couple_link_id = $1
         and i.place_id = $2
         and i.status = 'accepted'
         and m.origin = 'outing'
         and m.outing_completed_at is not null
       limit 1`,
      [link.id, placeId],
    );
    if (!finished.rowCount) throw badRequest('OUTING_NOT_OURS', '先完成这次时光，再收藏这个地址');
    await db.query(
      `insert into outing_place_favorites(couple_link_id, place_id)
       values ($1, $2)
       on conflict do nothing`,
      [link.id, placeId],
    );
    return { ok: true };
  });

  app.delete('/api/outings/favorite-places/:id', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const { id } = idSchema.parse(request.params);
    await db.query(
      `delete from outing_place_favorites
       where couple_link_id = $1 and place_id = $2`,
      [link.id, id],
    );
    return { ok: true };
  });

  app.get('/api/outings/history', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const rows = await db.query<{
      id: string;
      status: string;
      initiatorId: string;
      recipientId: string;
      placeId: string;
      placeName: string;
      area: string;
      address: string;
      imageKey: string | null;
      imageMime: string | null;
      meetAt: Date | string | null;
      createdAt: Date | string;
      resolvedAt: Date | string | null;
      completedAt: Date | string | null;
      mediaItemId: string | null;
    }>(
      `select i.id, i.status, i.initiator_id as "initiatorId", i.recipient_id as "recipientId",
              p.id as "placeId", p.name as "placeName", p.area, p.address, ${placeImageColumns},
              i.meet_at as "meetAt", i.created_at as "createdAt", i.resolved_at as "resolvedAt",
              coalesce(i.completed_at, m.outing_completed_at) as "completedAt",
              case when m.outing_completed_at is not null then m.id end as "mediaItemId"
       from outing_invites i
       join outing_places p on p.id = i.place_id
       left join media_items m on m.id = i.media_item_id
       where i.couple_link_id = $1
         and not (i.status = 'cancelled' and i.accepted_at is null)
       order by i.created_at desc
       limit 50`,
      [link.id],
    );
    const items = await Promise.all(rows.rows.map(async (row) => ({
      id: row.id,
      status: row.status,
      role: outingRole(row.initiatorId, row.recipientId, request.user.id) ?? 'recipient',
      placeId: row.placeId,
      placeName: row.placeName,
      area: row.area,
      address: row.address,
      meetAt: isoOrNull(row.meetAt),
      createdAt: isoOrEmpty(row.createdAt),
      resolvedAt: isoOrNull(row.resolvedAt),
      completedAt: isoOrNull(row.completedAt),
      mediaItemId: row.mediaItemId ?? '',
      imageUrl: await signOutingPlaceImage(context, {
        id: row.placeId,
        imageKey: row.imageKey,
        imageMime: row.imageMime,
      }),
    })));
    return { items };
  });

  app.get('/api/outings/current', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const result = await db.query<InviteRow>(
      `${inviteSelect}
       where i.couple_link_id = $1
         and (i.status = 'pending'
              or (i.status = 'accepted' and i.completed_at is null))
       order by case when i.status = 'pending' then 0 else 1 end, i.created_at desc
       limit 1`,
      [link.id],
    );
    const row = result.rows[0];
    return { invite: row ? await presentInvite(context, row, request.user.id) : null };
  });

  app.get('/api/outings/pending', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const result = await db.query<InviteRow>(
      `${inviteSelect}
       where i.couple_link_id = $1 and i.status = 'pending'
       order by i.created_at desc`,
      [link.id],
    );
    return {
      items: await Promise.all(result.rows.map((row) => presentInvite(context, row, request.user.id))),
    };
  });

  app.get('/api/outings/pending-memories', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const result = await db.query<{
      id: string;
      mediaItemId: string | null;
      placeId: string;
      placeName: string;
      blurb: string;
      note: string;
      area: string;
      address: string;
      city: string;
      mediaDate: string | null;
      meetAt: Date | string | null;
      caption: string;
      assetCount: number;
      imageKey: string | null;
      imageMime: string | null;
    }>(
      `select i.id, m.id as "mediaItemId", p.id as "placeId", p.name as "placeName", p.blurb, p.note,
              p.area, p.address, p.city,
              m.media_date as "mediaDate", i.meet_at as "meetAt", m.caption,
              (select count(*)::int from media_item_assets a where a.media_item_id = m.id) as "assetCount",
              ${placeImageColumns}
       from outing_invites i
       join outing_places p on p.id = i.place_id
       left join media_items m on m.id = i.media_item_id
       where i.couple_link_id = $1
         and i.status = 'accepted'
         and i.completed_at is null
       order by i.meet_at asc nulls last, i.created_at desc`,
      [link.id],
    );
    return {
      items: await Promise.all(result.rows.map(async (row) => ({
        id: row.id,
        mediaItemId: row.mediaItemId ?? '',
        placeId: row.placeId,
        placeName: row.placeName,
        blurb: row.blurb ?? '',
        note: row.note ?? '',
        area: row.area ?? '',
        address: row.address ?? '',
        city: row.city,
        mediaDate: row.mediaDate ?? '',
        meetAt: isoOrNull(row.meetAt),
        caption: row.caption ?? '',
        assetCount: row.assetCount,
        imageUrl: await signOutingPlaceImage(context, {
          id: row.placeId,
          imageKey: row.imageKey,
          imageMime: row.imageMime,
        }),
      }))),
    };
  });

  app.post('/api/outings/:id/memory', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const { id } = idSchema.parse(request.params);
    return db.transaction(async (client) => {
      const locked = await client.query<{
        initiatorId: string;
        recipientId: string;
        status: string;
        mediaItemId: string | null;
        mediaPublishedAt: Date | null;
        completedAt: Date | null;
        meetAt: Date | string | null;
        placeId: string;
        placeName: string;
        blurb: string;
        note: string;
        area: string;
        address: string;
        city: string;
        imageKey: string | null;
        imageMime: string | null;
      }>(
        `select i.initiator_id as "initiatorId", i.recipient_id as "recipientId", i.status,
                i.media_item_id as "mediaItemId", m.outing_completed_at as "mediaPublishedAt",
                i.completed_at as "completedAt", i.meet_at as "meetAt",
                p.id as "placeId", p.name as "placeName", p.blurb, p.note, p.area, p.address, p.city,
                ${placeImageColumns}
         from outing_invites i
         join outing_places p on p.id = i.place_id
         left join media_items m on m.id = i.media_item_id
         where i.id = $1 and i.couple_link_id = $2
         for update of i`,
        [id, link.id],
      );
      const row = locked.rows[0];
      if (!row || row.status !== 'accepted') throw notFound('邀约不存在');
      if (!outingRole(row.initiatorId, row.recipientId, request.user.id)) throw forbidden();
      if (!row.completedAt) throw conflict('OUTING_NOT_COMPLETED', '邀约还没完成，先从待完成里补记吧');
      if (row.mediaPublishedAt) throw conflict('OUTING_HAS_MEMORY', '这次邀约已经有时光了');
      let mediaId = row.mediaItemId;
      let mediaDate = '';
      let caption = row.placeName;
      let assetCount = 0;
      if (mediaId) {
        // 打开过补记页但未保存：复用已有的未发布草稿，避免重复创建
        const existing = await client.query<{ mediaDate: string | null; caption: string | null; assetCount: number }>(
          `select m.media_date as "mediaDate", m.caption,
                  (select count(*)::int from media_item_assets a where a.media_item_id = m.id) as "assetCount"
           from media_items m where m.id = $1`,
          [mediaId],
        );
        mediaDate = existing.rows[0]?.mediaDate ?? '';
        caption = existing.rows[0]?.caption ?? row.placeName;
        assetCount = existing.rows[0]?.assetCount ?? 0;
      } else {
        const baseDate = row.meetAt ? new Date(row.meetAt) : new Date(row.completedAt);
        mediaDate = userCalendarDate(baseDate);
        const created = await client.query<{ id: string }>(
          `insert into media_items(
             space_id, uploader_id, caption, media_date, ownership, couple_link_id, origin
           ) values ($1, $2, $3, $4, 'couple', $5, 'outing')
           returning id`,
          [link.loverSpaceId, request.user.id, caption, mediaDate, link.id],
        );
        mediaId = created.rows[0]!.id;
        await client.query(
          `update outing_invites set media_item_id = $2 where id = $1`,
          [id, mediaId],
        );
      }
      return {
        id,
        mediaItemId: mediaId,
        placeId: row.placeId,
        placeName: row.placeName,
        blurb: row.blurb ?? '',
        note: row.note ?? '',
        area: row.area ?? '',
        address: row.address ?? '',
        city: row.city,
        mediaDate,
        meetAt: isoOrNull(row.meetAt),
        caption,
        assetCount,
        imageUrl: await signOutingPlaceImage(context, {
          id: row.placeId,
          imageKey: row.imageKey,
          imageMime: row.imageMime,
        }),
      };
    });
  });

  app.post('/api/outings/here', { preHandler: auth }, async (request) => {
    await requireLink(context, request.user.id);
    const input = hereSchema.parse(request.body);
    const address = await reverseGeocodeHere(context.config, input.latitude, input.longitude, request.log);
    return address ?? { city: '', detail: '' };
  });

  app.post('/api/outings', { preHandler: auth }, async (request, reply) => {
    const link = await requireLink(context, request.user.id);
    const input = createSchema.parse(request.body);
    const meetAt = new Date(input.meetAt);
    if (Number.isNaN(meetAt.getTime())) throw badRequest('MEET_AT', '请选择日期和时间');
    const place = await db.query<PlaceRow>(
      `select id, city, name, blurb, note, area, address, category,
              image_key as "imageKey", image_mime as "imageMime"
       from outing_places where id = $1 and active`,
      [input.placeId],
    );
    if (!place.rows[0]) throw notFound('地点不存在');
    const recipientId = partnerIdFromLink(link, request.user.id);
    const invite = await db.transaction(async (client) => {
      // 锁空间行串行化并发创建，保证计数上限不被竞态突破
      await client.query(`select 1 from couple_links where id = $1 for update`, [link.id]);
      const tally = await client.query<{ pending: number; active: number }>(
        `select count(*) filter (where status = 'pending')::int as pending,
                count(*) filter (where status = 'accepted' and completed_at is null)::int as active
         from outing_invites where couple_link_id = $1`,
        [link.id],
      );
      const counts = tally.rows[0]!;
      if (counts.pending >= 3) throw conflict('OUTING_PENDING_LIMIT', '待回应的邀约最多 3 个，先处理一条吧');
      if (counts.active >= 3) throw conflict('OUTING_ACTIVE_LIMIT', '待完成的约定最多 3 个，先完成或取消一条吧');
      const created = await client.query<InviteRow>(
        `with inserted as (
           insert into outing_invites(couple_link_id, initiator_id, recipient_id, place_id, record_memory, meet_at)
           values ($1, $2, $3, $4, $5, $6)
           returning id, initiator_id, recipient_id, status, media_item_id, created_at, place_id, record_memory, meet_at
         )
         select i.id, i.initiator_id as "initiatorId", i.recipient_id as "recipientId",
                i.status, i.media_item_id as "mediaItemId", i.created_at as "createdAt",
                i.record_memory as "recordMemory", i.meet_at as "meetAt",
                p.id as "placeId", p.city, p.name, p.blurb, p.note, p.area, p.address, p.category,
                p.latitude, p.longitude, ${placeImageColumns}
         from inserted i
         join outing_places p on p.id = i.place_id`,
        [link.id, request.user.id, recipientId, input.placeId, input.recordMemory, meetAt],
      );
      return created.rows[0]!;
    });
    const placeName = place.rows[0]?.name ?? '';
    await tellPartner(context, request.user.id, request.user.nickname, link, invite.id, 'invited', placeName);
    return reply.code(201).send(await presentInvite(context, invite, request.user.id));
  });

  app.post('/api/outings/:id/cancel', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const { id } = idSchema.parse(request.params);
    const result = await db.query(
      `update outing_invites
       set status = 'cancelled', resolved_at = now()
       where id = $1 and couple_link_id = $2 and initiator_id = $3 and status = 'pending'`,
      [id, link.id, request.user.id],
    );
    if (!result.rowCount) throw conflict('OUTING_CLOSED', '邀约已处理');
    await tellPartner(context, request.user.id, request.user.nickname, link, id, 'cancelled', await invitePlaceName(context, id));
    return { ok: true };
  });

  app.post('/api/outings/:id/decline', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const { id } = idSchema.parse(request.params);
    const result = await db.query(
      `update outing_invites
       set status = 'declined', resolved_at = now()
       where id = $1 and couple_link_id = $2 and recipient_id = $3 and status = 'pending'`,
      [id, link.id, request.user.id],
    );
    if (!result.rowCount) throw conflict('OUTING_CLOSED', '邀约已处理');
    await tellPartner(context, request.user.id, request.user.nickname, link, id, 'declined', await invitePlaceName(context, id));
    return { ok: true };
  });

  app.post('/api/outings/:id/accept', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const { id } = idSchema.parse(request.params);
    const today = userCalendarDate();
    try {
      const invite = await db.transaction(async (client) => {
        const locked = await client.query<InviteRow & { placeName: string }>(
          `select i.id, i.initiator_id as "initiatorId", i.recipient_id as "recipientId",
                  i.status, i.media_item_id as "mediaItemId", i.created_at as "createdAt",
                  i.record_memory as "recordMemory", i.meet_at as "meetAt",
                  p.id as "placeId", p.city, p.name, p.blurb, p.note, p.area, p.address, p.category,
                  p.latitude, p.longitude, p.name as "placeName",
                  ${placeImageColumns}
           from outing_invites i
           join outing_places p on p.id = i.place_id
           where i.id = $1 and i.couple_link_id = $2
           for update of i`,
          [id, link.id],
        );
        const row = locked.rows[0];
        if (!row) throw notFound('邀约不存在');
        if (row.recipientId !== request.user.id) throw forbidden('只有被邀请的一方可以接受');
        if (row.status !== 'pending') throw conflict('OUTING_CLOSED', '邀约已处理');
        await client.query(`select 1 from couple_links where id = $1 for update`, [link.id]);
        const active = await client.query<{ n: number }>(
          `select count(*)::int as n from outing_invites
           where couple_link_id = $1 and status = 'accepted' and completed_at is null`,
          [link.id],
        );
        if ((active.rows[0]?.n ?? 0) >= 3) {
          throw conflict('OUTING_ACTIVE_LIMIT', '待完成的约定最多 3 个，先完成或取消一条吧');
        }
        if (!row.recordMemory) {
          const updated = await client.query(
            `update outing_invites
             set status = 'accepted', accepted_at = now(), resolved_at = now()
             where id = $1 and status = 'pending'`,
            [id],
          );
          if (!updated.rowCount) throw conflict('OUTING_CLOSED', '邀约已处理');
          return presentInvite(context, { ...row, status: 'accepted' }, request.user.id);
        }
        const mediaDate = row.meetAt ? userCalendarDate(new Date(row.meetAt)) : today;
        const media = await client.query<{ id: string }>(
          `insert into media_items(
             space_id, uploader_id, caption, media_date, ownership, couple_link_id, origin
           ) values ($1, $2, $3, $4, 'couple', $5, 'outing')
           returning id`,
          [link.loverSpaceId, row.initiatorId, row.name, mediaDate, link.id],
        );
        const mediaId = media.rows[0]!.id;
        const updated = await client.query<InviteRow>(
          `update outing_invites
           set status = 'accepted', media_item_id = $2, accepted_at = now(), resolved_at = now()
           where id = $1 and status = 'pending'
           returning id, initiator_id as "initiatorId", recipient_id as "recipientId",
                     status, media_item_id as "mediaItemId", created_at as "createdAt", place_id as "placeId"`,
          [id, mediaId],
        );
        if (!updated.rowCount) throw conflict('OUTING_CLOSED', '邀约已处理');
        return {
          ...(await presentInvite(context, { ...row, mediaItemId: mediaId, status: 'accepted' }, request.user.id)),
          mediaDate: today,
        };
      });
      await tellPartner(context, request.user.id, request.user.nickname, link, id, 'accepted', await invitePlaceName(context, id));
      return invite;
    } catch (error) {
      if (isUniqueViolation(error)) throw conflict('OUTING_CLOSED', '邀约已处理');
      throw error;
    }
  });

  app.post('/api/outings/:id/complete', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const { id } = idSchema.parse(request.params);
    const found = await db.query<{
      initiatorId: string;
      recipientId: string;
      status: string;
      mediaItemId: string | null;
      placeId: string;
      placeName: string;
      city: string;
      area: string;
      address: string;
      assetCount: number;
      completedAt: Date | null;
      inviteCompletedAt: Date | null;
    }>(
      `select i.initiator_id as "initiatorId", i.recipient_id as "recipientId", i.status,
              i.media_item_id as "mediaItemId", i.place_id as "placeId",
              p.name as "placeName", p.city, p.area, p.address,
              m.outing_completed_at as "completedAt", i.completed_at as "inviteCompletedAt",
              (select count(*)::int from media_item_assets a where a.media_item_id = m.id) as "assetCount"
       from outing_invites i
       left join media_items m on m.id = i.media_item_id
       join outing_places p on p.id = i.place_id
       where i.id = $1 and i.couple_link_id = $2`,
      [id, link.id],
    );
    const row = found.rows[0];
    if (!row || row.status !== 'accepted') throw notFound('邀约不存在');
    if (!outingRole(row.initiatorId, row.recipientId, request.user.id)) throw forbidden();
    const saved = await db.query(
      `select 1 from outing_place_favorites where couple_link_id = $1 and place_id = $2`,
      [link.id, row.placeId],
    );
    const favorited = (saved.rowCount ?? 0) > 0;
    const done = {
      ok: true,
      mediaItemId: row.mediaItemId ?? '',
      placeId: row.placeId,
      placeName: row.placeName,
      city: row.city,
      area: row.area,
      address: row.address,
      favorited,
    };
    if (row.completedAt || row.inviteCompletedAt) {
      // 补记草稿：邀约已完成但时光未发布时，用邀约完成时间发布它
      if (row.mediaItemId && !row.completedAt && row.inviteCompletedAt && canCompleteOuting(row.assetCount)) {
        await db.query(
          `update media_items set outing_completed_at = $2, updated_at = now()
           where id = $1 and origin = 'outing' and outing_completed_at is null`,
          [row.mediaItemId, row.inviteCompletedAt],
        );
      }
      return done;
    }
    if (!row.mediaItemId) {
      // 没有时光草稿的邀约：完成时间直接记在邀约自身上
      await db.query(
        `update outing_invites set completed_at = now()
         where id = $1 and status = 'accepted' and completed_at is null`,
        [id],
      );
      return done;
    }
    if (!canCompleteOuting(row.assetCount)) {
      throw badRequest('OUTING_NEEDS_MEDIA', '先补上一张照片或一段视频，再完成这次时光');
    }
    await db.query(
      `update media_items set outing_completed_at = now(), updated_at = now()
       where id = $1 and origin = 'outing' and outing_completed_at is null`,
      [row.mediaItemId],
    );
    await db.query(
      `update outing_invites set completed_at = now() where id = $1 and completed_at is null`,
      [id],
    );
    return done;
  });

  app.delete('/api/outings/:id', { preHandler: auth }, async (request) => {
    const link = await requireLink(context, request.user.id);
    const { id } = idSchema.parse(request.params);
    const found = await db.query<{
      initiatorId: string;
      recipientId: string;
      status: string;
      mediaItemId: string | null;
      completedAt: Date | null;
    }>(
      `select i.initiator_id as "initiatorId", i.recipient_id as "recipientId", i.status,
              i.media_item_id as "mediaItemId", coalesce(i.completed_at, m.outing_completed_at) as "completedAt"
       from outing_invites i
       left join media_items m on m.id = i.media_item_id
       where i.id = $1 and i.couple_link_id = $2`,
      [id, link.id],
    );
    const row = found.rows[0];
    if (!row) throw notFound('邀约不存在');
    const role = outingRole(row.initiatorId, row.recipientId, request.user.id);
    if (!role) throw forbidden();
    if (row.status === 'pending') {
      if (role !== 'initiator') throw forbidden('只有发起人可以取消等待中的邀约');
      await db.query(
        `update outing_invites set status = 'cancelled', resolved_at = now()
         where id = $1 and status = 'pending'`,
        [id],
      );
      await tellPartner(context, request.user.id, request.user.nickname, link, id, 'cancelled', await invitePlaceName(context, id));
      return { ok: true };
    }
    if (row.status !== 'accepted') {
      throw conflict('OUTING_CLOSED', '邀约已处理');
    }
    if (row.completedAt) throw conflict('OUTING_COMPLETED', '完成后请在时光里删除');
    await db.transaction(async (client) => {
      await client.query(
        `update outing_invites
         set status = 'cancelled', media_item_id = null, resolved_at = now()
         where id = $1`,
        [id],
      );
      if (row.mediaItemId) {
        await client.query(`delete from media_items where id = $1 and origin = 'outing'`, [row.mediaItemId]);
      }
    });
    // 已约定的邀约被取消时同样通知对方，与 cancel/decline 通知链一致
    await tellPartner(context, request.user.id, request.user.nickname, link, id, 'cancelled', await invitePlaceName(context, id));
    return { ok: true };
  });
}
