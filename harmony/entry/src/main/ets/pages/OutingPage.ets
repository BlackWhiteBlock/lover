/**
 * 去哪玩 — 对齐安卓 OutingScreen / OutingMemoryScreen。
 */
import { AppNav } from '../core/nav/AppNav'
import { AppViewModel } from '../core/data/AppViewModel'
import { CoupleMood, FontSizes, Radii } from '../core/design/Theme'
import { SoftTextField, LoverDateField } from '../core/design/SoftInputs'
import { MediaPicker } from '../core/media/MediaPicker'
import { MediaFileInput, OutingInvite, OutingPlace } from '../core/model/Models'
import { geoLocationManager } from '@kit.LocationKit'
import { abilityAccessCtrl, common } from '@kit.AbilityKit'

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
  @State category: string = ''
  @State visitedIds: string[] = []
  @State skipVisited: boolean = false
  @State radiusKm: number = 0
  @State hereLat: number = 0
  @State hereLng: number = 0
  @State hasHere: boolean = false
  @State recordMemory: boolean = true
  @State invite: OutingInvite | null = null
  @State cityNote: string = ''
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
  private picker: MediaPicker = new MediaPicker()
  private mood = CoupleMood

  aboutToAppear(): void {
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
    this.reload()
  }

  private async reload(): Promise<void> {
    try {
      this.places = await this.vm.repository.outingPlaces()
      this.categories = await this.vm.repository.outingPlaceCategories()
      this.visitedIds = await this.vm.repository.visitedOutingPlaces()
      await this.vm.repository.refreshOutingState(true)
      this.invite = this.vm.data.currentOuting
    } catch (e) {
      this.message = e instanceof Error ? e.message : '加载失败'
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
    const pool: OutingPlace[] = []
    for (const place of places) {
      if (place.id !== this.drawnId) {
        pool.push(place)
      }
    }
    const source = pool.length > 0 ? pool : places
    if (source.length === 0) {
      return
    }
    const index = Math.floor(Math.random() * source.length)
    this.drawnId = source[index].id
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
      await atManager.requestPermissionsFromUser(context, ['ohos.permission.APPROXIMATELY_LOCATION'])
      const request: geoLocationManager.CurrentLocationRequest = {
        priority: geoLocationManager.LocationRequestPriority.FIRST_FIX,
        scenario: geoLocationManager.LocationRequestScenario.UNSET,
        maxAccuracy: 5000,
      }
      const location = await geoLocationManager.getCurrentLocation(request)
      const addresses = await geoLocationManager.getAddressesFromLocation({
        latitude: location.latitude,
        longitude: location.longitude,
        maxItems: 1,
      })
      const city = addresses.length > 0 ? (addresses[0].locality || addresses[0].placeName || '') : ''
      this.cityNote = city.indexOf('南京') >= 0 ? '' : '现在先从南京抽'
    } catch (_e) {
      this.cityNote = '现在先从南京抽'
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
      this.invite = this.vm.data.currentOuting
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
          Text('南京')
            .fontSize(FontSizes.titleLarge)
            .fontColor(this.mood.accent)
          Text('使用当前位置')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(this.mood.soft)
            .padding({ left: 10, right: 2, top: 6, bottom: 6 })
            .onClick(() => { void this.useLocation() })
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .alignItems(VerticalAlign.Center)
        if (this.cityNote.length > 0) {
          Text(this.cityNote).fontSize(FontSizes.bodySmall).fontColor(this.mood.stone)
        }
        if (this.invite === null && this.categories.length > 0) {
          Scroll() {
            Row({ space: 8 }) {
              Text('全部')
                .fontSize(FontSizes.bodySmall)
                .fontColor(this.category.length === 0 ? Color.White : this.mood.stone)
                .backgroundColor(this.category.length === 0 ? this.mood.soft : this.mood.blush)
                .borderRadius(18)
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.selectCategory('') })
              ForEach(this.categories, (item: string) => {
                Text(item)
                  .fontSize(FontSizes.bodySmall)
                  .fontColor(this.category === item ? Color.White : this.mood.stone)
                  .backgroundColor(this.category === item ? this.mood.soft : this.mood.blush)
                  .borderRadius(18)
                  .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                  .onClick(() => { this.selectCategory(item) })
              }, (item: string) => item)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
        }
        if (this.invite === null) {
          Row() {
            Checkbox()
              .select(this.skipVisited)
              .selectedColor(this.mood.soft)
              .shape(CheckBoxShape.ROUNDED_SQUARE)
              .onChange((value: boolean) => { this.skipVisited = value })
            Text('不去已经去过的')
              .fontSize(FontSizes.bodySmall)
              .fontColor(this.mood.stone)
              .margin({ left: 6 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          Scroll() {
            Row({ space: 8 }) {
              Text('不限')
                .fontSize(FontSizes.bodySmall)
                .fontColor(this.radiusKm === 0 ? Color.White : this.mood.stone)
                .backgroundColor(this.radiusKm === 0 ? this.mood.soft : this.mood.blush)
                .borderRadius(18)
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { void this.chooseRadius(0) })
              Text('1 公里')
                .fontSize(FontSizes.bodySmall)
                .fontColor(this.radiusKm === 1 ? Color.White : this.mood.stone)
                .backgroundColor(this.radiusKm === 1 ? this.mood.soft : this.mood.blush)
                .borderRadius(18)
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { void this.chooseRadius(1) })
              Text('3 公里')
                .fontSize(FontSizes.bodySmall)
                .fontColor(this.radiusKm === 3 ? Color.White : this.mood.stone)
                .backgroundColor(this.radiusKm === 3 ? this.mood.soft : this.mood.blush)
                .borderRadius(18)
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { void this.chooseRadius(3) })
              Text('5 公里')
                .fontSize(FontSizes.bodySmall)
                .fontColor(this.radiusKm === 5 ? Color.White : this.mood.stone)
                .backgroundColor(this.radiusKm === 5 ? this.mood.soft : this.mood.blush)
                .borderRadius(18)
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { void this.chooseRadius(5) })
              Text('10 公里')
                .fontSize(FontSizes.bodySmall)
                .fontColor(this.radiusKm === 10 ? Color.White : this.mood.stone)
                .backgroundColor(this.radiusKm === 10 ? this.mood.soft : this.mood.blush)
                .borderRadius(18)
                .padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { void this.chooseRadius(10) })
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          if (this.filterNote().length > 0) {
            Text(this.filterNote())
              .fontSize(FontSizes.bodySmall)
              .fontColor(this.mood.stone)
          }
        }
        this.placeCard(this.cardPlace(), this.cardIdle(), this.distanceText(this.cardPlace()))
        if (this.invite === null) {
          if (this.drawnPlace() === null) {
            this.roseButton('去哪玩', () => { this.pickNext() })
          } else {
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
                void this.run(() => this.vm.repository.createOuting(place.id, this.recordMemory), '已邀请，等 TA 回应')
              }
            })
            Text('换一个')
              .fontColor(this.mood.stone)
              .width('100%')
              .textAlign(TextAlign.Center)
              .onClick(() => { this.pickNext() })
          }
        } else if (this.inviteRole() === 'recipient') {
          Text(`你的另一半随机了一个地方，我们一起去 ${this.currentPlaceName()} 玩呀`)
            .fontSize(FontSizes.bodyLarge)
            .fontColor(this.mood.accent)
            .textAlign(TextAlign.Center)
          this.roseButton('没问题', () => {
            const id = this.currentInviteId()
            void this.run(async () => {
              await this.vm.repository.acceptOuting(id)
              AppNav.back()
            }, '要约成功')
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
