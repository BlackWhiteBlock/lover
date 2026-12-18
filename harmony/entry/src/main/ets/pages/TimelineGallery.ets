/**
 * Timeline gallery — mirrors Android TimelineGallery.kt
 * Featured card + dual-column staggered masonry (SINGLE / DUO / STRIP).
 */
import { Fonts } from '../core/design/Fonts'
import { Colors, FontSizes, Radii } from '../core/design/Theme'
import type { MoodPalette } from '../core/design/Theme'
import { MediaAssetPart, MediaItem, MediaType, PendingOutingMemory } from '../core/model/Models'
import { AppNav } from '../core/nav/AppNav'
import { PendingMediaUpload } from '../core/data/AppViewModel'

enum TimelineCardVariant {
  SINGLE = 0,
  DUO = 1,
  STRIP = 2,
}

const HEIGHT_BEAT: number[] = [210, 240, 230, 180, 220, 250, 200, 215, 190]
const STRIP_SLOTS: number[] = [0, 1]

class TimelineCardPlan {
  item: MediaItem = new MediaItem()
  variant: TimelineCardVariant = TimelineCardVariant.SINGLE
  heightDp: number = 210
  key: string = ''
}

function mediaCount(item: MediaItem): number {
  const n = item.assets ? item.assets.length : 0
  if (n > 0) {
    return n
  }
  return MediaItem.coverOf(item) !== null ? 1 : 0
}

/** 邀约时光：约定 + 完成时间，一眼看到“什么时候约的、什么时候去的”。对齐安卓 outingTimeLine。 */
function outingTimeLine(item: MediaItem): string {
  if (item.origin !== 'outing') {
    return ''
  }
  const parts: string[] = []
  const meet = formatOutingMoment(item.outingMeetAt, true)
  if (meet.length > 0) {
    parts.push(`约定 ${meet}`)
  }
  const done = formatOutingMoment(item.outingCompletedAt, false)
  if (done.length > 0) {
    parts.push(`完成 ${done}`)
  }
  return parts.join(' · ')
}

function formatOutingMoment(iso: string, withTime: boolean): string {
  if (iso.length === 0) {
    return ''
  }
  const time = Date.parse(iso)
  if (Number.isNaN(time)) {
    return ''
  }
  const shanghai = new Date(time + 8 * 60 * 60 * 1000)
  const month = shanghai.getUTCMonth() + 1
  const day = shanghai.getUTCDate()
  const dayText = `${month}月${day}日`
  if (!withTime) {
    return dayText
  }
  const hour = shanghai.getUTCHours()
  const minute = shanghai.getUTCMinutes()
  const hh = hour < 10 ? `0${hour}` : `${hour}`
  const mm = minute < 10 ? `0${minute}` : `${minute}`
  return `${dayText} ${hh}:${mm}`
}

function uploadProgress(u: PendingMediaUpload): number {
  if (u.total <= 0) {
    return 0
  }
  const fraction = Math.min(u.fileFraction, 1)
  return Math.min(1, Math.max(0, (u.completed + fraction) / u.total))
}

function preferredVariant(item: MediaItem): TimelineCardVariant {
  const count = mediaCount(item)
  const hasVideo = MediaItem.hasVideoAsset(item)
  if (count <= 1) {
    return TimelineCardVariant.SINGLE
  }
  if (hasVideo) {
    return TimelineCardVariant.DUO
  }
  if (count >= 4) {
    return TimelineCardVariant.STRIP
  }
  return TimelineCardVariant.DUO
}

function eligibleVariants(item: MediaItem): TimelineCardVariant[] {
  const count = mediaCount(item)
  if (count <= 1) {
    return [TimelineCardVariant.SINGLE]
  }
  if (count <= 3) {
    return [TimelineCardVariant.DUO, TimelineCardVariant.SINGLE]
  }
  return [TimelineCardVariant.STRIP, TimelineCardVariant.DUO, TimelineCardVariant.SINGLE]
}

