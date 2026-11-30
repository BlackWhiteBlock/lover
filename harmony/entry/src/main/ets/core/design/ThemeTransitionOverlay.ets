/**
 * Solo → couple reveal (~3.3s). Timing follows Android ThemeTransitionOverlay.
 * Hearts use the same petal asset as splash; logo is lover_logo.
 */
import { CoupleMood } from './Theme'
import { Fonts } from './Fonts'
import { LoverLogo } from './LoverBrand'

@Component
export struct ThemeTransitionOverlay {
  @Prop @Watch('onVisible') visible: boolean = false
  onComplete: () => void = () => {}
  @State rootOpacity: number = 1
  @State leftX: number = -160
  @State rightX: number = 160
  @State heartOpacity: number = 0
  @State heartScale: number = 0.8
  @State fillScale: number = 0
  @State fillOpacity: number = 0
  @State logoOpacity: number = 0
  @State logoScale: number = 0.6
  @State textOpacity: number = 0
  @State textY: number = 16
  private started: boolean = false
  private timers: number[] = []

  aboutToAppear(): void {
    if (this.visible) {
      this.play()
    }
  }

  aboutToDisappear(): void {
    this.clearTimers()
  }

  onVisible(): void {
    if (this.visible) {
      this.play()
    }
  }

  private clearTimers(): void {
    for (let i = 0; i < this.timers.length; i++) {
      clearTimeout(this.timers[i])
    }
    this.timers = []
  }

  private later(ms: number, fn: () => void): void {
    const id = setTimeout(fn, ms)
    this.timers.push(id)
  }

  private anim(duration: number, update: () => void): void {
    try {
      this.getUIContext().animateTo({ duration: duration, curve: Curve.FastOutSlowIn }, update)
    } catch (_e) {
      update()
    }
  }

  private play(): void {
    if (this.started) {
      return
    }
    this.started = true
    this.rootOpacity = 1
    this.leftX = -160
    this.rightX = 160
    this.heartOpacity = 0
    this.heartScale = 0.8
    this.fillScale = 0.2
    this.fillOpacity = 0
    this.logoOpacity = 0
    this.logoScale = 0.6
    this.textOpacity = 0
    this.textY = 16

    this.anim(300, () => {
      this.heartOpacity = 1
    })
    this.anim(900, () => {
      this.leftX = -26
      this.heartScale = 1
    })
    this.later(50, () => {
      this.anim(900, () => {
        this.rightX = 26
      })
    })

    this.later(900, () => {
      this.anim(250, () => {
        this.heartScale = 1.4
      })
    })

    this.later(1050, () => {
      this.anim(900, () => {
        this.fillScale = 18
        this.fillOpacity = 1
      })
      this.anim(250, () => {
        this.heartOpacity = 0
        this.heartScale = 0.3
      })
    })

    this.later(1200, () => {
      this.anim(500, () => {
        this.logoOpacity = 1
        this.logoScale = 1
      })
    })

    this.later(1500, () => {
      this.anim(600, () => {
        this.textOpacity = 1
        this.textY = 0
      })
    })

    this.later(2500, () => {
      this.anim(800, () => {
        this.rootOpacity = 0
      })
    })

    this.later(3300, () => {
      const done = this.onComplete
      if (done !== undefined) {
        done()
      }
    })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(80)
        .height(80)
        .borderRadius(40)
        .scale({ x: this.fillScale, y: this.fillScale })
        .opacity(this.fillOpacity)
        .linearGradient({
          angle: 180,
          colors: [['#FFF0F2', 0], ['#FECDD3', 0.55], ['#FB7185', 1]],
        })

      Text('♥')
        .fontSize(42)
        .fontColor('#FB7185')
        .opacity(this.heartOpacity)
        .scale({ x: this.heartScale, y: this.heartScale })
        .translate({ x: this.leftX, y: 0 })

      Text('♥')
        .fontSize(42)
        .fontColor('#FB7185')
        .opacity(this.heartOpacity)
        .scale({ x: this.heartScale, y: this.heartScale })
        .translate({ x: this.rightX, y: 0 })

      Column({ space: 8 }) {
        LoverLogo({ mood: CoupleMood, logoSide: 72, usePhoto: false })
          .opacity(this.logoOpacity)
          .scale({ x: this.logoScale, y: this.logoScale })
        Text('欢迎你来到“我们”的空间 ♡')
          .fontSize(22)
          .fontFamily(Fonts.GARAMOND)
          .fontColor('#BE185D')
          .opacity(this.textOpacity * 0.88)
          .translate({ x: 0, y: this.textY })
          .textAlign(TextAlign.Center)
          .padding({ left: 28, right: 28 })
        Text('YOU FOUND EACH OTHER')
          .fontSize(10)
          .fontFamily(Fonts.LATO_LIGHT)
          .fontColor('#F43F5E')
          .opacity(this.textOpacity * 0.55)
          .letterSpacing(3)
          .translate({ x: 0, y: this.textY })
      }
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .opacity(this.rootOpacity)
    .linearGradient({
      angle: 180,
      colors: [['#FFF7F8', 0], ['#FFE4E8', 1]],
    })
    .hitTestBehavior(HitTestMode.Block)
  }
}
