/**
 * Aliyun PNVS one-click login (Harmony).
 * Requires `numberauth_standard` har — see entry/libs/README.md.
 */
import { common } from '@kit.AbilityKit'
import { display } from '@kit.ArkUI'
import { hilog } from '@kit.PerformanceAnalysisKit'
import PhoneNumberAuthHelper, {
  TokenResultListener,
  AuthUiConfig,
} from 'numberauth_standard'

const TAG = 'PnvsAuth'
const DOMAIN = 0x0002
const CARD_COLOR = '#FFFCFB'
const BUTTON_COLOR = '#E88998'
const STONE_COLOR = '#857A78'
const INK_COLOR = '#332927'

export type PnvsTokenCallback = (ok: boolean, tokenOrMsg: string) => void

class PnvsCardMetrics {
  widthVp: number = 360
  heightVp: number = 400
  buttonWidthVp: number = 312
}

/** 授权页改成贴底卡片后，盖住 SDK 默认 Logo，避免挡住号码和按钮。 */
@Builder
function PnvsBottomCardChrome() {
  RelativeContainer() {
    Column()
      .width('100%')
      .height('100%')
      .backgroundColor(CARD_COLOR)
      .borderRadius({ topLeft: 28, topRight: 28, bottomLeft: 0, bottomRight: 0 })
      .hitTestBehavior(HitTestMode.None)

    Column()
      .width(96)
      .height(96)
      .backgroundColor(CARD_COLOR)
      .alignRules({
        middle: { anchor: '__container__', align: HorizontalAlign.Center },
        top: { anchor: '__container__', align: VerticalAlign.Top },
      })
      .margin({ top: 112 })
      .zIndex(20)
      .hitTestBehavior(HitTestMode.None)
  }
  .width('100%')
  .height('100%')
  .hitTestBehavior(HitTestMode.None)
}

class LoginTokenListener implements TokenResultListener {
  private helperRef: PhoneNumberAuthHelper | undefined = undefined
  private callback: PnvsTokenCallback | undefined
  private pageOpened: boolean = false

  constructor(callback: PnvsTokenCallback) {
    this.callback = callback
  }

  bindHelper(helper: PhoneNumberAuthHelper): void {
    this.helperRef = helper
  }

  private finish(ok: boolean, value: string): void {
    // quitLoginPage 也可能同步触发取消事件，先摘下回调再关闭授权页。
    const callback = this.callback
    if (!callback) return
    this.callback = undefined
    this.close(ok || this.pageOpened)
    callback(ok, value)
  }

  dispose(): void {
    this.callback = undefined
    this.close(this.pageOpened)
  }

  private close(quit: boolean): void {
    const helper = this.helperRef
    this.helperRef = undefined
    if (!helper) return
    try {
      helper.clearAuthListener()
      if (quit) helper.quitLoginPage().catch(() => {})
    } catch (_e) {
      // SDK 已关闭授权页。
    }
  }

  onSuccess(msg: string): void {
    if (!this.callback) return
    try {
      const result: Record<string, Object> = JSON.parse(msg) as Record<string, Object>
      const code: string = `${result['_code'] ?? result['code'] ?? ''}`
      const token: string = `${result['_token'] ?? result['token'] ?? ''}`.trim()
      if (code === '600001') {
        this.pageOpened = true
        return
      }
      if (code === '600000' && token.length > 0) {
        this.finish(true, token)
        return
      }
      if (code === '700000' || code === '700001') {
        this.finish(false, '已取消本机号登录')
        return
      }
      this.finish(false, '本机号登录失败，请使用短信验证码')
    } catch {
      this.finish(false, '本机号登录解析失败')
    }
  }

  onFailure(ret: string): void {
    if (!this.callback) return
    if (ret.length > 0) {
      try {
        const result = JSON.parse(ret) as Record<string, Object>
        const code = `${result['_code'] ?? result['code'] ?? ret}`
        if (code === '700000' || code === '700001') {
          this.finish(false, '已取消本机号登录')
          return
        }
      } catch (_e) {
        // 非结构化 SDK 错误不展示原文。
      }
    }
    this.finish(false, '本机号登录失败，请使用短信验证码')
  }
}

export class PnvsAuthHelper {
  private listener: LoginTokenListener | undefined = undefined
  private prepared: boolean = false
  private context: common.UIAbilityContext | undefined = undefined
  private secretInfo: string = ''
  private privacyUrl: string = ''
  private termsUrl: string = ''

  dispose(): void {
    this.listener?.dispose()
    this.listener = undefined
    this.context = undefined
    this.secretInfo = ''
    this.prepared = false
  }

