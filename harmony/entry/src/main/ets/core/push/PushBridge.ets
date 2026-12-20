/** Push Kit 的 token，登录后上传，退出时清掉。 */
export class PushBridge {
  static registrationId: string = ''
  static onNotification: (() => void) | null = null

  static notifyArrived(): void {
    PushBridge.onNotification?.()
  }
}
