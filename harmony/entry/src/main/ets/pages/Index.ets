/**
 * Splash — two heart petals approach, tips meet, rotate ±15° → logo.
 * Timing keeps the Android splash sequence, shortened to 3.5s so store cold-start can finish under 4s.
 */
import { AppNav, finishAction, PageScope } from '../core/nav/AppNav'
import { SessionStartup } from '../core/auth/SessionStartup'
import { AppViewModel } from '../core/data/AppViewModel'
import { Colors, CoupleMood } from '../core/design/Theme'
import type { MoodPalette } from '../core/design/Theme'
import { LoverAppName } from '../core/design/LoverBrand'
import { Fonts } from '../core/design/Fonts'
import { ensureBrandFonts, resetBrandFontsFlag } from '../core/design/BrandFonts'
import { curves } from '@kit.ArkUI'
import {
  SplashHeartStage,
  SPLASH_SVG_SIZE,
  SPLASH_APPROACH_DELAY_MS,
  SPLASH_APPROACH_DUR_MS,
  SPLASH_IMPACT_MS,
  SPLASH_TOTAL_MS,
  SPLASH_STAGE_GAP,
  SPLASH_SCALE_DUR_MS,
  SPLASH_FADE_MS,
  SPLASH_FADE_LEFT_LEAD_MS,
  SPLASH_FADE_RIGHT_LEAD_MS,
  SPLASH_RIGHT_STAGGER_MS,
  SPLASH_ROTATE_MS,
  SPLASH_GLOW_MS,
  SPLASH_RIPPLE_MS,
  SPLASH_RIPPLE2_DELAY_MS,
  SPLASH_RIPPLE3_DELAY_MS,
  SPLASH_WORD_DELAY_MS,
  SPLASH_WORD_MS,
  SPLASH_WASH_MS,
} from './SplashHearts'

@Entry
@Component
struct Index {
  @State mood: MoodPalette = CoupleMood
  @State fontEpoch: number = 0
  @State rootOpacity: number = 1
  @State leftX: number = -SPLASH_SVG_SIZE * 0.95
  @State rightX: number = SPLASH_SVG_SIZE * 0.95
  @State leftOpacity: number = 0
  @State rightOpacity: number = 0
  @State leftRotate: number = 0
  @State rightRotate: number = 0
  @State leftScaleT: number = 0
  @State rightScaleT: number = 0
  @State wordOpacity: number = 0
  @State wordY: number = 14
  @State ripple1: number = 0
  @State ripple2: number = 0
  @State ripple3: number = 0
  @State glowT: number = 0
  @State washPulse: number = 0.94
  @State splashDone: boolean = false
  @State failure: string = ''
  private page: PageScope = new PageScope()
  private timers: number[] = []
  private vm: AppViewModel | null = null
  private restoring: boolean = false
  private navigating: boolean = false
  private splashStarted: boolean = false

  aboutToAppear(): void {
    resetBrandFontsFlag()
    ensureBrandFonts()
    this.fontEpoch += 1
    finishAction(this.startSessionRestore())
  }

  onPageShow(): void {
    this.page.show()
    if (!this.splashStarted) {
      this.splashStarted = true
      this.loopWash(true)
      this.runSplash()
    } else if (!this.splashDone) {
      // 切回前台时不重播开屏，也不让半途暂停的淡出动画留下白屏。
      this.finishSplash()
    } else {
      this.tryNavigate()
    }
  }

  onPageHide(): void {
    this.page.hide()
    this.clearTimers()
  }

  aboutToDisappear(): void {
    this.page.dispose()
    this.clearTimers()
  }

  private schedule(action: () => void, delay: number): void {
    const epoch = this.page.epoch
    this.timers.push(setTimeout(() => {
      if (this.page.current(epoch)) action()
    }, delay))
  }

  private clearTimers(): void {
    this.timers.forEach((id: number) => clearTimeout(id))
    this.timers = []
  }

  private finishSplash(): void {
    this.clearTimers()
    this.splashDone = true
    this.tryNavigate()
  }

