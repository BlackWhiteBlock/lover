/**
 * Main shell — 5-tab capsule nav aligned with Android MainScreen.
 */
import { AppNav, AppDialog, finishAction } from '../core/nav/AppNav'
import { AppViewModel, MainTab, PendingMediaUpload } from '../core/data/AppViewModel'
import { CoupleMood, SoleilMood, Colors, FontSizes, Radii } from '../core/design/Theme'
import type { MoodPalette } from '../core/design/Theme'
import { Fonts } from '../core/design/Fonts'
import { PageHeader } from '../core/design/PageHeader'
import { UnreadMemoryIcon } from '../core/design/UnreadMemoryIcon'
import { LoverNoticeBar } from '../core/design/LoverNotice'
import {
  MediaItem, Anniversary, Letter, AnniversaryType, LetterType, MediaType,
  CoupleMember, IncomingBindRequest, OutgoingBindRequest, UnbindingRequest,
  PendingOutingMemory, OutingInvite,
} from '../core/model/Models'
import { DateUtils } from '../core/util/DateUtils'
import { SoftTextField } from '../core/design/SoftInputs'
import { ensureBrandFonts } from '../core/design/BrandFonts'
import {
  HomeTopBar, LovingJourneyCard, DailyQuoteCard, RecentGlimpseSection,
} from './HomeSections'
import { TimelineGalleryContent } from './TimelineGallery'
import { OutingPageParams, OutingInviteCard } from './OutingPage'
import { curves } from '@kit.ArkUI'
import {
  EmptyCoupleCard, IncomingBindCard, BoundCoupleCard, ProfileSettingRow, bindInviterLabel,
} from './ProfileSections'
import { ThemeTransitionOverlay } from '../core/design/ThemeTransitionOverlay'
import { FeedbackPage, LegalDocumentPage } from './AboutPages'
import { Constants } from '../common/Constants'
import { bundleManager, common, Want } from '@kit.AbilityKit'

class NavItem {
  tab: MainTab = MainTab.HOME
  label: string = ''
  iconRes: Resource | null = null
}

enum LetterHistoryFilter {
  ALL = 0,
  RECEIVED = 1,
  SENT = 2,
  CAPSULE = 3,
}

class LetterHistoryFilterOption {
  value: LetterHistoryFilter = LetterHistoryFilter.ALL
  label: string = ''
  apiValue: string = 'all'

  constructor(value: LetterHistoryFilter, label: string, apiValue: string) {
    this.value = value
    this.label = label
    this.apiValue = apiValue
  }
}

const LETTER_HISTORY_FILTERS: LetterHistoryFilterOption[] = [
  new LetterHistoryFilterOption(LetterHistoryFilter.ALL, '全部', 'all'),
  new LetterHistoryFilterOption(LetterHistoryFilter.RECEIVED, '收到', 'received'),
  new LetterHistoryFilterOption(LetterHistoryFilter.SENT, '寄出', 'sent'),
  new LetterHistoryFilterOption(LetterHistoryFilter.CAPSULE, '时间胶囊', 'capsule'),
]

function incomingBinds(vm: AppViewModel): IncomingBindRequest[] {
  if (vm.data.linked) return []
  const list = vm.data.pendingIncomingBinds ?? []
  return list.length > 0 ? list : (vm.data.couple?.pendingIncomingBinds ?? [])
}

@Entry
@Component
struct MainPage {
  @Provide mainVisible: boolean = false
  @State currentIndex: number = 0
  @State mood: MoodPalette = CoupleMood
  @State uiEpoch: number = 0
  @State uploadEpoch: number = 0
  @State fontEpoch: number = 0
  @State errorMessage: string | null = null
  @State successMessage: string | null = null
  @State noticeMessage: string | null = null
  @State promptTogetherDate: boolean = false
  @State togetherDraft: string = ''
  @State revealVisible: boolean = false
  @State revealLinkId: string = ''
  @State sessionUserId: string = ''
  @State postponedBindIds: string[] = []
  @State bindPromptLabel: string = ''
  private bindPromptId: string = ''
  @State showBindPrompt: boolean = false
  @State ballX: number = 0
  @State ballY: number = 0
  @State ballDragging: boolean = false
  @State glowScale: number = 1
  @State glowAlpha: number = 0
  @State homeWidth: number = 0
  @State homeHeight: number = 0
  private ballReady: boolean = false
  private ballStartX: number = 0
  private ballStartY: number = 0
  private glowLooping: boolean = false
  private glowEpoch: number = 0
  private redirecting: boolean = false
  @State redirectFailed: boolean = false
  private disposed: boolean = false
  private vm: AppViewModel = AppViewModel.getInstance()
  private syncTimer: number = -1

  aboutToAppear(): void {
    ensureBrandFonts()
    this.fontEpoch += 1
    this.syncFromVm()
    if ((this.vm.selectedTab as number) >= 0 && (this.vm.selectedTab as number) <= 4) {
      this.currentIndex = this.vm.selectedTab as number
    }
  }

  /** 从 AvatarEditPage 等子页返回时 aboutToAppear 不一定再触发，用 onPageShow 拉最新状态 */
  onPageShow(): void {
    this.mainVisible = true
    this.startSyncTimer()
    // 从去哪玩返回时刷新邀约列表，首页才能轮播到刚发出或刚取消的卡
    this.vm.bumpUi()
    this.syncFromVm()
  }

  onPageHide(): void {
    this.mainVisible = false
    this.glowLooping = false
    this.glowEpoch++
    this.stopSyncTimer()
  }

  aboutToDisappear(): void {
    this.disposed = true
    this.glowLooping = false
    this.stopSyncTimer()
  }

  onBackPress(): boolean {
    if (this.revealVisible) {
      return true
    }
    if (this.showBindPrompt) {
      this.postponeIncoming()
      return true
    }
    return false
  }

  private startSyncTimer(): void {
    if (this.syncTimer !== -1) {
      return
    }
    this.syncTimer = setInterval(() => {
      if (!this.mainVisible) return
      if (this.uiEpoch !== this.vm.uiEpoch ||
        !this.vm.data.accessToken ||
        this.uploadEpoch !== this.vm.uploadEpoch ||
        this.errorMessage !== this.vm.errorMessage ||
        this.successMessage !== this.vm.successMessage ||
        this.noticeMessage !== this.vm.noticeMessage ||
        this.promptTogetherDate !== this.vm.promptTogetherDate) {
        this.syncFromVm()
      }
    }, 400)
  }

  private stopSyncTimer(): void {
    if (this.syncTimer !== -1) {
      clearInterval(this.syncTimer)
      this.syncTimer = -1
    }
  }

  syncFromVm(): void {
    // 退出、注销、会话失效统一由栈顶主页处理，子组件的异步回调不替换其他页面。
    if (this.mainVisible && !this.vm.data.accessToken) {
      if (!this.redirecting && !this.redirectFailed) {
        this.redirecting = true
        finishAction(AppNav.replaceChecked('pages/AuthPage').then((ok: boolean) => {
          if (!ok && !this.disposed) {
            this.redirecting = false
            this.redirectFailed = true
          }
        }))
      }
      return
    }
    this.uiEpoch = this.vm.uiEpoch
    this.uploadEpoch = this.vm.uploadEpoch
    const uid = this.vm.data.user?.id ?? ''
    if (uid !== this.sessionUserId) {
      this.sessionUserId = uid
      this.postponedBindIds = []
    }
    // 揭幕播放时底下已经是情侣粉，和安卓 revealVisible 时 soloMode=false 一致
    this.mood = (this.vm.data.linked || this.revealVisible) ? CoupleMood : SoleilMood
    this.errorMessage = this.vm.errorMessage
    this.successMessage = this.vm.successMessage
    this.noticeMessage = this.vm.noticeMessage
    this.promptTogetherDate = this.vm.promptTogetherDate
    const eventId = this.vm.coupleRevealEvent ?? ''
    if (eventId.length > 0 && !this.revealVisible) {
      this.revealLinkId = eventId
      this.revealVisible = true
      this.mood = CoupleMood
    }
    this.refreshBindPrompt()
    this.syncGlow()
    if (!this.togetherDraft) {
      const d = new Date()
      d.setFullYear(d.getFullYear() - 1)
      this.togetherDraft = DateUtils.formatDate(d)
    }
  }

  private refreshBindPrompt(): void {
    const incoming = incomingBinds(this.vm)[0]
    if (!incoming?.id || this.currentIndex === (MainTab.PROFILE as number)) {
      this.showBindPrompt = false
      this.bindPromptLabel = ''
      return
    }
    if (this.postponedBindIds.indexOf(incoming.id) >= 0) {
      this.showBindPrompt = false
      return
    }
    this.bindPromptId = incoming.id
    this.bindPromptLabel = bindInviterLabel(incoming.requesterNickname, incoming.requesterPhone)
    this.showBindPrompt = true
  }

  private postponeIncoming(): void {
    if (this.bindPromptId && this.postponedBindIds.indexOf(this.bindPromptId) < 0) {
      this.postponedBindIds = [...this.postponedBindIds, this.bindPromptId]
    }
    this.showBindPrompt = false
  }

  private finishReveal(): void {
    if (this.disposed || !this.mainVisible) return
    const id = this.revealLinkId
    this.revealVisible = false
    this.revealLinkId = ''
    if (id.length > 0) {
      this.vm.finishCoupleReveal(id)
    }
    this.syncFromVm()
  }

  /** API 未读数 + 本地未拆列表兜底 */
  hasLetterUnread(): boolean {
    if (this.vm.letterUnreadCount > 0) {
      return true
    }
    const me = this.vm.data.user?.id ?? null
    const letters = this.vm.data.letters
    for (let i = 0; i < letters.length; i++) {
      if (Letter.isSealedFor(letters[i], me)) {
        return true
      }
    }
    return false
  }

  navItems(): NavItem[] {
    const linked = this.vm.data.linked
    const items: NavItem[] = []
    const a = new NavItem()
    a.tab = MainTab.HOME
    a.label = '空间'
    a.iconRes = $r('app.media.ic_nav_favorite')
    items.push(a)
    const b = new NavItem()
    b.tab = MainTab.TIMELINE
    b.label = '时光'
    b.iconRes = $r('app.media.ic_nav_photo_library')
    items.push(b)
    const c = new NavItem()
    c.tab = MainTab.ANNIVERSARY
    c.label = '纪念'
    c.iconRes = linked ? $r('app.media.ic_nav_anniversary') : $r('app.media.ic_nav_event')
    items.push(c)
    const d = new NavItem()
    d.tab = MainTab.LETTERS
    d.label = '信封'
    d.iconRes = $r('app.media.ic_nav_mail')
    items.push(d)
    const e = new NavItem()
    e.tab = MainTab.PROFILE
    e.label = linked ? '我们' : '我'
    e.iconRes = linked ? $r('app.media.ic_nav_us') : $r('app.media.ic_nav_person')
    items.push(e)
    return items
  }

