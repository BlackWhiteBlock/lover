import { createHash } from 'node:crypto';

export function sha256Hex(value: string) {
  return createHash('sha256').update(value).digest('hex');
}

export function md5Hex(value: string) {
  return createHash('md5').update(value).digest('hex');
}

/** OPPO 鉴权签名：sha256(AppKey + 毫秒时间戳 + MasterSecret)。 */
export function oppoAuthSign(appKey: string, timestamp: string, masterSecret: string) {
  return sha256Hex(`${appKey}${timestamp}${masterSecret}`);
}

/** vivo 鉴权签名：md5(AppID + AppKey + 毫秒时间戳 + AppSecret)。 */
export function vivoAuthSign(appId: string, appKey: string, timestamp: string, appSecret: string) {
  return md5Hex(`${appId}${appKey}${timestamp}${appSecret}`);
}
