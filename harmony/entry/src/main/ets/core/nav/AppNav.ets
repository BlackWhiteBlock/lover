/**
 * Thin navigation helper + typed route params (ArkTS forbids untyped object literals).
 */
import { router, promptAction } from '@kit.ArkUI'
import { Colors } from '../design/Theme'

export class MediaDetailParams {
  mediaId: string = ''

  constructor(mediaId: string) {
    this.mediaId = mediaId
  }
}

export class LetterDetailParams {
  letterId: string = ''
  playOpenAnimation: boolean = false

  constructor(letterId: string, playOpenAnimation: boolean = false) {
    this.letterId = letterId
    this.playOpenAnimation = playOpenAnimation
  }
}

export class AnniversaryComposeParams {
  id: string = ''

  constructor(id: string = '') {
    this.id = id
  }
}

class RouterJumpOptions {
  url: string = ''
  params?: Object

  constructor(url: string, params?: Object) {
    this.url = url
    this.params = params
  }
}

class DialogButtonOption {
  text: string = ''
  color: string = ''

  constructor(text: string, color: string) {
    this.text = text
    this.color = color
  }
}

class ShowDialogOptions {
  title: string = ''
  message: string = ''
  buttons: DialogButtonOption[] = []

  constructor(title: string, message: string, buttons: DialogButtonOption[]) {
    this.title = title
    this.message = message
    this.buttons = buttons
  }
}

class ToastOption {
  message: string = ''
  duration: number = 2500

  constructor(message: string, duration: number = 2500) {
    this.message = message
    this.duration = duration
  }
}

/** 仅用于错误已由 VM 通知条或页面处理的事件入口。void 本身不会消费 rejection。 */
export function finishAction(action: Promise<void>): void {
  action.catch(() => {})
}

/** 页面被覆盖后，即使再回到栈顶也不能执行上一次显示期间的返回操作。 */
export class PageScope {
  visible: boolean = false
  disposed: boolean = false
  epoch: number = 0

  show(): void {
    this.visible = true
  }

  hide(): void {
    this.visible = false
    this.epoch++
  }

  dispose(): void {
    this.hide()
    this.disposed = true
  }

  current(epoch: number): boolean {
    return this.visible && !this.disposed && this.epoch === epoch
  }

  back(epoch?: number): void {
    if (this.current(epoch ?? this.epoch)) {
      this.hide()
      if (!AppNav.tryBack()) this.show()
    }
  }
}

export class AppNav {
  static async replaceChecked(url: string, params?: Object): Promise<boolean> {
    try {
      await router.replaceUrl(new RouterJumpOptions(url, params))
      return true
    } catch (_e) {
      return false
    }
  }

  static replace(url: string, params?: Object): void {
    finishAction(AppNav.replaceChecked(url, params).then((ok: boolean) => {
      if (!ok) AppDialog.toast('打开页面失败，请重试')
    }))
  }

  static push(url: string, params?: Object): void {
    try {
      router.pushUrl(new RouterJumpOptions(url, params)).catch(() => {
        AppDialog.toast('打开页面失败，请重试')
      })
    } catch (_e) {
      AppDialog.toast('打开页面失败，请重试')
    }
  }

  static pushMediaDetail(mediaId: string): void {
    AppNav.push('pages/MediaDetailPage', new MediaDetailParams(mediaId))
  }

  static replaceMediaDetail(mediaId: string): void {
    AppNav.replace('pages/MediaDetailPage', new MediaDetailParams(mediaId))
  }

  static pushMediaEdit(mediaId: string): void {
    AppNav.push('pages/MediaEditPage', new MediaDetailParams(mediaId))
  }

  static pushLetterDetail(letterId: string, playOpenAnimation: boolean = false): void {
    AppNav.push('pages/LetterDetailPage', new LetterDetailParams(letterId, playOpenAnimation))
  }

  static pushAnniversaryCompose(id: string = ''): void {
    if (id.length > 0) {
      AppNav.push('pages/AnniversaryComposePage', new AnniversaryComposeParams(id))
    } else {
      AppNav.push('pages/AnniversaryComposePage')
    }
  }

  static back(): void {
    AppNav.tryBack()
  }

  static tryBack(): boolean {
    try {
      router.back()
      return true
    } catch (_e) {
      AppDialog.toast('返回失败，请重试')
      return false
    }
  }

  static params<T extends Object>(): T | undefined {
    return router.getParams() as T | undefined
  }
}

export class AppDialog {
  static async confirm(
    title: string,
    message: string,
    confirmText: string = '确定',
    cancelText: string = '取消',
  ): Promise<boolean> {
    try {
      const cancelBtn = new DialogButtonOption(cancelText, Colors.stone)
      const confirmBtn = new DialogButtonOption(confirmText, Colors.error)
      const buttons: DialogButtonOption[] = [cancelBtn, confirmBtn]
      const options = new ShowDialogOptions(title, message, buttons)
      const result = await promptAction.showDialog(options)
      return result.index === 1
    } catch (_e) {
      return false
    }
  }

  static toast(message: string, duration: number = 2500): void {
    try {
      promptAction.showToast(new ToastOption(message, duration))
    } catch (_e) {
      // ignore
    }
  }

  static notice(title: string, message: string, buttonText: string = '知道了'): void {
    finishAction(AppDialog.showNotice(title, message, buttonText))
  }

  private static async showNotice(title: string, message: string, buttonText: string): Promise<void> {
    try {
      const button = new DialogButtonOption(buttonText, Colors.deepRose)
      const options = new ShowDialogOptions(title, message, [button])
      await promptAction.showDialog(options)
    } catch (_e) {
      // ignore
    }
  }
}
