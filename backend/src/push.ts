import http2 from 'node:http2';
import { randomUUID } from 'node:crypto';
import jwt from 'jsonwebtoken';
import type { Config } from './config.js';
import { oppoAuthSign, vivoAuthSign } from './push-sign.js';
import type { AppContext } from './types.js';

const LAUNCHER = 'com.lover.app.MainActivity';

export type PushTarget = 'timeline' | 'letters' | 'anniversaries' | 'outings';

type DeviceRow = {
  registrationId: string;
  vendor: string;
  sandbox: boolean;
};

type AccessToken = { value: string; until: number };

const accessTokens = new Map<string, AccessToken>();

/** 发给这一位用户名下已登记的设备。没配某一家的密钥、或没有设备时跳过。 */
export async function notifyUser(
  context: AppContext,
  userId: string,
  title: string,
  alert: string,
  target?: PushTarget,
) {
  if (!alert.trim()) return;
  try {
    const devices = await context.db.query<DeviceRow>(
      `select registration_id as "registrationId", vendor, sandbox
       from push_devices
       where user_id = $1`,
      [userId],
    );
    await Promise.all(devices.rows.map((device) => sendOne(context, device, title, alert, target)));
  } catch (error) {
    console.error(`push ${error instanceof Error ? error.message : 'failed'}`);
  }
}

async function sendOne(
  context: AppContext,
  device: DeviceRow,
  title: string,
  alert: string,
  target?: PushTarget,
) {
  const token = device.registrationId.trim();
  if (!token) return;
  try {
    switch (device.vendor) {
      case 'apns':
        await sendApns(context, token, device.sandbox, title, alert, target);
        break;
      case 'huawei':
        await sendHuawei(context.config, token, title, alert, target);
        break;
      case 'honor':
        await sendHonor(context.config, token, title, alert, target);
        break;
      case 'xiaomi':
        await sendXiaomi(context.config, token, title, alert, target);
        break;
      case 'oppo':
        await sendOppo(context.config, token, title, alert, target);
        break;
      case 'vivo':
        await sendVivo(context.config, token, title, alert, target);
        break;
      case 'harmony':
        await sendHarmony(context.config, token, title, alert, target);
        break;
      default:
        break;
    }
  } catch (error) {
    console.error(`push ${device.vendor} ${error instanceof Error ? error.message : 'failed'}`);
  }
}

async function sendApns(
  context: AppContext,
  token: string,
  sandbox: boolean,
  title: string,
  alert: string,
  target?: PushTarget,
) {
  const { teamId, keyId, bundleId, privateKey } = context.config.push.apns;
  if (!teamId || !keyId || !privateKey) {
    console.error('push apns missing credentials');
    return;
  }
  const host = sandbox ? 'https://api.sandbox.push.apple.com' : 'https://api.push.apple.com';
  const authorization = apnsJwt(teamId, keyId, privateKey);
  const body = JSON.stringify({
    aps: {
      alert: { title, body: alert },
      sound: 'default',
      badge: 0,
    },
    ...(target ? { target } : {}),
  });
  const response = await postApns(host, token, authorization, bundleId, body);
  if (response.status === 410 || (response.status === 400 && response.text.includes('BadDeviceToken'))) {
    console.error(`push apns ${response.status} removing stale token ${response.text.slice(0, 120)}`);
    await context.db.query(
      `delete from push_devices where registration_id = $1 and vendor = 'apns'`,
      [token],
    ).catch(() => {});
    return;
  }
  if (response.status !== 200) {
    console.error(`push apns ${response.status} ${response.text.slice(0, 300)}`);
  }
}

const apnsJwtCache = new Map<string, AccessToken>();

function apnsJwt(teamId: string, keyId: string, privateKey: string) {
  const cacheKey = `${teamId}:${keyId}`;
  const cached = apnsJwtCache.get(cacheKey);
  if (cached && cached.until > Date.now()) return cached.value;
  const value = jwt.sign({}, privateKey, {
    algorithm: 'ES256',
    issuer: teamId,
    expiresIn: '50m',
    header: { alg: 'ES256', kid: keyId },
  });
  apnsJwtCache.set(cacheKey, { value, until: Date.now() + 40 * 60 * 1000 });
  return value;
}

function postApns(host: string, deviceToken: string, authorization: string, topic: string, body: string) {
  return new Promise<{ status: number; text: string }>((resolve, reject) => {
    const client = http2.connect(host);
    const timer = setTimeout(() => {
      client.close();
      reject(new Error('apns timeout'));
    }, 8000);
    const fail = (error: Error) => {
      clearTimeout(timer);
      client.close();
      reject(error);
    };
    client.on('error', fail);
    const req = client.request({
      ':method': 'POST',
      ':path': `/3/device/${deviceToken}`,
      authorization: `bearer ${authorization}`,
      'apns-topic': topic,
      'apns-push-type': 'alert',
      'apns-priority': '10',
    });
    const chunks: Buffer[] = [];
    req.on('response', (headers) => {
      const status = Number(headers[':status'] ?? 0);
      req.on('data', (chunk: Buffer) => chunks.push(chunk));
      req.on('end', () => {
        clearTimeout(timer);
        client.close();
        resolve({ status, text: Buffer.concat(chunks).toString('utf8') });
      });
    });
    req.on('error', fail);
    req.end(body);
  });
}

