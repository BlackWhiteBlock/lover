/**
 * Media detail — memory page aligned with Android MediaDetailScreen.
 * Hero + meta + caption card + asset collage + lightbox (not a black full-screen viewer).
 */
import { display } from '@kit.ArkUI'
import { AppNav, MediaDetailParams } from '../core/nav/AppNav'
import { AppViewModel, PendingMediaEdit } from '../core/data/AppViewModel'
import { CoupleMood, SoleilMood, Colors, FontSizes } from '../core/design/Theme'
import type { MoodPalette } from '../core/design/Theme'
import { Fonts } from '../core/design/Fonts'
import { LoverNoticeBar, NoticeKind } from '../core/design/LoverNotice'
import { MediaItem, MediaAssetPart, MediaType, CoupleMember } from '../core/model/Models'
import { DateUtils } from '../core/util/DateUtils'

const SOFT_ROSE_BORDER = '#FFF1F2'
const SOFT_ROSE_FILL = '#FFF1F2'
const LIGHT_ROSE_LINE = '#FECDD3'

@Entry
@Component
struct MediaDetailPage {
  @State mood: MoodPalette = CoupleMood
  @State mediaItem: MediaItem | null = null
  @State assets: MediaAssetPart[] = []
  @State loading: boolean = true
  @State lightboxIndex: number = -1
  @State heroHeight: number = 480
  @State savePending: boolean = false
  @State saveFailed: boolean = false
  @State saveProgress: number = 0
  @State saveError: string = ''
  @State notice: string = ''
  @State noticeKind: NoticeKind = 'info'
  private vm: AppViewModel = AppViewModel.getInstance()
  private mediaId: string = ''
  private requestVersion: number = 0
  private owner: string = ''
  private ownerEpoch: number = -1
  private videoController: VideoController = new VideoController()
  private openingEdit: boolean = false
  private syncTimer: number = -1
  private seenUiEpoch: number = -1
  private noticeTimer: number = -1

  aboutToAppear(): void {
    this.mood = this.vm.data.linked ? CoupleMood : SoleilMood
    try {
      const d = display.getDefaultDisplaySync()
      this.heroHeight = this.getUIContext().px2vp(d.height * 0.62)
    } catch (_e) {
      this.heroHeight = 480
    }
    const params = AppNav.params<MediaDetailParams>()
    this.mediaId = params?.mediaId ?? ''
    this.owner = this.vm.data.user?.id ?? ''
    this.ownerEpoch = this.vm.sessionEpoch
  }

  onPageShow(): void {
    this.openingEdit = false
    this.startSyncTimer()
    if (this.mediaId.length > 0 && this.current(this.requestVersion)) {
      if (!this.applyPendingEdit()) {
        void this.loadMedia()
      }
    } else {
      this.mediaItem = null
      this.assets = []
      this.closeLightbox()
      this.loading = false
    }
  }

  onPageHide(): void {
    this.requestVersion++
    this.stopSyncTimer()
    if (this.assets[this.lightboxIndex]?.type === MediaType.VIDEO) {
      try { this.videoController.pause() } catch (_e) { this.closeLightbox() }
    }
  }

  aboutToDisappear(): void {
    this.requestVersion++
    this.stopSyncTimer()
    if (this.noticeTimer >= 0) {
      clearTimeout(this.noticeTimer)
      this.noticeTimer = -1
    }
  }

  private startSyncTimer(): void {
    if (this.syncTimer !== -1) {
      return
    }
    this.seenUiEpoch = this.vm.uiEpoch
    this.syncTimer = setInterval(() => {
      if (this.seenUiEpoch !== this.vm.uiEpoch) {
        this.seenUiEpoch = this.vm.uiEpoch
        this.syncSaveState()
      }
    }, 400)
  }

  private stopSyncTimer(): void {
    if (this.syncTimer !== -1) {
      clearInterval(this.syncTimer)
      this.syncTimer = -1
    }
  }

  private pendingEdit(): PendingMediaEdit | null {
    const pending = this.vm.pendingMediaEdit
    if (pending && pending.mediaId === this.mediaId) {
      return pending
    }
    return null
  }

  private applyPendingEdit(): boolean {
    const pending = this.pendingEdit()
    if (!pending) {
      this.savePending = false
      this.saveFailed = false
      this.saveProgress = 0
      this.saveError = ''
      return false
    }
    this.mediaItem = pending.preview
    this.assets = MediaItem.sortedAssets(pending.preview)
    this.loading = false
    this.savePending = true
    this.saveFailed = pending.failed
    this.saveProgress = pending.progress
    this.saveError = pending.errorText
    return true
  }