function resolveVariant(item: MediaItem, previous: TimelineCardVariant | null): TimelineCardVariant {
  const eligible = eligibleVariants(item)
  let preferred = preferredVariant(item)
  let found = false
  for (let i = 0; i < eligible.length; i++) {
    if (eligible[i] === preferred) {
      found = true
      break
    }
  }
  if (!found) {
    preferred = eligible[0]
  }
  if (previous === null || preferred !== previous) {
    return preferred
  }
  for (let i = 0; i < eligible.length; i++) {
    if (eligible[i] !== previous) {
      return eligible[i]
    }
  }
  return preferred
}

function planTimelineCards(items: MediaItem[]): TimelineCardPlan[] {
  const plans: TimelineCardPlan[] = []
  let previous: TimelineCardVariant | null = null
  let previousHeight = 0
  for (let index = 0; index < items.length; index++) {
    const item = items[index]
    const variant = resolveVariant(item, previous)
    let height = HEIGHT_BEAT[index % HEIGHT_BEAT.length]
    if (item.caption.trim().length > 50) {
      height = Math.min(height + 20, 270)
    }
    if (height === previousHeight) {
      height = Math.min(270, Math.max(180, height + 20))
      if (height === previousHeight) {
        height = height >= 230 ? height - 30 : height + 30
      }
    }
    const plan = new TimelineCardPlan()
    plan.item = item
    plan.variant = variant
    plan.heightDp = height
    plan.key = `${item.id}_${variant}_${height}`
    plans.push(plan)
    previous = variant
    previousHeight = height
  }
  return plans
}

@Component
export struct TimelineGalleryContent {
  @Prop mood: MoodPalette
  @Prop @Watch('onMediaChange') media: MediaItem[] = []
  @Prop @Watch('onPendingUploads') pendingUploads: PendingMediaUpload[] = []
  @Prop pendingOutings: PendingOutingMemory[] = []
  @Prop hasMore: boolean = false
  onLoadMore: () => void = () => {}
  onOpenOuting: (item: PendingOutingMemory) => void = (_item: PendingOutingMemory) => {}
  onRetryUpload: (id: string) => void = (_id: string) => {}
  onAbandonUpload: (id: string) => void = (_id: string) => {}

  @State private featured: MediaItem | null = null
  @State private leftPlans: TimelineCardPlan[] = []
  @State private rightPlans: TimelineCardPlan[] = []
  private galleryScroller: Scroller = new Scroller()
  private pinnedUploadId: string = ''

  aboutToAppear(): void {
    this.rebuild()
    this.pinUpload()
  }

  onPendingUploads(): void {
    this.pinUpload()
  }

