/**
 * 去哪玩 — 对齐安卓 OutingScreen / OutingMemoryScreen。
 */
import { AppDialog, AppNav } from '../core/nav/AppNav'
import { AppViewModel } from '../core/data/AppViewModel'
import { Colors, CoupleMood, FontSizes, Radii, MoodPalette } from '../core/design/Theme'
import { SoftTextField, LoverDateField } from '../core/design/SoftInputs'
import { MediaPicker } from '../core/media/MediaPicker'
import { HereAddress, MediaFileInput, OutingHistoryItem, OutingInvite, OutingPlace, PendingOutingMemory } from '../core/model/Models'
import { geoLocationManager } from '@kit.LocationKit'
import { abilityAccessCtrl, common } from '@kit.AbilityKit'
import { i18n } from '@kit.LocalizationKit'

class MeetDateValue {
  year: number = 2026
  month: number = 0
  day: number = 1
}

class MeetTimeValue {
  hour: number = 14
  minute: number = 0
}

class FavoriteLine {
  key: string = ''
  heading: boolean = false
  title: string = ''
  detail: string = ''
}

class StreetReading {
  location: geoLocationManager.Location | null = null
  coarse: boolean = false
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
  @State city: string = '南京'
  @State cities: string[] = []
  @State cityOpen: boolean = false
  @State cityQuery: string = ''
  @State visitedIds: string[] = []
  @State favoriteIds: string[] = []
  @State skipVisited: boolean = false
  @State fromFavorites: boolean = false
  @State radiusKm: number = 0
  @State hereLat: number = 0
  @State hereLng: number = 0
  @State hasHere: boolean = false
  @State hereDetail: string = ''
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
  @State composing: boolean = false
  @State historyOpen: boolean = false
  @State favoritesOpen: boolean = false
  @State favoriteLines: FavoriteLine[] = []
  @State favoritesReady: boolean = false
  @State favoritesFailed: boolean = false
  @State favoriteOffer: boolean = false
  @State favoritePlaceId: string = ''
  @State records: OutingHistoryItem[] = []
  @State historyReady: boolean = false
  @State historyFailed: boolean = false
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

  private async loadHistory(): Promise<void> {
    try {
      const all = await this.vm.repository.outingHistory()
      const kept: OutingHistoryItem[] = []
      for (const item of all) {
        if (item.status === 'pending' || item.status === 'accepted') {
          kept.push(item)
        }
      }
      this.records = kept
      this.historyFailed = false
    } catch (_e) {
      this.historyFailed = true
    }
    this.historyReady = true
  }

  private canPickFavorites(): boolean {
    let count = 0
    for (const place of this.places) {
      if (place.city === this.city && this.favoriteIds.indexOf(place.id) >= 0) {
        count += 1
      }
    }
    return count >= 2
  }

  private pickingFavorites(): boolean {
    return this.fromFavorites && this.canPickFavorites()
  }

  private historyStatus(item: OutingHistoryItem): string {
    if (item.status === 'pending') {
      return item.role === 'initiator' ? '等对方回应' : '等你回应'
    }
    if (item.status === 'accepted') {
      return item.role === 'initiator' ? '对方答应了' : '你答应了'
    }
    if (item.status === 'declined') {
      return item.role === 'initiator' ? '对方下次再说' : '你说了下次再说'
    }
    if (item.status === 'cancelled') {
      return item.role === 'initiator' ? '你取消了' : '对方取消了'
    }
    return ''
  }