  prepare(
    context: common.UIAbilityContext,
    secretInfo: string,
    privacyUrl: string,
    termsUrl: string,
  ): boolean {
    this.context = context
    this.secretInfo = secretInfo
    this.privacyUrl = privacyUrl
    this.termsUrl = termsUrl
    if (secretInfo.length === 0) {
      this.prepared = false
      return false
    }
    try {
      const noop: LoginTokenListener = new LoginTokenListener((_ok: boolean, _msg: string) => {
      })
      const helper: PhoneNumberAuthHelper = PhoneNumberAuthHelper.getInstance(context, noop)
      helper.setAuthSDKInfo(secretInfo)
      helper.setAuthConfig(PnvsAuthHelper.buildUiConfig(privacyUrl, termsUrl))
      helper.setDialog(true)
      try {
        helper.checkEnvAvailable(1)
      } catch {
        // best-effort
      }
      this.prepared = true
      return true
    } catch {
      hilog.error(DOMAIN, TAG, 'prepare failed')
      this.prepared = false
      return false
    }
  }

  getLoginToken(timeoutMs: number, onResult: PnvsTokenCallback): void {
    if (!this.prepared || !this.context || this.secretInfo.length === 0) {
      onResult(false, '本机号登录不可用，请使用短信验证码')
      return
    }
    this.listener?.dispose()
    const listener = new LoginTokenListener(onResult)
    this.listener = listener
    try {
      const helper: PhoneNumberAuthHelper = PhoneNumberAuthHelper.getInstance(this.context, listener)
      listener.bindHelper(helper)
      helper.setAuthListener(listener)
      helper.setAuthSDKInfo(this.secretInfo)
      helper.setAuthConfig(PnvsAuthHelper.buildUiConfig(this.privacyUrl, this.termsUrl))
      helper.setDialog(true)
      helper.getLoginToken(timeoutMs).catch(() => listener.onFailure(''))
    } catch {
      listener.onFailure('')
    }
  }