  private pinUpload(): void {
    if (this.pendingUploads.length === 0) {
      return
    }
    const id = this.pendingUploads[0].id
    if (id.length === 0 || id === this.pinnedUploadId) {
      return
    }
    this.pinnedUploadId = id
    this.galleryScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: true })
  }

  onMediaChange(): void {
    this.rebuild()
  }

  private rebuild(): void {
    if (this.media.length === 0) {
      this.featured = null
      this.leftPlans = []
      this.rightPlans = []
      return
    }
    this.featured = this.media[0]
    const rest = planTimelineCards(this.media.slice(1))
    const left: TimelineCardPlan[] = []
    const right: TimelineCardPlan[] = []
    for (let i = 0; i < rest.length; i++) {
      if (i % 2 === 0) {
        left.push(rest[i])
      } else {
        right.push(rest[i])
      }
    }
    this.leftPlans = left
    this.rightPlans = right
  }

  build() {
    Scroll(this.galleryScroller) {
      Column({ space: 20 }) {
        if (this.pendingUploads.length > 0) {
          Column({ space: 12 }) {
            ForEach(this.pendingUploads, (u: PendingMediaUpload) => {
              UploadingMediaCard({
                mood: this.mood,
                pending: u,
                onRetry: () => this.onRetryUpload(u.id),
                onAbandon: () => this.onAbandonUpload(u.id),
              })
            }, (u: PendingMediaUpload) => u.id)
          }
          .width('100%')
        }
        if (this.pendingOutings.length > 0) {
          ForEach(this.pendingOutings, (outing: PendingOutingMemory) => {
            PendingOutingCard({
              mood: this.mood,
              outing: outing,
              onOpen: () => this.onOpenOuting(outing),
            })
          }, (outing: PendingOutingMemory) => outing.id)
        }

        if (this.featured !== null) {
          FeaturedTimelineCard({
            mood: this.mood,
            item: this.featured as MediaItem,
          })
        }

        if (this.leftPlans.length > 0 || this.rightPlans.length > 0) {
          Row({ space: 12 }) {
            Column({ space: 12 }) {
              ForEach(this.leftPlans, (plan: TimelineCardPlan) => {
                TimelineVariantCard({ mood: this.mood, plan: plan })
              }, (plan: TimelineCardPlan) => `L_${plan.key}`)
            }
            .layoutWeight(1)

            Column({ space: 12 }) {
              ForEach(this.rightPlans, (plan: TimelineCardPlan) => {
                TimelineVariantCard({ mood: this.mood, plan: plan })
              }, (plan: TimelineCardPlan) => `R_${plan.key}`)
            }
            .layoutWeight(1)
            .padding({ top: 40 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }

        // 触底：有下一页才转圈加载；否则显示「没有更多」
        if (this.media.length > 0) {
          Column() {
            if (this.hasMore) {
              LoadingProgress()
                .width(24)
                .height(24)
                .color(this.mood.soft)
                .onAppear(() => this.onLoadMore())
            } else {
              Text('没有更多时光记录')
                .fontSize(FontSizes.bodySmall)
                .fontFamily(Fonts.LATO)
                .fontColor(this.mood.stone)
            }
          }
          .width('100%')
          .height(56)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }

        Blank().height(120)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 4 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}

@Component
struct TimelineVariantCard {
  @Prop mood: MoodPalette
  @Prop plan: TimelineCardPlan = new TimelineCardPlan()

  build() {
    if (this.plan.variant === TimelineCardVariant.DUO) {
      CardDuo({ mood: this.mood, item: this.plan.item, heightDp: this.plan.heightDp })
    } else if (this.plan.variant === TimelineCardVariant.STRIP) {
      CardStrip({ mood: this.mood, item: this.plan.item, heightDp: this.plan.heightDp })
    } else {
      CardSingle({ mood: this.mood, item: this.plan.item, heightDp: this.plan.heightDp })
    }
  }
}

@Component
struct PendingOutingCard {
  @Prop mood: MoodPalette
  @Prop outing: PendingOutingMemory = new PendingOutingMemory()
  onOpen: () => void = () => {}
  @State photoLoaded: boolean = false

  private onPhoto(): boolean {
    return this.outing.imageUrl.length > 0 && this.photoLoaded
  }

  private metaLine(): string {
    const parts: string[] = []
    if (this.outing.mediaDate.length > 0) {
      parts.push(this.outing.mediaDate)
    }
    if (this.outing.area.length > 0) {
      parts.push(this.outing.area)
    }
    return parts.join(' · ')
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.outing.imageUrl.length > 0) {
        Image(this.outing.imageUrl)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .onComplete(() => {
            this.photoLoaded = true
          })
          .onError(() => {
            this.photoLoaded = false
          })
        if (this.onPhoto()) {
          Column()
            .width('100%')
            .height('100%')
            .linearGradient({
              angle: 180,
              colors: [['rgba(0,0,0,0.22)', 0], ['rgba(74,42,50,0.55)', 1]],
            })
        }
      }
      Column({ space: 6 }) {
        Text('待完成 · 邀约')
          .fontSize(FontSizes.labelSmall)
          .fontColor(this.onPhoto() ? 'rgba(255,255,255,0.78)' : this.mood.soft)
        Text(this.outing.placeName)
          .fontSize(FontSizes.headlineMedium)
          .fontColor(this.onPhoto() ? Colors.white : this.mood.accent)
        Text(this.metaLine())
          .fontSize(FontSizes.bodyMedium)
          .fontColor(this.onPhoto() ? 'rgba(255,255,255,0.7)' : this.mood.stone)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 22, right: 22, top: 20, bottom: 20 })
    }
    .width('100%')
    .borderRadius(34)
    .clip(true)
    .backgroundColor(this.outing.imageUrl.length > 0 ? Colors.white : this.mood.blush)
    .onClick(() => this.onOpen())
  }
}

@Component
struct FeaturedTimelineCard {
  @Prop mood: MoodPalette
  @Prop item: MediaItem = new MediaItem()

  private sorted(): MediaAssetPart[] {
    return MediaItem.sortedAssets(this.item)
  }

  private strip(): MediaAssetPart[] {
    return this.sorted().slice(0, 4)
  }

  private overflow(): number {
    return Math.max(0, this.sorted().length - 4)
  }

  private titleText(): string {
    return this.item.caption.length > 0 ? this.item.caption : this.item.mediaDate
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.BottomStart }) {
        MediaThumb({ mood: this.mood, part: MediaItem.coverOf(this.item) })
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: [
              ['rgba(0,0,0,0)', 0],
              ['rgba(0,0,0,0)', 0.55],
              ['rgba(0,0,0,0.5)', 1],
            ],
          })
        Column({ space: 4 }) {
          Text(this.titleText())
            .fontSize(FontSizes.titleLarge)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(Colors.white)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          if (outingTimeLine(this.item).length > 0) {
            Text(outingTimeLine(this.item))
              .fontSize(FontSizes.labelSmall)
              .fontColor('rgba(255,255,255,0.78)')
              .width('100%')
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 12, bottom: 12 })

        if (MediaItem.hasVideoAsset(this.item)) {
          VideoBadge()
            .position({ x: 14, y: 14 })
        }
      }
      .width('100%')
      .layoutWeight(0.65)

      Row({ space: 6 }) {
        ForEach(this.strip(), (part: MediaAssetPart, index: number) => {
          Stack() {
            MediaThumb({ mood: this.mood, part: part })
            if (part.type === MediaType.VIDEO) {
              VideoScrim({ large: false })
            }
          }
          .layoutWeight(index === 0 ? 1.5 : 1)
          .height('100%')
          .borderRadius(12)
          .clip(true)
        }, (part: MediaAssetPart, index: number) => `ft_${this.item.id}_${part.assetId}_${index}`)

        if (this.overflow() > 0) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.sorted().length > 4) {
              MediaThumb({ mood: this.mood, part: this.sorted()[4], alpha: 0.45 })
            } else {
              Column().width('100%').height('100%').backgroundColor(this.mood.blush)
            }
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('rgba(0,0,0,0.35)')
            Text(`+${this.overflow()}`)
              .fontSize(FontSizes.bodyMedium)
              .fontFamily(Fonts.LATO_LIGHT)
              .fontColor(Colors.white)
          }
          .layoutWeight(1)
          .height('100%')
          .borderRadius(12)
          .clip(true)
        }

        Column({ space: 2 }) {
          Text(this.item.mediaDate)
            .fontSize(9)
            .fontFamily(Fonts.LATO_LIGHT)
            .fontColor(this.mood.stone)
            .opacity(0.75)
            .maxLines(2)
          if (this.item.assets.length > 1) {
            Text(`${this.item.assets.length} 张`)
              .fontSize(9)
              .fontFamily(Fonts.LATO_LIGHT)
              .fontColor(this.mood.stone)
              .opacity(0.45)
          }
        }
        .width(56)
        .justifyContent(FlexAlign.Center)
      }
      .width('100%')
      .layoutWeight(0.35)
      .padding(8)
      .backgroundColor('rgba(255,255,255,0.72)')
    }
    .width('100%')
    .height(300)
    .borderRadius(Radii.extraLarge)
    .clip(true)
    .backgroundColor(this.mood.blush)
    .onClick(() => AppNav.pushMediaDetail(this.item.id))
  }
}

