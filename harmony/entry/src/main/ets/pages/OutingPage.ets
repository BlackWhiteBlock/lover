/**
 * 去哪玩 — 对齐安卓 OutingScreen / OutingMemoryScreen。
 */
import { AppDialog, AppNav } from '../core/nav/AppNav'
import { AppViewModel } from '../core/data/AppViewModel'
import { Colors, CoupleMood, FontSizes, Radii } from '../core/design/Theme'
import { SoftTextField, LoverDateField } from '../core/design/SoftInputs'
import { MediaPicker } from '../core/media/MediaPicker'
import { MediaFileInput, OutingInvite, OutingPlace } from '../core/model/Models'
import { geoLocationManager } from '@kit.LocationKit'
import { abilityAccessCtrl, common } from '@kit.AbilityKit'

class MeetDateValue {
  year: number = 2026
  month: number = 0
  day: number = 1
}

class MeetTimeValue {
  hour: number = 14
  minute: number = 0
}

export class OutingPageParams {
  mode: string = 'play'
  inviteId: string = ''
  mediaId: string = ''
  placeName: string = ''
  area: string = ''
  address: string = ''
  mediaDate: string = ''
  caption: string = ''
}

@Entry
@Component
struct OutingPage {
  @State mode: string = 'play'
  @State places: OutingPlace[] = []
  @State categories: string[] = []
  @State drawnId: string = ''
  @State seenIds: string[] = []
  @State category: string = ''
  @State visitedIds: string[] = []
  @State skipVisited: boolean = false
  @State radiusKm: number = 0
  @State hereLat: number = 0
  @State hereLng: number = 0
  @State hasHere: boolean = false
  @State recordMemory: boolean = true
  @State categoryOpen: boolean = false
  @State distanceOpen: boolean = false
  @State meetDate: string = ''
  @State meetTime: string = ''
  @State dateOpen: boolean = false
  @State timeOpen: boolean = false
  @State pickYear: number = 2026
  @State pickMonth: number = 1
  @State pickDay: number = 1
  @State pickHour: number = 14
  @State pickMinute: number = 0
  private readonly radiusChoices: number[] = [0, 1, 3, 5, 10]
  @State invite: OutingInvite | null = null
  @State hereDetail: string = ''
  @State busy: boolean = false
  @State message: string = ''
  @State placeName: string = ''
  @State area: string = ''
  @State address: string = ''
  @State date: string = ''
  @State caption: string = ''
  @State partIds: string[] = []
  @State newCount: number = 0
  private files: MediaFileInput[] = []
  private inviteId: string = ''
  private mediaId: string = ''
  private vm: AppViewModel = AppViewModel.getInstance()
  private picker: MediaPicker | null = null
  private mood = CoupleMood

  aboutToAppear(): void {
    this.picker = new MediaPicker(getContext(this) as common.UIAbilityContext)
    const params = AppNav.params<OutingPageParams>()
    if (params && params.mode === 'memory') {
      this.mode = 'memory'
      this.inviteId = params.inviteId
      this.mediaId = params.mediaId
      this.placeName = params.placeName
      this.area = params.area
      this.address = params.address
      this.date = params.mediaDate
      this.caption = params.caption
      this.loadMemory()
      return
    }
    this.prepareMeet()
    this.reload()
  }

  private weekLabel(year: number, month: number, day: number): string {
    const date = new Date(year, month - 1, day)
    const names = ['周日', '周一', '周二', '周三', '周四', '周五', '周六']
    return names[date.getDay()]
  }

  private meetRangeStart(): Date {
    const today = new Date()
    return new Date(today.getFullYear(), today.getMonth(), today.getDate())
  }

  private meetRangeEnd(): Date {
    const today = new Date()
    return new Date(today.getFullYear() + 2, today.getMonth(), today.getDate())
  }

