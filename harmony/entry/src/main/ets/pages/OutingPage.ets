/**
 * 去哪玩 — 对齐安卓 OutingScreen / OutingMemoryScreen。
 */
import { AppDialog, AppNav, PageScope } from '../core/nav/AppNav'
import { AppViewModel } from '../core/data/AppViewModel'
import { Colors, CoupleMood, FontSizes, Radii, MoodPalette } from '../core/design/Theme'
import { LoverNoticeBar, NoticeKind } from '../core/design/LoverNotice'
import { SoftTextField, LoverDateField, SoftPrimaryButton } from '../core/design/SoftInputs'
import { MediaPicker } from '../core/media/MediaPicker'
import { appendUniqueMedia, duplicateMediaNotice } from '../core/media/MediaDigest'
import { MediaFileAccess } from '../core/media/MediaFileAccess'
import {
  CoupleMember,
  HereAddress,
  MediaEditStep,
  MediaFileInput,
  MediaItem,
  MediaType,
  OutingHistoryItem,
  OutingInvite,
  OutingPlace,
  PendingOutingMemory,
} from '../core/model/Models'
import { relocateItem } from '../core/util/ListReorder'
import { DateUtils } from '../core/util/DateUtils'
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

class StreetReading {
  location: geoLocationManager.Location | null = null
  coarse: boolean = false
}

/** 补记时光网格里的一格：已有 partId，或待上传的本地文件。 */
class MemoryCell {
  id: string = ''
  url: string = ''
  isVideo: boolean = false
  partId: string = ''
  file: MediaFileInput | null = null
}

/** 邀请记录页顶部筛选胶囊。 */
class HistoryFilterChip {
  key: string = ''
  label: string = ''

  constructor(key: string, label: string) {
    this.key = key
    this.label = label
  }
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
  /** 地点照片，补记页顶部邀约卡背景（无图回退 blush） */
  imageUrl: string = ''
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
  @State composing: boolean = false
  @State historyOpen: boolean = false
  @State favoritesOpen: boolean = false
  @State favoritePlaces: OutingPlace[] = []
  @State favoritesReady: boolean = false
  @State favoritesFailed: boolean = false
  @State favoriteOffer: boolean = false
  @State favoritePlaceId: string = ''
  @State records: OutingHistoryItem[] = []
  @State historyReady: boolean = false
  @State historyFailed: boolean = false
  @State historyFilter: string = 'all'
  @State busy: boolean = false
  @State message: string = ''
  @State messageKind: NoticeKind = 'info'
  private messageTimer: number = -1
  @State myInvites: OutingInvite[] = []
  @State theirInvites: OutingInvite[] = []
  @State agreedPlans: PendingOutingMemory[] = []
  @State placeName: string = ''
  @State area: string = ''
  @State address: string = ''
  @State date: string = ''
  @State caption: string = ''
  @State cells: MemoryCell[] = []
  @State duplicateIds: string[] = []
  @State duplicateFlashOn: boolean = false
  private duplicateFlashTimer: number = -1
  @State picking: boolean = false
  @State imageUrl: string = ''
  @State memoryPhotoLoaded: boolean = false
  @State memoryReady: boolean = false
  @State memoryLoading: boolean = false
  private active: boolean = false
  private owner: string = ''
  private uploadingMemory: boolean = false
  private inviteId: string = ''
  private mediaId: string = ''
  private vm: AppViewModel = AppViewModel.getInstance()
  private picker: MediaPicker | null = null
  private mood = CoupleMood
  private page: PageScope = new PageScope()

  onPageShow(): void { this.page.show() }
  onPageHide(): void { this.page.hide() }

