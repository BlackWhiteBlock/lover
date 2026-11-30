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
  鼓楼公园: '19_鼓楼公园.jpg',
  石头城遗址公园: '21_石头城遗址公园.jpg',
  雨花台烈士陵园: '22_雨花台烈士陵园.jpg',
  珍珠泉旅游度假区: '23_珍珠泉旅游度假区.jpg',
  幕燕滨江风貌区: '24_幕燕滨江风貌区.jpg',
  红山森林动物园: '25_红山森林动物园.jpg',
  七桥瓮湿地公园: '26_七桥瓮湿地公园.jpg',
  聚宝山公园: '27_聚宝山公园.jpg',
  将军山风景区: '28_将军山风景区.jpg',
  方山国家地质公园: '29_方山国家地质公园.jpg',
  汤山矿坑公园: '30_汤山矿坑公园.jpg',
  鱼嘴湿地公园: '31_鱼嘴湿地公园.jpg',
  绿博园: '32_绿博园.jpg',
  下关滨江风光带: '33_下关滨江风光带.jpg',
  南京眼步行桥: '34_南京眼步行桥.jpg',
  古林公园: '35_古林公园.jpg',
  朝天宫: '36_朝天宫.jpg',
  甘熙故居: '37_甘熙故居.jpg',
  大报恩寺遗址公园: '38_大报恩寺遗址公园.jpg',
  阅江楼: '39_阅江楼.jpg',
  静海寺: '40_静海寺.jpg',
  灵谷寺: '41_灵谷寺.jpg',
  美龄宫: '42_美龄宫.jpg',
  中山植物园: '43_中山植物园.jpg',
  阳山碑材: '44_阳山碑材.jpg',
  浦口火车站旧址: '45_浦口火车站旧址.jpg',
  石臼湖: '46_石臼湖.jpg',
  高淳老街: '47_高淳老街.jpg',
  佘村: '48_佘村.jpg',
  桦墅村: '49_桦墅村.jpg',
  不老村: '50_不老村.jpg',
  漆桥古村: '51_漆桥古村.jpg',
  石塘竹海: '52_石塘竹海.jpg',
  惠济寺: '53_惠济寺.jpg',
  乌龙潭公园: '54_乌龙潭公园.jpg',
  绣球公园: '55_绣球公园.jpg',
  小桃园: '56_小桃园.jpg',
  情侣园: '57_情侣园.jpg',
  仙林湖公园: '58_仙林湖公园.jpg',
  毗卢寺: '59_毗卢寺.jpg',
  台城明城墙: '60_台城明城墙.jpg',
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
