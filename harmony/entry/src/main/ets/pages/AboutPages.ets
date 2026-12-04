import { common, Want } from '@kit.AbilityKit'
import { promptAction } from '@kit.ArkUI'
import { webview } from '@kit.ArkWeb'
import { AppViewModel } from '../core/data/AppViewModel'
import { Fonts } from '../core/design/Fonts'
import { SoftTextField } from '../core/design/SoftInputs'
import { Colors, FontSizes, Radii } from '../core/design/Theme'
import type { MoodPalette } from '../core/design/Theme'

@Component
export struct LegalDocumentPage {
  @Prop mood: MoodPalette
  @Prop title: string = ''
  @Prop url: string = ''
  onBack: () => void = () => {}
  private controller: webview.WebviewController = new webview.WebviewController()

  build() {
    Column() {
      Row() {
        Text('←')
          .fontSize(22)
          .fontColor(this.mood.accent)
          .width(40)
          .height(40)
          .textAlign(TextAlign.Center)
          .onClick(() => { this.onBack() })
        Text(this.title)
          .fontSize(FontSizes.headlineMedium)
          .fontFamily(Fonts.GARAMOND)
          .fontColor(this.mood.accent)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ top: 8, right: 16, bottom: 4 })
      Web({ src: this.url, controller: this.controller })
        .javaScriptAccess(false)
        .domStorageAccess(false)
        .fileAccess(false)
        .layoutWeight(1)
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.mood.background)
  }
}

@Component
export struct FeedbackPage {
  @Prop mood: MoodPalette
  onBack: () => void = () => {}
  @State name: string = ''
  @State contact: string = ''
  @State message: string = ''
  @State sending: boolean = false
  private vm: AppViewModel = AppViewModel.getInstance()

  build() {
    Column() {
      Scroll() {
        Column({ space: 12 }) {
          Text('返回')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .padding({ top: 8, bottom: 4 })
            .onClick(() => { this.onBack() })
          Text('如果你有好的想法')
            .fontSize(FontSizes.headlineMedium)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(this.mood.accent)
            .width('100%')
          Text('你觉得哪里别扭、缺了什么、或哪一句写得不对，都可以寄过来。')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.onSurface)
            .width('100%')
          Text('如果有好的建议，也可以直接发邮件联系我们。')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.onSurface)
            .width('100%')
          Text('zhouzhuheyuan@zzhysmart.cn')
            .fontSize(FontSizes.bodyLarge)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.accent)
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
            .onClick(() => { this.openMail() })
          SoftTextField({
            mood: this.mood,
            label: '怎么称呼你  选填',
            placeholder: '可以不填',
            value: $name,
            maxLength: 40,
          })
          SoftTextField({
            mood: this.mood,
            label: '邮箱或手机  必填',
            placeholder: '用于回复',
            value: $contact,
            maxLength: 80,
          })
          Text('想说的话  必填，最多 1000 字')
            .fontSize(FontSizes.bodySmall)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.accent)
            .width('100%')
          TextArea({ placeholder: '哪里别扭、缺了什么，或者哪一句写得不对。', text: this.message })
            .height(140)
            .maxLength(1000)
            .fontSize(FontSizes.bodyLarge)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.onSurface)
            .caretColor(this.mood.soft)
            .backgroundColor(Colors.white)
            .borderRadius(Radii.small)
            .border({ width: 1, color: this.mood.softOutline })
            .padding(14)
            .width('100%')
            .onChange((value: string) => { this.message = value })
          Text(`${this.message.length} / 1000`)
            .fontSize(FontSizes.bodySmall)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .width('100%')
            .textAlign(TextAlign.End)
          Button(this.sending ? '正在寄出' : '寄出')
            .width('100%')
            .height(48)
            .borderRadius(22)
            .enabled(!this.sending)
            .backgroundColor(this.mood.soft)
            .fontColor(Colors.white)
            .fontFamily(Fonts.LATO)
            .margin({ top: 8, bottom: 24 })
            .onClick(() => { void this.send() })
        }
        .width('100%')
        .padding({ left: 24, right: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.mood.background)
  }

  private openMail(): void {
    const context = getContext(this) as common.UIAbilityContext
    const want: Want = {
      action: 'ohos.want.action.sendToData',
      uri: 'mailto:zhouzhuheyuan@zzhysmart.cn'
    }
    context.startAbility(want).catch(() => {
      promptAction.showToast({ message: '可以长按邮箱复制' })
    })
  }

  private async send(): Promise<void> {
    const contact = this.contact.trim()
    const message = this.message.trim()
    if (contact.length === 0) {
      promptAction.showToast({ message: '请填写邮箱或手机' })
      return
    }
    if (message.length === 0) {
      promptAction.showToast({ message: '请写下想说的话' })
      return
    }
    this.sending = true
    try {
      await this.vm.repository.submitFeedback(this.name.trim(), contact, message)
      promptAction.showToast({ message: '已寄出' })
      this.onBack()
    } catch (error) {
      const text = error instanceof Error ? error.message : '没有寄出，请稍后再试'
      promptAction.showToast({ message: text })
    }
    this.sending = false
  }
}