@Component
struct CardSingle {
  @Prop mood: MoodPalette
  @Prop item: MediaItem = new MediaItem()
  @Prop heightDp: number = 210

  private caption(): string {
    return this.item.caption.length > 0 ? this.item.caption : '未命名时光'
  }

  build() {
    Stack({ alignContent: Alignment.BottomStart }) {
      MediaThumb({ mood: this.mood, part: MediaItem.coverOf(this.item) })
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 180,
          colors: [
            ['rgba(0,0,0,0)', 0],
            ['rgba(0,0,0,0)', 0.55],
            ['rgba(0,0,0,0.65)', 1],
          ],
        })
      if (MediaItem.hasVideoAsset(this.item)) {
        VideoBadge()
          .position({ x: 12, y: 12 })
      }
      Column({ space: 2 }) {
        Text(this.caption())
          .fontSize(FontSizes.bodySmall)
          .fontFamily(Fonts.LATO)
          .fontColor(Colors.white)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.item.mediaDate)
          .fontSize(10)
          .fontFamily(Fonts.LATO_LIGHT)
          .fontColor(Colors.white)
          .opacity(0.55)
      }
      .width('100%')
      .padding(14)
    }
    .width('100%')
    .height(this.heightDp)
    .borderRadius(28)
    .clip(true)
    .backgroundColor(this.mood.blush)
    .onClick(() => AppNav.pushMediaDetail(this.item.id))
  }
}