  /**
   * 对齐安卓底部卡片：宽铺满、高 min(440, 62% 屏高) 且不少于 360。
   * 必须显式配置掩码/按钮/协议栏相对布局，否则默认偏移为 0。
   * 自定义协议文案不要自带《》，SDK 会用 vendorPrivacyPrefix/Suffix 再包一层。
   */
  private static buildUiConfig(privacyUrl: string, termsUrl: string): AuthUiConfig {
    const config: AuthUiConfig = new AuthUiConfig()
    const card = PnvsAuthHelper.cardMetrics()

    config.dialogWidth = '100%'
    config.dialogHeight = card.heightVp
    config.dialogAlignment = DialogAlignment.Bottom
    config.dialogAutoCancel = true
    config.loginPageComponent = wrapBuilder(PnvsBottomCardChrome)

    // 手机掩码：对齐安卓 number offset 84、字号 28
    config.numberMargin = { top: 84 }
    config.numberFontSize = 28
    config.numberFontColor = INK_COLOR
    config.numberFontIsBold = true
    config.numberAlignRuleOption = {
      middle: { anchor: '__container__', align: HorizontalAlign.Center },
      top: { anchor: '__container__', align: VerticalAlign.Top },
    }

    // 登录按钮：对齐安卓 offset 168、高 52、文案「一键登录」
    config.loginBtnText = '一键登录'
    config.loginBtnMargin = { left: 24, top: 168, right: 24 }
    config.loginBtnWidth = card.buttonWidthVp
    config.loginBtnHeight = 52
    config.loginBtnFontSize = 16
    config.loginBtnFontColor = Color.White
    config.loginBtnBackGroundColor = BUTTON_COLOR
    config.loginBtnDisableFontColor = Color.White
    config.loginBtnDisableBackGroundColor = BUTTON_COLOR
    config.loginBtnBorder = 22
    config.loginBtnAlignRuleOption = {
      middle: { anchor: '__container__', align: HorizontalAlign.Center },
      top: { anchor: '__container__', align: VerticalAlign.Top },
    }

    // 协议复选框紧跟在一键登录按钮下方，不贴卡片底部
    config.privacyCbWidth = 18
    config.privacyCbHeight = 18
    config.privacyCbMargin = { left: 24, top: 16 }
    config.privacyCbIsOn = false
    config.privacyCbSelectColor = BUTTON_COLOR
    config.privacyCbTipText = '请先勾选同意协议'
    config.privacyCbAlignRuleOption = {
      left: { anchor: '__container__', align: HorizontalAlign.Start },
      top: { anchor: 'loginBtn', align: VerticalAlign.Bottom },
    }

    config.privacyMargin = { left: 48, right: 24 }
    config.privacyAlignRuleOption = {
      left: { anchor: '__container__', align: HorizontalAlign.Start },
      top: { anchor: 'clause_checkBox', align: VerticalAlign.Top },
    }
    config.privacyFontSize = 12
    config.privacyFontColor = STONE_COLOR
    config.privacySpanBeforeText = '我已阅读并同意'
    config.privacySpanEndText = ''
    config.privacySpanOneText = '隐私政策'
    config.privacySpanOneUrl = privacyUrl
    config.privacySpanOneFontSize = 12
    config.privacySpanOneFontColor = BUTTON_COLOR
    config.privacySpanTwoText = '用户协议'
    config.privacySpanTwoUrl = termsUrl
    config.privacySpanTwoFontSize = 12
    config.privacySpanTwoFontColor = BUTTON_COLOR
    config.vendorPrivacyPrefix = '《'
    config.vendorPrivacySuffix = '》'

    // 未勾选协议时弹出确认框，点同意后由 SDK 勾选并直接登录
    config.needShowPrivacyAlert = true
    config.privacyAlertAutoCancel = true
    config.privacyAlertAlignment = DialogAlignment.Center
    config.privacyAlertWidth = 300
    config.privacyAlertHeight = 268
    config.privacyAlertMaskColor = '#73000000'
    config.privacyAlertBackgroundColor = CARD_COLOR
    config.privacyAlertBorderRadius = 20
    config.privacyAlertTitleText = '请阅读并同意以下条款'
    config.privacyAlertTitleFontColor = INK_COLOR
    config.privacyAlertTitleFontSize = 16
    config.privacyAlertContentVisibility = Visibility.Visible
    config.privacyAlertContentLineHeight = 20
    config.privacyAlertContentMargin = { left: 20, top: 12, right: 20 }
    config.privacyAlertContentAlignRuleOption = {
      top: { anchor: 'prvacy_title', align: VerticalAlign.Bottom },
      middle: { anchor: '__container__', align: HorizontalAlign.Center },
    }
    config.privacyAlertSpanBeforeText = '我已阅读并同意'
    config.privacyAlertSpanBeforeFontSize = 13
    config.privacyAlertSpanBeforeFontColor = STONE_COLOR
    config.privacyAlertSpanOneText = '隐私政策'
    config.privacyAlertSpanOneUrl = privacyUrl
    config.privacyAlertSpanOneFontSize = 13
    config.privacyAlertSpanOneFontColor = BUTTON_COLOR
    config.privacyAlertSpanTwoText = '用户协议'
    config.privacyAlertSpanTwoUrl = termsUrl
    config.privacyAlertSpanTwoFontSize = 13
    config.privacyAlertSpanTwoFontColor = BUTTON_COLOR
    config.privacyAlertOperatorFontColor = BUTTON_COLOR
    config.privacyAlertOperatorFontSize = 13
    config.privacyAlertConfirmBtnText = '同意并登录'
    config.privacyAlertConfirmBtnVisibility = Visibility.Visible
    config.privacyAlertConfirmBtnFontSize = 16
    config.privacyAlertConfirmBtnFontColor = Color.White
    config.privacyAlertConfirmBtnBackGroundColor = BUTTON_COLOR
    config.privacyAlertConfirmBtnBorder = 22
    config.privacyAlertConfirmBtnWidth = '80%'
    config.privacyAlertConfirmBtnHeight = 44
    // 按钮行高度是自适应的，贴底会把按钮挤出确认框。按 SDK 默认在这一行里垂直居中。
    config.privacyAlertConfirmBtnMargin = { top: 8, bottom: 16 }
    config.privacyAlertConfirmBtnAlignRuleOption = {
      middle: { anchor: '__container__', align: HorizontalAlign.Center },
      center: { anchor: '__container__', align: VerticalAlign.Center },
    }
    config.privacyAlertCancelBtnText = '取消'
    config.privacyAlertCancelBtnFontColor = STONE_COLOR
    config.privacyAlertCancelBtnBackGroundColor = CARD_COLOR
    config.privacyAlertCancelBtnBorderColor = CARD_COLOR
    config.privacyAlertCancelBtnVisibility = Visibility.None

    return config
  }

  private static cardMetrics(): PnvsCardMetrics {
    const metrics = new PnvsCardMetrics()
    try {
      const screen = display.getDefaultDisplaySync()
      const density = screen.densityPixels > 0 ? screen.densityPixels : 1
      const widthVp = screen.width / density
      const heightVp = screen.height / density
      metrics.widthVp = widthVp > 0 ? widthVp : 360
      let cardHeight = Math.min(440, heightVp * 0.62)
      if (cardHeight < 360) {
        cardHeight = 360
      }
      if (cardHeight > heightVp && heightVp > 0) {
        cardHeight = heightVp
      }
      metrics.heightVp = cardHeight
    } catch (_e) {
      metrics.widthVp = 360
      metrics.heightVp = 400
    }
    metrics.buttonWidthVp = Math.max(metrics.widthVp - 48, metrics.widthVp / 2)
    return metrics
  }
}
