/**
 * 鸿蒙通知开关默认关闭，首次需要向用户申请。
 * 弹窗只能在页面稳定后拉起，开屏跳转期间调用会被系统关掉。
 */
import { notificationManager } from '@kit.NotificationKit'
import type { common } from '@kit.AbilityKit'
import type { BusinessError } from '@kit.BasicServicesKit'
import { hilog } from '@kit.PerformanceAnalysisKit'

const TAG = 'NotificationAccess'
const DOMAIN = 0x0001

export class NotificationAccess {
  private static asked: boolean = false
  private static running: boolean = false

  static async requestIfNeeded(context: common.UIAbilityContext): Promise<void> {
    if (NotificationAccess.asked || NotificationAccess.running) {
      return
    }
    NotificationAccess.running = true
    try {
      let enabled = false
      try {
        enabled = await notificationManager.isNotificationEnabled()
      } catch (_e) {
        enabled = false
      }
      if (enabled) {
        NotificationAccess.asked = true
        return
      }
      NotificationAccess.asked = true
      await notificationManager.requestEnableNotification(context)
    } catch (error) {
      const err = error as BusinessError
      hilog.info(DOMAIN, TAG, '通知授权未开启 code=%{public}d', err.code ?? -1)
    } finally {
      NotificationAccess.running = false
    }
  }
}