  private historyStatusColor(item: OutingHistoryItem): string {
    if (item.status === 'accepted' || item.status === 'pending') {
      return this.mood.accent
    }
    return this.mood.stone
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
      const liked = await this.vm.repository.favoriteOutingPlaces()
      const ids: string[] = []
      for (const place of liked) {
        ids.push(place.id)
      }
      this.favoriteIds = ids
      if (!this.canPickFavorites()) {
        this.fromFavorites = false
      }
    } catch (_e) { /* keep last known favorites */ }
    try {
      this.cities = await this.vm.repository.outingCities()
    } catch (_e) { /* 城市接口失败时，用地点里出现过的城市 */ }
    try {
      this.places = await this.vm.repository.outingPlaces()
    } catch (e) {
      this.message = e instanceof Error ? e.message : '地点加载失败'
    }
    this.syncCities()
    if (!this.canPickFavorites()) {
      this.fromFavorites = false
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
      if (place.city !== this.city) {
        continue
      }
      if (this.category.length > 0 && place.category !== this.category) {
        continue
      }
      if (this.pickingFavorites() && this.favoriteIds.indexOf(place.id) < 0) {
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
    const inCity: OutingPlace[] = []
    for (const place of this.places) {
      if (place.city === this.city) {
        inCity.push(place)
      }
    }
    const byCategory: OutingPlace[] = []
    let cityFavoriteCount = 0
    for (const place of inCity) {
      if (this.favoriteIds.indexOf(place.id) >= 0) {
        cityFavoriteCount += 1
      }
      if (this.category.length === 0 || place.category === this.category) {
        byCategory.push(place)
      }
    }
    if (this.pickingFavorites() && cityFavoriteCount === 0) {
      return '这座城市还没有我们喜欢的地址'
    }
    if (this.category.length > 0 && byCategory.length === 0) {
      return '这一类还没有地点'
    }
    const byFavorite: OutingPlace[] = []
    for (const place of byCategory) {
      if (!this.pickingFavorites() || this.favoriteIds.indexOf(place.id) >= 0) {
        byFavorite.push(place)
      }
    }
    if (this.pickingFavorites() && byFavorite.length === 0 && byCategory.length > 0) {
      return '这一类还没有我们喜欢的地址'
    }
    const byVisited: OutingPlace[] = []
    for (const place of byFavorite) {
      if (!this.skipVisited || this.visitedIds.indexOf(place.id) < 0) {
        byVisited.push(place)
      }
    }
    if (this.skipVisited && byVisited.length === 0 && byFavorite.length > 0) {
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
      return this.pickingFavorites() ? '这个范围内还没有我们喜欢的地址' : '这个范围内还没有地点'
    }
    return ''
  }

  private selectCategory(value: string): void {
    this.category = value
    this.ensureDrawnStillValid()
  }

  /** 筛选变了以后，抽中的地点如果不在当前池子里，就回到未抽取。 */
  private ensureDrawnStillValid(): void {
    if (this.drawnId.length === 0) {
      return
    }
    if (this.drawnPlace() === null) {
      this.drawnId = ''
    }
  }

  private pickNext(): void {
    const places = this.drawPool()
    if (places.length === 0) {
      const note = this.filterNote()
      this.message = note.length > 0 ? note : '地点还没准备好，请稍后再试'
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
    this.message = ''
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
    this.ensureDrawnStillValid()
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
      const location = await this.readAnyLocation()
      if (location === null) {
        this.hasHere = false
        this.ensureDrawnStillValid()
        return
      }
      this.hereLat = location.latitude
      this.hereLng = location.longitude
      this.hasHere = true
      this.ensureDrawnStillValid()
    } catch (_e) {
      this.hasHere = false
      this.ensureDrawnStillValid()
    }
  }

  private locationUsable(location: geoLocationManager.Location): boolean {
    if (location.latitude === 0 && location.longitude === 0) {
      return false
    }
    return location.accuracy >= 0 && location.accuracy <= 50
  }

  private async readStreetLocation(): Promise<StreetReading> {
    const reading = new StreetReading()
    try {
      const current = await geoLocationManager.getCurrentLocation({
        priority: geoLocationManager.LocationRequestPriority.ACCURACY,
        scenario: geoLocationManager.LocationRequestScenario.UNSET,
      })
      if (this.locationUsable(current)) {
        reading.location = current
        return reading
      }
      if (this.coordinatePresent(current) && current.accuracy > 50) {
        reading.coarse = true
      }
    } catch (_e) {
    }
    const cached = await this.readCachedLocation(false)
    if (cached !== null && this.locationUsable(cached)) {
      reading.location = cached
      reading.coarse = false
      return reading
    }
    if (cached !== null && cached.accuracy > 50) {
      reading.coarse = true
    }
    return reading
  }

  private coordinatePresent(location: geoLocationManager.Location): boolean {
    return location.latitude !== 0 || location.longitude !== 0
  }

  private async readAnyLocation(): Promise<geoLocationManager.Location | null> {
    try {
      const current = await geoLocationManager.getCurrentLocation({
        priority: geoLocationManager.LocationRequestPriority.ACCURACY,
        scenario: geoLocationManager.LocationRequestScenario.UNSET,
      })
      if (!(current.latitude === 0 && current.longitude === 0)) {
        return current
      }
    } catch (_e) {
    }
    return await this.readCachedLocation(false)
  }

  private async readCachedLocation(street: boolean): Promise<geoLocationManager.Location | null> {
    try {
      const cached = await geoLocationManager.getLastLocation()
      if (cached.latitude === 0 && cached.longitude === 0) {
        return null
      }
      const age = Date.now() - cached.timeStamp
      if (age < 0 || age >= 120_000) {
        return null
      }
      if (street && !this.locationUsable(cached)) {
        return null
      }
      return cached
    } catch (_e) {
      return null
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

  private clockText(hour: number, minute: number): string {
    const hh = hour < 10 ? `0${hour}` : `${hour}`
    const mm = minute < 10 ? `0${minute}` : `${minute}`
    return `${hh}:${mm}`
  }

  /** 卡片文案直接读 drawnId / invite，避免 @Builder 参数传值后不刷新。 */
  private shownPlace(drawnId: string, hasInvite: boolean): OutingPlace | null {
    if (hasInvite) {
      const invite = this.invite
      return invite !== null ? invite.place : null
    }
    if (drawnId.length === 0) {
      return null
    }
    for (const place of this.places) {
      if (place.id === drawnId) {
        return place
      }
    }
    return null
  }

  private placeNote(drawnId: string, hasInvite: boolean): string {
    const place = this.shownPlace(drawnId, hasInvite)
    if (place === null) {
      return ''
    }
    return place.note.trim()
  }

  private shownField(drawnId: string, hasInvite: boolean, field: number): string {
    const place = this.shownPlace(drawnId, hasInvite)
    if (place === null) {
      return ''
    }
    if (field === 0) {
      return place.category
    }
    if (field === 1) {
      return place.name
    }
    if (field === 2) {
      return place.blurb
    }
    if (field === 3) {
      return place.area
    }
    if (field === 4) {
      return place.address
    }
    return this.distanceText(place)
  }

  private shownImage(drawnId: string, hasInvite: boolean): string {
    const place = this.shownPlace(drawnId, hasInvite)
    return place !== null ? place.imageUrl : ''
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
      const reading = await this.readStreetLocation()
      const location = reading.location
      if (location === null) {
        this.hereDetail = ''
        this.message = reading.coarse ? '当前地理定位有偏差，暂时无法使用' : '没有拿到当前位置'
        return
      }
      let described: HereAddress | null = null
      try {
        described = await this.vm.repository.describeHere(location.latitude, location.longitude)
      } catch (_e) {
        this.hereLat = location.latitude
        this.hereLng = location.longitude
        this.hasHere = true
        this.hereDetail = ''
        this.message = '当前位置已拿到，地址没有解析出来'
        return
      }
      if (described === null) {
        this.message = '当前位置已拿到，地址没有解析出来'
        return
      }
      this.hereLat = location.latitude
      this.hereLng = location.longitude
      this.hasHere = true
      this.hereDetail = described.detail ?? ''
      const matched = this.matchCity(described.city ?? '')
      if (matched.length > 0) {
        this.city = matched
        if (!this.canPickFavorites()) {
          this.fromFavorites = false
        }
        this.ensureDrawnStillValid()
      } else if ((described.city ?? '').length > 0) {
        this.message = `${this.bareCity(described.city ?? '')}还没有可去的地点`
      } else if ((described.detail ?? '').length === 0) {
        this.message = '当前位置已拿到，地址没有解析出来'
      }
    } catch (_e) {
      this.hereDetail = ''
      this.message = '需要允许定位，才能使用当前位置'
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
    Stack() {
      Column() {
        this.pageHeader()
        if (this.mode === 'memory') {
          Scroll() {
            this.memoryBody()
          }
          .layoutWeight(1)
          .align(Alignment.Top)
          .scrollBar(BarState.Off)
        } else {
          this.playBody()
        }

        if (this.message.length > 0) {
          Text(this.message)
            .fontSize(FontSizes.bodySmall)
            .fontColor(this.mood.stone)
            .margin({ top: 8 })
        }
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Start)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 22, right: 22 })
      .backgroundColor(this.mood.background)

      if (this.cityOpen || this.categoryOpen || this.distanceOpen || this.dateOpen || this.timeOpen) {
        this.sheetOverlay()
      }
      if (this.historyOpen) {
        this.historyPage()
      }
      if (this.favoritesOpen) {
        this.favoritesPage()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  pageHeader() {
    Row() {
      Row() {
        Image($r('app.media.ic_arrow_back'))
          .width(22)
          .height(22)
          .fillColor(this.mood.accent)
      }
      .width(40)
      .height(40)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .onClick(() => AppNav.back())
      Column() {
        Text(this.mode === 'memory' ? '待完成 · 邀约' : '去哪玩')
          .fontSize(FontSizes.headlineMedium)
          .fontColor(this.mood.accent)
          .textAlign(TextAlign.Start)
        if (this.mode !== 'memory') {
          Text('WHERE NEXT')
            .fontSize(FontSizes.labelSmall)
            .fontColor(this.mood.stone)
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
      .margin({ left: 2 })
      if (this.mode !== 'memory') {
        Text('喜欢')
          .fontSize(FontSizes.bodyMedium)
          .fontColor(this.mood.accent)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(Colors.white)
          .borderRadius(14)
          .border({ width: 1, color: this.mood.softOutline })
          .margin({ right: 8 })
          .onClick(() => {
            this.favoritesOpen = true
            this.favoritesReady = false
            this.favoritesFailed = false
            void this.loadFavorites()
          })
        Text('记录')
          .fontSize(FontSizes.bodyMedium)
          .fontColor(this.mood.accent)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(Colors.white)
          .borderRadius(14)
          .border({ width: 1, color: this.mood.softOutline })
          .onClick(() => {
            this.historyOpen = true
            this.historyReady = false
            this.historyFailed = false
            this.loadHistory()
          })
      }
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Start)
  }

  @Builder
  historyPage() {
    Column() {
      Row() {
        Row() {
          Image($r('app.media.ic_arrow_back'))
            .width(22)
            .height(22)
            .fillColor(this.mood.accent)
        }
        .width(40)
        .height(40)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.historyOpen = false
        })
        Column() {
          Text('邀请记录')
            .fontSize(FontSizes.headlineMedium)
            .fontColor(this.mood.accent)
          Text('等对方回应，和已经答应的，会留在这里')
            .fontSize(FontSizes.labelSmall)
            .fontColor(this.mood.stone)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ top: 4, bottom: 4 })
      if (!this.historyReady) {
        Column()
          .layoutWeight(1)
      } else if (this.historyFailed) {
        Text('记录暂时没加载出来')
          .fontSize(FontSizes.bodyLarge)
          .fontColor(this.mood.stone)
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ top: 48 })
      } else if (this.records.length === 0) {
        Text('还没有待确认或已成行的记录')
          .fontSize(FontSizes.bodyLarge)
          .fontColor(this.mood.stone)
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ top: 48 })
      } else {
        Scroll() {
          Column({ space: 12 }) {
            ForEach(this.records, (item: OutingHistoryItem) => {
              Column() {
                Row() {
                  Text(item.placeName)
                    .fontSize(FontSizes.bodyLarge)
                    .fontColor(this.mood.accent)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.historyStatus(item))
                    .fontSize(FontSizes.bodySmall)
                    .fontColor(this.historyStatusColor(item))
                    .margin({ left: 8 })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
                if (item.area.length > 0) {
                  Text(item.area)
                    .fontSize(FontSizes.bodySmall)
                    .fontColor(this.mood.stone)
                    .margin({ top: 4 })
                }
                if (item.meetAt.length > 0) {
                  Text(`见面 ${this.formatMeet(item.meetAt)}`)
                    .fontSize(FontSizes.bodyMedium)
                    .fontColor(this.mood.accent)
                    .margin({ top: 8 })
                }
                if (item.createdAt.length > 0) {
                  Text(`发起于 ${this.formatMeet(item.createdAt)}`)
                    .fontSize(FontSizes.labelMedium)
                    .fontColor(this.mood.stone)
                    .margin({ top: 4 })
                }
              }
              .width('100%')
              .padding(16)
              .backgroundColor(Colors.white)
              .borderRadius(20)
              .alignItems(HorizontalAlign.Start)
            }, (item: OutingHistoryItem) => item.id)
          }
          .width('100%')
          .padding({ top: 12, bottom: 24 })
        }
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 22, right: 22 })
    .backgroundColor(this.mood.background)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  favoritesPage() {
    Column() {
      Row() {
        Row() {
          Image($r('app.media.ic_arrow_back'))
            .width(22)
            .height(22)
            .fillColor(this.mood.accent)
        }
        .width(40)
        .height(40)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.favoritesOpen = false
        })
        Column() {
          Text('我们喜欢的地址')
            .fontSize(FontSizes.headlineMedium)
            .fontColor(this.mood.accent)
          Text('这一对关系一起收下的地方')
            .fontSize(FontSizes.labelSmall)
            .fontColor(this.mood.stone)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Center)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ top: 4, bottom: 4 })
      if (!this.favoritesReady) {
        Column()
          .layoutWeight(1)
      } else if (this.favoritesFailed) {
        Text('喜欢的地址暂时没加载出来')
          .fontSize(FontSizes.bodyLarge)
          .fontColor(this.mood.stone)
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ top: 48 })
      } else if (this.favoriteLines.length === 0) {
        Text('还没有我们喜欢的地址')
          .fontSize(FontSizes.bodyLarge)
          .fontColor(this.mood.stone)
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ top: 48 })
      } else {
        Scroll() {
          Column({ space: 12 }) {
            ForEach(this.favoriteLines, (line: FavoriteLine) => {
              if (line.heading) {
                Text(line.title)
                  .fontSize(FontSizes.bodyLarge)
                  .fontColor(this.mood.accent)
                  .width('100%')
                  .margin({ top: 8 })
              }
              if (!line.heading) {
                Column() {
                  Text(line.title)
                    .fontSize(FontSizes.bodyLarge)
                    .fontColor(this.mood.accent)
                    .width('100%')
                  if (line.detail.length > 0) {
                    Text(line.detail)
                      .fontSize(FontSizes.bodySmall)
                      .fontColor(this.mood.stone)
                      .margin({ top: 4 })
                  }
                }
                .width('100%')
                .padding(16)
                .backgroundColor(Colors.white)
                .borderRadius(20)
                .alignItems(HorizontalAlign.Start)
              }
            }, (line: FavoriteLine) => line.key)
          }
          .width('100%')
          .padding({ top: 12, bottom: 24 })
        }
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 22, right: 22 })
    .backgroundColor(this.mood.background)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  playBody() {
    Scroll() {
      Column({ space: 12 }) {
        Row() {
          Row() {
            Row() {
              Text(this.city)
                .fontSize(FontSizes.titleLarge)
                .fontColor(this.mood.accent)
              Text('▾')
                .fontSize(14)
                .fontColor(this.mood.soft)
                .margin({ left: 2, bottom: 2 })
            }
            .alignItems(VerticalAlign.Bottom)
            .onClick(() => {
              if (this.cityChoices().length > 0) {
                this.openSheet('city')
              }
            })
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
          .padding({ left: 12 })
          Text('使用当前位置')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(this.mood.soft)
            .padding({ left: 10, right: 2, top: 6, bottom: 6 })
            .onClick(() => { void this.useLocation() })
        }
          .width('100%')
          .justifyContent(FlexAlign.SpaceBetween)
          .alignItems(VerticalAlign.Bottom)
          .margin({ top: 4 })
        if (this.invite === null && this.upcomingPlans().length > 0) {
          ForEach(this.upcomingPlans(), (item: PendingOutingMemory) => {
            AgreedPlanCard({
              mood: this.mood,
              name: item.placeName,
              whenText: this.planWhen(item),
              area: item.area,
              address: item.address,
              imageUrl: this.planImage(item),
              note: this.planNote(item),
            })
          }, (item: PendingOutingMemory) => item.id)
          Text(this.composing ? '收起' : '新建要约')
            .fontSize(FontSizes.titleMedium)
            .fontColor(this.mood.accent)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 14, bottom: 14 })
            .backgroundColor(Colors.white)
            .borderRadius(28)
            .border({ width: 1, color: this.mood.softOutline })
            .onClick(() => { this.composing = !this.composing })
        }
        if (this.showDraw()) {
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
            .onClick(() => { this.openSheet('category') })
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
            .onClick(() => { this.openSheet('distance') })
          }
          .width('100%')
          Column({ space: 8 }) {
            if (this.canPickFavorites()) {
              this.FilterChoice('从我们喜欢的地址中挑选', this.fromFavorites, 'favorites')
            }
            this.FilterChoice('去个陌生的地方约会', this.skipVisited, 'strange')
          }
          .width('100%')
          .margin({ top: 10 })
          if (this.filterNote().length > 0) {
            Text(this.filterNote())
              .fontSize(FontSizes.bodySmall)
              .fontColor(this.mood.stone)
          }
        }
        if (this.invite !== null || this.showDraw()) {
        this.placeCard()
        if (this.currentMeetText().length > 0) {
          Text(this.currentMeetText())
            .fontSize(FontSizes.titleLarge)
            .fontColor(this.mood.accent)
            .width('100%')
            .textAlign(TextAlign.Center)
        }
        if (this.showDraw()) {
          if (this.drawnId.length === 0) {
            this.roseButton('去哪玩', () => { this.pickNext() })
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
              .onClick(() => { this.openSheet('date') })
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
              .onClick(() => { this.openSheet('time') })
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
      }
      .width('100%')
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  memoryBody() {
    if (this.favoriteOffer) {
      this.favoriteOfferBody()
    } else {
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
  }

  @Builder
  placeCard() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.shownImage(this.drawnId, this.invite !== null).length > 0) {
        Image(this.shownImage(this.drawnId, this.invite !== null))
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
        if (this.invite === null && this.drawnId.length === 0) {
          Text('今天去哪儿')
            .fontSize(FontSizes.headlineMedium)
            .fontColor(Color.White)
        } else {
          if (this.shownField(this.drawnId, this.invite !== null, 0).length > 0) {
            Text(this.shownField(this.drawnId, this.invite !== null, 0))
              .fontSize(FontSizes.labelSmall)
              .fontColor('rgba(255,255,255,0.78)')
              .margin({ bottom: 8 })
          }
          Text(this.shownField(this.drawnId, this.invite !== null, 1))
            .fontSize(FontSizes.headlineMedium)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
          Text(this.shownField(this.drawnId, this.invite !== null, 2))
            .fontSize(FontSizes.bodyLarge)
            .fontColor('rgba(255,255,255,0.92)')
            .textAlign(TextAlign.Center)
            .margin({ top: 8 })
          Text(this.shownField(this.drawnId, this.invite !== null, 3))
            .fontSize(FontSizes.labelSmall)
            .fontColor('rgba(255,255,255,0.78)')
            .margin({ top: 8 })
          if (this.shownField(this.drawnId, this.invite !== null, 4).length > 0) {
            Text(this.shownField(this.drawnId, this.invite !== null, 4))
              .fontSize(FontSizes.labelSmall)
              .fontColor('rgba(255,255,255,0.72)')
              .textAlign(TextAlign.Center)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 6 })
          }
          if (this.shownField(this.drawnId, this.invite !== null, 5).length > 0) {
            Text(this.shownField(this.drawnId, this.invite !== null, 5))
              .fontSize(FontSizes.labelSmall)
              .fontColor('rgba(255,255,255,0.86)')
              .margin({ top: 6 })
          }
        }
      }
      .width('100%')
      .padding(28)
      .alignItems(HorizontalAlign.Center)
      if (this.placeNote(this.drawnId, this.invite !== null).length > 0) {
        Text('i')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#B84F66')
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .borderRadius(16)
          .backgroundColor('#FFFCFB')
          .align(Alignment.TopEnd)
          .margin({ top: 14, right: 14 })
          .onClick(() => {
            const note = this.placeNote(this.drawnId, this.invite !== null)
            if (note.length > 0) {
              AppDialog.notice('注意事项', note)
            }
          })
      }
    }
    .width('100%')
    .height(280)
    .borderRadius(Radii.large)
    .clip(true)
    .margin({ top: this.invite === null ? 8 : 0 })
  }

  @Builder
  sheetOverlay() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => { this.closeSheets() })
      Column() {
        Row() {
          Column()
            .width(36)
            .height(4)
            .borderRadius(2)
            .backgroundColor(this.mood.softOutline)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: 12, bottom: 4 })
        if (this.cityOpen) {
          this.CitySheet()
        } else if (this.categoryOpen) {
          this.CategorySheet()
        } else if (this.distanceOpen) {
          this.DistanceSheet()
        } else if (this.dateOpen) {
          this.MeetDateSheet()
        } else {
          this.MeetTimeSheet()
        }
      }
      .width('100%')
      .backgroundColor(this.mood.background)
      .borderRadius({ topLeft: 28, topRight: 28 })
      .clip(true)
      .onClick(() => {})
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  sheetActions(confirm: () => void) {
    Row({ space: 12 }) {
      Button('取消')
        .layoutWeight(1)
        .height(48)
        .borderRadius(22)
        .backgroundColor(this.mood.softSurface)
        .fontColor(this.mood.stone)
        .onClick(() => { this.closeSheets() })
      Button('确定')
        .layoutWeight(1)
        .height(48)
        .borderRadius(22)
        .backgroundColor(this.mood.soft)
        .fontColor(Color.White)
        .onClick(confirm)
    }
    .width('100%')
    .margin({ top: 8 })
  }

  @Builder
  MeetDateSheet() {
    Column({ space: 8 }) {
      Text('日期')
        .fontSize(FontSizes.titleLarge)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.mood.accent)
        .width('100%')
      Text(`${this.pickYear}年${this.pickMonth}月${this.pickDay}日 ${this.weekLabel(this.pickYear, this.pickMonth, this.pickDay)}`)
        .fontSize(FontSizes.titleLarge)
        .fontColor(this.mood.accent)
        .width('100%')
      DatePicker({
        start: this.meetRangeStart(),
        end: this.meetRangeEnd(),
        selected: new Date(this.pickYear, this.pickMonth - 1, this.pickDay),
      })
        .lunar(false)
        .disappearTextStyle({ color: this.mood.stone, font: { size: 16, weight: FontWeight.Normal } })
        .textStyle({ color: '#3A2C2A', font: { size: 18, weight: FontWeight.Medium } })
        .selectedTextStyle({ color: this.mood.accent, font: { size: 22, weight: FontWeight.Medium } })
        .onChange((value: MeetDateValue) => {
          this.pickYear = value.year ?? this.pickYear
          this.pickMonth = (value.month ?? 0) + 1
          this.pickDay = value.day ?? this.pickDay
        })
        .width('100%')
        .height(200)
      this.sheetActions(() => {
        const month = this.pickMonth < 10 ? `0${this.pickMonth}` : `${this.pickMonth}`
        const day = this.pickDay < 10 ? `0${this.pickDay}` : `${this.pickDay}`
        this.meetDate = `${this.pickYear}-${month}-${day}`
        this.closeSheets()
      })
    }
    .width('100%')
    .padding({ left: 22, right: 22, bottom: 28 })
  }

  @Builder
  MeetTimeSheet() {
    Column({ space: 8 }) {
      Text('时间')
        .fontSize(FontSizes.titleLarge)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.mood.accent)
        .width('100%')
      Text(this.clockText(this.pickHour, this.pickMinute))
        .fontSize(FontSizes.titleLarge)
        .fontColor(this.mood.accent)
        .width('100%')
      TimePicker({
        selected: new Date(this.pickYear, this.pickMonth - 1, this.pickDay, this.pickHour, this.pickMinute),
      })
        .useMilitaryTime(true)
        .disappearTextStyle({ color: this.mood.stone, font: { size: 16, weight: FontWeight.Normal } })
        .textStyle({ color: '#3A2C2A', font: { size: 18, weight: FontWeight.Medium } })
        .selectedTextStyle({ color: this.mood.accent, font: { size: 22, weight: FontWeight.Medium } })
        .onChange((value: MeetTimeValue) => {
          this.pickHour = value.hour
          this.pickMinute = value.minute
        })
        .width('100%')
        .height(200)
      this.sheetActions(() => {
        this.meetTime = this.clockText(this.pickHour, this.pickMinute)
        this.closeSheets()
      })
    }
    .width('100%')
    .padding({ left: 22, right: 22, bottom: 28 })
  }

  @Builder
  CitySheet() {
    Column() {
      Text('选择城市')
        .fontSize(FontSizes.titleLarge)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.mood.accent)
        .width('100%')
        .margin({ bottom: 8 })
      SoftTextField({
        mood: this.mood,
        value: $cityQuery,
        placeholder: '城市或首字母'
      })
      if (this.matchedCities().length > 0) {
        Scroll() {
          Column() {
            ForEach(this.matchedCities(), (item: string) => {
              Row() {
                Text(item)
                  .fontSize(FontSizes.bodyLarge)
                  .fontWeight(this.city === item ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.city === item ? this.mood.accent : this.mood.stone)
                  .layoutWeight(1)
                if (this.city === item) {
                  Column().width(8).height(8).borderRadius(4).backgroundColor(this.mood.soft)
                }
              }
              .width('100%')
              .padding({ top: 12, bottom: 12 })
              .onClick(() => {
                if (item !== this.city) {
                  this.hereDetail = ''
                }
                this.city = item
                if (!this.canPickFavorites()) {
                  this.fromFavorites = false
                }
                this.ensureDrawnStillValid()
                this.closeSheets()
              })
            }, (item: string) => item)
          }
          .width('100%')
        }
        .width('100%')
        .align(Alignment.Top)
        .constraintSize({ maxHeight: 280 })
        .margin({ top: 8 })
      }
    }
    .width('100%')
    .constraintSize({ maxHeight: '62%' })
    .padding({ left: 22, right: 22, bottom: 28 })
  }

  @Builder
  CategorySheet() {
    Column() {
      Text('类型')
        .fontSize(FontSizes.titleLarge)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.mood.accent)
        .width('100%')
        .margin({ bottom: 8 })
      Scroll() {
        Column() {
          Row() {
            Text('全部')
              .fontSize(FontSizes.bodyLarge)
              .fontWeight(this.category.length === 0 ? FontWeight.Medium : FontWeight.Normal)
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
            this.closeSheets()
          })
          ForEach(this.categories, (item: string) => {
            Row() {
              Text(item)
                .fontSize(FontSizes.bodyLarge)
                .fontWeight(this.category === item ? FontWeight.Medium : FontWeight.Normal)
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
              this.closeSheets()
            })
          }, (item: string) => item)
        }
        .width('100%')
      }
      .width('100%')
      .align(Alignment.Top)
      .constraintSize({ maxHeight: 360 })
    }
    .width('100%')
    .padding({ left: 22, right: 22, bottom: 28 })
  }

  @Builder
  DistanceSheet() {
    Column() {
      Text('距离')
        .fontSize(FontSizes.titleLarge)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.mood.accent)
        .width('100%')
        .margin({ bottom: 8 })
      ForEach(this.radiusChoices, (km: number) => {
        Row() {
          Text(this.radiusLabel(km))
            .fontSize(FontSizes.bodyLarge)
            .fontWeight(this.radiusKm === km ? FontWeight.Medium : FontWeight.Normal)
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
          this.closeSheets()
        })
      }, (km: number) => km.toString())
    }
    .width('100%')
    .padding({ left: 22, right: 22, bottom: 28 })
  }

  @Builder
  favoriteOfferBody() {
    Column({ space: 12 }) {
      Text('这次去过了')
        .fontSize(FontSizes.labelSmall)
        .fontColor(this.mood.soft)
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: 48 })
      Text(this.placeName)
        .fontSize(FontSizes.headlineMedium)
        .fontColor(this.mood.accent)
        .width('100%')
        .textAlign(TextAlign.Center)
      if (this.area.length > 0) {
        Text(this.area)
          .fontSize(FontSizes.bodyMedium)
          .fontColor(this.mood.stone)
          .width('100%')
          .textAlign(TextAlign.Center)
      }
      Text('要收进我们喜欢的地址吗？之后两个人都可以从这座城市的喜欢里挑选。')
        .fontSize(FontSizes.bodyMedium)
        .fontColor(this.mood.stone)
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: 8, bottom: 12 })
      this.roseButton('收藏我们喜欢的地址', () => {
        void this.run(async () => {
          await this.vm.repository.favoriteOutingPlace(this.favoritePlaceId)
          AppNav.back()
        }, '已收进我们喜欢的地址')
      })
      Text('先不收藏')
        .fontColor(this.mood.stone)
        .width('100%')
        .textAlign(TextAlign.Center)
        .onClick(() => { AppNav.back() })
    }
    .width('100%')
  }

  @Builder
  FilterChoice(label: string, checked: boolean, kind: string) {
    Row() {
      Circle()
        .width(8)
        .height(8)
        .fill(checked ? this.mood.soft : this.mood.softOutline)
      Text(label)
        .fontSize(FontSizes.bodyMedium)
        .fontColor(checked ? this.mood.accent : this.mood.stone)
        .margin({ left: 10 })
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor(checked ? this.mood.blush : Colors.white)
    .borderRadius(16)
    .border({ width: 1, color: this.mood.softOutline })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      if (kind === 'favorites') {
        this.onFromFavorites(!this.fromFavorites)
      } else {
        this.onSkipVisited(!this.skipVisited)
      }
    })
  }

  private onFromFavorites(value: boolean): void {
    this.fromFavorites = value
    this.ensureDrawnStillValid()
  }

  private onSkipVisited(value: boolean): void {
    this.skipVisited = value
    this.ensureDrawnStillValid()
    if (value) {
      AppDialog.notice('去个陌生的地方约会', '选中后，会排除已接收过邀请的地方')
    }
  }

  private openSheet(which: string): void {
    this.cityOpen = which === 'city'
    this.categoryOpen = which === 'category'
    this.distanceOpen = which === 'distance'
    this.dateOpen = which === 'date'
    this.timeOpen = which === 'time'
  }

  private closeSheets(): void {
    this.cityOpen = false
    this.cityQuery = ''
    this.categoryOpen = false
    this.distanceOpen = false
    this.dateOpen = false
    this.timeOpen = false
  }

  private matchedCities(): string[] {
    const query = this.cityQuery.trim()
    if (query.length === 0) {
      return this.cities
    }
    const matched: string[] = []
    for (let i = 0; i < this.cities.length; i++) {
      if (this.cityMatches(this.cities[i], query)) {
        matched.push(this.cities[i])
      }
    }
    return matched
  }

  private cityMatches(city: string, query: string): boolean {
    const needle = query.toLowerCase()
    if (city.toLowerCase().indexOf(needle) >= 0) {
      return true
    }
    let letters = ''
    for (let i = 0; i < needle.length; i++) {
      const ch = needle.charAt(i)
      if (ch >= 'a' && ch <= 'z') {
        letters += ch
      } else if (ch !== ' ') {
        return false
      }
    }
    if (letters.length === 0) {
      return false
    }
    const spelling = this.citySpelling(city)
    if (spelling.length === 0) {
      return false
    }
    let full = ''
    let initials = ''
    let atWord = true
    for (let i = 0; i < spelling.length; i++) {
      const ch = spelling.charAt(i)
      if (ch >= 'a' && ch <= 'z') {
        full += ch
        if (atWord) {
          initials += ch
          atWord = false
        }
      } else {
        atWord = true
      }
    }
    return full.indexOf(letters) >= 0 || initials.indexOf(letters) >= 0
  }

  private citySpelling(city: string): string {
    try {
      const transliterator = i18n.Transliterator.getInstance('Any-Latn')
      return this.foldLatin(transliterator.transform(city).toLowerCase())
    } catch (_e) {
      return ''
    }
  }

  private foldLatin(text: string): string {
    let folded = ''
    for (let i = 0; i < text.length; i++) {
      const ch = text.charAt(i)
      if (ch === 'ā' || ch === 'á' || ch === 'ǎ' || ch === 'à') {
        folded += 'a'
      } else if (ch === 'ē' || ch === 'é' || ch === 'ě' || ch === 'è') {
        folded += 'e'
      } else if (ch === 'ī' || ch === 'í' || ch === 'ǐ' || ch === 'ì') {
        folded += 'i'
      } else if (ch === 'ō' || ch === 'ó' || ch === 'ǒ' || ch === 'ò') {
        folded += 'o'
      } else if (ch === 'ū' || ch === 'ú' || ch === 'ǔ' || ch === 'ù' || ch === 'ü' || ch === 'ǖ' || ch === 'ǘ' || ch === 'ǚ' || ch === 'ǜ') {
        folded += 'u'
      } else {
        folded += ch
      }
    }
    return folded
  }

  private cityChoices(): string[] {
    return this.cities
  }

  private syncCities(): void {
    if (this.cities.length === 0) {
      const names: string[] = []
      for (const place of this.places) {
        if (place.city.length > 0 && names.indexOf(place.city) < 0) {
          names.push(place.city)
        }
      }
      this.cities = names
    }
    if (this.cities.length > 0 && this.cities.indexOf(this.city) < 0) {
      this.city = this.cities[0]
    }
  }

  private bareCity(name: string): string {
    let text = name.trim()
    if (text.endsWith('地区') && text.length > 2) {
      return text.substring(0, text.length - 2)
    }
    if (text.endsWith('市') || text.endsWith('州') || text.endsWith('盟')) {
      return text.substring(0, text.length - 1)
    }
    return text
  }

  private matchCity(located: string): string {
    const raw = located.trim()
    if (raw.length === 0) {
      return ''
    }
    const bare = this.bareCity(raw)
    for (const city of this.cityChoices()) {
      if (city === raw || city === bare || raw.startsWith(city) || bare.startsWith(city)) {
        return city
      }
    }
    return ''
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
  private showDraw(): boolean {
    return this.invite === null && (this.upcomingPlans().length === 0 || this.composing)
  }

  private upcomingPlans(): PendingOutingMemory[] {
    const items = this.vm.data.pendingOutingMemories.slice()
    items.sort((left: PendingOutingMemory, right: PendingOutingMemory) => {
      const a = left.meetAt.length > 0 ? left.meetAt : left.mediaDate
      const b = right.meetAt.length > 0 ? right.meetAt : right.mediaDate
      if (a < b) {
        return -1
      }
      if (a > b) {
        return 1
      }
      return 0
    })
    return items
  }

  private planImage(item: PendingOutingMemory): string {
    if (item.imageUrl.length > 0) {
      return item.imageUrl
    }
    for (const place of this.places) {
      if (place.city === item.city && place.name === item.placeName && place.imageUrl.length > 0) {
        return place.imageUrl
      }
    }
    return ''
  }

  private planNote(item: PendingOutingMemory): string {
    if (item.note.trim().length > 0) {
      return item.note.trim()
    }
    for (const place of this.places) {
      if (place.city === item.city && place.name === item.placeName) {
        return place.note.trim()
      }
    }
    return ''
  }

  private planWhen(item: PendingOutingMemory): string {
    const meet = this.formatMeet(item.meetAt)
    if (meet.length > 0) {
      return meet
    }
    const date = item.mediaDate.length >= 10 ? item.mediaDate.substring(0, 10) : item.mediaDate
    const parts = date.split('-')
    if (parts.length === 3) {
      const month = Number(parts[1])
      const day = Number(parts[2])
      if (month > 0 && day > 0) {
        return `${month}月${day}日`
      }
    }
    return item.mediaDate
  }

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

  private backdrop(): Resource {
    return $r('app.media.outing_idle')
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

  private async loadFavorites(): Promise<void> {
    try {
      const places = await this.vm.repository.favoriteOutingPlaces()
      const lines: FavoriteLine[] = []
      let city = ''
      for (const place of places) {
        if (place.city !== city) {
          city = place.city
          const heading = new FavoriteLine()
          heading.key = `city-${city}`
          heading.heading = true
          heading.title = city
          lines.push(heading)
        }
        const line = new FavoriteLine()
        line.key = place.id
        line.title = place.name
        const bits: string[] = []
        if (place.area.length > 0) {
          bits.push(place.area)
        }
        if (place.address.length > 0) {
          bits.push(place.address)
        }
        line.detail = bits.join(' · ')
        lines.push(line)
      }
      this.favoriteLines = lines
      this.favoritesFailed = false
    } catch (_e) {
      this.favoritesFailed = true
    }
    this.favoritesReady = true
  }

  private async finish(): Promise<void> {
    if (this.partIds.length === 0 && this.files.length === 0) {
      this.message = '先补上一张照片或一段视频'
      return
    }
    await this.run(async () => {
      await this.vm.repository.saveOutingMemory(this.mediaId, this.caption, this.date, this.partIds, this.files)
      const done = await this.vm.repository.completeOuting(this.inviteId)
      const placeId = done.placeId ?? ''
      if (done.favorited === true || placeId.length === 0) {
        AppNav.back()
        return
      }
      this.favoritePlaceId = placeId
      if ((done.placeName ?? '').length > 0) {
        this.placeName = done.placeName ?? this.placeName
      }
      if ((done.area ?? '').length > 0) {
        this.area = done.area ?? this.area
      }
      this.favoriteOffer = true
    }, '这次时光已完成')
  }
}

@Component
struct AgreedPlanCard {
  @Prop mood: MoodPalette = CoupleMood
  @Prop name: string = ''
  @Prop whenText: string = ''
  @Prop area: string = ''
  @Prop address: string = ''
  @Prop imageUrl: string = ''
  @Prop note: string = ''

  build() {
    Stack({ alignContent: Alignment.BottomStart }) {
      if (this.imageUrl.length > 0) {
        Image(this.imageUrl)
          .width('100%')
          .height(232)
          .objectFit(ImageFit.Cover)
      } else {
        Image($r('app.media.outing_idle'))
          .width('100%')
          .height(232)
          .objectFit(ImageFit.Cover)
      }
      Column()
        .width('100%')
        .height(232)
        .linearGradient({
          angle: 180,
          colors: [['#00000000', 0.12], ['#4A2A32B8', 1]],
        })
      Column() {
        Text('约定好了')
          .fontSize(FontSizes.labelSmall)
          .fontColor('rgba(255,255,255,0.82)')
        Text(this.name)
          .fontSize(FontSizes.headlineMedium)
          .fontColor(Color.White)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 6 })
        if (this.detail().length > 0) {
          Text(this.detail())
            .fontSize(FontSizes.bodyMedium)
            .fontColor('rgba(255,255,255,0.9)')
            .maxLines(1)
            .margin({ top: 6 })
        }
        if (this.address.length > 0) {
          Text(this.address)
            .fontSize(FontSizes.labelSmall)
            .fontColor('rgba(255,255,255,0.74)')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 4 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 22, right: 22, bottom: 20 })
      if (this.note.trim().length > 0) {
        Text('i')
          .fontSize(15)
          .fontColor('#B84F66')
          .width(32)
          .height(32)
          .textAlign(TextAlign.Center)
          .borderRadius(16)
          .backgroundColor('#EBFFFCFB')
          .align(Alignment.TopEnd)
          .margin({ top: 14, right: 14 })
          .onClick(() => { AppDialog.notice('注意事项', this.note) })
      }
    }
    .width('100%')
    .height(232)
    .borderRadius(34)
    .clip(true)
  }

  private detail(): string {
    if (this.whenText.length > 0 && this.area.length > 0) {
      return `${this.whenText} · ${this.area}`
    }
    return this.whenText.length > 0 ? this.whenText : this.area
  }
}
