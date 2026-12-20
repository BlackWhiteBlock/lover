/** Push Kit 的 token，登录后上传，退出时清掉。 */
export class PushBridge {
  static registrationId: string = ''
  static pendingTarget: string = ''
  static onNotification: ((target?: string) => void) | null = null

  static notifyArrived(target?: string): void {
    if (target) PushBridge.pendingTarget = target
    PushBridge.onNotification?.(target)
  }
}