async function sendHuawei(config: Config, token: string, title: string, alert: string, target?: PushTarget) {
  const { appId, clientId, clientSecret } = config.push.huawei;
  if (!appId || !clientId || !clientSecret) return;
  const access = await clientCredentials(
    `huawei:${clientId}`,
    'https://oauth-login.cloud.huawei.com/oauth2/v3/token',
    clientId,
    clientSecret,
  );
  await postJson(
    `https://push-api.cloud.huawei.com/v1/${appId}/messages:send`,
    access,
    {
      validate_only: false,
      message: {
        token: [token],
        ...(target ? { data: JSON.stringify({ target }) } : {}),
        android: {
          notification: {
            title,
            body: alert,
            click_action: { type: 3 },
            importance: 'NORMAL',
            category: 'IM',
            badge: { set_num: 0, class: LAUNCHER },
          },
        },
      },
    },
    'huawei',
  );
}

async function sendHonor(config: Config, token: string, title: string, alert: string, target?: PushTarget) {
  const { appId, clientId, clientSecret } = config.push.honor;
  if (!appId || !clientId || !clientSecret) return;
  const access = await clientCredentials(
    `honor:${clientId}`,
    'https://iam.developer.hihonor.com/auth/realms/developer/protocol/openid-connect/token',
    clientId,
    clientSecret,
  );
  await postJson(
    `https://push-api.cloud.hihonor.com/api/v1/${appId}/sendMessage`,
    access,
    {
      token: [token],
      ...(target ? { data: JSON.stringify({ target }) } : {}),
      android: {
        notification: {
          title,
          body: alert,
          clickAction: { type: 3 },
          importance: 'NORMAL',
          badge: { setNum: 0, badgeClass: LAUNCHER },
        },
      },
    },
    'honor',
    // 缺这个头时荣耀返回 10001 timestamp is null，手机上不会出现通知。
    { timestamp: String(Date.now()) },
  );
}

async function sendXiaomi(config: Config, token: string, title: string, alert: string, target?: PushTarget) {
  const { appSecret, packageName } = config.push.xiaomi;
  if (!appSecret) return;
  const params: Record<string, string> = {
    registration_id: token,
    restricted_package_name: packageName,
    title,
    description: alert,
    payload: alert,
    pass_through: '0',
    notify_type: '-1',
    'extra.notify_effect': '1',
  };
  if (target) params['extra.target'] = target;
  const body = new URLSearchParams(params);
  const response = await fetch('https://api.xmpush.xiaomi.com/v3/message/regid', {
    method: 'POST',
    headers: {
      Authorization: `key=${appSecret}`,
      'Content-Type': 'application/x-www-form-urlencoded',
    },
    body,
    signal: AbortSignal.timeout(8000),
  });
  await logIfFailed(response, 'xiaomi');
}

async function sendOppo(config: Config, token: string, title: string, alert: string, target?: PushTarget) {
  const { appKey, masterSecret } = config.push.oppo;
  if (!appKey || !masterSecret) return;
  const timestamp = String(Date.now());
  const authBody = new URLSearchParams({
    app_key: appKey,
    timestamp,
    sign: oppoAuthSign(appKey, timestamp, masterSecret),
  });
  const auth = await fetch('https://api.push.oppomobile.com/server/v1/auth', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: authBody,
    signal: AbortSignal.timeout(8000),
  });
  const authJson = await auth.json() as { code?: number; data?: { auth_token?: string }; message?: string };
  const authToken = authJson.data?.auth_token;
  if (!auth.ok || authJson.code !== 0 || !authToken) {
    console.error(`push oppo auth ${auth.status} ${JSON.stringify(authJson).slice(0, 300)}`);
    return;
  }
  const message = JSON.stringify({
    target_type: 2,
    target_value: token,
    notification: {
      title,
      content: alert,
      click_action_type: 0,
      ...(target ? { action_parameters: JSON.stringify({ target }) } : {}),
    },
  });
  const response = await fetch('https://api.push.oppomobile.com/server/v1/message/notification/unicast', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ auth_token: authToken, message }),
    signal: AbortSignal.timeout(8000),
  });
  await logIfFailed(response, 'oppo');
}