  private prepareMeet(): void {
    const when = new Date()
    when.setHours(when.getHours() + 1, 0, 0, 0)
    const month = when.getMonth() + 1
    const day = when.getDate()
    const hour = when.getHours()
    this.meetDate = `${when.getFullYear()}-${month < 10 ? '0' : ''}${month}-${day < 10 ? '0' : ''}${day}`
    this.meetTime = `${hour < 10 ? '0' : ''}${hour}:00`
    this.pickYear = when.getFullYear()
    this.pickMonth = month
    this.pickDay = day
    this.pickHour = hour
    this.pickMinute = 0
  }

  private currentMeetText(): string {
    const invite = this.invite
    if (invite === null) {
      return ''
    }
    return this.formatMeet(invite.meetAt)
  }

  private meetAtIso(): string {
    return `${this.meetDate}T${this.meetTime}:00+08:00`
  }

  private formatMeet(iso: string): string {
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
    const hour = shanghai.getUTCHours()
    const minute = shanghai.getUTCMinutes()
    const hh = hour < 10 ? `0${hour}` : `${hour}`
    const mm = minute < 10 ? `0${minute}` : `${minute}`
    return `${month}月${day}日 ${hh}:${mm}`
  }

  private async reload(): Promise<void> {
    // Match Android: establish the active invite before enabling a new draw.
    try {
      await this.vm.repository.refreshOutingState(true)
    } catch (_e) {
      // Repository keeps the last known invite when refresh fails.
    }
    this.invite = this.pendingInvite()
    try {
      this.categories = await this.vm.repository.outingPlaceCategories()
    } catch (_e) { /* keep last known categories */ }
    try {
      this.visitedIds = await this.vm.repository.visitedOutingPlaces()
    } catch (_e) { /* keep last known visited set */ }
    try {
      this.places = await this.vm.repository.outingPlaces()
    } catch (e) {
      this.message = e instanceof Error ? e.message : '地点加载失败'
    }
  }

  private async loadMemory(): Promise<void> {
    try {
      const item = await this.vm.repository.loadMedia(this.mediaId)
      const ids: string[] = []
      for (const part of item.assets) {
        ids.push(part.id)
      }
      this.partIds = ids
      if (this.caption.length === 0) {
        this.caption = item.caption
      }
      if (item.mediaDate.length > 0) {
        this.date = item.mediaDate
      }
    } catch (e) {
      this.message = e instanceof Error ? e.message : '时光加载失败'
    }
  }

  private drawnPlace(): OutingPlace | null {
    for (const place of this.drawPool()) {
      if (place.id === this.drawnId) {
        return place
      }
    }
    return null
  }

  private drawPool(): OutingPlace[] {
    const matched: OutingPlace[] = []
    for (const place of this.places) {
      if (this.category.length > 0 && place.category !== this.category) {
        continue
      }
      if (this.skipVisited && this.visitedIds.indexOf(place.id) >= 0) {
        continue
      }
      if (this.radiusKm > 0) {
        if (!this.hasHere || place.latitude === null || place.longitude === null) {
          continue
        }
        if (this.distanceKm(place.latitude, place.longitude) > this.radiusKm) {
          continue
        }
      }
      matched.push(place)
    }
    return matched
  }

  private filterNote(): string {
    if (this.invite !== null) {
      return ''
    }
    const byCategory: OutingPlace[] = []
    for (const place of this.places) {
      if (this.category.length === 0 || place.category === this.category) {
        byCategory.push(place)
      }
    }
    if (this.category.length > 0 && byCategory.length === 0) {
      return '这一类还没有地点'
    }
    const byVisited: OutingPlace[] = []
    for (const place of byCategory) {
      if (!this.skipVisited || this.visitedIds.indexOf(place.id) < 0) {
        byVisited.push(place)
      }
    }
    if (this.skipVisited && byVisited.length === 0 && byCategory.length > 0) {
      return '去过的都抽过了'
    }
    if (this.radiusKm > 0 && !this.hasHere) {
      return '要按距离抽，需要允许定位'
    }
    let located = 0
    for (const place of byVisited) {
      if (place.latitude !== null && place.longitude !== null) {
        located += 1
      }
    }
    if (this.radiusKm > 0 && located === 0 && byVisited.length > 0) {
      return '这些地点还没能定位，暂时不能按距离抽'
    }
    if (this.radiusKm > 0 && this.drawPool().length === 0) {
      return '这个范围内还没有地点'
    }
    return ''
  }