@Component
struct CardDuo {
  @Prop mood: MoodPalette
  @Prop item: MediaItem = new MediaItem()
  @Prop heightDp: number = 210

  private sorted(): MediaAssetPart[] {
    return MediaItem.sortedAssets(this.item)
  }

  private top(): MediaAssetPart | null {
    const s = this.sorted()
    return s.length > 0 ? s[0] : null
  }

  private bottom(): MediaAssetPart | null {
    const s = this.sorted()
    if (s.length > 1) {
      return s[1]
    }
    return this.top()
  }

  private caption(): string {
    return this.item.caption.length > 0 ? this.item.caption : '未命名时光'
  }

  build() {
    Column({ space: 4 }) {
      Stack({ alignContent: Alignment.BottomStart }) {
        MediaThumb({ mood: this.mood, part: this.top() })
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: [
              ['rgba(0,0,0,0.18)', 0],
              ['rgba(0,0,0,0)', 1],
            ],
          })
        Text(this.caption())
          .fontSize(FontSizes.bodySmall)
          .fontFamily(Fonts.LATO)
          .fontColor(Colors.white)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      }
      .width('100%')
      .layoutWeight(3)
      .borderRadius({ topLeft: 28, topRight: 28 })
      .clip(true)
      .backgroundColor(this.mood.blush)

      Stack({ alignContent: Alignment.BottomEnd }) {
        MediaThumb({ mood: this.mood, part: this.bottom() })
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: [
              ['rgba(0,0,0,0)', 0],
              ['rgba(0,0,0,0.4)', 1],
            ],
          })
        Text(this.item.mediaDate)
          .fontSize(9)
          .fontFamily(Fonts.LATO_LIGHT)
          .fontColor(Colors.white)
          .opacity(0.65)
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        if (this.bottom() !== null && (this.bottom() as MediaAssetPart).type === MediaType.VIDEO) {
          VideoScrim({ large: true })
        }
      }
      .width('100%')
      .layoutWeight(2)
      .borderRadius({ bottomLeft: 28, bottomRight: 28 })
      .clip(true)
      .backgroundColor(this.mood.blush)
    }
    .width('100%')
    .height(this.heightDp)
    .onClick(() => AppNav.pushMediaDetail(this.item.id))
  }
}

@Component
struct CardStrip {
  @Prop mood: MoodPalette
  @Prop item: MediaItem = new MediaItem()
  @Prop heightDp: number = 210

  private sorted(): MediaAssetPart[] {
    return MediaItem.sortedAssets(this.item)
  }

  private thumbs(): MediaAssetPart[] {
    return this.sorted().slice(1, 3)
  }

  private caption(): string {
    return this.item.caption.length > 0 ? this.item.caption : '未命名时光'
  }