  incomingOuting(): boolean {
    const outing = this.vm.data.currentOuting
    if (outing === null) {
      return false
    }
    return outing.role === 'recipient' && outing.status === 'pending'
  }

  private syncGlow(): void {
    if (!this.mainVisible || this.currentIndex !== MainTab.HOME || !this.incomingOuting()) {
      this.glowLooping = false
      this.glowEpoch++
      this.glowAlpha = 0
      this.glowScale = 1
      return
    }
    if (this.glowLooping) {
      return
    }
    this.glowLooping = true
    this.runGlow()
  }

  private runGlow(): void {
    if (!this.glowLooping) {
      this.glowAlpha = 0
      this.glowScale = 1
      return
    }
    this.glowScale = 1
    this.glowAlpha = 0.55
    const epoch = this.glowEpoch
    this.getUIContext().animateTo({
      duration: 1400,
      curve: Curve.EaseInOut,
      onFinish: (): void => {
        if (this.glowLooping && epoch === this.glowEpoch) this.runGlow()
      },
    }, () => {
      this.glowScale = 1.48
      this.glowAlpha = 0.1
    })
  }

  showFab(): boolean {
    return this.currentIndex === (MainTab.TIMELINE as number) ||
      this.currentIndex === (MainTab.ANNIVERSARY as number) ||
      this.currentIndex === (MainTab.LETTERS as number)
  }

  onFab(): void {
    // Align Android: FAB opens compose overlay immediately; picker is inside the page.
    if (this.currentIndex === (MainTab.TIMELINE as number)) {
      this.vm.clearComposePending()
      AppNav.push('pages/MediaComposePage')
    } else if (this.currentIndex === (MainTab.ANNIVERSARY as number)) {
      AppNav.pushAnniversaryCompose()
    } else if (this.currentIndex === (MainTab.LETTERS as number)) {
      AppNav.push('pages/LetterComposePage')
    }
  }

