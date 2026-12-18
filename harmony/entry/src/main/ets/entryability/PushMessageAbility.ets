import { UIAbility } from '@kit.AbilityKit'
import { pushCommon, pushService } from '@kit.PushKit'
import { hilog } from '@kit.PerformanceAnalysisKit'

const TAG = 'PushMessageAbility'

/** 通知栏由系统展示。这里只接住数据消息，避免 Push Kit 认为应用没有接收方。 */
export default class PushMessageAbility extends UIAbility {
  onCreate(): void {
    try {
      pushService.receiveMessage('BACKGROUND', this, (_data: pushCommon.PushPayload) => {
      })
    } catch (error) {
      hilog.info(0x0000, TAG, 'BACKGROUND %{public}s', JSON.stringify(error))
    }
    try {
      pushService.receiveMessage('IM', this, (_data: pushCommon.PushPayload) => {
      })
    } catch (error) {
      hilog.info(0x0000, TAG, 'IM %{public}s', JSON.stringify(error))
    }
  }
}
