import { AbilityStage } from '@kit.AbilityKit'
import { notificationManager } from '@kit.NotificationKit'

/** 桌面图标不显示数字角标。推送本身在登录后向 Push Kit 取 token。 */
export default class LoverAbilityStage extends AbilityStage {
  onCreate(): void {
    try {
      notificationManager.setBadgeNumber(0).catch(() => {
        // best-effort：清角标失败不影响推送
      })
    } catch (_e) { /* 系统不支持时忽略 */ }
  }
}