  private selectCategory(value: string): void {
    this.category = value
  }

  private pickNext(): void {
    const places = this.drawPool()
    if (places.length === 0) {
      return
    }
    const fresh: OutingPlace[] = []
    for (const place of places) {
      if (this.seenIds.indexOf(place.id) < 0) {
        fresh.push(place)
      }
    }
    const restart = fresh.length === 0
    const source = restart ? places : fresh
    const picked = source[Math.floor(Math.random() * source.length)].id
    this.drawnId = picked
    if (restart) {
      this.seenIds = [picked]
      return
    }
    const next: string[] = []
    for (const id of this.seenIds) {
      next.push(id)
    }
    next.push(picked)
    this.seenIds = next
  }

  private async chooseRadius(km: number): Promise<void> {
    this.radiusKm = km
    if (km <= 0) {
      return
    }
    try {
      const context = getContext(this) as common.UIAbilityContext
      const atManager = abilityAccessCtrl.createAtManager()
      await atManager.requestPermissionsFromUser(context, [
        'ohos.permission.APPROXIMATELY_LOCATION',
        'ohos.permission.LOCATION',
      ])
      const location = await geoLocationManager.getCurrentLocation({
        priority: geoLocationManager.LocationRequestPriority.ACCURACY,
        scenario: geoLocationManager.LocationRequestScenario.UNSET,
        maxAccuracy: 100,
      })
      this.hereLat = location.latitude
      this.hereLng = location.longitude
      this.hasHere = true
    } catch (_e) {
      this.hasHere = false
    }
  }