  private syncSaveState(): void {
    this.syncNotice()
    if (this.applyPendingEdit()) {
      return
    }
    const saved = this.vm.mediaEditSaved
    if (saved && saved.id === this.mediaId) {
      this.vm.consumeMediaEditSaved()
      this.mediaItem = saved
      this.assets = MediaItem.sortedAssets(saved)
      this.loading = false
      void this.loadMedia()
    }
  }

  private syncNotice(): void {
    if (this.vm.errorMessage && this.vm.errorMessage.length > 0) {
      this.showNotice(this.vm.errorMessage, 'error')
    } else if (this.vm.successMessage && this.vm.successMessage.length > 0) {
      this.showNotice(this.vm.successMessage, 'success')
    } else if (this.vm.noticeMessage && this.vm.noticeMessage.length > 0) {
      this.showNotice(this.vm.noticeMessage, 'info')
    }
  }

  private showNotice(message: string, kind: NoticeKind): void {
    this.notice = message
    this.noticeKind = kind
    if (this.noticeTimer >= 0) {
      clearTimeout(this.noticeTimer)
    }
    this.noticeTimer = setTimeout(() => {
      this.notice = ''
      this.noticeTimer = -1
    }, 3600)
  }

  private current(version: number): boolean {
    return version === this.requestVersion && this.ownerEpoch === this.vm.sessionEpoch &&
      this.owner === (this.vm.data.user?.id ?? '')
  }

  async loadMedia(): Promise<void> {
    if (this.applyPendingEdit()) {
      return
    }
    const version = ++this.requestVersion
    let found = this.vm.consumePendingOpenMedia(this.mediaId)
    if (!found) {
      found = this.vm.data.media.find((m: MediaItem) => m.id === this.mediaId) ?? null
    }
    // 未读列表等入口可能不在当前年份筛选缓存里，回退拉详情
    if (!found) {
      found = await this.vm.fetchMediaDetail(this.mediaId)
    }
    if (!this.current(version)) {
      return
    }
    if (!found) {
      this.mediaItem = null
      this.assets = []
      this.loading = false
      return
    }
    this.mediaItem = found
    this.assets = MediaItem.sortedAssets(found)
    try {
      const signed = await this.vm.openMediaDetail(found)
      if (!this.current(version) || this.pendingEdit()) {
        return
      }
      this.mediaItem = signed
      this.assets = MediaItem.sortedAssets(signed)
    } catch (_e) {
      // Keep thumbnail/preview URLs — same as Android fallback
    }
    if (this.current(version)) {
      this.loading = false
    }
  }

  private titleText(): string {
    const cap = (this.mediaItem?.caption ?? '').trim()
    if (cap.length === 0) {
      return '我们的时光'
    }
    const nl = cap.indexOf('\n')
    return nl >= 0 ? cap.substring(0, nl) : cap
  }

  private moodLabel(): string {
    const n = this.assets.length
    if (n === 0) {
      return '瞬间'
    }
    if (n > 1) {
      return '相册'
    }
    return this.assets[0].type === MediaType.VIDEO ? '视频' : '照片'
  }

  private displayDate(): string {
    const raw = this.mediaItem?.mediaDate ?? ''
    if (raw.length < 8) {
      return raw
    }
    try {
      const d = DateUtils.parseDate(raw.substring(0, 10))
      return `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`
    } catch (_e) {
      return raw.replace(/-/g, '.')
    }
  }

  private uploaderName(): string {
    const uid = this.mediaItem?.uploaderId
    if (!uid || uid.length === 0) {
      return '我们'
    }
    const members: CoupleMember[] = this.vm.data.couple?.members ?? []
    for (let i = 0; i < members.length; i++) {
      if (members[i].id === uid) {
        return members[i].nickname.length > 0 ? members[i].nickname : 'TA'
      }
    }
    return 'TA'
  }

  private coverUrl(): string {
    if (this.assets.length === 0) {
      return ''
    }
    return MediaItem.partUrl(this.assets[0])
  }

  private assetPreview(part: MediaAssetPart): string {
    return MediaItem.partUrl(part)
  }

  private assetFull(part: MediaAssetPart): string {
    if (part.url && part.url.length > 0) {
      return part.url
    }
    return part.type === MediaType.VIDEO ? '' : MediaItem.partUrl(part)
  }

  private openLightbox(index: number): void {
    if (index < 0 || index >= this.assets.length) {
      return
    }
    this.lightboxIndex = index
  }

