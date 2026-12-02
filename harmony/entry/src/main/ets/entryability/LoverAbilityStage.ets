import { AbilityStage } from '@kit.AbilityKit'
import { JPushInterface, CallBackMsg, JMessage } from '@jg/push'
import { AppViewModel } from '../core/data/AppViewModel'
import { PushBridge } from '../core/push/PushBridge'

const JPUSH_APP_KEY = 'b2ba9fa5488134855a6481bb'

class LoverPushCallback extends CallBackMsg {
  onRegister(registrationId: string): void {
    if (registrationId.length === 0) return
    PushBridge.registrationId = registrationId
    try {
      AppViewModel.getInstance().uploadPushDevice()
    } catch (_e) { /* 还没进到主界面 */ }
  }

  /** 正在使用 App 时，极光通道把通知送进这里，直接滑出顶部提示。 */
  onArrivedMessage(jMessage: JMessage): void {
    LoverPushCallback.showAlert(jMessage.content ?? '')
  }

  onUnShowMessage(jMessage: JMessage): void {
    LoverPushCallback.showAlert(jMessage.content ?? '')
  }

  private static showAlert(content: string): void {
    if (content.trim().length === 0) return
    try {
      AppViewModel.getInstance().showPushAlert(content)
    } catch (_e) { /* 还没进到主界面 */ }
  }
}

/** 极光要求在 AbilityStage 里、init 之前先设回调和 AppKey。 */
export default class LoverAbilityStage extends AbilityStage {
  onCreate(): void {
    JPushInterface.setCallBackMsg(new LoverPushCallback())
    JPushInterface.setAppKey(JPUSH_APP_KEY)
    JPushInterface.init(this.context)
  }
}
