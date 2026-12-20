/** Application entry point. */
import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { window } from '@kit.ArkUI'
import { SessionStartup } from '../core/auth/SessionStartup'
import { ensureBrandFonts, resetBrandFontsFlag } from '../core/design/BrandFonts'
import { PushBridge } from '../core/push/PushBridge'

const TAG = 'EntryAbility'
const DOMAIN = 0x0001

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'onCreate')
    resetBrandFontsFlag()
    ensureBrandFonts()
    // 偏好存储可能暂时不可用，等 Index 已能显示重试入口后再初始化 VM。
    SessionStartup.attach(this.context)
    const target = typeof want.parameters?.['target'] === 'string' ? want.parameters['target'] as string : undefined
    if (target) PushBridge.notifyArrived(target)
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, 'onWindowStageCreate')
    // Match system startWindow + Index splash (#FFFCFB) so cold start feels continuous.
    try {
      const win = windowStage.getMainWindowSync()
      win.setWindowBackgroundColor('#FFFCFB')
    } catch (_e) {
      // ignore — older APIs may not support
    }
    // Register fonts before first frame so "lover." uses Pinyon Script.
    ensureBrandFonts()
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load content: %{public}s', JSON.stringify(err))
        return
      }
      ensureBrandFonts()
      hilog.info(DOMAIN, TAG, 'Content loaded successfully')
    })
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, 'onWindowStageDestroy')
    SessionStartup.setForeground(this.context, false)
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'onNewWant')
    const target = typeof want.parameters?.['target'] === 'string' ? want.parameters['target'] as string : undefined
    PushBridge.notifyArrived(target)
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, 'onForeground')
    SessionStartup.setForeground(this.context, true)
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, 'onBackground')
    SessionStartup.setForeground(this.context, false)
  }

  onDestroy(): void {
    SessionStartup.detach(this.context)
  }
}
