import { common } from '@kit.AbilityKit'
import { AppViewModel, MainTab } from '../data/AppViewModel'
import { finishAction } from '../nav/AppNav'
import { NotificationAccess } from '../push/NotificationAccess'
import { PushBridge } from '../push/PushBridge'

/** Index 独占启动恢复（含重试）；Ability 只在启动完成后的回前台做静默刷新。 */
export class SessionStartup {
  private static context: common.UIAbilityContext | null = null
  private static vm: AppViewModel | null = null
  private static foreground: boolean = false
  private static hasForegrounded: boolean = false
  private static ready: boolean = false
  private static notificationTimer: number = -1

  static attach(context: common.UIAbilityContext): void {
    SessionStartup.context = context
    SessionStartup.vm = null
    SessionStartup.foreground = false
    SessionStartup.hasForegrounded = false
    SessionStartup.ready = false
  }

  static initialize(): AppViewModel {
    const context = SessionStartup.context
    if (!context) throw new Error('应用尚未就绪')
    SessionStartup.ready = false
    const vm = SessionStartup.vm ?? AppViewModel.init(context)
    SessionStartup.vm = vm
    vm.setForeground(SessionStartup.foreground)
    PushBridge.onNotification = (target?: string) => {
      SessionStartup.refreshOnNotification(target)
    }
    return vm
  }

  static refreshOnNotification(target?: string): void {
    const vm = SessionStartup.vm
    if (!vm) return
    const next = target || PushBridge.pendingTarget
    if (next) {
      PushBridge.pendingTarget = ''
      if (next === 'timeline') vm.selectTab(MainTab.TIMELINE)
      else if (next === 'letters') vm.selectTab(MainTab.LETTERS)
      else if (next === 'anniversaries') vm.selectTab(MainTab.ANNIVERSARY)
      else if (next === 'outings') vm.selectTab(MainTab.HOME)
    }
    if (SessionStartup.ready && vm.restoreComplete && vm.data.sessionReady && vm.data.profileCompleted) {
      finishAction(vm.refreshSessionQuietly())
    }
  }

  static setForeground(context: common.UIAbilityContext, visible: boolean): void {
    if (SessionStartup.context !== context) return
    const resumed = visible && !SessionStartup.foreground && SessionStartup.hasForegrounded
    if (visible) SessionStartup.hasForegrounded = true
    SessionStartup.foreground = visible
    const vm = SessionStartup.vm
    if (!vm) return
    vm.setForeground(visible)
    if (resumed && SessionStartup.ready && vm.restoreComplete && vm.data.sessionReady && vm.data.profileCompleted) {
      finishAction(vm.refreshSessionQuietly())
    }
  }

  static complete(): void {
    SessionStartup.ready = true
    SessionStartup.scheduleNotificationRequest()
  }

  /** 开屏结束后目标页已经稳定，再申请通知，避免弹窗被页面跳转关掉。 */
  private static scheduleNotificationRequest(): void {
    const context = SessionStartup.context
    if (!context) return
    if (SessionStartup.notificationTimer !== -1) {
      clearTimeout(SessionStartup.notificationTimer)
    }
    SessionStartup.notificationTimer = setTimeout(() => {
      SessionStartup.notificationTimer = -1
      if (SessionStartup.context !== context) return
      finishAction(NotificationAccess.requestIfNeeded(context))
    }, 500)
  }

  static detach(context: common.UIAbilityContext): void {
    if (SessionStartup.context !== context) return
    if (SessionStartup.notificationTimer !== -1) {
      clearTimeout(SessionStartup.notificationTimer)
      SessionStartup.notificationTimer = -1
    }
    PushBridge.onNotification = null
    SessionStartup.context = null
    SessionStartup.vm?.detach(context)
    SessionStartup.vm = null
  }

  /** 有令牌但 /me 尚未返回时，profileCompleted 的默认 false 不代表需要建档。 */
  static destination(vm: AppViewModel): string {
    const state = vm.data
    if (!state.sessionLoaded) return ''
    if (!state.accessToken) return 'pages/AuthPage'
    if (!state.sessionReady || !state.user?.id) return ''
    return state.profileCompleted ? 'pages/MainPage' : 'pages/OnboardingPage'
  }
}