  private async startSessionRestore(): Promise<void> {
    if (this.restoring || this.navigating || this.page.disposed) return
    this.restoring = true
    this.failure = ''
    this.vm = null
    try {
      const vm = SessionStartup.initialize()
      this.vm = vm
      await vm.restoreSession()
    } catch (_e) {
      if (!this.page.disposed) {
        this.failure = this.vm ? '无法恢复登录，请检查网络后重试' : '应用初始化失败，请重试'
      }
    } finally {
      this.restoring = false
    }
    this.tryNavigate()
  }

  private animTo(duration: number, curve: Curve, update: () => void): void {
    try {
      this.getUIContext().animateTo({ duration: duration, curve: curve }, update)
    } catch (_e) {
      update()
    }
  }

  private animBezier(duration: number, x1: number, y1: number, x2: number, y2: number,
    update: () => void): void {
    try {
      this.getUIContext().animateTo({
        duration: duration,
        curve: curves.cubicBezierCurve(x1, y1, x2, y2),
      }, update)
    } catch (_e) {
      update()
    }
  }

  private loopWash(toHigh: boolean): void {
    const target = toHigh ? 1.1 : 0.94
    this.animBezier(SPLASH_WASH_MS, 0.4, 0, 0.2, 1, () => {
      this.washPulse = target
    })
    this.schedule(() => this.loopWash(!toHigh), SPLASH_WASH_MS)
  }

  runSplash(): void {
    // 1) Fade petals in
    this.schedule(() => {
      this.animTo(SPLASH_FADE_MS, Curve.EaseOut, () => {
        this.leftOpacity = 1
      })
    }, SPLASH_APPROACH_DELAY_MS - SPLASH_FADE_LEFT_LEAD_MS)
    this.schedule(() => {
      this.animTo(SPLASH_FADE_MS, Curve.EaseOut, () => {
        this.rightOpacity = 1
      })
    }, SPLASH_APPROACH_DELAY_MS - SPLASH_FADE_RIGHT_LEAD_MS)

    // 2) Approach from sides → tips meet at center
    this.schedule(() => {
      this.animBezier(SPLASH_APPROACH_DUR_MS, 0.33, 0, 0.2, 1, () => {
        this.leftX = 0
      })
    }, SPLASH_APPROACH_DELAY_MS)
    this.schedule(() => {
      this.animBezier(SPLASH_APPROACH_DUR_MS, 0.33, 0, 0.2, 1, () => {
        this.rightX = 0
      })
    }, SPLASH_APPROACH_DELAY_MS + SPLASH_RIGHT_STAGGER_MS)

    // 3) Impact: rotate ±15° + bounce + glow/ripples
    this.schedule(() => {
      this.animBezier(SPLASH_ROTATE_MS, 0.34, 1.56, 0.64, 1, () => {
        this.leftRotate = 15
      })
      this.animBezier(SPLASH_ROTATE_MS, 0.34, 1.56, 0.64, 1, () => {
        this.rightRotate = -15
      })
      this.animTo(SPLASH_SCALE_DUR_MS, Curve.Linear, () => {
        this.leftScaleT = 1
      })
      this.animTo(SPLASH_GLOW_MS, Curve.FastOutSlowIn, () => {
        this.glowT = 1
      })
      this.animBezier(SPLASH_RIPPLE_MS, 0.22, 1, 0.36, 1, () => {
        this.ripple1 = 1
      })
    }, SPLASH_IMPACT_MS)

    this.schedule(() => {
      this.animTo(SPLASH_SCALE_DUR_MS, Curve.Linear, () => {
        this.rightScaleT = 1
      })
    }, SPLASH_IMPACT_MS + SPLASH_RIGHT_STAGGER_MS)

    this.schedule(() => {
      this.animBezier(SPLASH_RIPPLE_MS, 0.22, 1, 0.36, 1, () => {
        this.ripple2 = 1
      })
    }, SPLASH_IMPACT_MS + SPLASH_RIPPLE2_DELAY_MS)
    this.schedule(() => {
      this.animBezier(SPLASH_RIPPLE_MS, 0.22, 1, 0.36, 1, () => {
        this.ripple3 = 1
      })
    }, SPLASH_IMPACT_MS + SPLASH_RIPPLE3_DELAY_MS)

    // 4) Wordmark
    this.schedule(() => {
      this.animBezier(SPLASH_WORD_MS, 0.22, 1, 0.36, 1, () => {
        this.wordOpacity = 1
        this.wordY = 0
      })
    }, SPLASH_IMPACT_MS + SPLASH_WORD_DELAY_MS)

    // 5) Fade out → navigate
    this.schedule(() => {
      this.animTo(Math.floor(SPLASH_TOTAL_MS * 0.18), Curve.FastOutSlowIn, () => {
        this.rootOpacity = 0
      })
    }, Math.floor(SPLASH_TOTAL_MS * 0.82))

    this.schedule(() => this.finishSplash(), SPLASH_TOTAL_MS)
  }

