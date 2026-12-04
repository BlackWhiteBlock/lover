import type { AppContext } from './types.js';

/** 发给这一位用户名下的安卓、鸿蒙和 iOS 设备。没配极光或没有设备时直接跳过。 */
export async function notifyUser(context: AppContext, userId: string, title: string, alert: string) {
  const { appKey, masterSecret } = context.config.jpush;
  if (!appKey || !masterSecret || !alert.trim()) return;
  try {
    await sendToUser(context, userId, title, alert, appKey, masterSecret);
  } catch (error) {
    const message = error instanceof Error ? error.message : 'push failed';
    console.error(`jpush ${message}`);
  }
}

async function sendToUser(
  context: AppContext,
  userId: string,
  title: string,
  alert: string,
  appKey: string,
  masterSecret: string,
) {
  const devices = await context.db.query<{ registrationId: string }>(
    `select registration_id as "registrationId"
     from push_devices
     where user_id = $1`,
    [userId],
  );
  const registrationIds = devices.rows.map((row) => row.registrationId).filter((id) => id.length > 0);
  if (!registrationIds.length) return;

  const authorization = Buffer.from(`${appKey}:${masterSecret}`).toString('base64');
  const body = {
    platform: ['android', 'hmos', 'ios'],
    audience: { registration_id: registrationIds },
    notification: {
      android: {
        alert,
        title,
      },
      hmos: {
        alert,
        title,
        category: 'IM',
        intent: { url: 'action.system.home' },
      },
      ios: {
        alert: { title, body: alert },
        sound: 'default',
      },
    },
    options: {
      third_party_channel: {
        huawei: {
          distribution: 'secondary_push',
          importance: 'NORMAL',
          category: 'IM',
        },
        honor: {
          distribution: 'secondary_push',
          importance: 'NORMAL',
        },
        hmos: {
          distribution: 'secondary_push',
        },
      },
    },
  };

  const response = await fetch('https://api.jpush.cn/v3/push', {
    method: 'POST',
    headers: {
      Authorization: `Basic ${authorization}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(5000),
  });
  if (!response.ok) {
    const text = await response.text();
    console.error(`jpush ${response.status} ${text.slice(0, 300)}`);
  }
}