  aboutToAppear(): void {
    this.active = true
    this.owner = this.vm.data.user?.id ?? ''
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
      this.imageUrl = params.imageUrl
      this.loadMemory()
      return
    }
    this.prepareMeet()
    this.reload()
  }

  aboutToDisappear(): void {
    this.active = false
    this.page.dispose()
    if (this.mode === 'memory' && !this.uploadingMemory) {
      this.cleanupMemory()
    }
    if (this.messageTimer >= 0) {
      clearTimeout(this.messageTimer)
      this.messageTimer = -1
    }
    this.clearDuplicateFlash()
  }

  private isDuplicateFlashing(id: string): boolean {
    return this.duplicateFlashOn && this.duplicateIds.includes(id)
  }

  private clearDuplicateFlash(): void {
    if (this.duplicateFlashTimer >= 0) {
      clearTimeout(this.duplicateFlashTimer)
      this.duplicateFlashTimer = -1
    }
    this.duplicateFlashOn = false
    this.duplicateIds = []
  }

  private triggerDuplicateFlash(ids: string[]): void {
    this.clearDuplicateFlash()
    if (ids.length === 0) {
      return
    }
    this.duplicateIds = ids
    let step = 0
    const tick = (): void => {
      if (!this.current() || step >= 4) {
        this.clearDuplicateFlash()
        return
      }
      this.duplicateFlashOn = step % 2 === 0
      step += 1
      this.duplicateFlashTimer = setTimeout(tick, step % 2 === 1 ? 180 : 200)
    }
    tick()
  }

  private current(): boolean {
    return this.active && this.owner === (this.vm.data.user?.id ?? '')
  }

  private memoryBlocked(): boolean {
    return !this.current() || !this.memoryReady || this.busy || this.picking
  }

  private cleanupMemory(): void {
    for (const cell of this.cells) {
      if (cell.file) {
        void MediaFileAccess.removePicked(cell.file)
      }
    }
  }

  onBackPress(): boolean {
    return this.mode === 'memory' && (this.busy || !this.active)
  }

  private goBack(epoch: number = this.page.epoch): void {
    if (this.active && this.page.current(epoch)) {
      this.active = false
      this.page.back(epoch)
    }
  }

  /** 对齐安卓顶部提示：滑下来，约 3.6 秒后自己收起。 */
  private showBanner(text: string, kind: NoticeKind): void {
    if (!this.current()) {
      return
    }
    const trimmed = text.trim()
    if (trimmed.length === 0) {
      this.clearBanner()
      return
    }
    if (this.messageTimer >= 0) {
      clearTimeout(this.messageTimer)
      this.messageTimer = -1
    }
    this.getUIContext().animateTo({ duration: 280, curve: Curve.EaseOut }, () => {
      this.messageKind = kind
      this.message = trimmed
    })
    this.messageTimer = setTimeout(() => {
      this.messageTimer = -1
      this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseIn }, () => {
        this.message = ''
      })
    }, 3600)
  }

  private clearBanner(): void {
    if (this.messageTimer >= 0) {
      clearTimeout(this.messageTimer)
      this.messageTimer = -1
    }
    if (this.message.length === 0) {
      return
    }
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseIn }, () => {
      this.message = ''
    })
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

  private meetAtIso(): string {
    return `${this.meetDate}T${this.meetTime}:00+08:00`
  }

  private async loadHistory(): Promise<void> {
    try {
      const all = await this.vm.repository.outingHistory()
      const kept: OutingHistoryItem[] = []
      for (const item of all) {
        if (item.status === 'pending' || item.status === 'accepted' || item.status === 'cancelled') {
          kept.push(item)
        }
      }
      this.records = kept
      this.historyFailed = false
    } catch (_e) {
      this.historyFailed = true
    }
    // 收藏集合失败静默保留旧值（对齐安卓 refreshFavorites 的 runCatching）。
    try {
      const liked = await this.vm.repository.favoriteOutingPlaces()
      const ids: string[] = []
      for (const place of liked) {
        ids.push(place.id)
      }
      this.favoriteIds = ids
    } catch (_e) {
      // 保留旧 favoriteIds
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

  /** 已完成邀约（accepted 且有 completedAt）才可整卡点击进时光/补记。 */
  private isCompleted(item: OutingHistoryItem): boolean {
    return item.status === 'accepted' && item.completedAt.length > 0
  }

  /** 记录页筛选：全部 / 我发起的 / 我被邀请的 / 遗憾未成行；对齐安卓 OutingHistoryScreen.shown。 */
  private shownRecords(): OutingHistoryItem[] {
    const shown: OutingHistoryItem[] = []
    for (const item of this.records) {
      if (this.historyFilter === 'mine' && item.role !== 'initiator') {
        continue
      }
      if (this.historyFilter === 'theirs' && item.role !== 'recipient') {
        continue
      }
      if (this.historyFilter === 'missed' && item.status !== 'cancelled') {
        continue
      }
      shown.push(item)
    }
    return shown
  }

  private historyFilters(): HistoryFilterChip[] {
    return [
      new HistoryFilterChip('all', '全部'),
      new HistoryFilterChip('mine', '我发起的'),
      new HistoryFilterChip('theirs', '我被邀请的'),
      new HistoryFilterChip('missed', '遗憾未成行'),
    ]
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
      this.showBanner(e instanceof Error ? e.message : '地点加载失败', 'error')
    }
    this.syncCities()
    if (!this.canPickFavorites()) {
      this.fromFavorites = false
    }
    this.syncOutingCards()
  }

  private async loadMemory(): Promise<void> {
    if (this.memoryLoading || this.memoryReady || !this.current()) {
      return
    }
    this.memoryLoading = true
    try {
      const item = await this.vm.repository.loadMedia(this.mediaId)
      if (!this.current()) {
        return
      }
      this.cells = this.buildCells(item)
      if (this.caption.length === 0) {
        this.caption = item.caption
      }
      if (item.mediaDate.length > 0) {
        this.date = item.mediaDate
      }
      this.memoryReady = true
    } catch (e) {
      this.showBanner(e instanceof Error ? e.message : '时光加载失败', 'error')
    } finally {
      if (this.current()) {
        this.memoryLoading = false
      }
    }
  }

  /** 已有素材 → Remote 格；对齐安卓 OutingMemoryScreen 的 cells 初始值。 */
  private buildCells(item: MediaItem): MemoryCell[] {
    const assets = MediaItem.sortedAssets(item)
    const out: MemoryCell[] = []
    for (let i = 0; i < assets.length; i++) {
      const part = assets[i]
      const c = new MemoryCell()
      c.id = part.id.length > 0 ? part.id : `a_${i}_${part.assetId}`
      c.partId = part.id
      c.isVideo = part.type === MediaType.VIDEO
      c.url = MediaItem.partUrl(part)
      out.push(c)
    }
    return out
  }

  private drawnPlace(): OutingPlace | null {
    for (const place of this.drawPool()) {
      if (place.id === this.drawnId) {
        return place
      }
    }
    // 补遗憾/再去一次预选的地址可能不在当前筛选池里，回退到全量地点。
    for (const place of this.places) {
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
    if (!this.showDraw()) {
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
      this.showBanner(note.length > 0 ? note : '地点还没准备好，请稍后再试', 'info')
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
    this.clearBanner()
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

  private hereAddressPresent(address: HereAddress): boolean {
    return (address.city ?? '').trim().length > 0 || (address.detail ?? '').trim().length > 0
  }

  private async resolvedHereAddress(latitude: number, longitude: number): Promise<HereAddress | null> {
    try {
      const remote = await this.vm.repository.describeHere(latitude, longitude)
      if (this.hereAddressPresent(remote)) {
        return remote
      }
    } catch (_e) {
    }
    return await this.localHereAddress(latitude, longitude)
  }

  private async localHereAddress(latitude: number, longitude: number): Promise<HereAddress | null> {
    try {
      if (!geoLocationManager.isGeocoderAvailable()) {
        return null
      }
      const request: geoLocationManager.ReverseGeoCodeRequest = {
        latitude: latitude,
        longitude: longitude,
        locale: 'zh',
        maxItems: 1
      }
      const list = await geoLocationManager.getAddressesFromLocation(request)
      if (list.length === 0) {
        return null
      }
      const address = list[0]
      const city = this.firstAddressText([address.locality, address.subAdministrativeArea, address.administrativeArea])
      const pieces: string[] = []
      const parts: Array<string | undefined> = [address.subLocality, address.roadName, address.subRoadName, address.premises]
      for (const part of parts) {
        const text = (part ?? '').trim()
        if (text.length > 0 && pieces.indexOf(text) < 0) {
          pieces.push(text)
        }
      }
      let detail = pieces.join('')
      if (detail.length === 0) {
        detail = (address.placeName ?? '').trim()
      }
      const prefixes: string[] = [
        address.administrativeArea ?? '',
        address.locality ?? '',
        city,
        '南京市',
        '南京'
      ]
      for (const prefix of prefixes) {
        const text = prefix.trim()
        if (text.length > 0 && detail.startsWith(text)) {
          detail = detail.substring(text.length)
        }
      }
      detail = detail.replace(/\s+/g, '')
      if (city.length === 0 && detail.length === 0) {
        return null
      }
      const resolved: HereAddress = { city: city, detail: detail }
      return resolved
    } catch (_e) {
      return null
    }
  }

  private firstAddressText(values: Array<string | undefined>): string {
    for (const value of values) {
      const text = (value ?? '').trim()
      if (text.length > 0) {
        return text
      }
    }
    return ''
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

  /** 卡片文案直接读 drawnId，避免 @Builder 参数传值后不刷新。 */
  private shownPlace(drawnId: string): OutingPlace | null {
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

  private placeNote(drawnId: string): string {
    const place = this.shownPlace(drawnId)
    if (place === null) {
      return ''
    }
    return place.note.trim()
  }

  private shownField(drawnId: string, field: number): string {
    const place = this.shownPlace(drawnId)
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

  private shownImage(drawnId: string): string {
    const place = this.shownPlace(drawnId)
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
        this.showBanner(reading.coarse ? '当前地理定位有偏差，暂时无法使用' : '没有拿到当前位置', 'info')
        return
      }
      const described = await this.resolvedHereAddress(location.latitude, location.longitude)
      this.hereLat = location.latitude
      this.hereLng = location.longitude
      this.hasHere = true
      if (described === null) {
        this.hereDetail = ''
        this.showBanner('当前位置已拿到，地址没有解析出来', 'info')
        return
      }
      this.hereDetail = described.detail ?? ''
      const matched = this.matchCity(described.city ?? '')
      if (matched.length > 0) {
        this.city = matched
        if (!this.canPickFavorites()) {
          this.fromFavorites = false
        }
        this.ensureDrawnStillValid()
      } else if ((described.city ?? '').length > 0) {
        this.showBanner(`${this.bareCity(described.city ?? '')}还没有可去的地点`, 'info')
      } else if ((described.detail ?? '').length === 0) {
        this.showBanner('当前位置已拿到，地址没有解析出来', 'info')
      }
    } catch (_e) {
      this.hereDetail = ''
      this.showBanner('需要允许定位，才能使用当前位置', 'info')
    }
  }

  private async run(action: () => Promise<void>, success: string, onDone?: () => void): Promise<void> {
    if (this.busy || !this.current()) {
      return
    }
    this.busy = true
    this.clearBanner()
    try {
      await action()
      this.vm.bumpUi()
      if (!this.current()) {
        return
      }
      this.syncOutingCards()
      this.showBanner(success, 'success')
      if (onDone) {
        onDone()
      }
    } catch (e) {
      this.showBanner(e instanceof Error ? e.message : '操作失败', 'error')
    }
    if (this.current()) {
      this.busy = false
    }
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
          .enabled(!this.busy && !this.picking)
        } else {
          this.playBody()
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
      if (this.message.length > 0) {
        Column() {
          LoverNoticeBar({
            mood: this.mood,
            message: this.message,
            kind: this.messageKind,
            onDismiss: () => { this.clearBanner() },
          })
        }
        .width('88%')
        .position({ x: '6%', y: 12 })
        .transition(TransitionEffect.OPACITY.combine(TransitionEffect.move(TransitionEdge.TOP)).animation({ duration: 280 }))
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
      .onClick(() => {
        if (this.mode !== 'memory' || !this.busy) {
          this.goBack()
        }
      })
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
          Text('等对方回应、已经答应，和答应后取消的，会留在这里')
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

      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.historyFilters(), (chip: HistoryFilterChip) => {
            Text(chip.label)
              .fontSize(FontSizes.labelMedium)
              .fontColor(this.historyFilter === chip.key ? Colors.white : this.mood.stone)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(this.historyFilter === chip.key ? this.mood.soft : this.mood.softSurface)
              .borderRadius(14)
              .onClick(() => {
                this.historyFilter = chip.key
              })
          }, (chip: HistoryFilterChip) => chip.key)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .width('100%')
      .margin({ top: 12 })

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
      } else if (this.shownRecords().length === 0) {
        Column({ space: 12 }) {
          Image($r('app.media.lover_logo_full'))
            .width(64)
            .height(64)
            .objectFit(ImageFit.Contain)
            .opacity(0.14)
            .rotate({ angle: 12 })
          Text(this.records.length === 0 ? '还没有邀约记录' : '这个筛选下还没有记录')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(this.mood.stone)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .margin({ top: 48 })
      } else {
        Scroll() {
          Column({ space: 12 }) {
            ForEach(this.shownRecords(), (item: OutingHistoryItem) => {
              HistoryCard({
                mood: this.mood,
                item: item,
                busy: this.busy,
                onCancel: () => {
                  this.confirmCancelHistory(item)
                },
                onMakeUp: () => {
                  this.makeUpPlace(item.placeId)
                },
                onOpen: () => {
                  this.openHistoryItem(item)
                },
                favorited: this.favoriteIds.indexOf(item.placeId) >= 0,
                onToggleFavorite: () => {
                  this.toggleHistoryFavorite(item)
                },
              })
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
      } else if (this.favoritePlaces.length === 0) {
        Column({ space: 12 }) {
          Image($r('app.media.lover_logo_full'))
            .width(64)
            .height(64)
            .objectFit(ImageFit.Contain)
            .opacity(0.14)
            .rotate({ angle: 12 })
          Text('还没有我们喜欢的地址')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(this.mood.stone)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .margin({ top: 48 })
      } else {
        Scroll() {
          Column({ space: 12 }) {
            ForEach(this.favoritePlaces, (place: OutingPlace) => {
              FavoritePlaceCard({
                mood: this.mood,
                place: place,
                busy: this.busy,
                onUnlike: () => {
                  this.confirmDropFavorite(place)
                },
                onAgain: () => {
                  this.goAgainPlace(place.id)
                },
              })
            }, (place: OutingPlace) => place.id)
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
        // 对齐安卓：新建/收起按钮置顶，有任一待回应或已约定卡时可见
        if (this.theirInvites.length > 0 || this.myInvites.length > 0 || this.agreedPlans.length > 0) {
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
        if (this.showDraw()) {
          this.placeCard()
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
                // 邀约发出后收起新建面板，回到列表看新发出的卡（对齐安卓 onInvite）
                void this.run(() => this.vm.repository.createOuting(place.id, this.recordMemory, this.meetAtIso()), '已邀请，等 TA 回应', () => {
                  this.composing = false
                  this.drawnId = ''
                })
              }
            })
            Text('换一个')
              .fontColor(this.mood.stone)
              .width('100%')
              .textAlign(TextAlign.Center)
              .onClick(() => { this.pickNext() })
          }
        }
        // 卡片顺序对齐安卓：对方发来的 → 我发出的 → 已约定
        if (this.theirInvites.length > 0 || this.myInvites.length > 0 || this.agreedPlans.length > 0) {
          Column({ space: 12 }) {
            ForEach(this.theirInvites, (pending: OutingInvite) => {
              OutingInviteCard({
                mood: this.mood,
                invite: pending,
                inviterNickname: this.outingPartner()?.nickname ?? 'TA',
                inviterAvatarUrl: this.outingPartner()?.avatarUrl ?? '',
                busy: this.busy,
                onAccept: () => {
                  void this.run(() => this.vm.repository.acceptOuting(pending.id), '要约成功')
                },
                onDecline: () => {
                  void this.run(() => this.vm.repository.declineOuting(pending.id), '已告诉对方，这次先不去')
                },
              })
            }, (pending: OutingInvite) => pending.id)
            ForEach(this.myInvites, (pending: OutingInvite) => {
              OutingInviteCard({
                mood: this.mood,
                invite: pending,
                inviterNickname: this.vm.data.user?.nickname ?? 'TA',
                inviterAvatarUrl: this.vm.data.user?.avatarUrl ?? '',
                busy: this.busy,
                onCancel: () => {
                  void this.run(() => this.vm.repository.cancelOuting(pending.id), '已取消邀请')
                },
              })
            }, (pending: OutingInvite) => pending.id)
            ForEach(this.agreedPlans, (item: PendingOutingMemory) => {
              AgreedPlanCard({
                mood: this.mood,
                name: item.placeName,
                whenText: this.planWhen(item),
                area: item.area,
                address: item.address,
                imageUrl: this.planImage(item),
                note: this.planNote(item),
                meNickname: this.vm.data.user?.nickname ?? '',
                meAvatarUrl: this.vm.data.user?.avatarUrl ?? '',
                partnerNickname: this.outingPartner()?.nickname ?? '',
                partnerAvatarUrl: this.outingPartner()?.avatarUrl ?? '',
                canComplete: item.mediaItemId.length === 0,
                busy: this.busy,
                onComplete: () => {
                  this.confirmCompletePlan(item)
                },
              })
            }, (item: PendingOutingMemory) => item.id)
          }
          .width('100%')
          .margin({ top: 4 })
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
    if (this.memoryLoading) {
      LoadingProgress().width(36).height(36).color(this.mood.soft)
    } else if (!this.memoryReady) {
      Button('重新加载时光').onClick(() => { void this.loadMemory() })
    } else if (this.favoriteOffer) {
      this.favoriteOfferBody()
    } else {
      Column({ space: 18 }) {
        this.memoryHeaderCard()
        if (this.cells.length === 0) {
          this.memoryEmptyCard()
        } else {
          Column({ space: 8 }) {
            Grid() {
              ForEach(this.cells, (cell: MemoryCell) => {
                GridItem() {
                  Stack({ alignContent: Alignment.TopEnd }) {
                    if (cell.url.length > 0) {
                      Image(cell.url)
                        .width('100%')
                        .height('100%')
                        .objectFit(ImageFit.Cover)
                        .borderRadius(16)
                    } else {
                      Column()
                        .width('100%')
                        .height('100%')
                        .borderRadius(16)
                        .backgroundColor(this.mood.blush)
                    }
                    if (cell.isVideo) {
                      Text('▶')
                        .fontSize(14)
                        .fontColor(Colors.white)
                        .padding(6)
                        .borderRadius(14)
                        .backgroundColor('rgba(0,0,0,0.35)')
                        .position({ x: '38%', y: '38%' })
                    }
                    if (this.canRemoveCell(cell)) {
                      Text('×')
                        .fontSize(14)
                        .fontColor(Colors.white)
                        .width(24)
                        .height(24)
                        .textAlign(TextAlign.Center)
                        .borderRadius(12)
                        .backgroundColor('rgba(0,0,0,0.45)')
                        .margin({ top: 6, right: 6 })
                        .onClick(() => this.removeCell(cell.id))
                    }
                    Text(`${this.cellIndex(cell.id)}`)
                      .fontSize(11)
                      .fontColor(Colors.white)
                      .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                      .borderRadius(6)
                      .backgroundColor(this.mood.soft)
                      .position({ x: 6, y: '78%' })
                    if (this.duplicateIds.includes(cell.id)) {
                      Column()
                        .width('100%')
                        .height('100%')
                        .borderRadius(16)
                        .backgroundColor(this.mood.accent)
                        .opacity(this.duplicateFlashOn ? 0.32 : 0)
                        .animation({ duration: 160, curve: Curve.EaseInOut })
                        .hitTestBehavior(HitTestMode.None)
                    }
                  }
                  .width('100%')
                  .aspectRatio(1)
                  .clip(true)
                  .scale(this.isDuplicateFlashing(cell.id) ? { x: 1.03, y: 1.03 } : { x: 1, y: 1 })
                  .animation({ duration: 160, curve: Curve.EaseInOut })
                  .border(this.isDuplicateFlashing(cell.id)
                    ? { width: 2.5, color: this.mood.accent, radius: 16 }
                    : { width: 0, color: '#00000000', radius: 16 })
                }
              }, (cell: MemoryCell) => cell.id)
            }
            .columnsTemplate('1fr 1fr 1fr')
            .columnsGap(8)
            .rowsGap(8)
            .width('100%')
            .editMode(this.cells.length > 1)
            .supportAnimation(true)
            .onItemDragStart((_event: ItemDragInfo, itemIndex: number) => {
              return this.memoryDragPreview(itemIndex)
            })
            .onItemDrop((_event: ItemDragInfo, itemIndex: number, insertIndex: number, isSuccess: boolean) => {
              this.onMemoryDrop(itemIndex, insertIndex, isSuccess)
            })
            if (this.cells.length > 1) {
              Text('长按拖动可调整顺序')
                .fontSize(FontSizes.bodySmall)
                .fontColor(this.mood.stone)
                .width('100%')
            }
            if (this.remaining() > 0) {
              Text(this.picking ? '选择中…' : `继续添加（还可 ${this.remaining()} 项）`)
                .fontSize(FontSizes.bodyMedium)
                .fontColor(this.mood.soft)
                .padding({ top: 4, bottom: 4 })
                .onClick(() => { void this.pickMore() })
            }
          }
          .width('100%')
        }
        SoftTextField({
          mood: this.mood,
          value: $caption,
          label: '这一次想说…',
          placeholder: '想补一句就写在这里',
          maxLength: 200,
          multiline: true,
          areaHeight: 90,
        })
        Column({ space: 6 }) {
          LoverDateField({
            mood: this.mood,
            value: $date,
            label: '记录日期',
            maxDate: DateUtils.formatDate(new Date()),
          })
          Text('优先使用草稿日期，可手动修改')
            .fontSize(FontSizes.bodySmall)
            .fontColor(this.mood.stone)
            .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        SoftPrimaryButton({
          mood: this.mood,
          label: this.busy ? '完成中…' : '完成这次时光',
          isEnabled: !this.memoryBlocked() && this.cells.length > 0,
          onTap: () => { void this.finish() },
        })
        Button('删除这次时光记录')
          .width('100%')
          .height(48)
          .borderRadius(22)
          .backgroundColor(Colors.white)
          .fontColor(Colors.error)
          .border({ width: 1, color: 'rgba(196,92,92,0.5)' })
          .enabled(!this.memoryBlocked())
          .onClick(() => { void this.deleteDraft() })
      }
      .width('100%')
    }
  }

  /** 补记页顶部邀约卡：地点照片背景 + 暖暗渐变遮罩 + 白字（无图回退 blush）。 */
  @Builder
  memoryHeaderCard() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.imageUrl.length > 0) {
        Image(this.imageUrl)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .onComplete(() => { this.memoryPhotoLoaded = true })
          .onError(() => { this.memoryPhotoLoaded = false })
      }
      if (this.imageUrl.length > 0 && this.memoryPhotoLoaded) {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: [['rgba(0,0,0,0.22)', 0], ['rgba(74,42,50,0.55)', 1]],
          })
      }
      Row({ space: 14 }) {
        Stack({ alignContent: Alignment.Center }) {
          Image($r('app.media.ic_place'))
            .width(24)
            .height(24)
            .fillColor(this.onMemoryPhoto() ? Colors.white : this.mood.soft)
        }
        .width(52)
        .height(52)
        .borderRadius(26)
        .backgroundColor(this.onMemoryPhoto() ? 'rgba(255,255,255,0.22)' : 'rgba(255,255,255,0.7)')
        Column({ space: 2 }) {
          Text('去哪玩 · 待完成邀约')
            .fontSize(FontSizes.labelSmall)
            .fontColor(this.onMemoryPhoto() ? 'rgba(255,255,255,0.78)' : this.mood.soft)
          Text(this.placeName)
            .fontSize(FontSizes.titleMedium)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.onMemoryPhoto() ? Colors.white : this.mood.accent)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.area.length > 0) {
            Text(this.area)
              .fontSize(FontSizes.bodySmall)
              .fontColor(this.onMemoryPhoto() ? 'rgba(255,255,255,0.7)' : this.mood.stone)
          }
          if (this.address.length > 0) {
            Text(this.address)
              .fontSize(FontSizes.labelSmall)
              .fontColor(this.onMemoryPhoto() ? 'rgba(255,255,255,0.7)' : this.mood.stone)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding(20)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .borderRadius(28)
    .clip(true)
    .backgroundColor(this.imageUrl.length > 0 ? Colors.white : 'rgba(255,233,230,0.65)')
  }

  private onMemoryPhoto(): boolean {
    return this.imageUrl.length > 0 && this.memoryPhotoLoaded
  }

  /** 无素材时的空态添加卡。 */
  @Builder
  memoryEmptyCard() {
    Column({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        Text('＋')
          .fontSize(28)
          .fontColor(this.mood.soft)
      }
      .width(56)
      .height(56)
      .borderRadius(28)
      .backgroundColor(this.mood.blush)
      Text('添加照片或视频')
        .fontSize(FontSizes.bodyLarge)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.mood.accent)
      Text('最多 20 项，支持混选')
        .fontSize(FontSizes.bodySmall)
        .fontColor(this.mood.stone)
    }
    .width('100%')
    .height(180)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.mood.softSurface)
    .borderRadius(28)
    .border({ width: 1, color: this.mood.softOutline })
    .onClick(() => { void this.pickMore() })
  }

  @Builder
  placeCard() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.shownImage(this.drawnId).length > 0) {
        Image(this.shownImage(this.drawnId))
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
        if (this.drawnId.length === 0) {
          Text('今天去哪儿')
            .fontSize(FontSizes.headlineMedium)
            .fontColor(Color.White)
        } else {
          if (this.shownField(this.drawnId, 0).length > 0) {
            Text(this.shownField(this.drawnId, 0))
              .fontSize(FontSizes.labelSmall)
              .fontColor('rgba(255,255,255,0.78)')
              .margin({ bottom: 8 })
          }
          Text(this.shownField(this.drawnId, 1))
            .fontSize(FontSizes.headlineMedium)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
          Text(this.shownField(this.drawnId, 2))
            .fontSize(FontSizes.bodyLarge)
            .fontColor('rgba(255,255,255,0.92)')
            .textAlign(TextAlign.Center)
            .margin({ top: 8 })
          Text(this.shownField(this.drawnId, 3))
            .fontSize(FontSizes.labelSmall)
            .fontColor('rgba(255,255,255,0.78)')
            .margin({ top: 8 })
          if (this.shownField(this.drawnId, 4).length > 0) {
            Text(this.shownField(this.drawnId, 4))
              .fontSize(FontSizes.labelSmall)
              .fontColor('rgba(255,255,255,0.72)')
              .textAlign(TextAlign.Center)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 6 })
          }
          if (this.shownField(this.drawnId, 5).length > 0) {
            Text(this.shownField(this.drawnId, 5))
              .fontSize(FontSizes.labelSmall)
              .fontColor('rgba(255,255,255,0.86)')
              .margin({ top: 6 })
          }
        }
      }
      .width('100%')
      .height(280)
      .justifyContent(FlexAlign.Center)
      .padding(28)
      .alignItems(HorizontalAlign.Center)
      if (this.placeNote(this.drawnId).length > 0) {
        PlaceNoteBadge({ note: this.placeNote(this.drawnId) })
      }
    }
    .width('100%')
    .height(280)
    .borderRadius(Radii.large)
    .clip(true)
    .margin({ top: 8 })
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
        const epoch = this.page.epoch
        void this.run(async () => {
          await this.vm.repository.favoriteOutingPlace(this.favoritePlaceId)
          if (this.current()) {
            this.goBack(epoch)
          }
        }, '已收进我们喜欢的地址')
      })
      Text('先不收藏')
        .fontColor(this.mood.stone)
        .width('100%')
        .textAlign(TextAlign.Center)
        .onClick(() => { this.goBack() })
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

  /** 待回应邀约不再阻塞抽签：无卡或展开新建面板时都可抽（对齐安卓）。 */
  private showDraw(): boolean {
    return (this.agreedPlans.length === 0 && this.myInvites.length === 0 && this.theirInvites.length === 0) || this.composing
  }

  /** 邀约数据在仓库里，ArkUI 的 ForEach 只认状态数组，所以每次刷新后抄一份到页面上。 */
  private syncOutingCards(): void {
    this.myInvites = this.myPending()
    this.theirInvites = this.theirPending()
    this.agreedPlans = this.upcomingPlans()
  }

  /** 按角色拆分的待回应邀约（对齐安卓 myPending/theirPending），列表来自 /api/outings/pending。 */
  private myPending(): OutingInvite[] {
    return this.vm.data.pendingOutings.filter((item: OutingInvite) => item.role === 'initiator')
  }

  private theirPending(): OutingInvite[] {
    return this.vm.data.pendingOutings.filter((item: OutingInvite) => item.role === 'recipient')
  }

  private outingPartner(): CoupleMember | null {
    const meId = this.vm.data.user?.id ?? ''
    const members = this.vm.data.couple?.members ?? []
    for (const member of members) {
      if (member.id !== meId) {
        return member
      }
    }
    return null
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

  private backdrop(): Resource {
    return $r('app.media.outing_idle')
  }

  private remaining(): number {
    return Math.max(0, 20 - this.cells.length)
  }

  private cellIndex(id: string): number {
    for (let i = 0; i < this.cells.length; i++) {
      if (this.cells[i].id === id) {
        return i + 1
      }
    }
    return 1
  }

  /** Remote 格需至少保留一张才能删；本地新选格随时可删。对齐安卓 canRemoveAt。 */
  private canRemoveCell(cell: MemoryCell): boolean {
    if (cell.file !== null) {
      return true
    }
    return this.cells.length > 1
  }

  private removeCell(cellId: string): void {
    if (this.memoryBlocked()) {
      return
    }
    let target: MemoryCell | null = null
    for (let i = 0; i < this.cells.length; i++) {
      if (this.cells[i].id === cellId) {
        target = this.cells[i]
        break
      }
    }
    if (target === null || !this.canRemoveCell(target)) {
      return
    }
    const next: MemoryCell[] = []
    for (let i = 0; i < this.cells.length; i++) {
      if (this.cells[i].id !== cellId) {
        next.push(this.cells[i])
      }
    }
    this.cells = next
    if (target.file) {
      void MediaFileAccess.removePicked(target.file)
    }
  }

  private editSteps(): MediaEditStep[] {
    const steps: MediaEditStep[] = []
    for (let i = 0; i < this.cells.length; i++) {
      const cell = this.cells[i]
      const step = new MediaEditStep()
      if (cell.file) {
        step.file = cell.file
      } else {
        step.partId = cell.partId
      }
      steps.push(step)
    }
    return steps
  }

  @Builder
  memoryDragPreview(index: number) {
    Stack() {
      if (index >= 0 && index < this.cells.length && this.cells[index].url.length > 0) {
        Image(this.cells[index].url)
          .width(96)
          .height(96)
          .objectFit(ImageFit.Cover)
      }
    }
    .width(96)
    .height(96)
    .borderRadius(16)
    .clip(true)
    .backgroundColor(this.mood.blush)
  }

  private onMemoryDrop(from: number, insertIndex: number, isSuccess: boolean): void {
    if (this.memoryBlocked() || !isSuccess || insertIndex < 0 || from === insertIndex) {
      return
    }
    this.cells = relocateItem(this.cells, from, insertIndex)
  }

  private localPreview(file: MediaFileInput): string {
    const path = file.previewPath.length > 0 ? file.previewPath : file.cachePath
    if (path.startsWith('file://') || path.startsWith('http') || path.startsWith('data:')) {
      return path
    }
    return path.length > 0 ? `file://${path}` : ''
  }

  private async pickMore(): Promise<void> {
    if (this.picker === null) {
      this.showBanner('媒体选择器未初始化', 'error')
      return
    }
    if (this.memoryBlocked() || this.remaining() <= 0) {
      return
    }
    this.picking = true
    try {
      const picker = this.picker
      const picked = await picker.pickMedia(this.remaining(), true)
      const inputs = MediaPicker.toMediaInputs(picked)
      if (!this.current()) {
        for (const input of inputs) {
          await MediaFileAccess.removePicked(input)
        }
        return
      }
      if (inputs.length > 0) {
        const existing: MediaFileInput[] = []
        for (let i = 0; i < this.cells.length; i++) {
          const file = this.cells[i].file
          if (file !== null) {
            existing.push(file)
          }
        }
        const merged = appendUniqueMedia(existing, inputs, existing.length + this.remaining())
        const next: MemoryCell[] = []
        for (let i = 0; i < this.cells.length; i++) {
          next.push(this.cells[i])
        }
        for (let i = existing.length; i < merged.files.length; i++) {
          const file = merged.files[i]
          const cell = new MemoryCell()
          cell.id = file.draftId.length > 0 ? file.draftId : `new_${Date.now()}_${i}`
          cell.file = file
          cell.isVideo = file.isVideo
          cell.url = this.localPreview(file)
          next.push(cell)
        }
        this.cells = next
        if (merged.duplicateIds.length > 0) {
          this.triggerDuplicateFlash(merged.duplicateIds)
        }
        const notice = picker.warning || duplicateMediaNotice(merged.skipped)
        if (notice.length > 0) {
          this.showBanner(notice, 'info')
        }
      }
    } catch (e) {
      this.showBanner(e instanceof Error ? e.message : '选择媒体失败', 'error')
    }
    if (this.current()) {
      this.picking = false
    }
  }

  private async loadFavorites(): Promise<void> {
    try {
      this.favoritePlaces = await this.vm.repository.favoriteOutingPlaces()
      this.favoritesFailed = false
    } catch (_e) {
      this.favoritesFailed = true
    }
    this.favoritesReady = true
  }

  private async finish(): Promise<void> {
    if (this.memoryBlocked()) {
      return
    }
    if (this.cells.length === 0) {
      this.showBanner('先补上一张照片或一段视频', 'info')
      return
    }
    const epoch = this.page.epoch
    await this.run(async () => {
      this.uploadingMemory = true
      try {
        await this.vm.repository.updateMediaOrdered(this.mediaId, this.caption.trim(), this.date, this.editSteps())
      } finally {
        this.uploadingMemory = false
        if (!this.active) {
          this.cleanupMemory()
        }
      }
      if (!this.current()) {
        return
      }
      const done = await this.vm.repository.completeOuting(this.inviteId)
      if (!this.current()) {
        return
      }
      const placeId = done.placeId ?? ''
      if (done.favorited === true || placeId.length === 0) {
        this.goBack(epoch)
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

  /** 只删时光草稿（media_item），邀约保留；外键 on delete set null 自动清 media_item_id。 */
  private async deleteDraft(): Promise<void> {
    if (this.memoryBlocked()) {
      return
    }
    const epoch = this.page.epoch
    const ok = await AppDialog.confirm(
      '删除这次时光记录？',
      '只会删除这条时光草稿，邀约本身会保留，之后可以重新补记。',
      '删除',
      '再想想',
    )
    if (!ok || this.memoryBlocked() || !this.page.current(epoch)) {
      return
    }
    await this.run(async () => {
      await this.vm.deleteMedia(this.mediaId)
      if (!this.current()) {
        return
      }
      await this.vm.repository.refreshOutingState(true)
      if (this.current()) {
        this.goBack(epoch)
      }
    }, '已删除这次时光记录')
  }

  /** 历史卡整卡点击：已完成且有时光→详情；已完成无时光→幂等补记草稿后打开补记页。 */
  private openHistoryItem(item: OutingHistoryItem): void {
    if (!this.isCompleted(item) || this.busy) {
      return
    }
    if (item.mediaItemId.length > 0) {
      AppNav.pushMediaDetail(item.mediaItemId)
      return
    }
    void this.makeupThenOpen(item)
  }

  private async makeupThenOpen(item: OutingHistoryItem): Promise<void> {
    if (this.busy || !this.current()) {
      return
    }
    const epoch = this.page.epoch
    this.busy = true
    this.clearBanner()
    try {
      const memory = await this.vm.repository.makeupOutingMemory(item.id)
      if (!this.current() || !this.page.current(epoch)) {
        return
      }
      const params = new OutingPageParams()
      params.mode = 'memory'
      params.inviteId = item.id
      params.mediaId = memory.mediaItemId
      params.placeName = memory.placeName.length > 0 ? memory.placeName : item.placeName
      params.area = memory.area.length > 0 ? memory.area : item.area
      params.address = memory.address.length > 0 ? memory.address : item.address
      params.mediaDate = memory.mediaDate
      params.caption = memory.caption.length > 0 ? memory.caption : memory.placeName
      params.imageUrl = memory.imageUrl.length > 0 ? memory.imageUrl : item.imageUrl
      this.historyOpen = false
      AppNav.push('pages/OutingPage', params)
    } catch (e) {
      this.showBanner(e instanceof Error ? e.message : '补记打开失败', 'error')
    } finally {
      if (this.current()) {
        this.busy = false
      }
    }
  }

  private confirmCancelHistory(item: OutingHistoryItem): void {
    const detail = item.status === 'pending'
      ? '取消后会通知对方，这条邀约不再等待回应。'
      : '取消后会通知对方，这次邀约的时光草稿也会一并删除。'
    void (async () => {
      const ok = await AppDialog.confirm('取消这次邀约？', detail, '取消邀约', '再想想')
      if (!ok) {
        return
      }
      await this.run(async () => {
        await this.vm.repository.abandonOuting(item.id)
        await this.loadHistory()
      }, '已取消这次邀约')
    })()
  }

  /** 补遗憾：关记录页、展开新建面板并预选该地址，可直接邀请 TA。 */
  private makeUpPlace(placeId: string): void {
    if (placeId.length === 0) {
      return
    }
    this.historyOpen = false
    this.composing = true
    this.drawnId = placeId
    this.clearBanner()
  }

  /** 再去一次：关喜欢页、展开新建面板并预选该地址（对齐安卓 onAgain）。 */
  private goAgainPlace(placeId: string): void {
    if (placeId.length === 0) {
      return
    }
    this.favoritesOpen = false
    this.composing = true
    this.drawnId = placeId
    this.clearBanner()
  }

  /** 喜欢页「取消喜欢」：二次确认后 DELETE 并刷新列表（对齐安卓 dropTarget 对话框）。 */
  private confirmDropFavorite(place: OutingPlace): void {
    void (async () => {
      const ok = await AppDialog.confirm(
        '取消喜欢这个地址？',
        '取消后它会从我们喜欢的地址里移除，不影响已有的邀约记录。',
        '取消喜欢',
        '先留着',
      )
      if (!ok) {
        return
      }
      await this.run(async () => {
        await this.vm.repository.unfavoriteOutingPlace(place.id)
        await this.loadFavorites()
      }, '已移出我们喜欢的地址')
    })()
  }

  /** 记录卡收藏心形：未收藏直接收进；已收藏先弹确认（对齐安卓 onToggleFavorite）。 */
  private toggleHistoryFavorite(item: OutingHistoryItem): void {
    if (this.busy || item.placeId.length === 0) {
      return
    }
    if (this.favoriteIds.indexOf(item.placeId) >= 0) {
      void (async () => {
        const ok = await AppDialog.confirm(
          '取消喜欢这个地址？',
          '取消后它会从我们喜欢的地址里移除，不影响已有的邀约记录。',
          '取消喜欢',
          '先留着',
        )
        if (!ok) {
          return
        }
        await this.run(async () => {
          await this.vm.repository.unfavoriteOutingPlace(item.placeId)
          await this.loadHistory()
        }, '已移出我们喜欢的地址')
      })()
      return
    }
    void this.run(async () => {
      await this.vm.repository.favoriteOutingPlace(item.placeId)
      this.favoriteIds = [...this.favoriteIds, item.placeId]
    }, '已收进我们喜欢的地址')
  }

  /** 已约定卡「完成」：二次确认后标记完成，从待完成收起；对齐安卓 completeTarget 对话框。 */
  private confirmCompletePlan(item: PendingOutingMemory): void {
    void (async () => {
      const ok = await AppDialog.confirm(
        '完成这次约定',
        `「${item.placeName}」标记完成后会从待完成里收起，双方都不再看到这条待办。`,
        '完成',
        '再想想',
      )
      if (!ok) {
        return
      }
      await this.run(async () => {
        await this.vm.repository.completeOuting(item.id)
      }, '这次约定已完成')
    })()
  }
}

/** 右上角注意事项圆标。用顶栏排布，不依赖 Stack.align（父级 alignContent 会把它拉回中间）。 */
@Component
struct PlaceNoteBadge {
  @Prop note: string = ''

  build() {
    Row() {
      Blank()
        .layoutWeight(1)
        .hitTestBehavior(HitTestMode.None)
      Stack({ alignContent: Alignment.Center }) {
        Image($r('app.media.ic_info'))
          .width(18)
          .height(18)
          .fillColor('#B84F66')
      }
      .width(32)
      .height(32)
      .borderRadius(16)
      .backgroundColor('#EBFFFCFB')
      .margin({ top: 14, right: 14 })
      .onClick(() => {
        if (this.note.length > 0) {
          AppDialog.notice('注意事项', this.note)
        }
      })
    }
    .width('100%')
    .hitTestBehavior(HitTestMode.Transparent)
    .zIndex(2)
  }
}

/**
 * 按文字块量出的宽高铺照片和遮罩，避免 height 100% 去跟滚动视口比、把卡片撑满。
 */
@Component
struct MeasuredCover {
  @Prop imageUrl: string = ''
  @Prop cardWidth: number = 0
  @Prop cardHeight: number = 0
  @Prop scrimTop: string = 'rgba(0,0,0,0.22)'
  @Prop scrimBottom: string = 'rgba(74,42,50,0.55)'
  onReady: (loaded: boolean) => void = (_loaded: boolean) => {}

  build() {
    if (this.imageUrl.length > 0 && this.cardWidth > 0 && this.cardHeight > 0) {
      Stack() {
        Image(this.imageUrl)
          .width(this.cardWidth)
          .height(this.cardHeight)
          .objectFit(ImageFit.Cover)
          .onComplete(() => { this.onReady(true) })
          .onError(() => { this.onReady(false) })
        Column()
          .width(this.cardWidth)
          .height(this.cardHeight)
          .linearGradient({
            angle: 180,
            colors: [[this.scrimTop, 0], [this.scrimBottom, 1]],
          })
      }
      .width(this.cardWidth)
      .height(this.cardHeight)
      .hitTestBehavior(HitTestMode.None)
    } else {
      Column()
        .width(0)
        .height(0)
    }
  }
}

/**
 * 「去哪玩」邀约卡（对齐安卓 OutingInviteCard）：
 * recipient+pending 完整卡（可快速接受/拒绝）；initiator+pending 等待变体（可取消）；
 * accepted 成功条（首页短暂停留后收起）。地点图做背景 + 暖暗遮罩，无图回退 blush→peach 渐变软卡。
 */
@Component
export struct OutingInviteCard {
  @Prop mood: MoodPalette = CoupleMood
  @Prop invite: OutingInvite = new OutingInvite()
  @Prop inviterNickname: string = 'TA'
  @Prop inviterAvatarUrl: string = ''
  @Prop busy: boolean = false
  onAccept: () => void = () => {}
  onDecline: () => void = () => {}
  onCancel: () => void = () => {}
  onOpen: () => void = () => {}
  onMeasured: (height: number) => void = (_height: number) => {}
  @State private breath: number = 1
  @State coverW: number = 0
  @State coverH: number = 0

  aboutToAppear(): void {
    // recipient 接受按钮呼吸动画（对齐安卓 breath 1→1.03 / 1.4s）
    if (this.invite.role === 'recipient' && this.invite.status !== 'accepted') {
      animateTo({ duration: 1400, curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate }, () => {
        this.breath = 1.03
      })
    }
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

  private nickname(): string {
    const trimmed = this.inviterNickname.trim()
    return trimmed.length > 0 ? trimmed : 'TA'
  }

  private recipient(): boolean {
    return this.invite.role === 'recipient'
  }

  // divergence: 鸿蒙无 photoLoaded 回调，有图即按白字遮罩渲染 — 原因: Image 不暴露加载结果 — 替代方案: 与 AgreedPlanCard 同策略
  private onPhoto(): boolean {
    return this.invite.place.imageUrl.length > 0
  }

  private cardFill(): Array<[string, number]> {
    if (this.onPhoto()) {
      const clear: Array<[string, number]> = [['#00000000', 0], ['#00000000', 1]]
      return clear
    }
    const blush: Array<[string, number]> = [[this.mood.blush, 0], [this.withAlpha(this.mood.peach, 0.55), 1]]
    return blush
  }

  private rememberCover(area: Area): void {
    const w = area.width as number
    const h = area.height as number
    if (w <= 0 || h <= 0) {
      return
    }
    if (Math.abs(w - this.coverW) < 0.5 && Math.abs(h - this.coverH) < 0.5) {
      return
    }
    this.coverW = w
    this.coverH = h
    this.onMeasured(h)
  }

  private nameColor(): string {
    return this.onPhoto() ? '#FFFFFF' : this.mood.accent
  }

  private nickColor(): string {
    return this.onPhoto() ? 'rgba(255,255,255,0.92)' : this.mood.accent
  }

  private labelColor(): string {
    return this.onPhoto() ? 'rgba(255,255,255,0.7)' : this.mood.stone
  }

  private leadColor(): string {
    return this.onPhoto() ? 'rgba(255,255,255,0.78)' : this.mood.stone
  }

  private metaColor(): string {
    return this.onPhoto() ? 'rgba(255,255,255,0.78)' : this.mood.stone
  }

  private quietColor(): string {
    return this.onPhoto() ? 'rgba(255,255,255,0.85)' : this.mood.stone
  }

  private meetLabel(): string {
    const iso = this.invite.meetAt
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

  private metaText(): string {
    const parts: string[] = []
    if (this.invite.place.area.length > 0) {
      parts.push(this.invite.place.area)
    }
    const meet = this.meetLabel()
    if (meet.length > 0) {
      parts.push(meet)
    }
    if (!this.recipient()) {
      parts.push('等 TA 回应')
    }
    return parts.join(' · ')
  }

  private acceptedText(): string {
    const parts: string[] = []
    const meet = this.meetLabel()
    if (meet.length > 0) {
      parts.push(meet)
    }
    if (this.invite.place.name.length > 0) {
      parts.push(this.invite.place.name)
    }
    return `已约定 · ${parts.join(' ')}`
  }

  build() {
    if (this.invite.status === 'accepted') {
      Row() {
        Text('✓')
          .fontSize(FontSizes.titleMedium)
          .fontColor(this.mood.soft)
        Text(this.acceptedText())
          .fontSize(FontSizes.bodyMedium)
          .fontColor(this.mood.accent)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .margin({ left: 10 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 18, right: 18, top: 14, bottom: 14 })
      .backgroundColor(this.mood.softSurface)
      .borderRadius(28)
      .border({ width: 1, color: this.mood.softOutline })
      .onClick(() => { this.onOpen() })
    } else {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.onPhoto()) {
          MeasuredCover({
            imageUrl: this.invite.place.imageUrl,
            cardWidth: this.coverW,
            cardHeight: this.coverH,
            scrimTop: 'rgba(0,0,0,0.22)',
            scrimBottom: 'rgba(74,42,50,0.55)',
          })
            .position({ x: 0, y: 0 })
        } else {
          Image($r('app.media.lover_logo_full'))
            .width(64)
            .height(64)
            .objectFit(ImageFit.Contain)
            .opacity(0.14)
            .rotate({ angle: 12 })
            .position({ x: '100%', y: 10 })
            .markAnchor({ x: '100%', y: 0 })
            .offset({ x: -10, y: 0 })
            .hitTestBehavior(HitTestMode.None)
        }
        this.inviteBody()
      }
      .width('100%')
      .borderRadius(28)
      .clip(true)
      .onClick(() => { this.onOpen() })
    }
  }

  @Builder
  inviteBody() {
    Column() {
      Row() {
            InviteAvatar({ mood: this.mood, nickname: this.nickname(), avatarUrl: this.inviterAvatarUrl })
            Column() {
              Text(this.nickname())
                .fontSize(FontSizes.bodyMedium)
                .fontColor(this.nickColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.recipient() ? 'OUTING INVITE · 去哪玩邀约' : 'OUTING INVITE · 已邀请')
                .fontSize(FontSizes.labelSmall)
                .fontColor(this.labelColor())
                .letterSpacing(1.2)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: 10 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          Text(this.recipient() ? '我们一起去' : '已邀请 TA 去')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(this.leadColor())
            .margin({ top: 10 })
          Text(this.recipient() ? `${this.invite.place.name} 玩呀` : this.invite.place.name)
            .fontSize(FontSizes.titleLarge)
            .fontColor(this.nameColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Row() {
            Image($r('app.media.ic_place'))
              .width(12)
              .height(12)
              .fillColor(this.metaColor())
            Text(this.metaText())
              .fontSize(FontSizes.bodySmall)
              .fontColor(this.metaColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .margin({ left: 4 })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .margin({ top: 4 })
          if (this.invite.place.address.length > 0) {
            Text(this.invite.place.address)
              .fontSize(FontSizes.labelSmall)
              .fontColor(this.metaColor())
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 4 })
          }
          if (this.recipient()) {
            Row({ space: 12 }) {
              Button() {
                Text('好呀，一起去')
                  .fontColor(Color.White)
                  .fontSize(FontSizes.bodyMedium)
                  .maxLines(1)
              }
              .layoutWeight(1)
              .height(40)
              .backgroundColor(this.mood.soft)
              .borderRadius(20)
              .enabled(!this.busy)
              .scale({ x: this.breath, y: this.breath })
              .onClick(() => { this.onAccept() })
              Text('下次再说')
                .fontSize(FontSizes.bodyMedium)
                .fontColor(this.quietColor())
                .opacity(this.busy ? 0.5 : 1)
                .onClick(() => {
                  if (!this.busy) {
                    this.onDecline()
                  }
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .margin({ top: 14 })
          } else {
            Text('取消邀请')
              .fontSize(FontSizes.bodyMedium)
              .fontColor(this.quietColor())
              .width('100%')
              .textAlign(TextAlign.Center)
              .opacity(this.busy ? 0.5 : 1)
              .margin({ top: 14 })
              .onClick(() => {
                if (!this.busy) {
                  this.onCancel()
                }
              })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ left: 18, right: 18, top: 16, bottom: 14 })
        .linearGradient({
          angle: this.onPhoto() ? 180 : 135,
          colors: this.cardFill(),
        })
        .onAreaChange((_old: Area, neu: Area) => { this.rememberCover(neu) })
  }
}

/** 邀约卡头像：白环 + 圆形头像/首字占位（对齐安卓 InviteAvatar 32dp）。 */
@Component
struct InviteAvatar {
  @Prop mood: MoodPalette = CoupleMood
  @Prop nickname: string = 'TA'
  @Prop avatarUrl: string = ''

  private withAlpha(hex: string, alpha: number): string {
    if (hex.length === 7 && hex.startsWith('#')) {
      const r = Number.parseInt(hex.substring(1, 3), 16)
      const g = Number.parseInt(hex.substring(3, 5), 16)
      const b = Number.parseInt(hex.substring(5, 7), 16)
      return `rgba(${r},${g},${b},${alpha})`
    }
    return hex
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(32)
        .height(32)
        .borderRadius(16)
        .backgroundColor(Colors.white)
      Stack({ alignContent: Alignment.Center }) {
        if (this.avatarUrl.length > 0) {
          Image(this.avatarUrl)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .borderRadius(14)
        } else {
          Text(this.nickname.length > 0 ? this.nickname.substring(0, 1) : 'T')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(Color.White)
        }
      }
      .width(28)
      .height(28)
      .borderRadius(14)
      .backgroundColor(this.withAlpha(this.mood.soft, 0.9))
      .clip(true)
    }
    .width(32)
    .height(32)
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
  @Prop meNickname: string = ''
  @Prop meAvatarUrl: string = ''
  @Prop partnerNickname: string = ''
  @Prop partnerAvatarUrl: string = ''
  @Prop canComplete: boolean = false
  @Prop busy: boolean = false
  onComplete: () => void = () => {}

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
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
        Row() {
          // 双人叠放小头像（白环保证照片上的对比度），与「我们」页双圆像同族（对齐安卓）
          Stack({ alignContent: Alignment.Start }) {
            InviteAvatar({ mood: this.mood, nickname: this.meNickname, avatarUrl: this.meAvatarUrl })
            InviteAvatar({ mood: this.mood, nickname: this.partnerNickname, avatarUrl: this.partnerAvatarUrl })
              .offset({ x: 24 })
          }
          .width(56)
          .height(32)
          Text('约定好了')
            .fontSize(FontSizes.labelSmall)
            .fontColor('rgba(255,255,255,0.82)')
            .margin({ left: 8 })
        }
        .alignItems(VerticalAlign.Center)
        Text(this.name)
          .fontSize(FontSizes.headlineMedium)
          .fontColor(Color.White)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 6 })
        if (this.detail().length > 0 || this.canComplete) {
          Row() {
            Text(this.detail())
              .fontSize(FontSizes.bodyMedium)
              .fontColor('rgba(255,255,255,0.9)')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (this.canComplete) {
              Text('完成')
                .fontSize(FontSizes.bodyMedium)
                .fontColor(Color.White)
                .padding({ left: 14, right: 14, top: 2, bottom: 2 })
                .borderRadius(14)
                .border({ width: 1, color: 'rgba(255,255,255,0.65)' })
                .margin({ left: 8 })
                .opacity(this.busy ? 0.5 : 1)
                .onClick(() => {
                  if (!this.busy) {
                    this.onComplete()
                  }
                })
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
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
      .width('100%')
      .height(232)
      .justifyContent(FlexAlign.End)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 22, right: 22, bottom: 20 })
      if (this.note.trim().length > 0) {
        PlaceNoteBadge({ note: this.note })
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

/**
 * 喜欢页照片卡——对齐安卓 FavoritePlaceCard：照片背景 + 暖暗渐变遮罩 + 白字，
 * 名称跑马灯、“喜欢”胶囊、area/address/city 元信息、取消喜欢 / 再去一次。
 */
@Component
struct FavoritePlaceCard {
  @Prop mood: MoodPalette = CoupleMood
  @Prop place: OutingPlace = new OutingPlace()
  @Prop busy: boolean = false
  onUnlike: () => void = () => {}
  onAgain: () => void = () => {}
  @State photoLoaded: boolean = false
  @State coverW: number = 0
  @State coverH: number = 0

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      MeasuredCover({
        imageUrl: this.place.imageUrl,
        cardWidth: this.coverW,
        cardHeight: this.coverH,
        onReady: (loaded: boolean) => {
          if (this.photoLoaded !== loaded) {
            this.photoLoaded = loaded
          }
        },
      })
        .position({ x: 0, y: 0 })
      Column() {
        Row({ space: 8 }) {
          Text(this.place.name)
            .fontSize(FontSizes.titleLarge)
            .fontColor(this.nameColor())
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.MARQUEE })
          Text('喜欢')
            .fontSize(FontSizes.labelMedium)
            .fontColor(Colors.white)
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor(this.onPhoto() ? 'rgba(255,255,255,0.22)' : this.mood.soft)
            .borderRadius(12)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        if (this.place.area.length > 0) {
          Text(this.place.area)
            .fontSize(FontSizes.bodySmall)
            .fontColor(this.metaColor())
            .margin({ top: 4 })
        }
        if (this.place.address.length > 0) {
          Text(this.place.address)
            .fontSize(FontSizes.labelSmall)
            .fontColor(this.metaColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
        Row() {
          Text(this.place.city)
            .fontSize(FontSizes.labelSmall)
            .fontColor(this.metaColor())
            .layoutWeight(1)
          Text('取消喜欢')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(this.actionColor())
            .padding({ left: 8, right: 8 })
            .onClick(() => {
              if (!this.busy) {
                this.onUnlike()
              }
            })
          Text('再去一次')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(this.onPhoto() ? Colors.white : this.mood.accent)
            .padding({ left: 8, right: 8 })
            .onClick(() => {
              if (!this.busy) {
                this.onAgain()
              }
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 4 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 18, right: 18, top: 16, bottom: 16 })
      .onAreaChange((_old: Area, neu: Area) => { this.rememberCover(neu) })
    }
    .width('100%')
    .backgroundColor(Colors.white)
    .borderRadius(28)
    .clip(true)
  }

  private rememberCover(area: Area): void {
    const w = area.width as number
    const h = area.height as number
    if (w <= 0 || h <= 0) {
      return
    }
    if (Math.abs(w - this.coverW) < 0.5 && Math.abs(h - this.coverH) < 0.5) {
      return
    }
    this.coverW = w
    this.coverH = h
  }

  private onPhoto(): boolean {
    return this.place.imageUrl.length > 0 && this.photoLoaded
  }

  private nameColor(): string {
    return this.onPhoto() ? Colors.white : this.mood.accent
  }

  private actionColor(): string {
    return this.onPhoto() ? 'rgba(255,255,255,0.78)' : this.mood.stone
  }

  private metaColor(): string {
    return this.onPhoto() ? 'rgba(255,255,255,0.7)' : this.mood.stone
  }
}

/**
 * 邀请记录卡——对齐安卓 OutingHistoryCard：
 * 照片背景 + 暖暗渐变遮罩 + 白字，状态胶囊、尾行操作（取消邀约/补遗憾/查看或补记时光/收藏心形）、整卡可点击。
 */
@Component
struct HistoryCard {
  @Prop mood: MoodPalette = CoupleMood
  @Prop item: OutingHistoryItem = new OutingHistoryItem()
  @Prop busy: boolean = false
  onCancel: () => void = () => {}
  onMakeUp: () => void = () => {}
  onOpen: () => void = () => {}
  @Prop favorited: boolean = false
  onToggleFavorite: () => void = () => {}
  @State photoLoaded: boolean = false
  @State coverW: number = 0
  @State coverH: number = 0

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      MeasuredCover({
        imageUrl: this.item.imageUrl,
        cardWidth: this.coverW,
        cardHeight: this.coverH,
        onReady: (loaded: boolean) => {
          if (this.photoLoaded !== loaded) {
            this.photoLoaded = loaded
          }
        },
      })
        .position({ x: 0, y: 0 })
      Column() {
        Row({ space: 8 }) {
          Text(this.item.placeName)
            .fontSize(FontSizes.titleLarge)
            .fontColor(this.nameColor())
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.MARQUEE })
          Text(this.statusLine())
            .fontSize(FontSizes.labelMedium)
            .fontColor(this.chipFg())
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor(this.chipBg())
            .borderRadius(12)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        if (this.item.area.length > 0) {
          Text(this.item.area)
            .fontSize(FontSizes.bodySmall)
            .fontColor(this.metaColor())
            .margin({ top: 4 })
        }
        if (this.item.address.length > 0) {
          Text(this.item.address)
            .fontSize(FontSizes.labelSmall)
            .fontColor(this.metaColor())
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
        if (this.formatMeet(this.item.meetAt).length > 0) {
          Text(`见面 ${this.formatMeet(this.item.meetAt)}`)
            .fontSize(FontSizes.bodyMedium)
            .fontColor(this.meetColor())
            .margin({ top: 8 })
        }
        Row() {
          Text(this.formatMeet(this.item.createdAt).length > 0 ? `发起于 ${this.formatMeet(this.item.createdAt)}` : '')
            .fontSize(FontSizes.labelSmall)
            .fontColor(this.metaColor())
            .layoutWeight(1)
          if (this.canCancel()) {
            Text('取消邀约')
              .fontSize(FontSizes.bodyMedium)
              .fontColor(this.actionColor())
              .padding({ left: 8, right: 8 })
              .onClick(() => {
                if (!this.busy) {
                  this.onCancel()
                }
              })
          }
          if (this.item.status === 'cancelled') {
            Text('我们去把遗憾补上吧')
              .fontSize(FontSizes.bodyMedium)
              .fontColor(this.onPhoto() ? Colors.white : this.mood.accent)
              .padding({ left: 8, right: 8 })
              .onClick(() => {
                if (!this.busy) {
                  this.onMakeUp()
                }
              })
          }
          if (this.isCompleted()) {
            Text(this.item.mediaItemId.length > 0 ? '查看时光 ›' : '补记时光 ›')
              .fontSize(FontSizes.labelSmall)
              .fontColor(this.actionColor())
              .padding({ right: 4 })
          }
          if (this.isCompleted() && this.item.placeId.length > 0) {
            Text(this.favorited ? '♥' : '♡')
              .fontSize(20)
              .fontColor(this.favorited ? (this.onPhoto() ? Colors.white : this.mood.soft) : this.actionColor())
              .width(32)
              .height(32)
              .textAlign(TextAlign.Center)
              .onClick(() => {
                if (!this.busy) {
                  this.onToggleFavorite()
                }
              })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 4 })
        if (this.item.status === 'cancelled' && this.formatMeet(this.item.resolvedAt).length > 0) {
          Text(`取消于 ${this.formatMeet(this.item.resolvedAt)}`)
            .fontSize(FontSizes.labelSmall)
            .fontColor(this.metaColor())
            .margin({ top: 4 })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 18, right: 18, top: 16, bottom: 16 })
      .onAreaChange((_old: Area, neu: Area) => { this.rememberCover(neu) })
    }
    .width('100%')
    .backgroundColor(Colors.white)
    .borderRadius(28)
    .clip(true)
    .onClick(() => {
      if (this.isCompleted() && !this.busy) {
        this.onOpen()
      }
    })
  }

  private rememberCover(area: Area): void {
    const w = area.width as number
    const h = area.height as number
    if (w <= 0 || h <= 0) {
      return
    }
    if (Math.abs(w - this.coverW) < 0.5 && Math.abs(h - this.coverH) < 0.5) {
      return
    }
    this.coverW = w
    this.coverH = h
  }

  private onPhoto(): boolean {
    return this.item.imageUrl.length > 0 && this.photoLoaded
  }

  private isCompleted(): boolean {
    return this.item.status === 'accepted' && this.item.completedAt.length > 0
  }

  private canCancel(): boolean {
    return (this.item.status === 'accepted' && this.item.completedAt.length === 0) ||
      (this.item.status === 'pending' && this.item.role === 'initiator')
  }

  private nameColor(): string {
    return this.onPhoto() ? Colors.white : this.mood.accent
  }

  private actionColor(): string {
    return this.onPhoto() ? 'rgba(255,255,255,0.78)' : this.mood.stone
  }

  private metaColor(): string {
    return this.onPhoto() ? 'rgba(255,255,255,0.7)' : this.mood.stone
  }

  private meetColor(): string {
    return this.onPhoto() ? 'rgba(255,255,255,0.9)' : this.mood.accent
  }

  private chipBg(): string {
    if (this.item.status === 'accepted') {
      return this.mood.soft
    }
    if (this.item.status === 'pending') {
      return this.onPhoto() ? 'rgba(255,255,255,0.22)' : this.mood.blush
    }
    return this.onPhoto() ? 'rgba(0,0,0,0.28)' : '#EDE7E4'
  }

  private chipFg(): string {
    if (this.item.status === 'accepted') {
      return Colors.white
    }
    if (this.item.status === 'pending') {
      return this.onPhoto() ? Colors.white : this.mood.accent
    }
    return this.onPhoto() ? 'rgba(255,255,255,0.85)' : this.mood.stone
  }

  private statusLine(): string {
    if (this.item.status === 'pending') {
      return this.item.role === 'initiator' ? '等对方回应' : '等你回应'
    }
    if (this.item.status === 'accepted') {
      if (this.item.completedAt.length > 0) {
        return '已完成'
      }
      return this.item.role === 'initiator' ? '对方答应了' : '你答应了'
    }
    if (this.item.status === 'declined') {
      return this.item.role === 'initiator' ? '对方下次再说' : '你说了下次再说'
    }
    if (this.item.status === 'cancelled') {
      return '很遗憾，我们这次没有成行'
    }
    return ''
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
}