async function sendVivo(config: Config, token: string, title: string, alert: string, target?: PushTarget) {
  const { appId, appKey, appSecret } = config.push.vivo;
  if (!appId || !appKey || !appSecret) return;
  const timestamp = Date.now();
  const auth = await fetch('https://api-push.vivo.com.cn/message/auth', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      appId: /^\d+$/.test(appId) ? Number(appId) : appId,
      appKey,
      timestamp,
      sign: vivoAuthSign(appId, appKey, String(timestamp), appSecret),
    }),
    signal: AbortSignal.timeout(8000),
  });
  const authJson = await auth.json() as { result?: number; authToken?: string; desc?: string };
  if (!auth.ok || authJson.result !== 0 || !authJson.authToken) {
    console.error(`push vivo auth ${auth.status} ${JSON.stringify(authJson).slice(0, 300)}`);
    return;
  }
  const response = await fetch('https://api-push.vivo.com.cn/message/send', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      authToken: authJson.authToken,
    },
    body: JSON.stringify({
      appId: /^\d+$/.test(appId) ? Number(appId) : appId,
      regId: token,
      notifyType: 1,
      title,
      content: alert,
      skipType: 1,
      ...(target ? { extra: { target } } : {}),
      requestId: randomUUID().replace(/-/g, ''),
      classification: 1,
      category: 'IM',
    }),
    signal: AbortSignal.timeout(8000),
  });
  await logIfFailed(response, 'vivo');
}

const HARMONY_TOKEN_AUD = 'https://oauth-login.cloud.huawei.com/oauth2/v3/token';

/** 鸿蒙 5 的推送只认服务账号 JWT（PS256），不认 OAuth access token。 */
export function signHarmonyJwt(
  keyId: string,
  subAccount: string,
  privateKey: string,
  nowSeconds = Math.floor(Date.now() / 1000),
) {
  return jwt.sign(
    {
      aud: HARMONY_TOKEN_AUD,
      iss: subAccount,
      iat: nowSeconds,
      exp: nowSeconds + 3600,
    },
    privateKey,
    {
      algorithm: 'PS256',
      header: { alg: 'PS256', kid: keyId, typ: 'JWT' },
    },
  );
}

function harmonyAuthorization(keyId: string, subAccount: string, privateKey: string) {
  const cacheKey = `harmony-jwt:${keyId}:${subAccount}`;
  const cached = accessTokens.get(cacheKey);
  if (cached && cached.until > Date.now()) return cached.value;
  const value = signHarmonyJwt(keyId, subAccount, privateKey);
  accessTokens.set(cacheKey, { value, until: Date.now() + 50 * 60 * 1000 });
  return value;
}

async function sendHarmony(config: Config, token: string, title: string, alert: string, target?: PushTarget) {
  const { projectId, keyId, subAccount, privateKey } = config.push.harmony;
  if (!projectId || !keyId || !subAccount || !privateKey) {
    console.error('push harmony missing service account');
    return;
  }
  const access = harmonyAuthorization(keyId, subAccount, privateKey);
  await postJson(
    `https://push-api.cloud.huawei.com/v3/${projectId}/messages:send`,
    access,
    {
      payload: {
        notification: {
          category: 'IM',
          title,
          body: alert,
          clickAction: { actionType: 0, ...(target ? { data: { target } } : {}) },
          badge: { setNum: 0 },
        },
      },
      target: { token: [token] },
      pushOptions: { testMessage: false },
    },
    'harmony',
    // 0 是通知消息。缺这个头时华为返回 80100003，手机上不会出现通知。
    { 'push-type': '0' },
  );
}

async function clientCredentials(cacheKey: string, url: string, clientId: string, clientSecret: string) {
  const cached = accessTokens.get(cacheKey);
  if (cached && cached.until > Date.now()) return cached.value;
  const response = await fetch(url, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'client_credentials',
      client_id: clientId,
      client_secret: clientSecret,
    }),
    signal: AbortSignal.timeout(8000),
  });
  const json = await response.json() as { access_token?: string; expires_in?: number };
  if (!response.ok || !json.access_token) {
    throw new Error(`oauth ${response.status}`);
  }
  const ttl = Math.max(60, (json.expires_in ?? 3600) - 120) * 1000;
  accessTokens.set(cacheKey, { value: json.access_token, until: Date.now() + ttl });
  return json.access_token;
}

async function postJson(
  url: string,
  accessToken: string,
  body: unknown,
  vendor: string,
  extraHeaders?: Record<string, string>,
) {
  const response = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
      ...extraHeaders,
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(8000),
  });
  await logIfFailed(response, vendor);
}

async function logIfFailed(response: Response, vendor: string) {
  const text = await response.text();
  if (!response.ok) {
    console.error(`push ${vendor} ${response.status} ${text.slice(0, 300)}`);
    return;
  }
  if (!text) return;
  let json: { code?: number | string; result?: number | string };
  try {
    json = JSON.parse(text) as { code?: number | string; result?: number | string };
  } catch {
    return;
  }
  const okCode = json.code === undefined || json.code === 0 || json.code === '0' || json.code === 200
    || json.code === '200' || json.code === 80000000 || json.code === '80000000';
  const okResult = json.result === undefined || json.result === 0 || json.result === '0' || json.result === 'ok';
  if (!okCode || !okResult) {
    console.error(`push ${vendor} ${text.slice(0, 300)}`);
  }
}