  tryNavigate(): void {
    if (!this.page.visible || !this.splashDone || this.restoring || this.navigating || this.failure || !this.vm) {
      return
    }
    const destination = SessionStartup.destination(this.vm)
    if (!destination) {
      this.failure = '无法加载个人资料，请检查网络后重试'
      return
    }
    this.navigating = true
    finishAction(AppNav.replaceChecked(destination).then((ok: boolean) => {
      if (ok) {
        SessionStartup.complete()
      } else if (!this.page.disposed) {
        this.navigating = false
        this.failure = '打开页面失败，请重试'
      }
    }))
  }

  build() {
    Stack() {
      if (!this.splashDone) {
        this.Splash()
      } else if (this.failure.length > 0) {
        Column({ space: 16 }) {
          Text(this.failure).fontSize(15).fontColor(Colors.stone)
          Button('重试')
            .backgroundColor(this.mood.soft)
            .fontColor(Colors.white)
            .onClick(() => finishAction(this.startSessionRestore()))
        }
        .padding(24)
      } else {
        LoadingProgress().width(48).height(48).color(this.mood.soft)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Colors.warmBackground)
  }

  @Builder
  Splash() {
    Stack() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(Colors.warmBackground)

      Column()
        .width(520)
        .height(520)
        .borderRadius(260)
        .radialGradient({
          center: [260, 260],
          radius: 260,
          colors: [
            ['rgba(255,232,236,0.9)', 0],
            ['rgba(255,244,245,0.5)', 0.3],
            ['rgba(255,252,251,0.25)', 0.58],
            ['rgba(255,252,251,0.06)', 0.85],
            ['rgba(255,252,251,0)', 1],
          ],
        })
        .scale({ x: this.washPulse * 0.75, y: this.washPulse * 0.75 })
        .markAnchor({ x: '50%', y: '50%' })
        .position({ x: '50%', y: '50%' })
        .translate({ y: -44 })
        .hitTestBehavior(HitTestMode.None)

      Column({ space: SPLASH_STAGE_GAP }) {
        SplashHeartStage({
          leftX: this.leftX,
          rightX: this.rightX,
          leftOpacity: this.leftOpacity,
          rightOpacity: this.rightOpacity,
          leftRotate: this.leftRotate,
          rightRotate: this.rightRotate,
          leftScaleT: this.leftScaleT,
          rightScaleT: this.rightScaleT,
          ripple1: this.ripple1,
          ripple2: this.ripple2,
          ripple3: this.ripple3,
          glowT: this.glowT,
        })

        Column({ space: 8 }) {
          LoverAppName({ mood: this.mood, fontSize: 60, fontEpoch: this.fontEpoch })
          Text('TWO HEARTS · ONE WORLD')
            .fontSize(9)
            .fontFamily(Fonts.LATO_LIGHT)
            .fontColor('#D6D3D1')
            .letterSpacing(4)
            .fontWeight(FontWeight.Lighter)
        }
        .opacity(this.wordOpacity)
        .translate({ y: this.wordY })
        .alignItems(HorizontalAlign.Center)
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .width('100%')
      .height('100%')
      .clip(false)
    }
    .width('100%')
    .height('100%')
    .opacity(this.rootOpacity)
    .clip(false)
  }
}
