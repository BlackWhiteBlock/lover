import { randomBytes } from 'node:crypto';
import fs from 'node:fs/promises';
import path from 'node:path';
import type { Config } from './config.js';
import { createDatabase } from './db.js';
import { putStoredObject } from './outing-place-image.js';
import { assertSafeObjectKey } from './storage/object-key.js';
import { createStorageProvider } from './storage/provider.js';

const PLACE_FILES: Record<string, string> = {
  玄武湖环湖: 'xuanwu.jpg',
  颐和路公馆区: 'yihe.jpg',
  台城: 'taicheng.jpg',
  清凉山: 'qingliang.jpg',
  莫愁湖: 'mochou.jpg',
  老门东: 'laomendong.jpg',
};

export async function seedOutingPlaceImages(config: Config) {
  if (config.env === 'test') return [];
  const db = createDatabase(config);
  const uploaded: string[] = [];
  try {
    const rows = await db.query<{ id: string; name: string }>(
      `select id, name from outing_places where image_key is null`,
    );
    const dir = path.resolve(process.cwd(), 'assets/outing-places');
    for (const row of rows.rows) {
      const fileName = PLACE_FILES[row.name];
      if (!fileName) continue;
      const body = await fs.readFile(path.join(dir, fileName));
      const objectKey = assertSafeObjectKey(
        `outing-places/${row.id}/${randomBytes(12).toString('hex')}.jpg`,
      );
      await putStoredObject(config, objectKey, body, 'image/jpeg');
      const updated = await db.query(
        `update outing_places
         set image_key = $2, image_mime = 'image/jpeg'
         where id = $1 and image_key is null`,
        [row.id, objectKey],
      );
      if (!updated.rowCount) {
        await createStorageProvider(config).deleteObject(objectKey).catch(() => {});
        continue;
      }
      uploaded.push(row.name);
    }
    return uploaded;
  } finally {
    await db.close();
  }
}