  build() {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        MediaThumb({ mood: this.mood, part: MediaItem.coverOf(this.item) })
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: [
              ['rgba(0,0,0,0)', 0],
              ['rgba(0,0,0,0.28)', 1],
            ],
          })
        if (MediaItem.hasVideoAsset(this.item)) {
          VideoBadge()
            .position({ x: 10, y: 10 })
        }
      }
      .width('100%')
      .layoutWeight(0.62)

      Row({ space: 6 }) {
        ForEach(STRIP_SLOTS, (index: number) => {
          Stack({ alignContent: Alignment.Center }) {
            if (this.thumbs().length > index) {
              MediaThumb({ mood: this.mood, part: this.thumbs()[index] })
              if (this.thumbs()[index].type === MediaType.VIDEO) {
                VideoScrim({ large: false })
              }
            } else {
              Column()
                .width('100%')
                .height('100%')
                .backgroundColor(this.withAlpha(this.mood.soft, 0.12))
              Text('图')
                .fontSize(12)
                .fontColor(this.mood.soft)
                .opacity(0.35)
            }
          }
          .layoutWeight(1)
          .height('100%')
          .borderRadius(12)
          .clip(true)
        }, (index: number) => `strip_${this.item.id}_${index}`)

        Column() {
          Text(this.caption())
            .fontSize(FontSizes.labelMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(this.item.mediaDate)
            .fontSize(9)
            .fontFamily(Fonts.LATO_LIGHT)
            .fontColor(this.mood.stone)
            .opacity(0.45)
        }
        .layoutWeight(1.05)
        .height('100%')
        .justifyContent(FlexAlign.End)
        .padding({ left: 2, bottom: 2 })
      }
      .width('100%')
      .layoutWeight(0.38)
      .padding(6)
    }
    .width('100%')
    .height(this.heightDp)
    .borderRadius(28)
    .clip(true)
    .backgroundColor('rgba(255,255,255,0.55)')
    .onClick(() => AppNav.pushMediaDetail(this.item.id))
  }

  private withAlpha(hex: string, alpha: number): string {
    if (hex.length === 7 && hex.startsWith('#')) {
      const r = Number.parseInt(hex.substring(1, 3), 16)
      const g = Number.parseInt(hex.substring(3, 5), 16)
      const b = Number.parseInt(hex.substring(5, 7), 16)
      return `rgba(${r},${g},${b},${alpha})`
    }
    return hex
  }
}

/**
 * Uploading placeholder card — full-width timeline card with progress.
 */
@Component
struct UploadWash {
  @Prop @Watch('onTarget') target: number = 0.04
  @State lead: number = 0.04
  private shown: number = -1

  aboutToAppear(): void {
    const lead = this.clamp(this.target)
    this.shown = lead
    this.lead = lead
  }

  onTarget(): void {
    const lead = this.clamp(this.target)
    if (Math.abs(lead - this.shown) < 0.008) {
      return
    }
    this.shown = lead
    animateTo({ duration: 480, curve: Curve.FastOutSlowIn }, () => {
      this.lead = lead
    })
  }

  private clamp(value: number): number {
    return Math.min(1, Math.max(0.04, value))
  }

  private washColors(): Array<[string, number]> {
    const lead = this.lead
    const before = Math.max(0, lead - 0.16)
    const after = Math.min(1, lead + 0.08)
    const colors: Array<[string, number]> = []
    const add = (at: number, color: string): void => {
      const pos = Math.min(1, Math.max(0, at))
      if (colors.length > 0 && pos <= colors[colors.length - 1][1] + 0.001) {
        return
      }
      colors.push([color, pos])
    }
    add(0, 'rgba(255,255,255,0)')
    add(before, 'rgba(255,255,255,0)')
    add(lead, 'rgba(255,214,222,0.78)')
    add(after, 'rgba(74,42,50,0.42)')
    add(1, 'rgba(74,42,50,0.42)')
    return colors
  }

  build() {
    Column()
      .width('100%')
      .height('100%')
      .linearGradient({
        angle: 90,
        colors: this.washColors(),
      })
      .hitTestBehavior(HitTestMode.None)
  }
}

@Component
struct UploadingMediaCard {
  @Prop mood: MoodPalette
  @Prop pending: PendingMediaUpload = new PendingMediaUpload()
  onRetry: () => void = () => {}
  onAbandon: () => void = () => {}