  private closeLightbox(): void {
    this.lightboxIndex = -1
  }

  private openEdit(): void {
    if (this.openingEdit || !this.mediaItem) {
      return
    }
    const pending = this.pendingEdit()
    if (pending) {
      this.showNotice(pending.failed ? '请先重试保存' : '正在保存，请稍候', 'info')
      return
    }
    this.openingEdit = true
    AppNav.pushMediaEdit(this.mediaId)
  }

  build() {
    Stack() {
      Column() {
        if (this.loading) {
          Column() {
            LoadingProgress().width(40).height(40).color(this.mood.soft)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (!this.mediaItem) {
          Column({ space: 12 }) {
            Text('找不到这段时光')
              .fontSize(FontSizes.bodyLarge)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
            Text('返回')
              .fontSize(FontSizes.bodyMedium)
              .fontColor(this.mood.accent)
              .onClick(() => AppNav.back())
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Scroll() {
            Column() {
              // ── Hero ──
              Stack({ alignContent: Alignment.BottomStart }) {
                if (this.coverUrl().length > 0) {
                  Image(this.coverUrl())
                    .width('100%')
                    .height('100%')
                    .objectFit(ImageFit.Cover)
                } else {
                  Column()
                    .width('100%')
                    .height('100%')
                    .backgroundColor(this.mood.blush)
                }

                // Dark protect + bottom blend into cream
                Column()
                  .width('100%')
                  .height('100%')
                  .linearGradient({
                    angle: 180,
                    colors: [
                      ['rgba(0,0,0,0.35)', 0],
                      ['rgba(0,0,0,0)', 0.35],
                      ['rgba(0,0,0,0.25)', 0.7],
                      ['rgba(0,0,0,0.5)', 1],
                    ],
                  })

                Column()
                  .width('100%')
                  .height('100%')
                  .linearGradient({
                    angle: 180,
                    colors: [
                      ['rgba(0,0,0,0)', 0],
                      ['rgba(0,0,0,0)', 0.55],
                      [this.mood.background, 1],
                    ],
                  })

                // Glass nav
                Row() {
                  Text('‹')
                    .fontSize(22)
                    .fontColor(Colors.white)
                    .width(40)
                    .height(40)
                    .textAlign(TextAlign.Center)
                    .borderRadius(20)
                    .backgroundColor('rgba(0,0,0,0.28)')
                    .border({ width: 1, color: 'rgba(255,255,255,0.35)' })
                    .onClick(() => AppNav.back())

                  Blank()

                  // Glass edit — dark glass so white SVG pencil is visible
                  Stack({ alignContent: Alignment.Center }) {
                    Image($r('app.media.ic_edit'))
                      .width(20)
                      .height(20)
                      .objectFit(ImageFit.Contain)
                      .fillColor('#FFFFFF')
                  }
                  .width(40)
                  .height(40)
                  .borderRadius(20)
                  .backgroundColor('rgba(0,0,0,0.28)')
                  .border({ width: 1, color: 'rgba(255,255,255,0.35)' })
                  .onClick(() => this.openEdit())
                }
                .width('100%')
                .padding({ left: 20, right: 20, top: 48, bottom: 12 })
                .alignItems(VerticalAlign.Center)
                .position({ x: 0, y: 0 })

                // Mood + title
                Column({ space: 12 }) {
                  Text(this.moodLabel().toUpperCase())
                    .fontSize(9)
                    .fontFamily(Fonts.LATO_LIGHT)
                    .fontColor(Colors.white)
                    .letterSpacing(2)
                    .padding({ left: 12, right: 12, top: 5, bottom: 5 })
                    .backgroundColor('rgba(255,255,255,0.2)')
                    .border({ width: 1, color: 'rgba(255,255,255,0.2)' })
                    .borderRadius(999)
                  Text(this.titleText())
                    .fontSize(30)
                    .fontFamily(Fonts.GARAMOND)
                    .fontColor(Colors.white)
                    .maxLines(3)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }
                .width('100%')
                .padding({ left: 24, right: 24, bottom: 28 })
              }
              .width('100%')
              .height(this.heroHeight)
              .clip(true)

              // ── Content ──
              Column({ space: 28 }) {
                if (this.savePending) {
                  this.SaveBanner()
                }
                Row({ space: 16 }) {
                  Row({ space: 6 }) {
                    Image($r('app.media.ic_calendar'))
                      .width(14)
                      .height(14)
                      .fillColor('rgba(133,122,120,0.7)')
                    Text(this.displayDate())
                      .fontSize(12)
                      .fontFamily(Fonts.LATO_LIGHT)
                      .fontColor('rgba(133,122,120,0.75)')
                  }
                  Text(this.uploaderName())
                    .fontSize(12)
                    .fontFamily(Fonts.LATO_LIGHT)
                    .fontColor('rgba(133,122,120,0.55)')
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                if ((this.mediaItem.caption ?? '').trim().length > 0) {
                  Column({ space: 20 }) {
                    Text(this.mediaItem.caption)
                      .fontSize(14)
                      .fontFamily(Fonts.LATO_LIGHT)
                      .fontColor('rgba(133,122,120,0.9)')
                      .lineHeight(26)
                      .width('100%')

                    Row({ space: 8 }) {
                      Divider()
                        .vertical(false)
                        .strokeWidth(1)
                        .color(LIGHT_ROSE_LINE)
                        .width(16)
                      Text('只有我们知道')
                        .fontSize(9)
                        .fontFamily(Fonts.LATO_LIGHT)
                        .fontColor('rgba(133,122,120,0.35)')
                        .letterSpacing(3)
                      Divider()
                        .vertical(false)
                        .strokeWidth(1)
                        .color('rgba(255,241,242,0.7)')
                        .layoutWeight(1)
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)
                  }
                  .width('100%')
                  .padding(24)
                  .backgroundColor('rgba(255,255,255,0.72)')
                  .border({ width: 1, color: SOFT_ROSE_BORDER })
                  .borderRadius(32)
                }

                if (this.assets.length > 0) {
                  Column({ space: 12 }) {
                    Text(`${this.assets.length} 个瞬间`)
                      .fontSize(9)
                      .fontFamily(Fonts.LATO_LIGHT)
                      .fontColor('rgba(133,122,120,0.35)')
                      .letterSpacing(3)
                      .alignSelf(ItemAlign.Start)

                    // Hero tile 4:3
                    this.MemoryTile(this.assets[0], 0, 56, 4 / 3, 32)

                    // Pair of squares
                    if (this.assets.length > 1) {
                      Row({ space: 12 }) {
                        Column() {
                          this.MemoryTile(this.assets[1], 1, 40, 1, 24)
                        }
                        .layoutWeight(1)

                        if (this.assets.length > 2) {
                          Column() {
                            this.MemoryTile(this.assets[2], 2, 40, 1, 24)
                          }
                          .layoutWeight(1)
                        } else {
                          Blank().layoutWeight(1)
                        }
                      }
                      .width('100%')
                    }

                    // Remaining alternating ratios
                    ForEach(this.tailAssets(), (entry: TailAsset) => {
                      this.MemoryTile(entry.part, entry.index, 48, entry.ratio, 28)
                    }, (entry: TailAsset) => `tail_${entry.index}_${entry.part.id}`)
                  }
                  .width('100%')
                }

                // Footer
                Column({ space: 12 }) {
                  Divider()
                    .vertical(false)
                    .strokeWidth(1)
                    .color(SOFT_ROSE_FILL)
                    .width(32)
                  Image($r('app.media.ic_nav_favorite'))
                    .width(16)
                    .height(16)
                    .fillColor(this.withAlpha(this.mood.soft, 0.35))
                  Text(`${this.displayDate()} · 永久珍藏`)
                    .fontSize(9)
                    .fontFamily(Fonts.LATO_LIGHT)
                    .fontColor('rgba(133,122,120,0.35)')
                    .letterSpacing(4)
                }
                .width('100%')
                .alignItems(HorizontalAlign.Center)
                .padding({ top: 8, bottom: 8 })
              }
              .width('100%')
              .padding({ left: 20, right: 20, bottom: 40, top: 8 })
            }
            .width('100%')
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.mood.background)

      // Lightbox overlay
      if (this.lightboxIndex >= 0 && this.lightboxIndex < this.assets.length) {
        this.Lightbox(this.assets[this.lightboxIndex])
      }

      if (this.notice.length > 0) {
        Column() {
          LoverNoticeBar({
            mood: this.mood,
            message: this.notice,
            kind: this.noticeKind,
            onDismiss: () => { this.notice = '' },
          })
        }
        .width('88%')
        .position({ x: '6%', y: 12 })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  SaveBanner() {
    Column({ space: 8 }) {
      Text(this.saveFailed ? '没有保存' : '正在保存')
        .fontSize(15)
        .fontFamily(Fonts.LATO)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.saveFailed ? this.mood.error : this.mood.accent)
      if (this.saveFailed) {
        Text(this.saveError.length > 0 ? this.saveError : '请重试，修改还留在这一页')
          .fontSize(13)
          .fontFamily(Fonts.LATO)
          .fontColor(this.mood.stone)
          .width('100%')
        Text('重试')
          .fontSize(14)
          .fontFamily(Fonts.LATO)
          .fontWeight(FontWeight.Medium)
          .fontColor(Colors.white)
          .padding({ left: 18, right: 18, top: 8, bottom: 8 })
          .borderRadius(18)
          .backgroundColor(this.mood.accent)
          .onClick(() => {
            this.vm.retryMediaEdit(this.mediaId)
            this.applyPendingEdit()
          })
      } else {
        Progress({ value: Math.round(this.saveProgress * 100), total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(4)
          .color(this.mood.accent)
          .backgroundColor(SOFT_ROSE_FILL)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 18, right: 18, top: 14, bottom: 14 })
    .backgroundColor('rgba(255,255,255,0.78)')
    .border({ width: 1, color: SOFT_ROSE_BORDER })
    .borderRadius(22)
  }

  private tailAssets(): TailAsset[] {
    const out: TailAsset[] = []
    for (let i = 3; i < this.assets.length; i++) {
      const t = new TailAsset()
      t.part = this.assets[i]
      t.index = i
      t.ratio = ((i - 3) % 2 === 0) ? (16 / 9) : (4 / 3)
      out.push(t)
    }
    return out
  }

  @Builder
  MemoryTile(
    part: MediaAssetPart,
    index: number,
    playSize: number,
    ratio: number,
    radius: number,
  ) {
    Stack({ alignContent: Alignment.Center }) {
      if (this.assetPreview(part).length > 0) {
        Image(this.assetPreview(part))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
      } else {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.mood.blush)
      }
      if (part.type === MediaType.VIDEO) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('rgba(0,0,0,0.2)')
        Column() {
          Image($r('app.media.ic_play_arrow'))
            .width(playSize * 0.4)
            .height(playSize * 0.4)
        }
        .width(playSize)
        .height(playSize)
        .justifyContent(FlexAlign.Center)
        .borderRadius(playSize / 2)
        .backgroundColor('rgba(255,255,255,0.3)')
        .border({ width: 1, color: 'rgba(255,255,255,0.35)' })
      }
    }
    .width('100%')
    .aspectRatio(ratio)
    .borderRadius(radius)
    .clip(true)
    .backgroundColor(this.mood.blush)
    .onClick(() => this.openLightbox(index))
  }

  @Builder
  Lightbox(part: MediaAssetPart) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(0,0,0,0.92)')
        .onClick(() => this.closeLightbox())

      if (part.type === MediaType.VIDEO && this.assetFull(part).length > 0) {
        Video({
          src: this.assetFull(part),
          previewUri: this.assetPreview(part),
          controller: this.videoController,
        })
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .controls(true)
          .autoPlay(true)
          .onClick(() => {
            // absorb — don't close while interacting with controls
          })
      } else if (part.type === MediaType.VIDEO) {
        Column({ space: 10 }) {
          Image($r('app.media.ic_play_arrow'))
            .width(36)
            .height(36)
            .opacity(0.55)
          Text('视频暂时无法加载')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(Colors.white)
        }
        .width('100%')
        .height(220)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Image(this.assetFull(part))
          .width('100%')
          .constraintSize({ maxHeight: '85%' })
          .objectFit(ImageFit.Contain)
          .margin({ left: 16, right: 16 })
          .borderRadius(16)
          .onClick(() => this.closeLightbox())
      }

      Text('‹')
        .fontSize(22)
        .fontColor(Colors.white)
        .width(40)
        .height(40)
        .textAlign(TextAlign.Center)
        .borderRadius(20)
        .backgroundColor('rgba(255,255,255,0.2)')
        .position({ x: 20, y: 48 })
        .onClick(() => this.closeLightbox())
    }
    .width('100%')
    .height('100%')
  }

  private withAlpha(hex: string, alpha: number): string {
    if (hex.length === 7 && hex.startsWith('#')) {
      const r = parseInt(hex.substring(1, 3), 16)
      const g = parseInt(hex.substring(3, 5), 16)
      const b = parseInt(hex.substring(5, 7), 16)
      return `rgba(${r},${g},${b},${alpha})`
    }
    return hex
  }
}

class TailAsset {
  part: MediaAssetPart = new MediaAssetPart()
  index: number = 0
  ratio: number = 16 / 9
}
