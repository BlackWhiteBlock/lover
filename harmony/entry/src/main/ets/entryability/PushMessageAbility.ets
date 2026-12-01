import { UIAbility } from '@kit.AbilityKit'
import { JPushInterface } from '@jg/push'
import { pushCommon, pushService } from '@kit.PushKit'
import { hilog } from '@kit.PerformanceAnalysisKit'

const TAG = 'PushMessageAbility'

/** 厂商通道的后台消息交给极光。通知栏消息不依赖这里。 */
export default class PushMessageAbility extends UIAbility {
  onCreate(): void {
    try {
      pushService.receiveMessage('BACKGROUND', this, async (data: pushCommon.PushPayload) => {
        const handled = await JPushInterface.customMessageBackgroundData(data)
        if (handled) return
      })
    } catch (error) {
      hilog.info(0x0000, TAG, 'BACKGROUND %{public}s', JSON.stringify(error))
    }
    try {
      pushService.receiveMessage('IM', this, async (data: pushCommon.PushPayload) => {
        const handled = await JPushInterface.extraMessageBackgroundData(data)
        if (handled) return
      })
    } catch (error) {
      hilog.info(0x0000, TAG, 'IM %{public}s', JSON.stringify(error))
    }
  }
}