  private previewSrc(): string {
    const p = this.pending.previewUri
    if (p.length === 0) {
      return ''
    }
    if (p.startsWith('file://') || p.startsWith('data:')) {
      return p
    }
    return `file://${p}`
  }

  private footerText(): string {
    const cap = this.pending.caption.trim()
    if (cap.length > 0) {
      return cap
    }
    return this.pending.mediaDate
  }

  build() {
    Stack() {
      if (this.previewSrc().length > 0) {
        Image(this.previewSrc())
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
      } else {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.mood.blush)
      }

      if (this.pending.failed) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('rgba(0,0,0,0.46)')
        Column({ space: 8 }) {
          Text('没有存下')
            .fontSize(FontSizes.titleMedium)
            .fontFamily(Fonts.LATO)
            .fontWeight(FontWeight.Medium)
            .fontColor(Colors.white)
          if (this.pending.errorText.length > 0) {
            Text(this.pending.errorText)
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor('rgba(255,255,255,0.86)')
              .textAlign(TextAlign.Center)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          Row({ space: 18 }) {
            Text('重试')
              .fontSize(FontSizes.bodyMedium)
              .fontColor(Colors.white)
              .fontWeight(FontWeight.Medium)
              .padding({ left: 18, right: 18, top: 8, bottom: 8 })
              .borderRadius(18)
              .backgroundColor('rgba(255,255,255,0.18)')
              .onClick(() => this.onRetry())
            Text('放弃')
              .fontSize(FontSizes.bodyMedium)
              .fontColor('rgba(255,255,255,0.9)')
              .padding({ left: 18, right: 18, top: 8, bottom: 8 })
              .onClick(() => this.onAbandon())
          }
        }
        .width('100%')
        .padding({ left: 28, right: 28 })
        .alignItems(HorizontalAlign.Center)
        .align(Alignment.Center)
      } else {
        UploadWash({ target: Math.min(1, Math.max(0.04, uploadProgress(this.pending))) })
      }

      Column() {
        Text(this.footerText())
          .fontSize(FontSizes.bodySmall)
          .fontFamily(Fonts.LATO)
          .fontColor(Colors.white)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .width('100%')
      .padding(12)
      .linearGradient({
        angle: 180,
        colors: [['rgba(0,0,0,0)', 0], ['rgba(0,0,0,0.5)', 1]],
      })
      .align(Alignment.Bottom)

      if (this.pending.assetCount > 1) {
        Text(`${this.pending.assetCount}`)
          .fontSize(FontSizes.labelMedium)
          .fontFamily(Fonts.LATO)
          .fontColor(Colors.white)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(10)
          .backgroundColor('rgba(0,0,0,0.45)')
          .margin({ top: 10, right: 10 })
          .align(Alignment.TopEnd)
      }
    }
    .width('100%')
    .height(188)
    .borderRadius(32)
    .clip(true)
    .backgroundColor(this.mood.blush)
  }
}

@Component
struct MediaThumb {
  @Prop mood: MoodPalette
  @Prop part: MediaAssetPart | null = null
  @Prop alpha: number = 1

  build() {
    if (this.part !== null && MediaItem.partUrl(this.part).length > 0) {
      Image(MediaItem.partUrl(this.part))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .opacity(this.alpha)
    } else {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.mood.blush)
        .opacity(this.alpha)
    }
  }
}

@Component
struct VideoBadge {
  build() {
    Stack({ alignContent: Alignment.Center }) {
      Image($r('app.media.ic_play_arrow'))
        .width(14)
        .height(14)
    }
    .width(24)
    .height(24)
    .borderRadius(12)
    .backgroundColor('rgba(255,255,255,0.28)')
  }
}

@Component
struct VideoScrim {
  @Prop large: boolean = false

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(0,0,0,0.22)')
      Stack({ alignContent: Alignment.Center }) {
        Image($r('app.media.ic_play_arrow'))
          .width(this.large ? 16 : 12)
          .height(this.large ? 16 : 12)
      }
      .width(this.large ? 28 : 22)
      .height(this.large ? 28 : 22)
      .borderRadius(14)
      .backgroundColor('rgba(255,255,255,0.28)')
    }
    .width('100%')
    .height('100%')
  }
}
