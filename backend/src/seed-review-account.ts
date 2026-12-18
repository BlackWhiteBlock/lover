import { createHash } from 'node:crypto';
import { existsSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import type { PoolClient } from 'pg';
import type { Config } from './config.js';
import { createDatabase, type Database } from './db.js';
import { putStoredObject } from './outing-place-image.js';
import { REVIEW_PARTNER_PHONE, REVIEW_PHONE, REVIEW_SOLO_PHONE } from './review-account.js';
import { createStorageProvider } from './storage/provider.js';
import { assertSafeObjectKey } from './storage/object-key.js';

function reviewImageDir() {
  const here = path.dirname(fileURLToPath(import.meta.url));
  const candidates = [
    path.resolve(process.cwd(), 'assets/review'),
    path.resolve(here, '../assets/review'),
    path.resolve(here, '../../assets/review'),
  ];
  return candidates.find((dir) => existsSync(path.join(dir, 'walk.jpg'))) ?? candidates[0]!;
}

const LOVER_ID = '01890000-0001-4000-8000-000000000001';
const PARTNER_ID = '01890000-0002-4000-8000-000000000002';
const SOLO_ID = '01890000-0003-4000-8000-000000000003';
const LOVER_PERSONAL = '01890000-0001-4000-8000-000000000011';
const PARTNER_PERSONAL = '01890000-0002-4000-8000-000000000012';
const SOLO_PERSONAL = '01890000-0003-4000-8000-000000000013';
const LOVER_SPACE = '01890000-00aa-4000-8000-000000000020';
const LINK_ID = '01890000-00aa-4000-8000-000000000021';
const TOGETHER = '2024-05-20';

const PORTRAITS = [
  { id: '01890000-00aa-4000-8000-000000000301', assetId: '01890000-00aa-4000-8000-000000000401', partId: '01890000-00aa-4000-8000-000000000501', file: 'walk.jpg', caption: '国庆那天，走了很久', date: '2026-10-02', by: 'lover' as const },
  { id: '01890000-00aa-4000-8000-000000000302', assetId: '01890000-00aa-4000-8000-000000000402', partId: '01890000-00aa-4000-8000-000000000502', file: 'together.jpg', caption: '两周年，什么都没买，只是在一起', date: '2026-05-20', by: 'partner' as const },
  { id: '01890000-00aa-4000-8000-000000000303', assetId: '01890000-00aa-4000-8000-000000000403', partId: '01890000-00aa-4000-8000-000000000503', file: 'dinner.jpg', caption: '平安夜的晚饭', date: '2025-12-24', by: 'lover' as const },
  { id: '01890000-00aa-4000-8000-000000000304', assetId: '01890000-00aa-4000-8000-000000000404', partId: '01890000-00aa-4000-8000-000000000504', file: 'birthday.jpg', caption: '生日，风很轻', date: '2025-06-01', by: 'partner' as const },
];

type DemoUser = { id: string; personalSpaceId: string };

export async function seedReviewAccount(config: Config) {
  const db = createDatabase(config);
  try {
    const lover = await ensurePerson(db, {
      id: LOVER_ID,
      phone: REVIEW_PHONE,
      nickname: 'Lover',
      birthday: '1998-06-01',
      personalSpaceId: LOVER_PERSONAL,
      personalName: '我的小宇宙',
    });
    const partner = await ensurePerson(db, {
      id: PARTNER_ID,
      phone: REVIEW_PARTNER_PHONE,
      nickname: '小圆',
      birthday: '1997-11-20',
      personalSpaceId: PARTNER_PERSONAL,
      personalName: '我的小宇宙',
    });
    const link = await ensureLink(db, lover, partner);
    const imageDir = reviewImageDir();
    const images = await Promise.all(PORTRAITS.map(async (item) => {
      const body = await readFile(path.join(imageDir, item.file));
      const stamp = createHash('sha256').update(body).digest('hex').slice(0, 8);
      const base = item.file.replace(/\.jpg$/, '');
      return { ...item, body, stamp, base };
    }));
    for (const image of images) {
      const key = assertSafeObjectKey(
        `couples/${link.spaceId}/images/2026-05/review-${image.base}-${image.stamp}.jpg`,
      );
      await ensureObject(config, key, image.body, 'image/jpeg');
      const ownerId = image.by === 'lover' ? lover.id : partner.id;
      await db.query(
        `insert into media_assets(
           id, space_id, owner_id, provider, bucket, object_key, mime_type,
           expected_size, size_bytes, status, completed_at
         ) values ($1,$2,$3,$4,$5,$6,'image/jpeg',$7,$7,'ready', now())
         on conflict (id) do update set
           object_key = excluded.object_key,
           mime_type = excluded.mime_type,
           expected_size = excluded.expected_size,
           size_bytes = excluded.size_bytes,
           provider = excluded.provider,
           bucket = excluded.bucket,
           status = 'ready',
           completed_at = now()`,
        [
          image.assetId,
          link.spaceId,
          ownerId,
          config.storage.provider,
          config.storage.provider === 'qiniu' ? config.storage.qiniu.bucket : null,
          key,
          image.body.length,
        ],
      );
    }
    await db.transaction(async (client) => {
      for (const image of images) {
        const ownerId = image.by === 'lover' ? lover.id : partner.id;
        await client.query(
          `insert into media_items(
             id, space_id, uploader_id, caption, media_date, ownership, couple_link_id, origin, created_at
           ) values ($1,$2,$3,$4,$5::date,'couple',$6,'upload',$5::timestamptz)
           on conflict (id) do nothing`,
          [image.id, link.spaceId, ownerId, image.caption, image.date, link.id],
        );
        await client.query(
          `insert into media_item_assets(id, media_item_id, sort_order, type, asset_id)
           values ($1,$2,0,'image',$3)
           on conflict (id) do nothing`,
          [image.partId, image.id, image.assetId],
        );
      }
      await insertAnniversary(client, {
        id: '01890000-00aa-4000-8000-000000000601',
        spaceId: link.spaceId,
        createdBy: lover.id,
        title: '在一起',
        date: TOGETHER,
        type: 'yearly',
        linkId: link.id,
      });
      await insertAnniversary(client, {
        id: '01890000-00aa-4000-8000-000000000602',
        spaceId: link.spaceId,
        createdBy: partner.id,
        title: '第一次见面',
        date: '2024-02-14',
        type: 'milestone',
        linkId: link.id,
      });
      await insertAnniversary(client, {
        id: '01890000-00aa-4000-8000-000000000603',
        spaceId: link.spaceId,
        createdBy: lover.id,
        title: '小圆的生日',
        date: '1997-11-20',
        type: 'yearly',
        linkId: link.id,
      });
      await insertAnniversary(client, {
        id: '01890000-00aa-4000-8000-000000000604',
        spaceId: link.spaceId,
        createdBy: partner.id,
        title: 'Lover 的生日',
        date: '1998-06-01',
        type: 'yearly',
        linkId: link.id,
      });
      await insertLetter(client, {
        id: '01890000-00aa-4000-8000-000000000701',
        spaceId: link.spaceId,
        senderId: partner.id,
        title: '到家了',
        content: '今天的路有点长，到家先想告诉你。灯还亮着，像你还在。',
        type: 'instant',
        unlockAt: null,
        createdAt: '2026-11-20T12:00:00+08:00',
        linkId: link.id,
      });
      await insertLetter(client, {
        id: '01890000-00aa-4000-8000-000000000702',
        spaceId: link.spaceId,
        senderId: lover.id,
        title: '我们的小宇宙',
        content: '这里只放我们两个人的日子。哪天想回头看，就从这一封开始。',
        type: 'instant',
        unlockAt: null,
        createdAt: '2026-10-02T12:00:00+08:00',
        linkId: link.id,
      });
      await insertLetter(client, {
        id: '01890000-00aa-4000-8000-000000000703',
        spaceId: link.spaceId,
        senderId: partner.id,
        title: '写在年初的话',
        content: '希望这一年平平常常，也热气腾腾。想和你把普通的一天过成纪念日。',
        type: 'capsule',
        unlockAt: '2026-01-01T00:00:00+08:00',
        createdAt: '2026-01-01T00:05:00+08:00',
        linkId: link.id,
      });
      await insertLetter(client, {
        id: '01890000-00aa-4000-8000-000000000704',
        spaceId: link.spaceId,
        senderId: lover.id,
        title: '给明年的我们',
        content: '如果读到这封信，说明又一年过去了。还是只属于两个人，就好。',
        type: 'capsule',
        unlockAt: '2027-05-20T00:00:00+08:00',
        createdAt: '2026-11-01T12:00:00+08:00',
        linkId: link.id,
      });
    });
    await seedSolo(db, config, imageDir);
  } finally {
    await db.close();
  }
}

const SOLO_PORTRAITS = [
  { id: '01890000-0003-4000-8000-000000000301', assetId: '01890000-0003-4000-8000-000000000401', partId: '01890000-0003-4000-8000-000000000501', file: 'walk.jpg', caption: '周末自己去走走', date: '2026-09-12' },
  { id: '01890000-0003-4000-8000-000000000302', assetId: '01890000-0003-4000-8000-000000000402', partId: '01890000-0003-4000-8000-000000000502', file: 'dinner.jpg', caption: '一个人的晚饭', date: '2026-03-08' },
  { id: '01890000-0003-4000-8000-000000000303', assetId: '01890000-0003-4000-8000-000000000403', partId: '01890000-0003-4000-8000-000000000503', file: 'birthday.jpg', caption: '生日这天', date: '2025-03-18' },
];

async function seedSolo(db: Database, config: Config, imageDir: string) {
  const solo = await ensurePerson(db, {
    id: SOLO_ID,
    phone: REVIEW_SOLO_PHONE,
    nickname: '阿宁',
    birthday: '1999-03-18',
    personalSpaceId: SOLO_PERSONAL,
    personalName: '我的小宇宙',
  });
  const linked = await db.query(
    `select 1 from couple_links
     where status = 'active' and (user_a_id = $1 or user_b_id = $1)
     limit 1`,
    [solo.id],
  );
  if (linked.rowCount) {
    throw new Error('单身测试号已经绑定了另一半，演示数据没有写入');
  }
  const images = await Promise.all(SOLO_PORTRAITS.map(async (item) => {
    const body = await readFile(path.join(imageDir, item.file));
    const stamp = createHash('sha256').update(body).digest('hex').slice(0, 8);
    const base = item.file.replace(/\.jpg$/, '');
    return { ...item, body, stamp, base };
  }));
  for (const image of images) {
    const key = assertSafeObjectKey(
      `personal/${solo.personalSpaceId}/images/2026-05/solo-${image.base}-${image.stamp}.jpg`,
    );
    await ensureObject(config, key, image.body, 'image/jpeg');
    await db.query(
      `insert into media_assets(
         id, space_id, owner_id, provider, bucket, object_key, mime_type,
         expected_size, size_bytes, status, completed_at
       ) values ($1,$2,$3,$4,$5,$6,'image/jpeg',$7,$7,'ready', now())
       on conflict (id) do update set
         object_key = excluded.object_key,
         mime_type = excluded.mime_type,
         expected_size = excluded.expected_size,
         size_bytes = excluded.size_bytes,
         provider = excluded.provider,
         bucket = excluded.bucket,
         status = 'ready',
         completed_at = now()`,
      [
        image.assetId,
        solo.personalSpaceId,
        solo.id,
        config.storage.provider,
        config.storage.provider === 'qiniu' ? config.storage.qiniu.bucket : null,
        key,
        image.body.length,
      ],
    );
  }
  await db.transaction(async (client) => {
    for (const image of images) {
      await client.query(
        `insert into media_items(
           id, space_id, uploader_id, caption, media_date, ownership, couple_link_id, origin, created_at
         ) values ($1,$2,$3,$4,$5::date,'personal',null,'upload',$5::timestamptz)
         on conflict (id) do nothing`,
        [image.id, solo.personalSpaceId, solo.id, image.caption, image.date],
      );
      await client.query(
        `insert into media_item_assets(id, media_item_id, sort_order, type, asset_id)
         values ($1,$2,0,'image',$3)
         on conflict (id) do nothing`,
        [image.partId, image.id, image.assetId],
      );
    }
    await insertAnniversary(client, {
      id: '01890000-0003-4000-8000-000000000601',
      spaceId: solo.personalSpaceId,
      createdBy: solo.id,
      title: '我的生日',
      date: '1999-03-18',
      type: 'yearly',
      linkId: null,
    });
    await insertAnniversary(client, {
      id: '01890000-0003-4000-8000-000000000602',
      spaceId: solo.personalSpaceId,
      createdBy: solo.id,
      title: '来到这座城市',
      date: '2022-08-01',
      type: 'milestone',
      linkId: null,
    });
    await insertLetter(client, {
      id: '01890000-0003-4000-8000-000000000701',
      spaceId: solo.personalSpaceId,
      senderId: solo.id,
      title: '写给自己',
      content: '今天没有特别的事。晚饭是自己做的，窗外的灯一盏一盏亮起来。这样也很好。',
      type: 'instant',
      unlockAt: null,
      createdAt: '2026-11-02T20:00:00+08:00',
      linkId: null,
    });
    await insertLetter(client, {
      id: '01890000-0003-4000-8000-000000000702',
      spaceId: solo.personalSpaceId,
      senderId: solo.id,
      title: '去年许的愿',
      content: '希望这一年把自己照顾好。想去的地方，就自己先去。',
      type: 'capsule',
      unlockAt: '2026-01-01T00:00:00+08:00',
      createdAt: '2025-12-01T12:00:00+08:00',
      linkId: null,
    });
    await insertLetter(client, {
      id: '01890000-0003-4000-8000-000000000703',
      spaceId: solo.personalSpaceId,
      senderId: solo.id,
      title: '给明年的自己',
      content: '如果读到这封信，看看这一年有没有好好吃饭，有没有去想去的地方。',
      type: 'capsule',
      unlockAt: '2027-01-01T00:00:00+08:00',
      createdAt: '2026-11-18T12:00:00+08:00',
      linkId: null,
    });
    await insertLetter(client, {
      id: '01890000-0003-4000-8000-000000000704',
      spaceId: solo.personalSpaceId,
      senderId: solo.id,
      title: '等你出现',
      content: '这封信先放在这里。等有人一起打开小宇宙的那天，再读。',
      type: 'capsule',
      unlockAt: null,
      createdAt: '2026-08-01T12:00:00+08:00',
      linkId: null,
      unlockOnPartnerBind: true,
    });
  });
}

async function ensurePerson(db: Database, input: {
  id: string;
  phone: string;
  nickname: string;
  birthday: string;
  personalSpaceId: string;
  personalName: string;
}): Promise<DemoUser> {
  const existing = await db.query<{ id: string; personalSpaceId: string | null; profileCompleted: boolean }>(
    `select id, personal_space_id as "personalSpaceId", profile_completed as "profileCompleted"
     from users where phone = $1`,
    [input.phone],
  );
  const found = existing.rows[0];
  if (found?.personalSpaceId && found.profileCompleted) {
    return { id: found.id, personalSpaceId: found.personalSpaceId };
  }
  const userId = found?.id ?? input.id;
  const personalSpaceId = found?.personalSpaceId ?? input.personalSpaceId;
  if (!found?.personalSpaceId) {
    await db.query(
      `insert into couple_spaces(id, name, together_date, kind)
       values ($1, $2, null, 'personal')
       on conflict (id) do nothing`,
      [personalSpaceId, input.personalName],
    );
  }
  if (!found) {
    await db.query(
      `insert into users(id, phone, nickname, gender, birthday, profile_completed, personal_space_id)
       values ($1, $2, $3, 'unspecified', $4::date, true, $5)`,
      [userId, input.phone, input.nickname, input.birthday, personalSpaceId],
    );
  } else {
    await db.query(
      `update users set
         nickname = case when profile_completed then nickname else $2 end,
         gender = coalesce(gender, 'unspecified'),
         birthday = coalesce(birthday, $3::date),
         profile_completed = true,
         personal_space_id = coalesce(personal_space_id, $4),
         updated_at = now()
       where id = $1`,
      [userId, input.nickname, input.birthday, personalSpaceId],
    );
  }
  await db.query(
    `insert into couple_members(space_id, user_id, status)
     values ($1, $2, 'active')
     on conflict (space_id, user_id) do nothing`,
    [personalSpaceId, userId],
  );
  return { id: userId, personalSpaceId };
}

async function ensureLink(db: Database, lover: DemoUser, partner: DemoUser) {
  const existing = await db.query<{ id: string; userAId: string; userBId: string; spaceId: string }>(
    `select id, user_a_id as "userAId", user_b_id as "userBId", lover_space_id as "spaceId"
     from couple_links
     where status = 'active' and (user_a_id = $1 or user_b_id = $1)`,
    [lover.id],
  );
  const row = existing.rows[0];
  if (row) {
    const otherId = row.userAId === lover.id ? row.userBId : row.userAId;
    if (otherId !== partner.id) {
      throw new Error('审核手机号已经绑定了别的账号，演示数据没有写入');
    }
    await db.query(
      `update couple_links set together_date = coalesce(together_date, $2::date) where id = $1`,
      [row.id, TOGETHER],
    );
    return { id: row.id, spaceId: row.spaceId };
  }
  const [userA, userB] = lover.id < partner.id ? [lover.id, partner.id] : [partner.id, lover.id];
  await db.query(
    `insert into couple_spaces(id, name, together_date, kind)
     values ($1, '我们的小宇宙', $2::date, 'lover')
     on conflict (id) do nothing`,
    [LOVER_SPACE, TOGETHER],
  );
  await db.query(
    `insert into couple_members(space_id, user_id, status)
     values ($1, $2, 'active'), ($1, $3, 'active')
     on conflict (space_id, user_id) do nothing`,
    [LOVER_SPACE, userA, userB],
  );
  const link = await db.query<{ id: string }>(
    `insert into couple_links(id, user_a_id, user_b_id, lover_space_id, together_date, status)
     values ($1, $2, $3, $4, $5::date, 'active')
     on conflict (id) do nothing
     returning id`,
    [LINK_ID, userA, userB, LOVER_SPACE, TOGETHER],
  );
  const id = link.rows[0]?.id ?? LINK_ID;
  return { id, spaceId: LOVER_SPACE };
}

async function ensureObject(config: Config, objectKey: string, body: Buffer, mime: string) {
  const provider = createStorageProvider(config);
  try {
    const stat = await provider.statObject(objectKey);
    if (stat.sizeBytes === body.length) return;
    await provider.deleteObject(objectKey);
  } catch {
    // 对象还不在，下面上传。
  }
  try {
    await putStoredObject(config, objectKey, body, mime);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    if (!/exist/i.test(message)) throw new Error(`审核照片上传失败 ${objectKey}: ${message}`);
  }
}

async function insertAnniversary(client: PoolClient, input: {
  id: string; spaceId: string; createdBy: string; title: string; date: string; type: string; linkId: string | null;
}) {
  await client.query(
    `insert into anniversaries(id, space_id, created_by, title, date, type, ownership, couple_link_id)
     values ($1,$2,$3,$4,$5::date,$6,$7,$8)
     on conflict (id) do nothing`,
    [
      input.id, input.spaceId, input.createdBy, input.title, input.date, input.type,
      input.linkId ? 'couple' : 'personal', input.linkId,
    ],
  );
}

async function insertLetter(client: PoolClient, input: {
  id: string; spaceId: string; senderId: string; title: string; content: string;
  type: 'instant' | 'capsule'; unlockAt: string | null; createdAt: string; linkId: string | null;
  unlockOnPartnerBind?: boolean;
}) {
  await client.query(
    `insert into letters(
       id, space_id, sender_id, title, content, type, unlock_at,
       unlock_on_partner_bind, ownership, couple_link_id, created_at
     ) values ($1,$2,$3,$4,$5,$6,$7::timestamptz,$8,$9,$10,$11::timestamptz)
     on conflict (id) do nothing`,
    [
      input.id, input.spaceId, input.senderId, input.title, input.content, input.type,
      input.unlockAt, input.unlockOnPartnerBind === true, input.linkId ? 'couple' : 'personal',
      input.linkId, input.createdAt,
    ],
  );
}