  private distanceKm(latitude: number, longitude: number): number {
    const earth = 6371
    const dLat = (latitude - this.hereLat) * Math.PI / 180
    const dLng = (longitude - this.hereLng) * Math.PI / 180
    const start = this.hereLat * Math.PI / 180
    const end = latitude * Math.PI / 180
    const a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(start) * Math.cos(end) * Math.sin(dLng / 2) * Math.sin(dLng / 2)
    return earth * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))
  }

  private radiusLabel(km: number): string {
    return km === 0 ? '不限' : `${km} 公里`
  }

  private distanceText(place: OutingPlace | null): string {
    if (!this.hasHere || place === null || place.latitude === null || place.longitude === null) {
      return ''
    }
    const km = this.distanceKm(place.latitude, place.longitude)
    const text = km < 10 ? km.toFixed(1) : km.toFixed(0)
    return `约 ${text} 公里`
  }

  private async useLocation(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext
      const atManager = abilityAccessCtrl.createAtManager()
      await atManager.requestPermissionsFromUser(context, [
        'ohos.permission.APPROXIMATELY_LOCATION',
        'ohos.permission.LOCATION',
      ])
      const request: geoLocationManager.CurrentLocationRequest = {
        priority: geoLocationManager.LocationRequestPriority.ACCURACY,
        scenario: geoLocationManager.LocationRequestScenario.UNSET,
        maxAccuracy: 50,
      }
      const location = await geoLocationManager.getCurrentLocation(request)
      if (!(location.accuracy > 0 && location.accuracy <= 50)) {
        this.hereDetail = ''
        return
      }
      const described = await this.vm.repository.describeHere(location.latitude, location.longitude)
      this.hereDetail = described.detail ?? ''
    } catch (_e) {
      this.hereDetail = ''
    }
  }

  private async run(action: () => Promise<void>, success: string): Promise<void> {
    if (this.busy) {
      return
    }
    this.busy = true
    this.message = ''
    try {
      await action()
      this.message = success
      this.invite = this.pendingInvite()
    } catch (e) {
      this.message = e instanceof Error ? e.message : '操作失败'
    }
    this.busy = false
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(FontSizes.bodyMedium)
          .fontColor(this.mood.accent)
          .onClick(() => AppNav.back())
        Column() {
          Text(this.mode === 'memory' ? '待完成 · 邀约' : '去哪玩')
            .fontSize(FontSizes.headlineMedium)
            .fontColor(this.mood.accent)
          if (this.mode !== 'memory') {
            Text('WHERE NEXT')
              .fontSize(FontSizes.labelSmall)
              .fontColor(this.mood.stone)
          }
        }
        .layoutWeight(1)
        .margin({ left: 12 })
      }
      .width('100%')
      .padding({ top: 16, bottom: 8 })

      if (this.mode === 'memory') {
        this.memoryBody()
      } else {
        this.playBody()
      }

      if (this.message.length > 0) {
        Text(this.message)
          .fontSize(FontSizes.bodySmall)
          .fontColor(this.mood.stone)
          .margin({ top: 12 })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 22, right: 22 })
    .backgroundColor(this.mood.background)
  }

  @Builder
  playBody() {
    Scroll() {
      Column({ space: 12 }) {
        Row() {
          Row() {
            Text('南京')
              .fontSize(FontSizes.titleLarge)
              .fontColor(this.mood.accent)
            if (this.hereDetail.length > 0) {
              Text(this.hereDetail)
                .fontSize(10)
                .fontColor(this.mood.stone)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.MARQUEE })
                .margin({ left: 6 })
                .layoutWeight(1)
            }
          }
          .layoutWeight(1)
          .alignItems(VerticalAlign.Bottom)
          Text('使用当前位置')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(this.mood.soft)
            .padding({ left: 10, right: 2, top: 6, bottom: 6 })
            .onClick(() => { void this.useLocation() })
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .alignItems(VerticalAlign.Bottom)
        if (this.invite === null) {
          Row({ space: 10 }) {
            Column() {
              Text('类型')
                .fontSize(FontSizes.labelMedium)
                .fontColor(this.mood.stone)
              Text(this.category.length > 0 ? this.category : '全部')
                .fontSize(FontSizes.bodyLarge)
                .fontColor(this.mood.accent)
                .margin({ top: 2 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .backgroundColor(Colors.white)
            .borderRadius(16)
            .border({ width: 1, color: this.mood.softOutline })
            .onClick(() => { this.categoryOpen = true })
            .bindSheet($$this.categoryOpen, this.CategorySheet(), {
              height: SheetSize.MEDIUM,
              dragBar: true,
              showClose: false,
              backgroundColor: this.mood.background,
              preferType: SheetType.BOTTOM,
              onDisappear: () => { this.categoryOpen = false },
            })
            Column() {
              Text('距离')
                .fontSize(FontSizes.labelMedium)
                .fontColor(this.mood.stone)
              Text(this.radiusLabel(this.radiusKm))
                .fontSize(FontSizes.bodyLarge)
                .fontColor(this.mood.accent)
                .margin({ top: 2 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .backgroundColor(Colors.white)
            .borderRadius(16)
            .border({ width: 1, color: this.mood.softOutline })
            .onClick(() => { this.distanceOpen = true })
            .bindSheet($$this.distanceOpen, this.DistanceSheet(), {
              height: SheetSize.FIT_CONTENT,
              dragBar: true,
              showClose: false,
              backgroundColor: this.mood.background,
              preferType: SheetType.BOTTOM,
              onDisappear: () => { this.distanceOpen = false },
            })
          }
          .width('100%')
          if (this.filterNote().length > 0) {
            Text(this.filterNote())
              .fontSize(FontSizes.bodySmall)
              .fontColor(this.mood.stone)
          }
        }
        this.placeCard(this.cardPlace(), this.cardIdle(), this.distanceText(this.cardPlace()))
        if (this.currentMeetText().length > 0) {
          Text(this.currentMeetText())
            .fontSize(FontSizes.titleLarge)
            .fontColor(this.mood.accent)
            .width('100%')
            .textAlign(TextAlign.Center)
        }
        if (this.invite === null) {
          if (this.drawnPlace() === null) {
            this.roseButton('去哪玩', () => { this.pickNext() })
            this.StrangePlaceCheck()
          } else {
            Row({ space: 10 }) {
              Column() {
                Text('日期')
                  .fontSize(FontSizes.labelMedium)
                  .fontColor(this.mood.stone)
                Text(this.meetDate)
                  .fontSize(FontSizes.bodyLarge)
                  .fontColor(this.mood.accent)
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .backgroundColor(Colors.white)
              .borderRadius(16)
              .border({ width: 1, color: this.mood.softOutline })
              .onClick(() => { this.dateOpen = true })
              .bindSheet($$this.dateOpen, this.MeetDateSheet(), {
                height: SheetSize.FIT_CONTENT,
                dragBar: true,
                showClose: false,
                backgroundColor: this.mood.background,
                preferType: SheetType.BOTTOM,
                onDisappear: () => { this.dateOpen = false },
              })
              Column() {
                Text('时间')
                  .fontSize(FontSizes.labelMedium)
                  .fontColor(this.mood.stone)
                Text(this.meetTime)
                  .fontSize(FontSizes.bodyLarge)
                  .fontColor(this.mood.accent)
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .backgroundColor(Colors.white)
              .borderRadius(16)
              .border({ width: 1, color: this.mood.softOutline })
              .onClick(() => { this.timeOpen = true })
              .bindSheet($$this.timeOpen, this.MeetTimeSheet(), {
                height: SheetSize.FIT_CONTENT,
                dragBar: true,
                showClose: false,
                backgroundColor: this.mood.background,
                preferType: SheetType.BOTTOM,
                onDisappear: () => { this.timeOpen = false },
              })
            }
            .width('100%')
            Row() {
              Checkbox()
                .select(this.recordMemory)
                .selectedColor(this.mood.soft)
                .shape(CheckBoxShape.ROUNDED_SQUARE)
                .onChange((value: boolean) => { this.recordMemory = value })
              Text('对方同意后，记一条待完成的时光')
                .fontSize(FontSizes.bodySmall)
                .fontColor(this.mood.stone)
                .margin({ left: 6 })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            this.roseButton('邀请 TA', () => {
              const place = this.drawnPlace()
              if (place) {
                void this.run(() => this.vm.repository.createOuting(place.id, this.recordMemory, this.meetAtIso()), '已邀请，等 TA 回应')
              }
            })
            Text('换一个')
              .fontColor(this.mood.stone)
              .width('100%')
              .textAlign(TextAlign.Center)
              .onClick(() => { this.pickNext() })
            this.StrangePlaceCheck()
          }
        } else if (this.inviteRole() === 'recipient') {
          Text(`你的另一半随机了一个地方，我们一起去 ${this.currentPlaceName()} 玩呀`)
            .fontSize(FontSizes.bodyLarge)
            .fontColor(this.mood.accent)
            .textAlign(TextAlign.Center)
          this.roseButton('没问题', () => {
            const id = this.currentInviteId()
            void this.run(() => this.vm.repository.acceptOuting(id), '要约成功')
          })
          Text('下次再说')
            .fontColor(this.mood.stone)
            .width('100%')
            .textAlign(TextAlign.Center)
            .onClick(() => {
              const id = this.currentInviteId()
              void this.run(() => this.vm.repository.declineOuting(id), '已告诉对方，这次先不去')
            })
        } else {
          Text('已邀请，等 TA 回应')
            .fontColor(this.mood.stone)
            .width('100%')
            .textAlign(TextAlign.Center)
          Text('取消邀请')
            .fontColor(this.mood.stone)
            .width('100%')
            .textAlign(TextAlign.Center)
            .onClick(() => {
              const id = this.currentInviteId()
              void this.run(() => this.vm.repository.cancelOuting(id), '已取消邀请')
            })
        }
      }
      .width('100%')
    }
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  memoryBody() {
    Column({ space: 12 }) {
      Text(this.placeName)
        .fontSize(FontSizes.headlineMedium)
        .fontColor(this.mood.accent)
      if (this.area.length > 0) {
        Text(this.area).fontSize(FontSizes.bodySmall).fontColor(this.mood.stone)
      }
      if (this.address.length > 0) {
        Text(this.address).fontSize(FontSizes.bodySmall).fontColor(this.mood.stone)
      }
      LoverDateField({
        mood: this.mood,
        value: $date,
        label: '日期',
      })
      SoftTextField({
        mood: this.mood,
        value: $caption,
        label: '这一次',
        placeholder: '想补一句就写在这里',
      })
      Text(`已有 ${this.partIds.length} 张，新选 ${this.newCount} 张`)
        .fontSize(FontSizes.bodySmall)
        .fontColor(this.mood.stone)
      Text('添加照片或视频')
        .fontColor(this.mood.soft)
        .onClick(() => { void this.pickFiles() })
      this.roseButton('完成这次时光', () => { void this.finish() })
      Text('取消这次邀约')
        .fontColor(this.mood.stone)
        .width('100%')
        .textAlign(TextAlign.Center)
        .onClick(() => {
          void this.run(async () => {
            await this.vm.repository.abandonOuting(this.inviteId)
            AppNav.back()
          }, '已取消这次邀约')
        })
    }
    .width('100%')
  }

  @Builder
  placeCard(place: OutingPlace | null, idle: string, distance: string) {
    Stack({ alignContent: Alignment.Center }) {
      if (this.hasRemoteBackdrop(place)) {
        Image(this.remoteBackdrop(place))
          .width('100%')
          .height(280)
          .objectFit(ImageFit.Cover)
      } else {
        Image(this.backdrop())
          .width('100%')
          .height(280)
          .objectFit(ImageFit.Cover)
      }
      Column()
        .width('100%')
        .height(280)
        .linearGradient({
          angle: 180,
          colors: [['#00000000', 0.15], ['#4A2A3278', 1]],
        })
      Column() {
        if (place === null) {
          Text(idle)
            .fontSize(FontSizes.headlineMedium)
            .fontColor(Color.White)
        } else {
          if (place.category.length > 0) {
            Text(place.category)
              .fontSize(FontSizes.labelSmall)
              .fontColor('rgba(255,255,255,0.78)')
              .margin({ bottom: 8 })
          }
          Text(place.name)
            .fontSize(FontSizes.headlineMedium)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
          Text(place.blurb)
            .fontSize(FontSizes.bodyLarge)
            .fontColor('rgba(255,255,255,0.92)')
            .textAlign(TextAlign.Center)
            .margin({ top: 8 })
          Text(place.area)
            .fontSize(FontSizes.labelSmall)
            .fontColor('rgba(255,255,255,0.78)')
            .margin({ top: 8 })
          if (place.address.length > 0) {
            Text(place.address)
              .fontSize(FontSizes.labelSmall)
              .fontColor('rgba(255,255,255,0.72)')
              .textAlign(TextAlign.Center)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 6 })
          }
          if (distance.length > 0) {
            Text(distance)
              .fontSize(FontSizes.labelSmall)
              .fontColor('rgba(255,255,255,0.86)')
              .margin({ top: 6 })
          }
        }
      }
      .width('100%')
      .padding(28)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height(280)
    .borderRadius(Radii.large)
    .clip(true)
    .margin({ top: this.invite === null ? 8 : 0 })
  }

  @Builder
  MeetDateSheet() {
    Column({ space: 8 }) {
      Text('日期')
        .fontSize(FontSizes.titleLarge)
        .fontColor(this.mood.accent)
        .width('100%')
        .textAlign(TextAlign.Center)
      Text(`${this.pickYear}年${this.pickMonth}月${this.pickDay}日 ${this.weekLabel(this.pickYear, this.pickMonth, this.pickDay)}`)
        .fontSize(28)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.mood.accent)
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: 4, bottom: 4 })
      DatePicker({
        start: this.meetRangeStart(),
        end: this.meetRangeEnd(),
        selected: new Date(this.pickYear, this.pickMonth - 1, this.pickDay),
      })
        .lunar(false)
        .disappearTextStyle({ color: '#857A78', font: { size: 16, weight: FontWeight.Normal } })
        .textStyle({ color: '#3A2C2A', font: { size: 20, weight: FontWeight.Medium } })
        .selectedTextStyle({ color: '#B84F66', font: { size: 26, weight: FontWeight.Bold } })
        .onChange((value: MeetDateValue) => {
          this.pickYear = value.year ?? this.pickYear
          this.pickMonth = (value.month ?? 0) + 1
          this.pickDay = value.day ?? this.pickDay
        })
        .width('100%')
        .height(240)
      Button('确认')
        .width('100%')
        .height(48)
        .backgroundColor(this.mood.soft)
        .fontColor(Color.White)
        .borderRadius(28)
        .onClick(() => {
          const month = this.pickMonth < 10 ? `0${this.pickMonth}` : `${this.pickMonth}`
          const day = this.pickDay < 10 ? `0${this.pickDay}` : `${this.pickDay}`
          this.meetDate = `${this.pickYear}-${month}-${day}`
          this.dateOpen = false
        })
    }
    .width('100%')
    .padding({ left: 22, right: 22, bottom: 28 })
  }

  @Builder
  MeetTimeSheet() {
    Column({ space: 12 }) {
      Text('时间')
        .fontSize(FontSizes.titleLarge)
        .fontColor(this.mood.accent)
        .width('100%')
      TimePicker({
        selected: new Date(this.pickYear, this.pickMonth - 1, this.pickDay, this.pickHour, this.pickMinute),
      })
        .useMilitaryTime(true)
        .disappearTextStyle({ color: '#857A78', font: { size: 16, weight: FontWeight.Normal } })
        .textStyle({ color: '#3A2C2A', font: { size: 20, weight: FontWeight.Medium } })
        .selectedTextStyle({ color: '#B84F66', font: { size: 26, weight: FontWeight.Bold } })
        .onChange((value: MeetTimeValue) => {
          this.pickHour = value.hour
          this.pickMinute = value.minute
        })
        .width('100%')
      Button('确认')
        .width('100%')
        .height(48)
        .backgroundColor(this.mood.soft)
        .fontColor(Color.White)
        .borderRadius(28)
        .onClick(() => {
          const hour = this.pickHour < 10 ? `0${this.pickHour}` : `${this.pickHour}`
          const minute = this.pickMinute < 10 ? `0${this.pickMinute}` : `${this.pickMinute}`
          this.meetTime = `${hour}:${minute}`
          this.timeOpen = false
        })
    }
    .width('100%')
    .padding({ left: 22, right: 22, bottom: 28 })
  }

  @Builder
  CategorySheet() {
    Scroll() {
      Column() {
        Text('类型')
          .fontSize(FontSizes.titleLarge)
          .fontColor(this.mood.accent)
          .width('100%')
          .margin({ bottom: 8 })
        Row() {
          Text('全部')
            .fontSize(FontSizes.bodyLarge)
            .fontColor(this.category.length === 0 ? this.mood.accent : this.mood.stone)
            .layoutWeight(1)
          if (this.category.length === 0) {
            Column().width(8).height(8).borderRadius(4).backgroundColor(this.mood.soft)
          }
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
        .onClick(() => {
          this.selectCategory('')
          this.categoryOpen = false
        })
        ForEach(this.categories, (item: string) => {
          Row() {
            Text(item)
              .fontSize(FontSizes.bodyLarge)
              .fontColor(this.category === item ? this.mood.accent : this.mood.stone)
              .layoutWeight(1)
            if (this.category === item) {
              Column().width(8).height(8).borderRadius(4).backgroundColor(this.mood.soft)
            }
          }
          .width('100%')
          .padding({ top: 12, bottom: 12 })
          .onClick(() => {
            this.selectCategory(item)
            this.categoryOpen = false
          })
        }, (item: string) => item)
      }
      .width('100%')
      .padding({ left: 22, right: 22, bottom: 28 })
    }
    .width('100%')
    .align(Alignment.Top)
  }

  @Builder
  DistanceSheet() {
    Column() {
      Text('距离')
        .fontSize(FontSizes.titleLarge)
        .fontColor(this.mood.accent)
        .width('100%')
        .margin({ bottom: 8 })
      ForEach(this.radiusChoices, (km: number) => {
        Row() {
          Text(this.radiusLabel(km))
            .fontSize(FontSizes.bodyLarge)
            .fontColor(this.radiusKm === km ? this.mood.accent : this.mood.stone)
            .layoutWeight(1)
          if (this.radiusKm === km) {
            Column().width(8).height(8).borderRadius(4).backgroundColor(this.mood.soft)
          }
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
        .onClick(() => {
          void this.chooseRadius(km)
          this.distanceOpen = false
        })
      }, (km: number) => km.toString())
    }
    .width('100%')
    .padding({ left: 22, right: 22, bottom: 28 })
  }

  @Builder
  StrangePlaceCheck() {
    Row() {
      Checkbox()
        .select(this.skipVisited)
        .selectedColor(this.mood.soft)
        .shape(CheckBoxShape.ROUNDED_SQUARE)
        .width(18)
        .height(18)
        .onChange((value: boolean) => { this.onSkipVisited(value) })
      Text('去个陌生的地方约会')
        .fontSize(FontSizes.bodySmall)
        .fontColor(this.mood.stone)
        .margin({ left: 4 })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .margin({ top: 2 })
  }

  private onSkipVisited(value: boolean): void {
    this.skipVisited = value
    if (value) {
      AppDialog.notice('去个陌生的地方约会', '选中后，会排除已接收过邀请的地方')
    }
  }

  @Builder
  roseButton(label: string, action: () => void) {
    Button() {
      Text(label).fontColor(Color.White).fontSize(FontSizes.bodyLarge)
    }
      .width('100%')
      .height(48)
      .backgroundColor(this.mood.soft)
      .borderRadius(28)
      .enabled(!this.busy)
      .onClick(action)
  }

  private cardPlace(): OutingPlace | null {
    const invite = this.invite
    if (invite !== null) {
      return invite.place
    }
    return this.drawnPlace()
  }

  /** Android only treats a pending invite as the active outing flow. */
  private pendingInvite(): OutingInvite | null {
    const invite = this.vm.data.currentOuting
    return invite !== null && invite.status === 'pending' ? invite : null
  }

  private inviteRole(): string {
    const invite = this.invite
    return invite !== null ? invite.role : ''
  }

  private currentInviteId(): string {
    const invite = this.invite
    return invite !== null ? invite.id : ''
  }

  private currentPlaceName(): string {
    const place = this.cardPlace()
    return place !== null ? place.name : ''
  }

  private hasRemoteBackdrop(place: OutingPlace | null): boolean {
    return place !== null && place.imageUrl.length > 0
  }

  private remoteBackdrop(place: OutingPlace | null): string {
    return place !== null ? place.imageUrl : ''
  }

  private backdrop(): Resource {
    return $r('app.media.outing_idle')
  }

  private cardIdle(): string {
    return this.invite === null && this.drawnPlace() === null ? '今天去哪儿' : ''
  }

  private async pickFiles(): Promise<void> {
    if (this.picker === null) {
      this.message = '媒体选择器未初始化'
      return
    }
    const picked = await this.picker.pickMedia(20, true)
    const inputs = MediaPicker.toMediaInputs(picked)
    this.files = inputs
    this.newCount = inputs.length
  }

  private async finish(): Promise<void> {
    if (this.partIds.length === 0 && this.files.length === 0) {
      this.message = '先补上一张照片或一段视频'
      return
    }
    await this.run(async () => {
      await this.vm.repository.saveOutingMemory(this.mediaId, this.caption, this.date, this.partIds, this.files)
      await this.vm.repository.completeOuting(this.inviteId)
      AppNav.back()
    }, '这次时光已完成')
  }
}