  build() {
    Stack() {
      Column() {
        Column() {
          if (this.currentIndex === (MainTab.HOME as number)) {
            HomeTabContent({
              mood: this.mood,
              uiEpoch: this.uiEpoch,
              fontEpoch: this.fontEpoch,
              onGoTimeline: () => this.selectTab(MainTab.TIMELINE),
              onGoProfile: () => this.selectTab(MainTab.PROFILE),
            })
          } else if (this.currentIndex === (MainTab.TIMELINE as number)) {
            TimelineTabContent({ mood: this.mood, uiEpoch: this.uiEpoch, uploadEpoch: this.uploadEpoch })
          } else if (this.currentIndex === (MainTab.ANNIVERSARY as number)) {
            AnniversaryTabContent({ mood: this.mood, uiEpoch: this.uiEpoch })
          } else if (this.currentIndex === (MainTab.LETTERS as number)) {
            LettersTabContent({ mood: this.mood, uiEpoch: this.uiEpoch })
          } else {
            ProfileTabContent({ mood: this.mood, uiEpoch: this.uiEpoch })
          }
        }
        .width('100%')
        .layoutWeight(1)

        // Capsule navigation
        Row() {
          ForEach(this.navItems(), (item: NavItem) => {
            Column({ space: 2 }) {
              Stack({ alignContent: Alignment.TopEnd }) {
                Image(item.iconRes as Resource)
                  .width(22)
                  .height(22)
                  .objectFit(ImageFit.Contain)
                  .fillColor(this.currentIndex === (item.tab as number) ? this.mood.soft : this.mood.stone)
                  .scale({
                    x: this.currentIndex === (item.tab as number) ? 1.06 : 1,
                    y: this.currentIndex === (item.tab as number) ? 1.06 : 1,
                  })
                if ((item.tab === MainTab.TIMELINE && this.vm.mediaUnreadCount > 0) ||
                  (item.tab === MainTab.LETTERS && this.hasLetterUnread())) {
                  Row()
                    .width(8)
                    .height(8)
                    .borderRadius(4)
                    .backgroundColor('#E53935')
                    .margin({ top: -2, right: -3 })
                }
              }
              .width(26)
              .height(24)
              if (this.currentIndex === (item.tab as number)) {
                Row()
                  .width(12)
                  .height(3)
                  .borderRadius(2)
                  .backgroundColor(this.mood.soft)
              } else {
                Row().width(12).height(3)
              }
              Text(item.label)
                .fontSize(FontSizes.labelSmall)
                .fontFamily(Fonts.LATO)
                .fontColor(this.currentIndex === (item.tab as number) ? this.mood.soft : this.mood.stone)
            }
            .layoutWeight(1)
            .height(56)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .onClick(() => this.selectTab(item.tab))
          }, (item: NavItem) => `${item.label}_${this.uiEpoch}_${this.vm.mediaUnreadCount}_${this.hasLetterUnread()}`)
        }
        .width('100%')
        .padding({ left: 8, right: 8, top: 6, bottom: 6 })
        .margin({ left: 14, right: 14, top: 6, bottom: 12 })
        .backgroundColor(this.mood.solo ? this.mood.softSurface : Colors.white)
        .opacity(0.98)
        .borderRadius(36)
        .border({ width: 1, color: this.mood.softOutline })
        .shadow({ radius: 12, color: 'rgba(0,0,0,0.10)', offsetY: 4 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.mood.background)

      if (this.currentIndex === (MainTab.HOME as number) && this.vm.data.linked && this.incomingOuting() && !this.ballDragging) {
        Circle()
          .width(56)
          .height(56)
          .fill('#E88998')
          .opacity(this.glowAlpha)
          .scale({ x: this.glowScale, y: this.glowScale })
          .position({ x: this.ballX, y: this.ballY })
      }
      if (this.currentIndex === (MainTab.HOME as number) && this.vm.data.linked) {
        Stack({ alignContent: Alignment.Center }) {
          Text('玩')
            .fontSize(22)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
        }
        .width(56)
        .height(56)
        .borderRadius(28)
        .backgroundColor(this.mood.soft)
        .shadow({
          radius: this.ballDragging ? 18 : 8,
          color: 'rgba(184,79,102,0.35)',
          offsetY: this.ballDragging ? 8 : 4,
        })
        .scale({
          x: this.ballDragging ? 1.12 : 1,
          y: this.ballDragging ? 1.12 : 1,
        })
        .position({ x: this.ballX, y: this.ballY })
        .gesture(
          GestureGroup(GestureMode.Exclusive,
            PanGesture({ direction: PanDirection.All, distance: 18 })
              .onActionStart(() => {
                this.ballDragging = true
                this.ballStartX = this.ballX
                this.ballStartY = this.ballY
              })
              .onActionUpdate((event: GestureEvent) => {
                const maxX = Math.max(16, this.homeWidth - 56 - 16)
                const maxY = Math.max(12, this.homeHeight - 56 - 108)
                this.ballX = Math.min(maxX, Math.max(16, this.ballStartX + event.offsetX))
                this.ballY = Math.min(maxY, Math.max(12, this.ballStartY + event.offsetY))
              })
              .onActionEnd(() => {
                const maxX = Math.max(16, this.homeWidth - 56 - 16)
                const targetX = (this.ballX + 28) < this.homeWidth / 2 ? 16 : maxX
                this.getUIContext().animateTo({
                  duration: 420,
                  curve: curves.cubicBezierCurve(0.22, 1.35, 0.36, 1),
                }, () => {
                  this.ballX = targetX
                  this.ballDragging = false
                })
              }),
            TapGesture({ count: 1 })
              .onAction(() => {
                AppNav.push('pages/OutingPage')
              }),
          )
        )
      }

      // Notices
      Column({ space: 8 }) {
        if (this.noticeMessage) {
          LoverNoticeBar({
            mood: this.mood,
            message: this.noticeMessage,
            kind: 'info',
            onDismiss: () => {
              this.vm.clearNotice()
              this.syncFromVm()
            },
          })
        }
        if (this.successMessage) {
          LoverNoticeBar({
            mood: this.mood,
            message: this.successMessage,
            kind: 'success',
            onDismiss: () => {
              this.vm.clearMessages()
              this.syncFromVm()
            },
          })
        }
        if (this.errorMessage) {
          LoverNoticeBar({
            mood: this.mood,
            message: this.errorMessage,
            kind: 'error',
            onDismiss: () => {
              this.vm.clearMessages()
              this.syncFromVm()
            },
          })
        }
      }
      .width('88%')
      .position({ x: '6%', y: 48 })

      if (this.showFab()) {
        Button('+')
          .width(56)
          .height(56)
          .borderRadius(22)
          .backgroundColor(this.mood.soft)
          .fontColor(Colors.white)
          .fontSize(28)
          .shadow({ radius: 10, color: 'rgba(0,0,0,0.18)', offsetY: 4 })
          .position({ x: '80%', y: '72%' })
          .onClick(() => this.onFab())
      }

      if (this.promptTogetherDate && !this.revealVisible) {
        Column() {
          Column({ space: 14 }) {
            Text('设置在一起的日子？')
              .fontSize(FontSizes.titleLarge)
              .fontFamily(Fonts.GARAMOND)
              .fontColor(this.mood.onSurface)
            Text('可以稍后在「我们」里再设置')
              .fontSize(FontSizes.bodyMedium)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
            TextInput({ placeholder: 'YYYY-MM-DD', text: this.togetherDraft })
              .height(52)
              .borderRadius(Radii.small)
              .backgroundColor(this.mood.softSurface)
              .onChange((v: string) => { this.togetherDraft = v })
            Row({ space: 12 }) {
              Button('跳过')
                .layoutWeight(1)
                .height(48)
                .backgroundColor(this.mood.softSurface)
                .fontColor(this.mood.stone)
                .borderRadius(Radii.small)
                .onClick(() => {
                  this.vm.dismissTogetherDatePrompt()
                  this.syncFromVm()
                })
              Button('保存')
                .layoutWeight(1)
                .height(48)
                .backgroundColor(this.mood.soft)
                .fontColor(Colors.white)
                .borderRadius(Radii.small)
                .onClick(() => finishAction(this.vm.saveTogetherDate(this.togetherDraft)))
            }
            .width('100%')
          }
          .width('86%')
          .padding(22)
          .backgroundColor(Colors.white)
          .borderRadius(Radii.medium)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('rgba(0,0,0,0.35)')
      }

      if (this.showBindPrompt) {
        Column() {
          Column({ space: 14 }) {
            Text('收到绑定邀请')
              .fontSize(FontSizes.titleLarge)
              .fontFamily(Fonts.GARAMOND)
              .fontColor(this.mood.onSurface)
              .width('100%')
            Text(`有一个来自「${this.bindPromptLabel}」的绑定邀请，请及时到「我」里去处理`)
              .fontSize(FontSizes.bodyMedium)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .width('100%')
            Row({ space: 12 }) {
              Button('暂时不处理')
                .layoutWeight(1)
                .height(48)
                .backgroundColor(this.mood.softSurface)
                .fontColor(this.mood.stone)
                .borderRadius(Radii.small)
                .onClick(() => this.postponeIncoming())
              Button('马上去')
                .layoutWeight(1)
                .height(48)
                .backgroundColor(this.mood.soft)
                .fontColor(Colors.white)
                .borderRadius(Radii.small)
                .onClick(() => {
                  this.postponeIncoming()
                  this.selectTab(MainTab.PROFILE)
                })
            }
            .width('100%')
          }
          .width('86%')
          .padding(22)
          .backgroundColor(this.mood.background)
          .borderRadius(28)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('rgba(0,0,0,0.35)')
      }

      if (this.revealVisible && this.mainVisible) {
        ThemeTransitionOverlay({
          visible: true,
          onComplete: () => this.finishReveal(),
        })
      }
      if (this.redirectFailed) {
        Column({ space: 16 }) {
          Text('打开页面失败，请重试').fontColor(Colors.stone)
          Button('重试').backgroundColor(this.mood.soft).onClick(() => {
            this.redirectFailed = false
            this.syncFromVm()
          })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(Colors.warmBackground)
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_old: Area, neu: Area) => {
      this.homeWidth = neu.width as number
      this.homeHeight = neu.height as number
      if (!this.ballReady && this.homeWidth > 0 && this.homeHeight > 0) {
        this.ballX = this.homeWidth - 56 - 16
        this.ballY = Math.max(12, this.homeHeight - 56 - 108)
        this.ballReady = true
      }
    })
  }

  selectTab(tab: MainTab): void {
    this.currentIndex = tab as number
    this.vm.selectTab(tab)
    this.syncFromVm()
  }
}

// ─── 空间 HOME ────────────────────────────────────────

@Component
struct HomeTabContent {
  @Consume @Watch('onVisibility') mainVisible: boolean
  @Prop mood: MoodPalette
  @Prop @Watch('onEpoch') uiEpoch: number
  @Prop fontEpoch: number = 0
  onGoTimeline: () => void = () => {}
  onGoProfile: () => void = () => {}
  @State mediaPreview: MediaItem[] = []
  // 首页邀约轮播（对齐安卓 MainScreen）：多条待回应 5s 自动翻页 + 圆点；acceptedFlash 停留 2.5s
  @State shownInvites: OutingInvite[] = []
  @State acceptedFlash: OutingInvite | null = null
  @State page: number = 0
  @State inviteSlot: number = 0
  @State outingBusy: boolean = false
  private lastOutingStatus: string = ''
  private lastOutingId: string = ''
  private disposed: boolean = false
  private flashTimer: number = -1
  private vm: AppViewModel = AppViewModel.getInstance()

  aboutToAppear(): void {
    this.reload()
  }

  aboutToDisappear(): void {
    this.disposed = true
    this.stopFlash()
  }

  onVisibility(): void {
    if (!this.mainVisible) {
      this.stopFlash()
      this.acceptedFlash = null
    }
  }

  private stopFlash(): void {
    if (this.flashTimer >= 0) {
      clearTimeout(this.flashTimer)
      this.flashTimer = -1
    }
  }

  onEpoch(): void { this.reload() }

  reload(): void {
    this.mediaPreview = this.vm.data.media.slice(0, 8)
    this.shownInvites = [...this.vm.data.pendingOutings]
    const shown = this.shownInvites.length
    if (this.page >= shown) {
      this.page = Math.max(0, shown - 1)
    }
    this.syncFlash()
  }

  private swiperHeight(): number {
    return this.inviteSlot > 0 ? this.inviteSlot : 300
  }

  private noteInviteHeight(height: number): void {
    const next = height + 2
    if (next > this.inviteSlot + 0.5) {
      this.inviteSlot = next
    }
  }

  /** 仅在 pending→accepted 跳变时触发成功条，避免重进首页重复闪现（对齐安卓）。 */
  private syncFlash(): void {
    const outing = this.vm.data.currentOuting
    const previous = this.lastOutingStatus
    const previousId = this.lastOutingId
    this.lastOutingId = outing?.id ?? ''
    this.lastOutingStatus = outing !== null ? outing.status : ''
    if (this.mainVisible && outing !== null && outing.id === previousId &&
      outing.status === 'accepted' && previous === 'pending') {
      this.acceptedFlash = outing
      this.stopFlash()
      this.flashTimer = setTimeout(() => {
        if (this.disposed || !this.mainVisible) return
        this.acceptedFlash = null
        this.flashTimer = -1
      }, 2500)
    }
  }

  private partner(): CoupleMember | null {
    const meId = this.vm.data.user?.id ?? ''
    const members = this.vm.data.couple?.members ?? []
    for (const member of members) {
      if (member.id !== meId) {
        return member
      }
    }
    return null
  }

  private act(id: string, work: () => Promise<void>): void {
    if (this.outingBusy || !this.mainVisible || this.disposed || !id ||
      !this.vm.data.pendingOutings.some((pending: OutingInvite) => pending.id === id)) {
      return
    }
    this.outingBusy = true
    finishAction(this.runOuting(work))
  }

  private async runOuting(work: () => Promise<void>): Promise<void> {
    try {
      await work()
      this.vm.bumpUi()
    } catch (e) {
      if (!this.disposed && this.mainVisible) AppDialog.toast(e instanceof Error ? e.message : '操作失败')
    } finally {
      if (!this.disposed) this.outingBusy = false
    }
  }

  @Builder
  inviteCard(invite: OutingInvite) {
    // 待回应只展示邀约方头像：我发起显示我，对方发起显示对方（对齐安卓）
    OutingInviteCard({
      mood: this.mood,
      invite: invite,
      inviterNickname: invite.role === 'initiator'
        ? (this.vm.data.user?.nickname ?? 'TA')
        : (this.partner()?.nickname ?? 'TA'),
      inviterAvatarUrl: invite.role === 'initiator'
        ? (this.vm.data.user?.avatarUrl ?? '')
        : (this.partner()?.avatarUrl ?? ''),
      busy: this.outingBusy,
      onAccept: () => { this.act(invite.id, () => this.vm.repository.acceptOuting(invite.id)) },
      onDecline: () => { this.act(invite.id, () => this.vm.repository.declineOuting(invite.id)) },
      onCancel: () => { this.act(invite.id, () => this.vm.repository.cancelOuting(invite.id)) },
      onOpen: () => { AppNav.push('pages/OutingPage') },
      onMeasured: (height: number) => { this.noteInviteHeight(height) },
    })
  }

  build() {
    Scroll() {
      Column({ space: 18 }) {
        HomeTopBar({ mood: this.mood, fontEpoch: this.fontEpoch })
        LovingJourneyCard({
          mood: this.mood,
          linked: this.vm.data.linked,
          lovingDays: this.vm.data.lovingDays,
          needsTogetherDate: this.vm.data.needsTogetherDate ||
            (this.vm.data.linked && !this.vm.data.couple?.togetherDate),
          onSetTogetherDate: () => this.onGoProfile(),
        })
        // 对齐安卓：邀约卡移到天数卡下方，多条待回应轮播 + 双角色 + acceptedFlash
        if (this.shownInvites.length > 0 || this.acceptedFlash !== null) {
          Column({ space: 8 }) {
            if (this.shownInvites.length === 1) {
              ForEach(this.shownInvites, (invite: OutingInvite) => {
                this.inviteCard(invite)
              }, (invite: OutingInvite) => invite.id)
            } else if (this.shownInvites.length > 1) {
              // 用状态数组驱动 Swiper，并交给组件自己每 5 秒翻页。不要用 index 把页码钉在 0。
              Swiper() {
                ForEach(this.shownInvites, (invite: OutingInvite) => {
                  this.inviteCard(invite)
                }, (invite: OutingInvite) => invite.id)
              }
              .autoPlay(this.mainVisible)
              .interval(5000)
              .duration(900)
              .loop(true)
              .indicator(false)
              .itemSpace(12)
              .height(this.swiperHeight())
              .onChange((index: number) => { this.page = index })
              Row({ space: 6 }) {
                ForEach(this.shownInvites, (invite: OutingInvite, index: number) => {
                  Column()
                    .width(6)
                    .height(6)
                    .borderRadius(3)
                    .backgroundColor(index === this.page ? this.mood.soft : this.mood.softOutline)
                }, (invite: OutingInvite, index: number) => `${index}_${invite.id}`)
              }
              .width('100%')
              .justifyContent(FlexAlign.Center)
            } else if (this.acceptedFlash !== null) {
              this.inviteCard(this.acceptedFlash)
            }
          }
          .width('100%')
          .transition(TransitionEffect.OPACITY.combine(TransitionEffect.move(TransitionEdge.TOP)).animation({ duration: 300 }))
        }
        DailyQuoteCard({ mood: this.mood, quote: this.vm.data.dailyQuote })
        RecentGlimpseSection({
          mood: this.mood,
          items: this.mediaPreview,
          onViewAll: () => this.onGoTimeline(),
        })
        Blank().height(24)
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 20 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
  }
}

// ─── 时光 TIMELINE ────────────────────────────────────

@Component
struct TimelineTabContent {
  @Prop mood: MoodPalette
  @Prop @Watch('onEpoch') uiEpoch: number
  @Prop @Watch('onUploadEpoch') uploadEpoch: number = 0
  @State mediaItems: MediaItem[] = []
  @State pendingUploads: PendingMediaUpload[] = []
  @State unreadCount: number = 0
  @State years: number[] = []
  @State selectedYear: number | null = null
  @State hasMore: boolean = false
  @State showUnreadSheet: boolean = false
  @State pendingOutings: PendingOutingMemory[] = []
  private vm: AppViewModel = AppViewModel.getInstance()

  aboutToAppear(): void { this.reload() }
  onEpoch(): void { this.reload() }
  onUploadEpoch(): void {
    this.pendingUploads = [...this.vm.pendingMediaUploads]
  }

  reload(): void {
    this.mediaItems = [...this.vm.data.media]
    this.pendingUploads = [...this.vm.pendingMediaUploads]
    this.unreadCount = this.vm.mediaUnreadCount
    this.years = [...this.vm.mediaYears]
    this.selectedYear = this.vm.mediaYearFilter
    this.hasMore = this.vm.mediaHasMore
    this.pendingOutings = [...this.vm.data.pendingOutingMemories]
  }

  emptyHint(): string {
    if (this.selectedYear !== null) {
      return '这一年还没有时光记录'
    }
    return this.mood.solo ? '选择照片或视频，记录这一刻' : '选择照片或视频，记录共同的故事'
  }

  build() {
    Column() {
      // 时光页自绘标题栏，保证未读图标一定挂载（不走 PageHeader BuilderParam）
      Row() {
        Column({ space: 4 }) {
          Text(this.mood.solo ? '时光' : '相爱时光')
            .fontSize(FontSizes.headlineMedium)
            .fontFamily(this.mood.solo ? Fonts.GARAMOND : Fonts.LATO)
            .fontColor(this.mood.accent)
            .opacity(0.92)
            .width('100%')
          Text((this.mood.solo ? 'Quiet Moments' : 'Visual Memories').toUpperCase())
            .fontSize(FontSizes.labelSmall)
            .fontFamily(Fonts.LATO_LIGHT)
            .fontColor(this.mood.stone)
            .letterSpacing(1.2)
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (!this.mood.solo) {
          UnreadMemoryIcon({
            count: this.unreadCount,
            onIconClick: () => {
              this.showUnreadSheet = true
            },
          })
        }
      }
      .width('100%')
      .padding({
        left: 22,
        right: 22,
        top: 18,
        bottom: this.years.length > 0 ? 6 : 18,
      })
      .alignItems(VerticalAlign.Center)

      if (this.years.length > 0) {
        TimelineYearFilterRow({
          mood: this.mood,
          years: this.years,
          selectedYear: this.selectedYear,
          onYearSelected: (year: number | null) => {
            finishAction(this.vm.setMediaYearFilter(year))
          },
        })
      }

      if (this.mediaItems.length === 0 && this.pendingUploads.length === 0 && this.pendingOutings.length === 0) {
        Column({ space: 12 }) {
          Image($r('app.media.ic_nav_photo_library'))
            .width(58)
            .height(58)
            .fillColor(this.mood.soft)
            .opacity(0.55)
          Text(this.emptyHint())
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .padding(38)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        TimelineGalleryContent({
          mood: this.mood,
          media: this.mediaItems,
          pendingUploads: this.pendingUploads,
          pendingOutings: this.pendingOutings,
          hasMore: this.hasMore,
          onLoadMore: () => finishAction(this.vm.loadMoreMedia()),
          onRetryUpload: (id: string) => {
            this.vm.retryTimelineUpload(id)
            this.reload()
          },
          onAbandonUpload: (id: string) => {
            this.vm.abandonTimelineUpload(id)
            this.reload()
          },
          onOpenOuting: (item: PendingOutingMemory) => {
            const params = new OutingPageParams()
            params.mode = 'memory'
            params.inviteId = item.id
            params.mediaId = item.mediaItemId
            params.placeName = item.placeName
            params.area = item.area
            params.address = item.address
            params.mediaDate = item.mediaDate
            params.caption = item.caption.length > 0 ? item.caption : item.placeName
            AppNav.push('pages/OutingPage', params)
          },
        })
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.showUnreadSheet, this.UnreadMediaSheetBuilder(), {
      height: SheetSize.LARGE,
      dragBar: true,
      showClose: true,
      backgroundColor: this.mood.background,
      preferType: SheetType.BOTTOM,
      onDisappear: () => {
        this.showUnreadSheet = false
      },
    })
  }

  @Builder
  UnreadMediaSheetBuilder() {
    UnreadMediaSheet({
      mood: this.mood,
      onClose: () => {
        this.showUnreadSheet = false
      },
      onOpenItem: (item: MediaItem) => {
        this.showUnreadSheet = false
        this.vm.prepareOpenMedia(item)
        AppNav.pushMediaDetail(item.id)
      },
      onMarkAllRead: () => {
        finishAction(this.vm.markAllUnreadMediaRead())
      },
    })
  }
}

@Component
struct TimelineYearFilterRow {
  @Prop mood: MoodPalette
  @Prop years: number[] = []
  @Prop selectedYear: number | null = null
  onYearSelected: (year: number | null) => void = (_y: number | null) => {}

  build() {
    Scroll() {
      Row({ space: 8 }) {
        Text('全部')
          .fontSize(FontSizes.labelSmall)
          .fontFamily(Fonts.LATO)
          .padding({ left: 14, right: 14, top: 8, bottom: 8 })
          .borderRadius(16)
          .backgroundColor(this.selectedYear === null ? this.mood.blush : this.mood.softSurface)
          .fontColor(this.selectedYear === null ? this.mood.soft : this.mood.stone)
          .onClick(() => this.onYearSelected(null))

        ForEach(this.years, (year: number) => {
          Text(`${year}年`)
            .fontSize(FontSizes.labelSmall)
            .fontFamily(Fonts.LATO)
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .borderRadius(16)
            .backgroundColor(this.selectedYear === year ? this.mood.blush : this.mood.softSurface)
            .fontColor(this.selectedYear === year ? this.mood.soft : this.mood.stone)
            .onClick(() => this.onYearSelected(year))
        }, (year: number) => `year_${year}`)
      }
      .padding({ left: 18, right: 18, top: 0, bottom: 4 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .width('100%')
  }
}

@Component
struct UnreadMediaSheet {
  @Prop mood: MoodPalette
  onClose: () => void = () => {}
  onOpenItem: (item: MediaItem) => void = (_i: MediaItem) => {}
  onMarkAllRead: () => void = () => {}

  @State items: MediaItem[] = []
  @State nextCursor: string | null = null
  @State totalCount: number = 0
  @State loading: boolean = true
  @State loadingMore: boolean = false
  private vm: AppViewModel = AppViewModel.getInstance()
  private disposed: boolean = false

  aboutToAppear(): void {
    finishAction(this.refreshFirstPage())
  }

  aboutToDisappear(): void {
    this.disposed = true
  }

  async refreshFirstPage(): Promise<void> {
    this.loading = true
    const page = await this.vm.loadUnreadMediaPage(null).catch(() => null)
    if (this.disposed) return
    this.items = page?.items ?? []
    this.nextCursor = page?.nextCursor ?? null
    this.totalCount = page?.count ?? 0
    this.loading = false
    // 打开即视为已读：角标归零、图标回静默；列表仍展示本次快照
    if (this.items.length > 0) {
      this.onMarkAllRead()
    }
  }

  async loadMore(): Promise<void> {
    if (this.loadingMore || !this.nextCursor) {
      return
    }
    this.loadingMore = true
    const page = await this.vm.loadUnreadMediaPage(this.nextCursor).catch(() => null)
    if (this.disposed) return
    if (page) {
      const existingIds: string[] = []
      for (let i = 0; i < this.items.length; i++) {
        existingIds.push(this.items[i].id)
      }
      const merged = [...this.items]
      for (let i = 0; i < page.items.length; i++) {
        if (existingIds.indexOf(page.items[i].id) < 0) {
          merged.push(page.items[i])
        }
      }
      this.items = merged
      this.nextCursor = page.nextCursor
      this.totalCount = page.count
    } else {
      this.nextCursor = null
    }
    this.loadingMore = false
  }

  build() {
    Column() {
      Row() {
        Column({ space: 4 }) {
          Text('未读时光')
            .fontSize(FontSizes.titleLarge)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(this.mood.accent)
          Text(this.totalCount > 0 ? `共 ${this.totalCount} 条对方更新` : '暂无未读')
            .fontSize(FontSizes.bodySmall)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (this.items.length > 0) {
          Text('全部已读')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.soft)
            .padding({ left: 8, right: 8, top: 8, bottom: 8 })
            .onClick(() => {
              this.onMarkAllRead()
              this.items = []
              this.nextCursor = null
              this.totalCount = 0
            })
        }
      }
      .width('100%')
      .padding({ bottom: 12 })

      if (this.loading) {
        Column() {
          LoadingProgress()
            .width(28)
            .height(28)
            .color(this.mood.soft)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.items.length === 0) {
        Column({ space: 12 }) {
          Image($r('app.media.ic_notifications'))
            .width(48)
            .height(48)
            .fillColor(this.mood.soft)
            .opacity(0.55)
          Text('对方的新时光会出现在这里')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        List({ space: 10 }) {
          ForEach(this.items, (item: MediaItem) => {
            ListItem() {
              UnreadMediaRow({
                mood: this.mood,
                item: item,
                onItemClick: () => this.onOpenItem(item),
              })
            }
          }, (item: MediaItem) => item.id)

          ListItem() {
            Column() {
              if (this.nextCursor) {
                LoadingProgress()
                  .width(22)
                  .height(22)
                  .color(this.mood.soft)
                  .onAppear(() => {
                    finishAction(this.loadMore())
                  })
              } else {
                Text('没有更多未读')
                  .fontSize(FontSizes.bodySmall)
                  .fontFamily(Fonts.LATO)
                  .fontColor(this.mood.stone)
              }
            }
            .width('100%')
            .height(48)
            .justifyContent(FlexAlign.Center)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 18, right: 18, top: 8, bottom: 28 })
  }
}

@Component
struct UnreadMediaRow {
  @Prop mood: MoodPalette
  @Prop item: MediaItem = new MediaItem()
  onItemClick: () => void = () => {}

  private thumb(): string {
    return MediaItem.thumbUrlOf(this.item)
  }

  private title(): string {
    const cap = (this.item.caption ?? '').trim()
    return cap.length > 0 ? cap : '未读时光'
  }

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.thumb().length > 0) {
          Image(this.thumb())
            .width(64)
            .height(64)
            .borderRadius(14)
            .objectFit(ImageFit.Cover)
        } else {
          Column() {
            Image($r('app.media.ic_nav_photo_library'))
              .width(28)
              .height(28)
              .fillColor(this.mood.stone)
          }
          .width(64)
          .height(64)
          .borderRadius(14)
          .backgroundColor(this.mood.blush)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }
        if (MediaItem.isVideoOf(this.item)) {
          Image($r('app.media.ic_play_arrow'))
            .width(18)
            .height(18)
            .padding(2)
            .borderRadius(10)
            .backgroundColor('rgba(0,0,0,0.35)')
        }
      }
      .width(64)
      .height(64)

      Column({ space: 4 }) {
        Text(this.title())
          .fontSize(FontSizes.bodyMedium)
          .fontFamily(Fonts.LATO)
          .fontColor(this.mood.accent)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text((this.item.mediaDate ?? '').substring(0, 10))
          .fontSize(FontSizes.bodySmall)
          .fontFamily(Fonts.LATO)
          .fontColor(this.mood.stone)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Row()
        .width(8)
        .height(8)
        .borderRadius(4)
        .backgroundColor('#E53935')
    }
    .width('100%')
    .padding(10)
    .borderRadius(18)
    .backgroundColor(this.mood.softSurface)
    .onClick(() => this.onItemClick())
  }
}

// ─── 纪念 ─────────────────────────────────────────────

@Component
struct AnniversaryTabContent {
  @Prop mood: MoodPalette
  @Prop @Watch('onEpoch') uiEpoch: number
  @State anniversaries: Anniversary[] = []
  @State coverUrls: string[] = []
  private coverGeneration: number = 0
  private vm: AppViewModel = AppViewModel.getInstance()

  aboutToAppear(): void { this.reload() }
  aboutToDisappear(): void { this.coverGeneration++ }
  onEpoch(): void { this.reload() }
  reload(): void {
    this.anniversaries = [...this.vm.data.anniversaries]
    this.coverUrls = this.anniversaries.map(() => '')
    this.coverGeneration++
    finishAction(this.loadCovers([...this.anniversaries], this.coverGeneration))
  }

  async loadCovers(items: Anniversary[], generation: number): Promise<void> {
    for (let i = 0; i < items.length; i++) {
      if (generation !== this.coverGeneration) return
      const assetId = items[i].coverAssetId ?? ''
      if (assetId.length === 0) {
        continue
      }
      try {
        const signed = await this.vm.signAssetUrl(assetId)
        if (generation !== this.coverGeneration) return
        if (this.anniversaries[i]?.id === items[i].id) {
          const next = [...this.coverUrls]
          next[i] = signed
          this.coverUrls = next
        }
      } catch (_e) {
        // 渐变背景是与 Android 一致的封面签名失败降级。
      }
    }
  }

  build() {
    Column() {
      PageHeader({
        mood: this.mood,
        title: this.mood.solo ? '纪念日' : '爱的纪念日',
        subtitle: this.mood.solo ? 'Gentle Dates' : 'Eternal Dates',
      })
      List({ space: 16 }) {
        if (this.anniversaries.length === 0) {
          ListItem() {
            Text('把重要的日子珍藏在这里')
              .fontSize(FontSizes.bodyMedium)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 28, bottom: 8 })
          }
        }
        ForEach(this.anniversaries, (item: Anniversary, index: number) => {
          ListItem() {
            Stack({ alignContent: Alignment.Start }) {
              if ((item.coverAssetId ?? '').length > 0 &&
                (this.coverUrls[index] ?? '').length > 0) {
                Image(this.coverUrls[index] ?? '')
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Cover)
              } else {
                Column()
                  .width('100%')
                  .height('100%')
                  .linearGradient({
                    angle: 90,
                    colors: [[this.mood.blush, 0], [this.mood.peach, 1]],
                  })
              }
              Column()
                .width('100%')
                .height('100%')
                .linearGradient({
                  angle: 90,
                  colors: [['rgba(0,0,0,0.45)', 0], ['rgba(0,0,0,0)', 1]],
                })
              Column() {
                Text(item.type === AnniversaryType.MILESTONE ? '里程碑' : '年度纪念')
                  .fontSize(FontSizes.labelSmall)
                  .fontFamily(Fonts.LATO_LIGHT)
                  .fontColor(Colors.white)
                  .letterSpacing(1.2)
                  .backgroundColor('rgba(255,255,255,0.2)')
                  .borderRadius(20)
                  .padding({ left: 12, right: 12, top: 5, bottom: 5 })
                  .alignSelf(ItemAlign.Start)
                Blank()
                Text(item.title)
                  .fontSize(FontSizes.titleLarge)
                  .fontFamily(Fonts.GARAMOND)
                  .fontColor(Colors.white)
                Text(item.date)
                  .fontSize(FontSizes.bodySmall)
                  .fontFamily(Fonts.LATO)
                  .fontColor(Colors.white)
                  .opacity(0.7)
                  .margin({ top: 4 })
                Row({ space: 4 }) {
                  Text('还有')
                    .fontSize(FontSizes.bodySmall)
                    .fontFamily(Fonts.LATO)
                    .fontColor(Colors.white)
                    .opacity(0.7)
                    .margin({ bottom: 4 })
                  Text(item.countdown?.reached ? '✓' :
                    (item.countdown ? `${item.countdown.days}` : '—'))
                    .fontSize(FontSizes.headlineMedium)
                    .fontFamily(Fonts.GARAMOND)
                    .fontColor(Colors.white)
                  Text(item.countdown?.reached ? '已达成' : '天')
                    .fontSize(FontSizes.bodySmall)
                    .fontFamily(Fonts.LATO)
                    .fontColor(Colors.white)
                    .opacity(0.7)
                    .margin({ bottom: 4 })
                }
                .alignItems(VerticalAlign.Bottom)
                .margin({ top: 8 })
              }
              .width('100%')
              .height('100%')
              .padding(24)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .height(192)
            .borderRadius(Radii.medium)
            .clip(true)
            .onClick(() => AppNav.pushAnniversaryCompose(item.id))
          }
        }, (item: Anniversary) => `${item.id}_${this.uiEpoch}`)

        ListItem() {
          Row({ space: 6 }) {
            Text('+')
              .fontSize(18)
              .fontColor(this.mood.soft)
            Text('添加新的纪念日')
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.soft)
          }
            .width('100%')
            .height(56)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .borderRadius(Radii.small)
            .border({ width: 1.5, color: this.mood.soft, style: BorderStyle.Dashed })
            .opacity(0.65)
            .onClick(() => AppNav.pushAnniversaryCompose())
        }
      }
      .width('100%')
      .padding({ left: 18, right: 18, bottom: 24 })
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }
}

// ─── 信封 ─────────────────────────────────────────────

@Component
struct LettersTabContent {
  @Consume @Watch('onVisibility') mainVisible: boolean
  @Prop mood: MoodPalette
  @Prop @Watch('onEpoch') uiEpoch: number
  @State letters: Letter[] = []
  private openGeneration: number = 0
  private disposed: boolean = false
  private vm: AppViewModel = AppViewModel.getInstance()

  aboutToAppear(): void { this.reload() }
  aboutToDisappear(): void {
    this.disposed = true
    this.openGeneration++
  }
  onVisibility(): void { this.openGeneration++ }
  onEpoch(): void { this.reload() }
  reload(): void { this.letters = [...this.vm.data.letters] }

  private viewerId(): string | null {
    return this.vm.data.user?.id ?? null
  }

  private async selectHistoryFilter(option: LetterHistoryFilterOption): Promise<void> {
    if (this.vm.letterHistoryFilter === option.apiValue) {
      return
    }
    if (await this.vm.setLetterHistoryFilter(option.apiValue) && !this.disposed && this.mainVisible) {
      this.reload()
    }
  }

  private async onLetterClick(item: Letter): Promise<void> {
    if (this.disposed || !this.mainVisible) return
    this.openGeneration++
    const generation = this.openGeneration
    const sealed = Letter.isSealedFor(item, this.viewerId())
    if (sealed) {
      const opened = await this.vm.openLetter(item.id)
      if (opened && generation === this.openGeneration && this.mainVisible && this.vm.data.accessToken) {
        AppNav.pushLetterDetail(opened.id, true)
      }
      return
    }
    AppNav.pushLetterDetail(item.id, false)
  }

  private lockHint(item: Letter): string {
    if (item.unlockOnPartnerBind) {
      return '时间胶囊 · 绑定另一半后解锁'
    }
    if (item.unlockAt && item.unlockAt.length >= 10) {
      return `时间胶囊 · ${item.unlockAt.substring(0, 10)} 解锁`
    }
    return '时间胶囊 · 尚未解锁'
  }

  private statusLabel(item: Letter): string {
    if (item.deliveryStatus === 'read') {
      return '已阅'
    }
    if (item.deliveryStatus === 'sent') {
      return '已寄'
    }
    return ''
  }

  build() {
    Column() {
      PageHeader({
        mood: this.mood,
        title: this.mood.solo ? '为爱信封' : '爱的信封',
        subtitle: this.mood.solo ? 'Letters to Love' : 'Secret Letters',
      })
      Scroll() {
        Row({ space: 8 }) {
          ForEach(LETTER_HISTORY_FILTERS, (option: LetterHistoryFilterOption) => {
            Text(option.label)
              .fontSize(FontSizes.labelSmall)
              .fontFamily(Fonts.LATO)
              .padding({ left: 14, right: 14, top: 8, bottom: 8 })
              .borderRadius(16)
              .backgroundColor(this.vm.letterHistoryFilter === option.apiValue ? this.mood.blush : this.mood.softSurface)
              .fontColor(this.vm.letterHistoryFilter === option.apiValue ? this.mood.accent : this.mood.stone)
              .border({
                width: 1,
                color: this.vm.letterHistoryFilter === option.apiValue ? this.mood.soft : this.mood.softOutline,
              })
              .onClick(() => {
                finishAction(this.selectHistoryFilter(option))
              })
          }, (option: LetterHistoryFilterOption) => `letter_filter_${option.value}`)
        }
        .padding({ left: 18, right: 18, top: 0, bottom: 4 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      if (this.letters.length === 0) {
        Text(this.vm.letterHistoryFilter === 'all' ?
          '给 TA 写第一封信吧' : '这里还没有符合条件的信件')
          .fontSize(FontSizes.bodyLarge)
          .fontFamily(Fonts.LATO)
          .fontColor(this.mood.stone)
          .width('100%')
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
          .margin({ top: 48 })
      } else {
        List({ space: 14 }) {
          ForEach(this.letters, (item: Letter) => {
            ListItem() {
              Stack({ alignContent: Alignment.TopEnd }) {
                Column({ space: 6 }) {
                  Row({ space: 8 }) {
                    Text(item.type === LetterType.CAPSULE ? 'Time Capsule' : 'Instant')
                      .fontSize(FontSizes.labelSmall)
                      .fontFamily(Fonts.LATO_LIGHT)
                      .fontColor(this.mood.accent)
                      .letterSpacing(1.2)
                    if (item.senderId === this.viewerId() && this.statusLabel(item).length > 0) {
                      Text(this.statusLabel(item))
                        .fontSize(9)
                        .fontFamily(Fonts.LATO)
                        .fontColor(item.deliveryStatus === 'read' ? this.mood.soft : this.mood.stone)
                        .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                        .borderRadius(4)
                        .backgroundColor(item.deliveryStatus === 'read' ?
                          'rgba(251,113,133,0.18)' : this.mood.softOutline)
                    }
                    if (Letter.isSealedFor(item, this.viewerId())) {
                      Text('未拆')
                        .fontSize(9)
                        .fontFamily(Fonts.LATO)
                        .fontColor('#E53935')
                        .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                        .borderRadius(4)
                        .backgroundColor('rgba(229,57,53,0.12)')
                    }
                  }

                  Text(item.title)
                    .fontSize(FontSizes.titleLarge)
                    .fontFamily(Fonts.GARAMOND)
                    .fontColor(this.mood.onSurface)

                  if (!item.isUnlocked) {
                    Text(this.lockHint(item))
                      .fontSize(FontSizes.bodySmall)
                      .fontFamily(Fonts.LATO)
                      .fontStyle(FontStyle.Italic)
                      .fontColor(this.mood.stone)
                  } else if (Letter.isSealedFor(item, this.viewerId())) {
                    Text('轻触拆开这封信')
                      .fontSize(FontSizes.bodySmall)
                      .fontFamily(Fonts.LATO)
                      .fontStyle(FontStyle.Italic)
                      .fontColor(this.mood.soft)
                  } else if (item.summary) {
                    Text(item.summary)
                      .fontSize(FontSizes.bodySmall)
                      .fontFamily(Fonts.LATO)
                      .fontColor(this.mood.stone)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }

                  Text(`FROM  ${item.senderNickname}`)
                    .fontSize(FontSizes.labelSmall)
                    .fontFamily(Fonts.LATO_LIGHT)
                    .fontColor(this.mood.stone)
                    .margin({ top: 8 })
                    .letterSpacing(1.2)
                }
                .width('100%')
                .padding(18)
                .alignItems(HorizontalAlign.Start)

                Text(Letter.isSealedFor(item, this.viewerId()) ? '✉' : '♥')
                  .fontSize(16)
                  .fontColor(this.mood.accent)
                  .width(36)
                  .height(36)
                  .textAlign(TextAlign.Center)
                  .border({ width: 1, color: this.mood.softOutline, style: BorderStyle.Dashed })
                  .borderRadius(4)
                  .margin({ top: 14, right: 14 })
                  .rotate({ angle: 12 })
              }
              .width('100%')
              .backgroundColor(Letter.isSealedFor(item, this.viewerId()) ?
                'rgba(255,228,232,0.65)' : this.mood.softSurface)
              .borderRadius(Radii.medium)
              .border({ width: 1, color: this.mood.softOutline })
              .onClick(() => {
                finishAction(this.onLetterClick(item))
              })
            }
          }, (item: Letter) => `${item.id}_${item.isOpened}_${item.deliveryStatus}_${this.uiEpoch}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 24 })
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
  }
}

// ─── 我 / 我们 ────────────────────────────────────────

@Component
struct ProfileTabContent {
  @Consume @Watch('onVisibility') mainVisible: boolean
  @Prop mood: MoodPalette
  @Prop @Watch('onEpoch') uiEpoch: number
  @State confirmAction: string = ''
  @State relationOpen: boolean = false
  @State unbindReason: string = ''
  @State meNicknameState: string = '我'
  @State meAvatarUrl: string = ''
  @State coverUrlState: string = ''
  @State spaceNameState: string = '我的小宇宙'
  @State partnerNicknameState: string = 'TA'
  @State partnerAvatarUrl: string = ''
  @State lovingDaysState: number = -1
  @State togetherDateState: string = ''
  @State boundSpaceName: string = '我们'
  @State hasPartnerState: boolean = false
  @State incomingCard: IncomingBindRequest = new IncomingBindRequest()
  @State outgoingCard: OutgoingBindRequest = new OutgoingBindRequest()
  @State unbindCard: UnbindingRequest = new UnbindingRequest()
  @State bindBusy: boolean = false
  private confirmUnbindId: string = ''
  private disposed: boolean = false
  private accountBusy: boolean = false
  @State versionName: string = '1.0.0'
  @State termsUrl: string = `${Constants.API_BASE_URL}legal/terms`
  @State privacyUrl: string = `${Constants.API_BASE_URL}legal/privacy`
  @State legalTitle: string = ''
  @State legalUrl: string = ''
  @State feedbackOpen: boolean = false
  @State accountOpen: boolean = false
  @State phoneEditor: boolean = false
  @State phoneStep: number = 0
  @State phoneProof: string = ''
  @State currentCode: string = ''
  @State currentCooldown: number = 0
  @State nextPhone: string = ''
  @State phoneCode: string = ''
  @State phoneCooldown: number = 0
  @State phoneBusy: boolean = false
  private phoneGeneration: number = 0
  private phoneTimer: number = -1
  private currentUntil: number = 0
  private phoneUntil: number = 0
  private vm: AppViewModel = AppViewModel.getInstance()

  private openIcp(): void {
    const context = getContext(this) as common.UIAbilityContext
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: 'https://beian.miit.gov.cn/',
    }
    context.startAbility(want).catch(() => {
    })
  }

  aboutToAppear(): void {
    this.reload()
    finishAction(this.loadLegalLinks())
    try {
      this.versionName = bundleManager
        .getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION)
        .versionName
    } catch (_e) {
      this.versionName = '1.0.0'
    }
  }
  aboutToDisappear(): void {
    this.disposed = true
    this.phoneGeneration++
    this.stopCooldown()
  }

  onVisibility(): void {
    if (this.mainVisible) {
      this.syncCooldown()
    } else {
      this.stopCooldown()
    }
  }

  onEpoch(): void {
    this.reload()
  }

  private async loadLegalLinks(): Promise<void> {
    try {
      const links = await this.vm.repository.legalLinks()
      if (this.disposed) return
      if ((links.termsUrl ?? '').length > 0) {
        this.termsUrl = links.termsUrl ?? this.termsUrl
      }
      if ((links.privacyUrl ?? '').length > 0) {
        this.privacyUrl = links.privacyUrl ?? this.privacyUrl
      }
    } catch (_e) {
      // 还没配好时，继续打开原来的协议页
    }
  }

  reload(): void {
    this.incomingCard = incomingBinds(this.vm)[0] ?? new IncomingBindRequest()
    this.outgoingCard = this.outgoing() ?? new OutgoingBindRequest()
    this.unbindCard = this.vm.data.couple?.pendingUnbinding ?? new UnbindingRequest()
    if ((this.confirmAction === 'confirm' || this.confirmAction === 'cancel') &&
      this.confirmUnbindId !== this.unbindCard.id) {
      this.confirmAction = ''
    }
    const nextAvatar = this.vm.data.user?.avatarUrl ?? ''
    // 先清空再赋值，确保 @State 即使 URL 相近也能驱动子组件刷新
    if (this.meAvatarUrl === nextAvatar && nextAvatar.length > 0) {
      this.meAvatarUrl = ''
    }
    this.meNicknameState = this.vm.data.user?.nickname ?? '我'
    this.meAvatarUrl = nextAvatar
    this.coverUrlState = this.vm.data.user?.coupleCoverUrl ?? ''
    const partner = this.partner()
    this.hasPartnerState = this.vm.data.linked && partner !== null
    this.partnerNicknameState = partner?.nickname ?? 'TA'
    this.partnerAvatarUrl = partner?.avatarUrl ?? ''
    this.lovingDaysState = this.vm.data.lovingDays !== null ? this.vm.data.lovingDays as number : -1
    this.togetherDateState = this.vm.data.couple?.togetherDate ?? ''
    this.boundSpaceName = this.vm.data.couple?.name ?? '我们'
    const n = this.vm.data.couple?.name
    if (n && n.trim().length > 0) {
      this.spaceNameState = n
    } else {
      this.spaceNameState = this.mood.solo ? '我的小宇宙' : '我们的小宇宙'
    }
  }

  private hasPartner(): boolean {
    return this.hasPartnerState
  }

  private partner(): CoupleMember | null {
    const meId = this.vm.data.user?.id ?? ''
    const members = this.vm.data.couple?.members
    if (!members) {
      return null
    }
    for (let i = 0; i < members.length; i++) {
      if (members[i].id !== meId) {
        return members[i]
      }
    }
    return null
  }

  private outgoing(): OutgoingBindRequest | null {
    if (this.vm.data.linked) return null
    const o = this.vm.data.pendingOutgoingBind ?? this.vm.data.couple?.pendingOutgoingBind ?? null
    if (o && o.id.length > 0) {
      return o
    }
    return null
  }

  private async handleBind(id: string, action: string): Promise<void> {
    if (!id || this.bindBusy || this.disposed || !this.mainVisible) return
    // 只校验当前请求是否仍有效，绝不用刷新后的列表首项替换用户点击的 ID。
    const pending = action === 'cancel' ? this.outgoing()?.id === id :
      incomingBinds(this.vm).some((request: IncomingBindRequest) => request.id === id)
    if (!pending) {
      this.reload()
      return
    }
    this.bindBusy = true
    try {
      if (action === 'accept') {
        await this.vm.acceptBind(id)
      } else if (action === 'reject') {
        await this.vm.rejectBind(id)
      } else {
        await this.vm.cancelBind(id)
      }
    } finally {
      if (!this.disposed) this.bindBusy = false
    }
  }

  private openUnbindConfirm(action: string): void {
    this.confirmUnbindId = this.unbindCard.id
    this.confirmAction = action
  }

  private cancelUnbind(id: string): void {
    if (id && id === this.vm.data.couple?.pendingUnbinding?.id) {
      finishAction(this.vm.cancelUnbinding(id))
    }
  }

  build() {
    Stack() {
      Scroll() {
        Column({ space: 0 }) {
          PageHeader({
            mood: this.mood,
            title: this.mood.solo ? '我的小宇宙' : '我们的小宇宙',
            subtitle: this.mood.solo ? 'My Soft World' : 'Our Private World',
          })

          if (!this.hasPartner()) {
            if (this.incomingCard.id.length > 0) {
              IncomingBindCard({
                mood: this.mood,
                requestId: this.incomingCard.id,
                busy: this.bindBusy,
                spaceName: this.spaceNameState,
                meNickname: this.meNicknameState,
                meAvatarUrl: this.meAvatarUrl,
                inviterNickname: this.incomingCard.requesterNickname,
                inviterAvatarUrl: this.incomingCard.requesterAvatarUrl ?? '',
                inviterLabel: bindInviterLabel(this.incomingCard.requesterNickname, this.incomingCard.requesterPhone),
                onEdit: () => AppNav.push('pages/SpaceEditPage'),
                onMeAvatarClick: () => AppNav.push('pages/AvatarEditPage'),
                onAccept: (id: string) => finishAction(this.handleBind(id, 'accept')),
                onReject: (id: string) => finishAction(this.handleBind(id, 'reject')),
              })
            } else {
              EmptyCoupleCard({
                mood: this.mood,
                spaceName: this.spaceNameState,
                meNickname: this.meNicknameState,
                meAvatarUrl: this.meAvatarUrl,
                outgoingId: this.outgoingCard.id,
                busy: this.bindBusy,
                outgoingNickname: this.outgoingCard.targetNickname,
                outgoingAvatarUrl: this.outgoingCard.targetAvatarUrl ?? '',
                outgoingLabel: bindInviterLabel(this.outgoingCard.targetNickname, this.outgoingCard.targetPhone),
                onEdit: () => AppNav.push('pages/SpaceEditPage'),
                onMeAvatarClick: () => AppNav.push('pages/AvatarEditPage'),
                onBind: () => AppNav.push('pages/CouplePage'),
                onCancelOutgoing: (id: string) => finishAction(this.handleBind(id, 'cancel')),
              })
            }
          } else {
            BoundCoupleCard({
              mood: this.mood,
              spaceName: this.boundSpaceName,
              togetherDate: this.togetherDateState,
              lovingDays: this.lovingDaysState,
              meNickname: this.meNicknameState,
              meAvatarUrl: this.meAvatarUrl,
              partnerNickname: this.partnerNicknameState,
              partnerAvatarUrl: this.partnerAvatarUrl,
              coupleCoverUrl: this.coverUrlState,
              onEdit: () => AppNav.push('pages/SpaceEditPage'),
              onMeAvatarClick: () => AppNav.push('pages/AvatarEditPage'),
            })
          }

          Text('账号')
            .fontSize(13)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .width('100%')
            .margin({ top: 22, left: 6, bottom: 8 })
          Column() {
            this.ProfileMenuLine('账号', this.accountPhoneLabel(), () => {
              this.accountOpen = true
            })
          }
          .width('100%')
          .borderRadius(24)
          .backgroundColor(this.mood.softSurface)
          .border({ width: 1, color: this.mood.softOutline })

          Text('关于 Lover')
            .fontSize(13)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .width('100%')
            .margin({ top: 22, left: 6, bottom: 8 })
          Column() {
            this.ProfileMenuLine('用户协议', '', () => {
              this.legalTitle = '用户协议'
              this.legalUrl = this.termsUrl
            })
            Divider().color(this.mood.softOutline).strokeWidth(1).margin({ left: 16, right: 16 })
            this.ProfileMenuLine('隐私政策', '', () => {
              this.legalTitle = '隐私政策'
              this.legalUrl = this.privacyUrl
            })
            Divider().color(this.mood.softOutline).strokeWidth(1).margin({ left: 16, right: 16 })
            this.ProfileMenuLine('意见反馈', '', () => {
              this.feedbackOpen = true
            })
          }
          .width('100%')
          .borderRadius(24)
          .backgroundColor(this.mood.softSurface)
          .border({ width: 1, color: this.mood.softOutline })

          Column({ space: 10 }) {
            if (this.hasPartner() && this.unbindCard.id && this.unbindCard.requestedBy === this.vm.data.user?.id) {
              Text('你提出了分开，还在等对方。在那之前，你们还在一起。')
                .fontSize(FontSizes.bodyMedium)
                .fontFamily(Fonts.LATO)
                .fontColor(this.mood.stone)
                .textAlign(TextAlign.Center)
                .width('100%')
              Button('收回这个申请')
                .width('100%')
                .height(44)
                .backgroundColor(Color.Transparent)
                .fontColor(this.mood.stone)
                .fontFamily(Fonts.LATO)
                .onClick(() => this.openUnbindConfirm('cancel'))
            } else if (this.hasPartner() && this.unbindCard.id) {
              Column({ space: 10 }) {
                Text('对方提起了分开')
                  .fontSize(FontSizes.titleLarge)
                  .fontFamily(Fonts.GARAMOND)
                  .fontColor(this.mood.onSurface)
                  .width('100%')
                Text('你还没有点头。点头之后，时光、信件和纪念日都还留着，但你们谁也打不开了。')
                  .fontSize(FontSizes.bodyMedium)
                  .fontFamily(Fonts.LATO)
                  .fontColor(this.mood.stone)
                  .width('100%')
                Button('我们继续')
                  .width('100%')
                  .height(48)
                  .borderRadius(22)
                  .backgroundColor(this.mood.soft)
                  .fontColor(Colors.white)
                  .fontFamily(Fonts.LATO)
                  .onClick(() => this.cancelUnbind(this.unbindCard.id))
                Button('若也决定分开')
                  .width('100%')
                  .height(44)
                  .backgroundColor(Color.Transparent)
                  .fontColor(this.mood.stone)
                  .fontFamily(Fonts.LATO)
                  .onClick(() => this.openUnbindConfirm('confirm'))
              }
              .width('100%')
              .padding(22)
              .backgroundColor(this.mood.blush)
              .borderRadius(28)
            }

            Text(`版本 ${this.versionName}`)
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .opacity(0.72)
              .textAlign(TextAlign.Center)
              .width('100%')
              .margin({ top: 28 })
            Text('苏ICP备2026092513号-7A')
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .opacity(0.72)
              .textAlign(TextAlign.Center)
              .width('100%')
              .margin({ top: 4 })
              .onClick(() => { this.openIcp() })
          }
          .width('100%')
          .margin({ top: 20 })
          .padding({ bottom: 48 })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 12, bottom: 12 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)

      if (this.legalUrl.length > 0) {
        LegalDocumentPage({
          mood: this.mood,
          title: this.legalTitle,
          url: this.legalUrl,
          onBack: () => { this.legalUrl = '' },
        })
      }
      if (this.feedbackOpen) {
        FeedbackPage({
          mood: this.mood,
          onBack: () => { this.feedbackOpen = false },
        })
      }
      if (this.accountOpen) {
        this.AccountOverlay()
      }
      if (this.phoneEditor) {
        this.PhoneChangeOverlay()
      }
      if (this.relationOpen && this.hasPartner()) {
        this.RelationOverlay()
      }
      if (this.confirmAction.length > 0) {
        this.ConfirmOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  RelationOverlay() {
    Column() {
      Scroll() {
        Column({ space: 12 }) {
          Text('返回')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .padding({ top: 8, bottom: 8 })
            .onClick(() => { this.relationOpen = false })
          Text('先别急着分开')
            .fontSize(FontSizes.headlineMedium)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(this.mood.accent)
            .width('100%')
            .margin({ top: 12 })
          Text('这里是你们两个人的地方。日子、照片和信，都是一天一天放进来的。')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.onSurface)
            .width('100%')
          Text('分开要两个人都点头。在对方同意之前，一切还和现在一样，也可以把申请收回。')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.onSurface)
            .width('100%')
          Text('一旦分开，时光、信件和纪念日都还留着，但你们谁也打不开了。')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.onSurface)
            .width('100%')
          SoftTextField({
            mood: this.mood,
            label: '想对对方说的话（可以不写）',
            value: $unbindReason,
            placeholder: '',
            maxLength: 300,
            multiline: true,
            areaHeight: 96,
          })
            .margin({ top: 10 })
          Text('我还是想申请分开')
            .fontSize(FontSizes.bodySmall)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ top: 28, bottom: 20 })
            .onClick(() => { this.confirmAction = 'request' })
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, top: 12, bottom: 12 })
    .backgroundColor(this.mood.background)
  }

  @Builder
  ConfirmOverlay() {
    Column() {
      Column({ space: 14 }) {
        Text(this.confirmTitle())
          .fontSize(FontSizes.titleLarge)
          .fontFamily(Fonts.GARAMOND)
          .fontColor(this.mood.onSurface)
          .width('100%')

        Text(this.confirmBody())
          .fontSize(FontSizes.bodyMedium)
          .fontFamily(Fonts.LATO)
          .fontColor(this.mood.stone)
          .width('100%')

        Row({ space: 12 }) {
          if (this.confirmAction === 'logout' || this.confirmAction === 'delete' || this.confirmAction === 'delete-blocked') {
            Button('取消')
              .layoutWeight(1)
              .height(44)
              .backgroundColor(Color.Transparent)
              .fontColor(this.mood.stone)
              .onClick(() => { this.confirmAction = '' })
            Button(this.confirmAction === 'delete' ? '注销' : (this.confirmAction === 'delete-blocked' ? '知道了' : '确认'))
              .layoutWeight(1)
              .height(44)
              .backgroundColor(Color.Transparent)
              .fontColor(this.mood.soft)
              .onClick(() => finishAction(this.runConfirm()))
          } else {
            Button(this.confirmLeaveLabel())
              .layoutWeight(1)
              .height(44)
              .backgroundColor(Color.Transparent)
              .fontColor(this.mood.stone)
              .onClick(() => finishAction(this.runLeave()))
            Button(this.confirmStayLabel())
              .layoutWeight(1)
              .height(44)
              .backgroundColor(Color.Transparent)
              .fontColor(this.mood.soft)
              .onClick(() => this.runStay())
          }
        }
        .width('100%')
      }
      .width('86%')
      .padding(22)
      .backgroundColor(this.mood.background)
      .borderRadius(28)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('rgba(0,0,0,0.35)')
  }

  private confirmTitle(): string {
    if (this.confirmAction === 'request') {
      return '再留一留，好吗'
    }
    if (this.confirmAction === 'confirm') {
      return '确定要答应分开吗'
    }
    if (this.confirmAction === 'cancel') {
      return '收回分开的申请？'
    }
    if (this.confirmAction === 'delete' || this.confirmAction === 'delete-blocked') {
      return '注销账号？'
    }
    return '确认退出？'
  }

  private confirmBody(): string {
    if (this.confirmAction === 'request') {
      return '申请送出后，对方会看到。对方拒绝的话，这段关系就继续。对方同意之后，时光、信件和纪念日都还留着，但你们谁也打不开了。'
    }
    if (this.confirmAction === 'confirm') {
      return '点头之后就不能撤回。这些日子会留下，但你们都无法再查看。如果还想走下去，就选择继续。'
    }
    if (this.confirmAction === 'cancel') {
      return '收回之后，对方就不会再被问到。你们还是现在这样。'
    }
    if (this.confirmAction === 'delete-blocked') {
      return '请先解除关系，再注销账号。'
    }
    if (this.confirmAction === 'delete') {
      return '注销后账号和其中的内容都会删掉，不能恢复。'
    }
    return '退出后可再次使用手机号登录。'
  }

  private confirmStayLabel(): string {
    if (this.confirmAction === 'request') {
      return '再留一留'
    }
    if (this.confirmAction === 'confirm') {
      return '我们继续'
    }
    return '收回申请'
  }

  private confirmLeaveLabel(): string {
    if (this.confirmAction === 'request') {
      return '送出申请'
    }
    if (this.confirmAction === 'confirm') {
      return '答应分开'
    }
    return '先留着'
  }

  private runStay(): void {
    const action = this.confirmAction
    this.confirmAction = ''
    if (action === 'confirm' || action === 'cancel') {
      this.cancelUnbind(this.confirmUnbindId)
    }
  }

  private async runLeave(): Promise<void> {
    const action = this.confirmAction
    this.confirmAction = ''
    if (action === 'request') {
      this.relationOpen = false
      const reason = this.unbindReason.trim()
      await this.vm.requestUnbinding(reason.length > 0 ? reason : null)
      return
    }
    if (action === 'confirm') {
      const id = this.confirmUnbindId
      if (id && id === this.vm.data.couple?.pendingUnbinding?.id) {
        await this.vm.confirmUnbinding(id)
      }
    }
  }

  private async runConfirm(): Promise<void> {
    const action = this.confirmAction
    this.confirmAction = ''
    if (this.accountBusy || (action !== 'delete' && action !== 'logout')) return
    this.accountBusy = true
    try {
      if (action === 'delete') {
        await this.vm.deleteAccount()
      } else {
        await this.vm.logout()
      }
    } catch (error) {
      if (this.disposed || !this.mainVisible) return
      this.vm.errorMessage = error instanceof Error ? error.message : (action === 'delete' ? '注销失败' : '退出失败')
      this.vm.bumpUi()
    } finally {
      this.accountBusy = false
    }
  }

  @Builder
  ProfileMenuLine(title: string, value: string, onTap: () => void) {
    Row() {
      Text(title)
        .fontSize(FontSizes.bodyLarge)
        .fontFamily(Fonts.LATO)
        .fontColor(this.mood.onSurface)
        .layoutWeight(1)
      if (value.length > 0) {
        Text(value)
          .fontSize(FontSizes.bodySmall)
          .fontFamily(Fonts.LATO)
          .fontColor(this.mood.stone)
          .margin({ right: 6 })
      }
      Text('›')
        .fontSize(18)
        .fontColor(this.mood.stone)
        .opacity(0.45)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 16, bottom: 16 })
    .onClick(() => { onTap() })
  }

  private accountPhoneLabel(): string {
    const phone = this.maskPhone(this.vm.data.user?.phone ?? '')
    return phone.length > 0 ? phone : '未记录'
  }

  private maskPhone(phone: string): string {
    const digits = phone.replace(/\D/g, '')
    if (digits.length < 7) {
      return phone.length > 0 ? phone : '未记录'
    }
    return `${digits.substring(0, 3)}****${digits.substring(digits.length - 4)}`
  }

  @Builder
  AccountOverlay() {
    Column() {
      Scroll() {
        Column({ space: 12 }) {
          Text('返回')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .padding({ top: 8, bottom: 8 })
            .onClick(() => { this.accountOpen = false })
          Text('账号')
            .fontSize(FontSizes.headlineMedium)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(this.mood.accent)
            .width('100%')
          Text('手机号')
            .fontSize(FontSizes.bodySmall)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .width('100%')
          Text(this.maskPhone(this.vm.data.user?.phone ?? ''))
            .fontSize(FontSizes.titleLarge)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.onSurface)
            .width('100%')
          ProfileSettingRow({
            mood: this.mood,
            title: '修改手机号',
            detail: '先验证当前号码，再验证新号码',
            iconGlyph: '☎',
            onTap: () => {
              this.phoneEditor = true
              this.syncCooldown()
            },
          })
          Text('登录')
            .fontSize(FontSizes.titleMedium)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(this.mood.onSurface)
            .width('100%')
            .margin({ top: 8 })
          ProfileSettingRow({
            mood: this.mood,
            title: '退出登录',
            detail: '退出后可用手机号再次进入',
            iconGlyph: '↪',
            onTap: () => { this.confirmAction = 'logout' },
          })
          if (this.hasPartner() && this.unbindCard.id && this.unbindCard.requestedBy === this.vm.data.user?.id) {
            Text('你提出了分开，还在等对方。')
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ top: 28 })
            Text('收回这个申请')
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ top: 8, bottom: 8 })
              .onClick(() => this.openUnbindConfirm('cancel'))
          } else if (this.hasPartner() && this.unbindCard.id) {
            Text('对方提起了分开。')
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ top: 28 })
            Text('我们继续')
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ top: 8, bottom: 4 })
              .onClick(() => this.cancelUnbind(this.unbindCard.id))
            Text('若也决定分开')
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .opacity(0.72)
              .textAlign(TextAlign.Center)
              .width('100%')
              .onClick(() => this.openUnbindConfirm('confirm'))
          } else if (this.hasPartner()) {
            Text('如果有一天真的要分开')
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .opacity(0.72)
              .textAlign(TextAlign.Center)
              .width('100%')
              .padding({ top: 36, bottom: 8 })
              .onClick(() => { this.relationOpen = true })
          }
          Text('注销账号')
            .fontSize(FontSizes.bodySmall)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ top: 36, bottom: 20 })
            .onClick(() => {
              this.confirmAction = this.hasPartner() ? 'delete-blocked' : 'delete'
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 24 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.mood.background)
  }

  @Builder
  PhoneChangeOverlay() {
    Column() {
      Scroll() {
        Column({ space: 12 }) {
          Text('返回')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .padding({ top: 8, bottom: 8 })
            .onClick(() => { this.backFromPhoneChange() })
          Text('修改手机号')
            .fontSize(FontSizes.headlineMedium)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(this.mood.accent)
            .width('100%')
          if (this.phoneStep === 0) {
            Text('先验证当前手机号。验证码会发到这个号码上。')
              .fontSize(FontSizes.bodyMedium)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .width('100%')
            Text(this.maskPhone(this.vm.data.user?.phone ?? ''))
              .fontSize(FontSizes.titleLarge)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.onSurface)
              .width('100%')
            if (this.phoneProof.length === 0) {
              Row({ space: 10 }) {
                Column() {
                  SoftTextField({
                    mood: this.mood,
                    label: '验证码',
                    value: $currentCode,
                    placeholder: '',
                    maxLength: 6,
                    inputType: InputType.Number,
                  })
                }
                .layoutWeight(1)
                Button(this.currentCooldown > 0 ? `${this.currentCooldown}s` : '获取')
                  .height(56)
                  .margin({ top: 8 })
                  .enabled(!this.phoneBusy && this.currentCooldown === 0)
                  .onClick(() => finishAction(this.runPhoneAction('sendCurrent')))
              }
              .width('100%')
              .alignItems(VerticalAlign.Bottom)
              Button('下一步')
                .width('100%')
                .height(48)
                .margin({ top: 12 })
                .enabled(!this.phoneBusy && this.currentCode.length === 6)
                .backgroundColor(this.mood.soft)
                .fontColor(this.mood.onSurface)
                .onClick(() => finishAction(this.runPhoneAction('verify')))
            } else {
              Text('当前手机号已验证')
                .fontSize(FontSizes.bodyMedium)
                .fontFamily(Fonts.LATO)
                .fontColor(this.mood.stone)
                .width('100%')
              Button('下一步')
                .width('100%')
                .height(48)
                .margin({ top: 12 })
                .backgroundColor(this.mood.soft)
                .fontColor(this.mood.onSurface)
                .onClick(() => { this.phoneStep = 1 })
              Text('重新验证')
                .fontSize(FontSizes.bodyMedium)
                .fontFamily(Fonts.LATO)
                .fontColor(this.mood.stone)
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 8, bottom: 8 })
                .onClick(() => { this.phoneProof = '' })
            }
            Text('如果这个号码已经收不到短信，请发邮件至 zhouzhuheyuan@zzhysmart.cn')
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .opacity(0.72)
              .width('100%')
              .margin({ top: 24 })
          } else {
            Text('再验证新手机号。更换后，用新号码登录。')
              .fontSize(FontSizes.bodyMedium)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .width('100%')
            SoftTextField({
              mood: this.mood,
              label: '新手机号',
              value: $nextPhone,
              placeholder: '请输入新手机号',
              maxLength: 11,
              inputType: InputType.PhoneNumber,
            })
            Row({ space: 10 }) {
              Column() {
                SoftTextField({
                  mood: this.mood,
                  label: '验证码',
                  value: $phoneCode,
                  placeholder: '',
                  maxLength: 6,
                  inputType: InputType.Number,
                })
              }
              .layoutWeight(1)
              Button(this.phoneCooldown > 0 ? `${this.phoneCooldown}s` : '获取')
                .height(56)
                .margin({ top: 8 })
                .enabled(!this.phoneBusy && this.nextPhone.length === 11 && this.phoneCooldown === 0)
                .onClick(() => finishAction(this.runPhoneAction('sendNext')))
            }
            .width('100%')
            .alignItems(VerticalAlign.Bottom)
            Button('确认更换')
              .width('100%')
              .height(48)
              .margin({ top: 12 })
              .enabled(!this.phoneBusy && this.nextPhone.length === 11 && this.phoneCode.length === 6)
              .backgroundColor(this.mood.soft)
              .fontColor(this.mood.onSurface)
              .onClick(() => finishAction(this.runPhoneAction('submit')))
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 24 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.mood.background)
  }

  private backFromPhoneChange(): void {
    if (this.phoneStep === 1) {
      this.phoneGeneration++
      this.phoneBusy = false
      this.phoneStep = 0
      return
    }
    this.closePhoneEditor()
  }

  private closePhoneEditor(): void {
    this.phoneGeneration++
    this.phoneBusy = false
    this.stopCooldown()
    this.phoneEditor = false
    this.phoneStep = 0
    this.currentCode = ''
    this.phoneProof = ''
    this.nextPhone = ''
    this.phoneCode = ''
  }

  private phoneProofExpired(message: string): boolean {
    if (message.indexOf('请先验证当前手机号') < 0) {
      return false
    }
    this.phoneProof = ''
    this.phoneStep = 0
    return true
  }

  private stopCooldown(): void {
    if (this.phoneTimer !== -1) {
      clearInterval(this.phoneTimer)
      this.phoneTimer = -1
    }
  }

  private syncCooldown(): void {
    if (this.disposed || !this.mainVisible || !this.phoneEditor) return
    const now = Date.now()
    this.currentCooldown = Math.max(0, Math.ceil((this.currentUntil - now) / 1000))
    this.phoneCooldown = Math.max(0, Math.ceil((this.phoneUntil - now) / 1000))
    if (this.currentCooldown === 0 && this.phoneCooldown === 0) {
      this.stopCooldown()
    } else if (this.phoneTimer === -1) {
      this.phoneTimer = setInterval(() => this.syncCooldown(), 1000)
    }
  }

  private async runPhoneAction(action: string): Promise<void> {
    if (this.phoneBusy || !this.phoneEditor || !this.mainVisible || this.disposed) return
    const generation = this.phoneGeneration
    this.phoneBusy = true
    try {
      if (action === 'verify') {
        if (this.currentCode.length !== 6) return
        const proof = await this.vm.repository.verifyCurrentPhone(this.currentCode)
        if (generation !== this.phoneGeneration) return
        this.phoneProof = proof
        this.currentCode = ''
        this.phoneStep = 1
      } else if (action === 'submit') {
        if (this.nextPhone.length !== 11 || this.phoneCode.length !== 6 || !this.phoneProof) return
        await this.vm.repository.changePhone(this.nextPhone, this.phoneCode, this.phoneProof)
        if (generation !== this.phoneGeneration) return
        this.closePhoneEditor()
        this.vm.bumpUi()
      } else {
        const current = action === 'sendCurrent'
        if (current ? this.currentCooldown > 0 : this.nextPhone.length !== 11 || this.phoneCooldown > 0 ||
          !this.phoneProof) return
        const resp = current ? await this.vm.repository.sendCurrentPhoneCode() :
          await this.vm.repository.sendPhoneCode(this.nextPhone, this.phoneProof)
        if (generation !== this.phoneGeneration) return
        const until = Date.now() + (resp.cooldownSeconds > 0 ? resp.cooldownSeconds : 60) * 1000
        if (current) this.currentUntil = until
        else this.phoneUntil = until
        this.syncCooldown()
      }
      this.vm.errorMessage = null
    } catch (error) {
      if (generation !== this.phoneGeneration) return
      const fallback = action === 'verify' ? '验证失败' : (action === 'submit' ? '更换失败' : '发送失败')
      const message = error instanceof Error ? error.message : fallback
      this.phoneProofExpired(message)
      this.vm.errorMessage = message
      this.vm.bumpUi()
    } finally {
      if (generation === this.phoneGeneration) this.phoneBusy = false
    }
  }
}