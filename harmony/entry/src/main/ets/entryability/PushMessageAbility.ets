import { UIAbility } from '@kit.AbilityKit'
import { pushCommon, pushService } from '@kit.PushKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { PushBridge } from '../core/push/PushBridge'

const TAG = 'PushMessageAbility'

/** 通知栏由系统展示。这里接住数据消息并通知前台页面实时刷新。 */
export default class PushMessageAbility extends UIAbility {
  onCreate(): void {
    try {
      pushService.receiveMessage('BACKGROUND', this, (_data: pushCommon.PushPayload) => {
        PushBridge.notifyArrived()
      })
    } catch (error) {
      hilog.info(0x0000, TAG, 'BACKGROUND %{public}s', JSON.stringify(error))
    }
    try {
      pushService.receiveMessage('IM', this, (_data: pushCommon.PushPayload) => {
        PushBridge.notifyArrived()
      })
    } catch (error) {
      hilog.info(0x0000, TAG, 'IM %{public}s', JSON.stringify(error))
    }
  }
}
