/**
 * AppRepository — central data layer wrapping all API calls.
 * Mirror of Android's AppRepository.kt
 */
import { pushService } from '@kit.PushKit'
import { ApiService } from '../network/ApiService'
import { PushBridge } from '../push/PushBridge'
import { AssetUploader } from '../network/AssetUploader'
import { MediaFileAccess } from '../media/MediaFileAccess'
import { TokenStore } from './TokenStore'
import { BackendException, toUserFacing } from '../network/NetworkErrors'
import {
  AppState, User, CoupleSpace, MediaItem, MediaAssetPart, Anniversary, Letter,
  MediaType, AnniversaryType, LetterType,
  SendSmsResponse, AuthResponse, MeResponse, OnboardingResponse,
  PnvsSdkInfoResponse, PnvsLoginRequest, LegalLinks, FeedbackRequest,
  UserLookupResponse, AcceptBindResponse, BootstrapResponse,
  CreateMediaAssetRequest, MediaAssetOrderItem,
  IncomingBindRequest, OutgoingBindRequest,
  PartnerActivityEvent, JsonMap, DailyQuote, SameDayMediaHint,
  MediaUnreadPage, MediaUnreadSummary,
  PendingBindsResponse,
  OutingPlace, OutingPlaceCategory, OutingInvite, OutingHistoryItem, PendingOutingMemory, MediaFileInput, MediaEditStep, HereAddress, OutingCompleteResult,
} from '../model/Models'
import type {
  SendSmsRequest, LoginRequest, OnboardingRequest,
  VerifyCurrentPhoneRequest, SendNewPhoneCodeRequest, ChangePhoneRequest,
  CreateBindRequest, UpdateCoupleLinkRequest, UpdateCoupleSpaceRequest,
  TokenAssetRequest, AssetRequest, SignAssetRequest,
  CreateMediaRequest, UpdateMediaRequest,
  CreateAnniversaryRequest, UpdateAnniversaryRequest,
  CreateLetterRequest, CreateUnbindingRequest,
  PatchMeRequest, MarkActivityReadRequest, MarkMediaReadRequest, CreateOutingRequest,
} from '../model/Models'

export class AppRepository {
  private api: ApiService
  private uploader: AssetUploader
  private tokenStore: TokenStore
  private mediaCursor: string | null = null
  private mediaYearFilter: number | null = null
  private requestedYear: number | null = null
  private pageGeneration: number = 0
  private refreshingMedia: boolean = false
  private letterHistoryFilter: string = 'all'
  private loadingMore: boolean = false
  mediaHasMore: boolean = false
  mediaYears: number[] = []
  mediaUnreadCount: number = 0
  letterUnreadCount: number = 0
  private secondaryReadyListener: (() => void) | null = null

  constructor(api: ApiService, uploader: AssetUploader, tokenStore: TokenStore) {
    this.api = api
    this.uploader = uploader
    this.tokenStore = tokenStore
  }

  get mediaYearFilterState(): number | null {
    return this.mediaYearFilter
  }

  resetSessionLists(): void {
    this.uploader.cancelAll()
    this.pageGeneration++
    this.requestedYear = null
    this.mediaYearFilter = null
    this.mediaCursor = null
    this.refreshingMedia = false
    this.loadingMore = false
    this.mediaHasMore = false
    this.mediaYears = []
    this.mediaUnreadCount = 0
    this.letterUnreadCount = 0
    this.letterHistoryFilter = 'all'
  }

  private checkSession(epoch: number): void {
    if (this.tokenStore.epoch !== epoch) {
      throw new BackendException('SESSION_CHANGED', '登录状态已变更')
    }
  }

  setSecondaryReadyListener(listener: (() => void) | null): void {
    this.secondaryReadyListener = listener
  }

  get state(): AppState {
    return this.tokenStore.state
  }

  // ─── Auth ───────────────────────────────────────────

  async sendSms(phone: string): Promise<SendSmsResponse> {
    return this.call(() => this.api.sendSms({ phone: phone.trim() } as SendSmsRequest))
  }

  async login(phone: string, code: string): Promise<void> {
    const auth = await this.call(() =>
      this.api.login({ phone: phone.trim(), code: code.trim() } as LoginRequest)
    )
    await this.applyAuthSession(auth)
  }

  async fetchPnvsSdkInfo(): Promise<PnvsSdkInfoResponse> {
    return this.call(() => this.api.pnvsSdkInfo('harmony'))
  }

  async legalLinks(): Promise<LegalLinks> {
    return this.call(() => this.api.legalLinks())
  }

  async submitFeedback(name: string, contact: string, message: string): Promise<void> {
    const body: FeedbackRequest = { name: name, contact: contact, message: message, source: 'app' }
    await this.call(() => this.api.submitFeedback(body))
  }

  async loginWithPnvsToken(loginToken: string): Promise<void> {
    const req: PnvsLoginRequest = { loginToken: loginToken }
    const auth = await this.call(() => this.api.pnvsLogin(req))
    await this.applyAuthSession(auth)
  }

  private async applyAuthSession(auth: AuthResponse): Promise<void> {
    this.letterHistoryFilter = 'all'
    await this.tokenStore.saveTokens(auth.accessToken, auth.refreshToken)
    const epoch = this.tokenStore.epoch
    try {
      const me = await this.call(() => this.api.me())
      this.applyMe(me, true)
      if (this.tokenStore.snapshot.profileCompleted) {
        // 登录首屏：只挡「空间」必需数据；时光/纪念/信封后台补齐
        await this.refreshHomeEssentials(false)
        this.warmSecondaryHomeData()
      } else {
        this.tokenStore.update((s) => { s.sessionReady = true; return s })
      }
    } catch (error) {
      if (epoch === this.tokenStore.epoch) await this.tokenStore.clearSession()
      return Promise.reject(error)
    }
  }

  async restoreSession(): Promise<void> {
    if (!this.tokenStore.snapshot.accessToken) return
    const epoch = this.tokenStore.epoch
    this.tokenStore.update((s) => { s.sessionReady = false; return s })
    try {
      const me = await this.call(() => this.api.me())
      this.applyMe(me, false)
      if (this.tokenStore.snapshot.profileCompleted) {
        await this.refreshHomeEssentials(false)
        this.warmSecondaryHomeData()
      } else {
        this.tokenStore.update((s) => { s.sessionReady = true; return s })
      }
    } catch (error) {
      if (epoch === this.tokenStore.epoch) {
        this.tokenStore.update((s) => { s.sessionReady = s.user !== null; return s })
      }
      return Promise.reject(error)
    }
  }

  private applyMe(me: MeResponse, clearContent: boolean): void {
    const user = User.fromJson(me.user)
    this.tokenStore.update((s) => {
      s.user = user
      s.activeSpaceId = me.activeSpaceId
      s.personalSpaceId = me.personalSpaceId
      s.loverSpaceId = me.loverSpaceId
      s.profileCompleted = me.profileCompleted || user.profileCompleted
      s.linked = me.linked
      if (clearContent || !s.profileCompleted) {
        s.couple = null
        s.pendingIncomingBinds = []
        s.pendingOutgoingBind = null
        s.lovingDays = null
        s.dailyQuote = null
        s.media = []
        s.anniversaries = []
        s.letters = []
      }
      return s
    })
  }

  // ─── Onboarding ─────────────────────────────────────

  async completeOnboarding(
    nickname: string, gender: string, birthday: string, spaceName: string,
  ): Promise<void> {
    const result = await this.call(() =>
      this.api.onboarding({
        nickname: nickname.trim(),
        avatarUrl: null,
        gender,
        birthday,
        spaceName: spaceName.trim(),
      } as OnboardingRequest)
    )
    const user = User.fromJson(result.user)
    this.tokenStore.update((s) => {
      s.user = user
      s.personalSpaceId = result.personalSpaceId
      s.activeSpaceId = result.personalSpaceId
      s.profileCompleted = true
      s.sessionReady = true
      s.linked = false
      return s
    })
    try { await this.refreshAll() } catch (_e) { console.warn('建档已完成，首页待刷新') }
  }

  // ─── Couple Binding ─────────────────────────────────

  async requestBind(phone: string): Promise<void> {
    const created = await this.call(() =>
      this.api.createBind({ phone: phone.trim() } as CreateBindRequest)
    )
    const outgoing = new OutgoingBindRequest()
    outgoing.id = created.id
    outgoing.targetUserId = created.targetUserId ?? ''
    outgoing.targetNickname = created.targetNickname ?? ''
    outgoing.targetPhone = created.targetPhone?.trim() || phone.trim()
    outgoing.targetAvatarUrl = created.targetAvatarUrl
    outgoing.status = created.status || 'pending'
    outgoing.expiresAt = created.expiresAt
    outgoing.createdAt = created.createdAt
    this.tokenStore.update((s) => {
      s.pendingOutgoingBind = outgoing
      if (!s.couple) s.couple = new CoupleSpace()
      s.couple!.pendingOutgoingBind = outgoing
      return s
    })
    await this.refreshAll()
  }

  async acceptBind(id: string): Promise<AcceptBindResponse> {
    const result = await this.call(() => this.api.acceptBind(id))
    this.tokenStore.update((s) => {
      s.linked = true
      s.coupleLinkId = result.coupleLinkId
      s.loverSpaceId = result.loverSpaceId
      s.needsTogetherDate = result.needsTogetherDate
      return s
    })
    await this.refreshAll()
    return result
  }

  async rejectBind(id: string): Promise<void> {
    await this.call(() => this.api.rejectBind(id))
    await this.refreshAll()
  }

  async cancelBind(id: string): Promise<void> {
    await this.call(() => this.api.cancelBind(id))
    this.tokenStore.update((s) => {
      s.pendingOutgoingBind = null
      if (s.couple) s.couple.pendingOutgoingBind = null
      return s
    })
    await this.refreshAll()
  }

  async markCoupleThemeRevealShown(linkId: string): Promise<void> {
    if (!linkId) return
    this.tokenStore.update((s) => { s.coupleThemeRevealShownLinkId = linkId; return s })
  }

  async updateTogetherDate(togetherDate: string | null): Promise<void> {
    await this.call(() =>
      this.api.updateCoupleLink({ togetherDate } as UpdateCoupleLinkRequest)
    )
    await this.refreshAll()
  }

  async updateCoupleCard(
    name: string | null,
    togetherDate: string | null,
    coverFile: MediaFileInput | null = null,
    clearCover: boolean = false,
  ): Promise<void> {
    if (name?.trim()) {
      await this.call(() =>
        this.api.updateCoupleLink({
          name: name.trim(),
          togetherDate,
        } as UpdateCoupleLinkRequest)
      )
    } else if (togetherDate !== undefined) {
      await this.call(() =>
        this.api.updateCoupleLink({
          togetherDate,
        } as UpdateCoupleLinkRequest)
      )
    }
    if (clearCover) {
      await this.call(() => this.api.patchMe({ clearCoupleCover: true } as PatchMeRequest))
    } else if (coverFile) {
      const assetId = await this.uploadFile(coverFile, 'cover', this.tokenStore.epoch)
      await this.call(() => this.api.patchMe({ coupleCoverAssetId: assetId } as PatchMeRequest))
    }
    await this.refreshAll()
  }

  async updatePersonalCard(spaceName: string, avatarFile: MediaFileInput | null = null): Promise<void> {
    const trimmed = spaceName.trim()
    if (!trimmed) throw new BackendException('VALIDATION', '请填写空间名称')
    await this.call(() =>
      this.api.updateCoupleSpace({ name: trimmed } as UpdateCoupleSpaceRequest)
    )
    if (avatarFile) {
      await this.applyAvatarUpload(avatarFile, '')
    } else {
      await this.refreshAll()
    }
  }

  /** 仅更新本账号个人头像（绑定 / 未绑定均可） */
  async updateAvatar(avatarFile: MediaFileInput, localPreviewUrl: string = ''): Promise<void> {
    await this.applyAvatarUpload(avatarFile, localPreviewUrl)
  }

  /**
   * 上传头像资产 → PATCH /api/me → 写入本地 user → refresh。
   * localPreviewUrl：鸿蒙 Image 有时不刷新网络图，用本地 file:// 兜底立刻可见。
   */
  private async applyAvatarUpload(avatarFile: MediaFileInput, localPreviewUrl: string): Promise<void> {
    if (avatarFile.isVideo) {
      throw new BackendException('VALIDATION', '头像仅支持图片')
    }
    const previousUrl = this.tokenStore.snapshot.user?.avatarUrl ?? ''
    const assetId = await this.uploadFile(avatarFile, 'avatar', this.tokenStore.epoch)
    // 显式 JsonMap，避免 ArkTS 对 interface 字面量 JSON.stringify 丢字段
    const body: JsonMap = {}
    body.avatarAssetId = assetId
    const patched = await this.call(() => this.api.patchMe(body as PatchMeRequest))
    const userJson: JsonMap | null | undefined = patched.user
    if (!userJson) {
      throw new BackendException('VALIDATION', '头像更新失败：服务端未返回用户信息')
    }
    let user = User.fromJson(userJson)
    user = this.withAvatarDisplayUrl(user, localPreviewUrl, previousUrl)
    this.tokenStore.update((s) => {
      s.user = user
      return s
    })
    await this.refreshAll()
    const after = this.tokenStore.snapshot.user
    if (!after) {
      return
    }
    const afterUrl = after.avatarUrl ?? ''
    // refresh 后若地址没变或为空，回落到本地预览，保证「我们」页立刻可见
    if (afterUrl.length === 0 || afterUrl === previousUrl) {
      if (localPreviewUrl.length > 0) {
        const next = this.cloneUser(after)
        next.avatarUrl = localPreviewUrl
        this.tokenStore.update((s) => {
          s.user = next
          return s
        })
      }
    } else {
      const next = this.withAvatarDisplayUrl(this.cloneUser(after), '', previousUrl)
      this.tokenStore.update((s) => {
        s.user = next
        return s
      })
    }
  }

  private cloneUser(user: User): User {
    const raw: JsonMap = {}
    raw.id = user.id
    raw.phone = user.phone
    raw.nickname = user.nickname
    raw.avatarUrl = user.avatarUrl
    raw.coupleCoverUrl = user.coupleCoverUrl
    raw.gender = user.gender
    raw.birthday = user.birthday
    raw.profileCompleted = user.profileCompleted
    raw.personalSpaceId = user.personalSpaceId
    raw.createdAt = user.createdAt
    return User.fromJson(raw)
  }

  private withAvatarDisplayUrl(user: User, localPreviewUrl: string, previousUrl: string): User {
    const next = this.cloneUser(user)
    let url = next.avatarUrl ?? ''
    if (url.length === 0 || url === previousUrl) {
      if (localPreviewUrl.length > 0) {
        next.avatarUrl = localPreviewUrl
        return next
      }
    }
    if (url.startsWith('http://') || url.startsWith('https://')) {
      const sep = url.includes('?') ? '&' : '?'
      next.avatarUrl = `${url}${sep}_ts=${Date.now()}`
    }
    return next
  }

  async lookupUser(phone: string): Promise<UserLookupResponse> {
    return this.call(() => this.api.lookupUser(phone.trim()))
  }

  // ─── Refresh All ────────────────────────────────────

  /**
   * 完整刷新：先解锁「空间」首屏，再等待时光/纪念/信封补齐（下拉刷新等场景）。
   * 登录/恢复会话请用 refreshHomeEssentials + warmSecondaryHomeData，避免挡在全量签名上。
   */
  async refreshAll(): Promise<void> {
    await this.refreshHomeEssentials(true)
    await this.awaitSecondaryHomeData()
  }

  /**
   * 「空间」首页必需：me（可选）+ bootstrap + coupleSpace。
   * 掠影只用 bootstrap.recentMedia（8 条）并为封面签 thumb，不再拉 media?limit=100。
   */
  async refreshHomeEssentials(fetchMe: boolean = true): Promise<void> {
    const epoch = this.tokenStore.epoch
    const previous = this.tokenStore.snapshot
    let meResult: MeResponse | null = null
    let bootstrapResult: BootstrapResponse | null = null
    let coupleBase: CoupleSpace | null = null
    let pendingResult: PendingBindsResponse | null = null

    if (fetchMe) {
      const results = await Promise.allSettled([
        this.api.me(),
        this.api.bootstrap(),
        this.api.coupleSpace(),
        this.api.pendingBinds(),
      ])
      if (results[0].status === 'fulfilled') {
        meResult = results[0].value as MeResponse
      }
      if (results[1].status === 'fulfilled') {
        bootstrapResult = results[1].value as BootstrapResponse
      }
      if (results[2].status === 'fulfilled') {
        coupleBase = CoupleSpace.fromJson(results[2].value as JsonMap)
      }
      if (results[3].status === 'fulfilled') {
        pendingResult = results[3].value as PendingBindsResponse
      }
    } else {
      const results = await Promise.allSettled([
        this.api.bootstrap(),
        this.api.coupleSpace(),
        this.api.pendingBinds(),
      ])
      if (results[0].status === 'fulfilled') {
        bootstrapResult = results[0].value as BootstrapResponse
      }
      if (results[1].status === 'fulfilled') {
        coupleBase = CoupleSpace.fromJson(results[1].value as JsonMap)
      }
      if (results[2].status === 'fulfilled') {
        pendingResult = results[2].value as PendingBindsResponse
      }
    }

    this.checkSession(epoch)
    if (!meResult && !bootstrapResult && !coupleBase && !pendingResult) {
      throw new BackendException('REFRESH_FAILED', '刷新失败，请检查网络后重试')
    }

    let lovingDays = previous.lovingDays
    let needsTogetherDate = previous.needsTogetherDate
    let dailyQuote = previous.dailyQuote
    let coupleLinkId = previous.coupleLinkId
    let mediaItems: MediaItem[] = previous.media

    if (bootstrapResult) {
      const journey = bootstrapResult.lovingJourney
      lovingDays = (journey.days as number) ?? lovingDays
      needsTogetherDate = (journey.needsTogetherDate as boolean) ?? needsTogetherDate
      if (bootstrapResult.dailyQuote) {
        dailyQuote = DailyQuote.fromJson(bootstrapResult.dailyQuote)
      }
      coupleLinkId = bootstrapResult.coupleLinkId ?? coupleLinkId
      const recent = bootstrapResult.recentMedia ?? []
      if (recent.length > 0 && previous.media.length === 0 && this.mediaYearFilter === null) {
        const raw = recent.map((m) => MediaItem.fromJson(m as JsonMap))
        mediaItems = await this.signMediaCovers(this.sortByDate(raw), previous.media)
      } else if (previous.media.length === 0) {
        mediaItems = []
      }
    }

    this.checkSession(epoch)
    const incoming = pendingResult
      ? pendingResult.incoming
      : (coupleBase ? coupleBase.pendingIncomingBinds : previous.pendingIncomingBinds)
    const outgoing = pendingResult
      ? (pendingResult.outgoing.length > 0 ? pendingResult.outgoing[0] : null)
      : (coupleBase ? coupleBase.pendingOutgoingBind : previous.pendingOutgoingBind)
    let couple = coupleBase ?? (pendingResult ? new CoupleSpace() : previous.couple)
    if (couple) {
      couple.pendingIncomingBinds = incoming
      couple.pendingOutgoingBind = outgoing
    }

    // 服务端任一首页快照确认已绑定才为 true；不能与旧本地值做粘性 OR，
    // 否则解绑后的 false 永远无法落地。
    const linked = meResult?.linked === true ||
      bootstrapResult?.linked === true ||
      coupleBase?.linked === true

    this.tokenStore.update((s) => {
      if (meResult) {
        s.user = User.fromJson(meResult.user)
        s.profileCompleted = meResult.profileCompleted || s.user.profileCompleted
      }
      s.activeSpaceId = meResult?.activeSpaceId ??
        (bootstrapResult?.space.id as string | null | undefined) ??
        couple?.id ??
        s.activeSpaceId
      s.personalSpaceId = meResult?.personalSpaceId ?? couple?.personalSpaceId ?? s.personalSpaceId
      s.loverSpaceId = meResult?.loverSpaceId ?? couple?.loverSpaceId ?? s.loverSpaceId
      s.coupleLinkId = bootstrapResult?.coupleLinkId ?? couple?.coupleLinkId ?? coupleLinkId
      s.linked = linked
      s.couple = couple
      s.pendingIncomingBinds = incoming
      s.pendingOutgoingBind = outgoing
      s.lovingDays = lovingDays
      s.needsTogetherDate = needsTogetherDate
      s.dailyQuote = dailyQuote
      if (s.media.length === 0 && this.mediaYearFilter === null) s.media = mediaItems
      s.sessionReady = true
      return s
    })
    await this.refreshOutingState(linked)
  }

  async refreshOutingState(linked: boolean = this.tokenStore.snapshot.linked): Promise<void> {
    const epoch = this.tokenStore.epoch
    if (!linked) {
      this.tokenStore.update((s) => {
        s.currentOuting = null
        s.pendingOutingMemories = []
        s.pendingOutings = []
        return s
      })
      return
    }
    let current: OutingInvite | null = this.tokenStore.snapshot.currentOuting
    let pending: PendingOutingMemory[] = this.tokenStore.snapshot.pendingOutingMemories
    let pendings: OutingInvite[] = this.tokenStore.snapshot.pendingOutings
    try {
      const response = await this.call(() => this.api.currentOuting())
      current = response.invite ? OutingInvite.fromJson(response.invite) : null
    } catch (_e) {
      current = this.tokenStore.snapshot.currentOuting
    }
    try {
      const response = await this.call(() => this.api.pendingOutingMemories())
      const rows = response.items ?? []
      pending = rows.map((row) => PendingOutingMemory.fromJson(row))
    } catch (_e) {
      pending = this.tokenStore.snapshot.pendingOutingMemories
    }
    try {
      const response = await this.call(() => this.api.pendingOutings())
      const rows = response.items ?? []
      pendings = rows.map((row) => OutingInvite.fromJson(row))
    } catch (_e) {
      pendings = this.tokenStore.snapshot.pendingOutings
    }
    this.checkSession(epoch)
    this.tokenStore.update((s) => {
      s.currentOuting = current
      s.pendingOutingMemories = pending
      s.pendingOutings = pendings
      return s
    })
  }

  async outingCities(): Promise<string[]> {
    const response = await this.call(() => this.api.outingCities())
    return response.cities ?? []
  }

  async outingPlaces(): Promise<OutingPlace[]> {
    const response = await this.call(() => this.api.outingPlaces())
    return (response.places ?? []).map((row) => OutingPlace.fromJson(row))
  }

  async outingPlaceCategories(): Promise<string[]> {
    const response = await this.call(() => this.api.outingPlaceCategories())
    const names: string[] = []
    for (const row of response.items ?? []) {
      const name = OutingPlaceCategory.fromJson(row).name
      if (name.length > 0) {
        names.push(name)
      }
    }
    return names
  }

  async visitedOutingPlaces(): Promise<string[]> {
    return this.call(() => this.api.visitedOutingPlaces())
  }

  async favoriteOutingPlaces(): Promise<OutingPlace[]> {
    const response = await this.call(() => this.api.favoriteOutingPlaces())
    return (response.items ?? []).map((row: JsonMap) => OutingPlace.fromJson(row))
  }

  async favoriteOutingPlace(placeId: string): Promise<void> {
    await this.call(() => this.api.favoriteOutingPlace(placeId))
  }

  async unfavoriteOutingPlace(placeId: string): Promise<void> {
    await this.call(() => this.api.unfavoriteOutingPlace(placeId))
  }

  async outingHistory(): Promise<OutingHistoryItem[]> {
    const response = await this.call(() => this.api.outingHistory())
    return (response.items ?? []).map((row: JsonMap) => OutingHistoryItem.fromJson(row))
  }

  async describeHere(latitude: number, longitude: number): Promise<HereAddress> {
    return await this.call(() => this.api.describeHere(latitude, longitude))
  }

  async createOuting(placeId: string, recordMemory: boolean = true, meetAt: string): Promise<void> {
    const body: CreateOutingRequest = { placeId, recordMemory, meetAt }
    await this.call(() => this.api.createOuting(body))
    await this.refreshOutingState(true)
  }

  async cancelOuting(id: string): Promise<void> {
    await this.call(() => this.api.cancelOuting(id))
    await this.refreshOutingState(true)
  }

  async acceptOuting(id: string): Promise<void> {
    await this.call(() => this.api.acceptOuting(id))
    await this.refreshOutingState(true)
    try { await this.refreshMedia() } catch (_e) { /* list refresh is best-effort */ }
  }

  async declineOuting(id: string): Promise<void> {
    await this.call(() => this.api.declineOuting(id))
    await this.refreshOutingState(true)
  }

  async completeOuting(id: string): Promise<OutingCompleteResult> {
    const done = await this.call(() => this.api.completeOuting(id))
    await this.refreshOutingState(true)
    try { await this.refreshMedia() } catch (_e) { /* gallery refresh is best-effort */ }
    try { await this.refreshHomeEssentials(false) } catch (_e) { /* home refresh is best-effort */ }
    return done
  }

  /** 为已完成邀约创建（或幂等复用）补记草稿，返回补记页所需的完整载荷 */
  async makeupOutingMemory(id: string): Promise<PendingOutingMemory> {
    const row = await this.call(() => this.api.makeupOutingMemory(id))
    return PendingOutingMemory.fromJson(row as JsonMap)
  }

  async abandonOuting(id: string): Promise<void> {
    await this.call(() => this.api.abandonOuting(id))
    await this.refreshOutingState(true)
    try { await this.refreshMedia() } catch (_e) { /* gallery refresh is best-effort */ }
  }

  async loadMedia(id: string): Promise<MediaItem> {
    const raw = await this.call(() => this.api.mediaDetail(id))
    return MediaItem.fromJson(raw as JsonMap)
  }

  async saveOutingMemory(
    mediaId: string,
    caption: string,
    date: string,
    existingPartIds: string[],
    files: MediaFileInput[],
  ): Promise<void> {
    const order: MediaAssetOrderItem[] = []
    const epoch = this.tokenStore.epoch
    for (const partId of existingPartIds) {
      const kept: MediaAssetOrderItem = { partId }
      order.push(kept)
    }
    for (const file of files) {
      const thumbnailAssetId = await this.uploadCover(file, epoch)
      const assetId = await this.uploadFile(file, 'media', epoch)
      const added: MediaAssetOrderItem = {
        type: file.isVideo ? MediaType.VIDEO : MediaType.IMAGE,
        assetId,
        thumbnailAssetId,
      }
      order.push(added)
    }
    this.checkSession(epoch)
    await this.updateMedia(mediaId, caption, date, order.length > 0 ? order : null)
  }

  /**
   * 按最终顺序同步媒体。已有项只传 partId；新文件先上传再写入 assetId。
   * 对齐安卓 AppRepository.updateMedia(assetOrder)。
   */
  async updateMediaOrdered(
    id: string,
    caption: string,
    date: string | null,
    steps: MediaEditStep[],
    onProgress: ((completed: number, total: number, fileFraction: number) => void) | null = null,
  ): Promise<void> {
    const order: MediaAssetOrderItem[] = []
    const epoch = this.tokenStore.epoch
    let total = 0
    for (let i = 0; i < steps.length; i++) {
      if (steps[i].file) {
        total += 1
      }
    }
    let uploaded = 0
    if (total > 0 && onProgress) {
      onProgress(0, total, 0)
    }
    for (let i = 0; i < steps.length; i++) {
      const step = steps[i]
      if (step.file) {
        const file = step.file
        const thumbnailAssetId = await this.uploadCover(file, epoch)
        const assetId = await this.uploadFile(file, 'media', epoch, (fraction: number) => {
          if (onProgress) {
            onProgress(uploaded, Math.max(total, 1), fraction)
          }
        })
        uploaded += 1
        if (onProgress) {
          onProgress(uploaded, Math.max(total, 1), 1)
        }
        const added: MediaAssetOrderItem = {
          type: file.isVideo ? MediaType.VIDEO : MediaType.IMAGE,
          assetId,
          thumbnailAssetId,
        }
        order.push(added)
      } else if (step.partId.length > 0) {
        const kept: MediaAssetOrderItem = { partId: step.partId }
        order.push(kept)
      }
    }
    this.checkSession(epoch)
    await this.updateMedia(id, caption, date, order.length > 0 ? order : null)
  }

  /** 登录后不阻塞进首页：后台补齐时光列表、年份、未读与纪念/信封 */
  private warmSecondaryHomeData(): void {
    this.awaitSecondaryHomeData()
      .then(() => {
        if (this.secondaryReadyListener) {
          this.secondaryReadyListener()
        }
      })
      .catch(() => {
        // best-effort
      })
  }

  private async awaitSecondaryHomeData(): Promise<void> {
    await Promise.allSettled([
      this.refreshMedia(),
      this.refreshMediaYears(),
      this.refreshMediaUnreadSummary(),
      this.refreshLetterUnreadSummary(),
      this.refreshAnniversariesAndLetters(),
    ])
  }

  private async refreshAnniversariesAndLetters(): Promise<void> {
    const epoch = this.tokenStore.epoch
    const results = await Promise.allSettled([
      this.api.anniversaries(),
      this.api.letters(this.letterHistoryFilter),
    ])
    this.checkSession(epoch)
    let anniversariesList: Anniversary[] = this.tokenStore.snapshot.anniversaries
    let lettersList: Letter[] = this.tokenStore.snapshot.letters
    if (results[0].status === 'fulfilled') {
      anniversariesList = results[0].value.items.map((a) => Anniversary.fromJson(a as JsonMap))
    }
    if (results[1].status === 'fulfilled') {
      lettersList = results[1].value.items.map((l) => Letter.fromJson(l as JsonMap))
    }
    this.tokenStore.update((s) => {
      s.anniversaries = anniversariesList
      s.letters = lettersList
      return s
    })
  }

  // ─── Media ──────────────────────────────────────────

  async refreshMedia(year: number | null = this.requestedYear): Promise<void> {
    const generation = ++this.pageGeneration
    this.requestedYear = year
    this.refreshingMedia = true
    this.loadingMore = false
    try {
      const page = await this.call(() => this.api.media(null, 30, year))
      if (generation !== this.pageGeneration) return
      const previous = this.tokenStore.snapshot.media
      const items = page.items.map((m) => MediaItem.fromJson(m as JsonMap))
      const signed = await this.signMediaCovers(this.sortByDate(items), previous)
      if (generation !== this.pageGeneration) return
      this.mediaYearFilter = year
      this.mediaCursor = page.nextCursor ?? null
      this.mediaHasMore = this.mediaCursor !== null
      this.tokenStore.update((s) => { s.media = signed; return s })
    } finally {
      if (generation === this.pageGeneration) {
        this.refreshingMedia = false
        this.requestedYear = this.mediaYearFilter
      }
    }
    if (this.tokenStore.snapshot.linked) {
      await this.refreshOutingState(true)
    }
  }

  async setMediaYearFilter(year: number | null): Promise<void> {
    if (this.requestedYear === year) {
      return
    }
    await this.refreshMedia(year)
  }

  async partnerMediaOnDate(date: string): Promise<SameDayMediaHint[]> {
    if (!this.tokenStore.snapshot.linked) {
      return []
    }
    const raw = await this.call(() => this.api.mediaSameDay(date))
    return SameDayMediaHint.listFrom(raw)
  }

  async refreshMediaYears(): Promise<void> {
    try {
      const res = await this.call(() => this.api.mediaYears())
      this.mediaYears = res.years ?? []
    } catch (_e) {
      this.mediaYears = []
    }
  }

  async refreshMediaUnreadSummary(): Promise<void> {
    if (!this.tokenStore.snapshot.linked) {
      this.mediaUnreadCount = 0
      return
    }
    try {
      const summary = await this.call(() => this.api.mediaUnreadSummary())
      this.mediaUnreadCount = summary.count ?? 0
    } catch (_e) {
      // keep previous count
    }
  }

  async refreshLetterUnreadSummary(): Promise<void> {
    if (!this.tokenStore.snapshot.linked) {
      this.letterUnreadCount = 0
      return
    }
    try {
      const summary = await this.call(() => this.api.letterUnreadSummary())
      this.letterUnreadCount = summary.count ?? 0
    } catch (_e) {
      // keep previous
    }
  }

  async openLetter(id: string): Promise<Letter> {
    const raw = await this.call(() => this.api.openLetter(id))
    const opened = Letter.fromJson(raw as JsonMap)
    this.tokenStore.update((s) => {
      s.letters = s.letters.map((l) => l.id === id ? opened : l)
      return s
    })
    await this.refreshLetterUnreadSummary()
    return opened
  }

  async fetchLetterDetail(id: string): Promise<Letter> {
    const raw = await this.call(() => this.api.letterDetail(id))
    return Letter.fromJson(raw as JsonMap)
  }

  async fetchUnreadMedia(cursor: string | null = null, limit: number = 30): Promise<MediaUnreadPage> {
    const epoch = this.tokenStore.epoch
    const page = await this.call(() => this.api.mediaUnread(cursor, limit))
    const previous = this.tokenStore.snapshot.media
    const rawItems = (page.items ?? []).map((m) => MediaItem.fromJson(m as JsonMap))
    let signed = rawItems
    try {
      signed = await this.signMediaCovers(this.sortByDate(rawItems), previous)
    } catch (_e) {
      signed = rawItems
    }
    this.checkSession(epoch)
    this.mediaUnreadCount = page.count ?? 0
    const result: MediaUnreadPage = {
      items: signed,
      nextCursor: page.nextCursor ?? null,
      count: page.count ?? 0,
    }
    return result
  }

  async markMediaRead(id: string): Promise<void> {
    try {
      const summary: MediaUnreadSummary = await this.call(() => this.api.markMediaRead(id))
      this.mediaUnreadCount = summary.count ?? 0
    } catch (_e) {
      // ignore
    }
  }

  async markAllUnreadMediaRead(): Promise<void> {
    try {
      const req: MarkMediaReadRequest = { all: true }
      const summary: MediaUnreadSummary = await this.call(() => this.api.markMediaReadBatch(req))
      this.mediaUnreadCount = summary.count ?? 0
    } catch (_e) {
      console.warn('时光全部已读未同步')
    }
  }

  async fetchMediaDetail(id: string): Promise<MediaItem> {
    const raw = await this.call(() => this.api.mediaDetail(id))
    return MediaItem.fromJson(raw as JsonMap)
  }

  async loadMoreMedia(): Promise<boolean> {
    const cursor = this.mediaCursor
    if (!cursor) {
      this.mediaHasMore = false
      return false
    }
    if (this.loadingMore || this.refreshingMedia) {
      return false
    }
    const generation = this.pageGeneration
    this.loadingMore = true
    try {
      const page = await this.call(() => this.api.media(cursor, 30, this.mediaYearFilter))
      if (generation !== this.pageGeneration) return false
      if (page.items.length === 0) {
        this.mediaCursor = null
        this.mediaHasMore = false
        return false
      }
      const newItems = page.items.map((m) => MediaItem.fromJson(m as JsonMap))
      const previous = this.tokenStore.snapshot.media
      let signed = newItems
      try {
        signed = await this.signMedia(newItems, previous)
      } catch (_e) {
        signed = newItems
      }
      if (generation !== this.pageGeneration) return false
      this.mediaCursor = page.nextCursor === cursor ? null : (page.nextCursor ?? null)
      this.mediaHasMore = this.mediaCursor !== null
      const merged = [...this.tokenStore.snapshot.media]
      const seen = new Set<string>(merged.map((item: MediaItem) => item.id))
      for (const item of signed) {
        if (seen.has(item.id)) continue
        seen.add(item.id)
        merged.push(item)
      }
      this.tokenStore.update((s) => { s.media = this.sortByDate(merged); return s })
      return true
    } finally {
      if (generation === this.pageGeneration) this.loadingMore = false
    }
  }

  /**
   * 列表缩略图签名。
   * 时光页 Featured strip 最多展示 5 张，Duo/Strip 需要 2–3 张；
   * 只签封面会导致后续格空白。详情原图仍走 ensureMediaOriginals。
   * 条目间并行签名，避免登录时串行 /sign。
   */
  private async signMedia(items: MediaItem[], previous: MediaItem[] = []): Promise<MediaItem[]> {
    return this.signMediaCovers(items, previous)
  }

  /** Timeline Featured 最多 5 格；超出部分详情再签。 */
  private static readonly LIST_SIGNED_ASSET_LIMIT: number = 5

  private async signMediaCovers(items: MediaItem[], previous: MediaItem[] = []): Promise<MediaItem[]> {
    const prevById = new Map<string, MediaItem>()
    for (const p of previous) {
      prevById.set(p.id, p)
    }
    const tasks: Promise<MediaItem>[] = items.map(async (item: MediaItem) => {
      const prev = prevById.get(item.id)
      if (prev && this.canReuseSignedThumbs(item, prev)) {
        return this.mergeSignedThumbs(item, prev)
      }
      return await this.signAssetsForList(item)
    })
    return await Promise.all(tasks)
  }

  private async signAssetsForList(item: MediaItem): Promise<MediaItem> {
    if (!item.assets || item.assets.length === 0) {
      return item
    }
    const toSign = MediaItem.sortedAssets(item).slice(0, AppRepository.LIST_SIGNED_ASSET_LIMIT)
    const signedParts = await Promise.all(toSign.map((part) => this.signAssetForList(part)))
    const byPartId = new Map<string, MediaAssetPart>()
    const byAssetId = new Map<string, MediaAssetPart>()
    for (const signed of signedParts) {
      if (signed.id) {
        byPartId.set(signed.id, signed)
      }
      byAssetId.set(signed.assetId, signed)
    }
    const assets: MediaAssetPart[] = []
    for (const part of item.assets) {
      assets.push(byPartId.get(part.id) ?? byAssetId.get(part.assetId) ?? part)
    }
    return this.cloneMediaItem(item, assets)
  }

  private mediaAssetFingerprint(assets: MediaAssetPart[]): string {
    const parts: string[] = []
    const sorted = [...assets].sort((a, b) => a.sortOrder - b.sortOrder)
    for (const part of sorted) {
      parts.push(`${part.id}:${part.assetId}:${part.type}:${part.sortOrder}`)
    }
    return parts.join('|')
  }

  private listVisibleAssets(assets: MediaAssetPart[]): MediaAssetPart[] {
    return [...assets]
      .sort((a, b) => a.sortOrder - b.sortOrder)
      .slice(0, AppRepository.LIST_SIGNED_ASSET_LIMIT)
  }

  private canReuseSignedThumbs(item: MediaItem, prev: MediaItem): boolean {
    if (this.mediaAssetFingerprint(item.assets) !== this.mediaAssetFingerprint(prev.assets)) {
      return false
    }
    const prevByPartId = new Map<string, MediaAssetPart>()
    const prevByAssetId = new Map<string, MediaAssetPart>()
    for (const a of prev.assets) {
      if (a.id) prevByPartId.set(a.id, a)
      prevByAssetId.set(a.assetId, a)
    }
    const visible = this.listVisibleAssets(item.assets)
    if (visible.length === 0) {
      return false
    }
    for (const part of visible) {
      const cached = prevByPartId.get(part.id) ?? prevByAssetId.get(part.assetId)
      if (!cached) {
        return false
      }
      if (!this.isReusableSignedUrl(cached.thumbnailUrl) && !this.isReusableSignedUrl(cached.url)) {
        return false
      }
    }
    return true
  }

  private mergeSignedThumbs(item: MediaItem, prev: MediaItem): MediaItem {
    const prevByPartId = new Map<string, MediaAssetPart>()
    const prevByAssetId = new Map<string, MediaAssetPart>()
    for (const a of prev.assets) {
      if (a.id) prevByPartId.set(a.id, a)
      prevByAssetId.set(a.assetId, a)
    }
    const merged: MediaAssetPart[] = []
    for (const part of item.assets) {
      const cached = prevByPartId.get(part.id) ?? prevByAssetId.get(part.assetId)
      const thumb = cached?.thumbnailUrl && this.isReusableSignedUrl(cached.thumbnailUrl)
        ? cached.thumbnailUrl : null
      const original = cached?.url && this.isReusableSignedUrl(cached.url) ? cached.url : ''
      if (thumb || original.length > 0) {
        const copy = this.clonePart(part)
        copy.url = original
        copy.thumbnailUrl = thumb
        merged.push(copy)
      } else {
        merged.push(part)
      }
    }
    return this.cloneMediaItem(item, merged)
  }

  private isReusableSignedUrl(url: string | null | undefined): boolean {
    if (!url || url.length === 0) return false
    if (!url.toLowerCase().startsWith('https://')) return false
    const lower = url.toLowerCase()
    return lower.indexOf('clouddn.com') < 0 && lower.indexOf('qiniucdn.com') < 0
  }

  private async signAssetForList(part: MediaAssetPart): Promise<MediaAssetPart> {
    let thumbUrl: string | null = null
    try {
      if (part.type === MediaType.VIDEO && part.thumbnailAssetId && part.thumbnailAssetId.length > 0) {
        const res = await this.call(() =>
          this.api.signAsset(part.thumbnailAssetId as string, { variant: 'original' } as SignAssetRequest)
        )
        thumbUrl = res.url
      } else {
        try {
          const res = await this.call(() =>
            this.api.signAsset(part.assetId, { variant: 'thumb' } as SignAssetRequest)
          )
          thumbUrl = res.url
        } catch (_thumbErr) {
          const res = await this.call(() =>
            this.api.signAsset(part.assetId, { variant: 'original' } as SignAssetRequest)
          )
          thumbUrl = res.url
        }
      }
    } catch (_e) {
      thumbUrl = null
    }
    const copy = this.clonePart(part)
    copy.url = ''
    copy.thumbnailUrl = thumbUrl
    return copy
  }

  private clonePart(part: MediaAssetPart): MediaAssetPart {
    const p = new MediaAssetPart()
    p.id = part.id
    p.type = part.type
    p.assetId = part.assetId
    p.thumbnailAssetId = part.thumbnailAssetId
    p.sortOrder = part.sortOrder
    p.url = part.url
    p.thumbnailUrl = part.thumbnailUrl
    return p
  }

  private cloneMediaItem(item: MediaItem, assets: MediaAssetPart[]): MediaItem {
    const m = new MediaItem()
    m.id = item.id
    m.caption = item.caption
    m.mediaDate = item.mediaDate
    m.uploaderId = item.uploaderId
    m.createdAt = item.createdAt
    m.updatedAt = item.updatedAt
    m.origin = item.origin
    m.outingMeetAt = item.outingMeetAt
    m.outingCompletedAt = item.outingCompletedAt
    m.assets = assets
    return m
  }

  async ensureMediaOriginals(item: MediaItem): Promise<MediaItem> {
    const signedAssets = await Promise.all(
      item.assets.map(async (part) => {
        if (part.url) return part
        try {
          const signResult = await this.call(() =>
            this.api.signAsset(part.assetId, { variant: 'original' } as SignAssetRequest)
          )
          const newPart = new MediaAssetPart()
          newPart.id = part.id
          newPart.type = part.type
          newPart.assetId = part.assetId
          newPart.thumbnailAssetId = part.thumbnailAssetId
          newPart.sortOrder = part.sortOrder
          newPart.url = signResult.url
          newPart.thumbnailUrl = part.thumbnailUrl
          return newPart
        } catch (_e) {
          return part
        }
      })
    )
    return this.cloneMediaItem(item, signedAssets)
  }

  async signAssetOriginalUrl(assetId: string): Promise<string> {
    const result = await this.call(() =>
      this.api.signAsset(assetId, { variant: 'original' } as SignAssetRequest)
    )
    return result.url
  }

  async addMediaBatch(
    fileDataList: Array<MediaFileInput>,
    caption: string,
    date: string,
    requestId: string,
    epoch: number,
    onProgress?: (completed: number, total: number, fraction: number, phase: string) => void,
  ): Promise<void> {
    if (fileDataList.length === 0) {
      throw new BackendException('VALIDATION', '请选择至少一张照片或视频')
    }
    const total = fileDataList.length
    this.notifyProgress(onProgress, 0, total, 0, '准备上传')
    const assets: CreateMediaAssetRequest[] = []

    for (let i = 0; i < total; i++) {
      const file = fileDataList[i]
      this.notifyProgress(onProgress, i, total, 0, '读取文件')

      this.checkSession(epoch)
      if (file.isVideo) this.notifyProgress(onProgress, i, total, 0.05, '生成封面')
      const thumbnailAssetId = await this.uploadCover(file, epoch)

      this.notifyProgress(onProgress, i, total, 0.1, '上传媒体')
      const progressCb = onProgress
      const assetId = await this.uploadFile(
        file, 'media', epoch,
        (fraction: number) => {
          this.notifyProgress(progressCb, i, total, 0.1 + fraction * 0.85, '上传媒体')
        },
      )
      this.notifyProgress(onProgress, i + 1, total, 1, '本项已完成')

      const asset: CreateMediaAssetRequest = {
        type: file.isVideo ? MediaType.VIDEO : MediaType.IMAGE,
        assetId: assetId,
        thumbnailAssetId: thumbnailAssetId,
      }
      assets.push(asset)
    }

    this.notifyProgress(onProgress, total, total, 1, '正在保存')
    const req: CreateMediaRequest = {
      caption: caption.trim(),
      mediaDate: date,
      assets: assets,
    }
    this.checkSession(epoch)
    await this.call(() => this.api.createMedia(req, requestId))
  }

  private notifyProgress(
    cb: ((completed: number, total: number, fraction: number, phase: string) => void) | undefined,
    completed: number,
    total: number,
    fraction: number,
    phase: string,
  ): void {
    if (cb !== undefined) {
      cb(completed, total, fraction, phase)
    }
  }

  async updateMedia(
    id: string, caption: string, date: string | null,
    assetOrder: MediaAssetOrderItem[] | null = null,
  ): Promise<void> {
    const request: UpdateMediaRequest = { caption: caption.trim() }
    if (date !== null) request.mediaDate = date
    if (assetOrder !== null) request.assetOrder = assetOrder
    const result = await this.call(() => this.api.updateMedia(id, request))
    const updated = MediaItem.fromJson(result as JsonMap)
    this.tokenStore.update((s) => {
      s.media = s.media.map((item) => item.id === id ? updated : item)
      return s
    })
    try { await this.refreshMedia() } catch (_e) { console.warn('时光已更新，列表待刷新') }
  }

  async deleteMedia(id: string): Promise<void> {
    await this.call(() => this.api.deleteMedia(id))
    // Drop local cache immediately even if list refresh fails
    this.tokenStore.update((s) => {
      const next = s.clone()
      next.media = s.media.filter((m) => m.id !== id)
      return next
    })
    try {
      await this.refreshMedia()
    } catch (_e) {
      // delete already succeeded
    }
  }

  // ─── Anniversaries ──────────────────────────────────

  async addAnniversary(title: string, date: string, type: AnniversaryType): Promise<void> {
    await this.call(() => this.api.createAnniversary({
      title: title.trim(), date, type, coverAssetId: null,
    } as CreateAnniversaryRequest))
    await this.refreshAll()
  }

  async updateAnniversary(id: string, title: string, date: string, type: AnniversaryType): Promise<void> {
    await this.call(() => this.api.updateAnniversary(id, {
      title: title.trim(), date, type,
    } as UpdateAnniversaryRequest))
    await this.refreshAll()
  }

  async deleteAnniversary(id: string): Promise<void> {
    await this.call(() => this.api.deleteAnniversary(id))
    await this.refreshAll()
  }

  // ─── Letters ────────────────────────────────────────

  async refreshLetters(filter: string): Promise<void> {
    const page = await this.call(() => this.api.letters(filter))
    const letters = page.items.map((item) => Letter.fromJson(item as JsonMap))
    this.letterHistoryFilter = filter
    this.tokenStore.update((state) => {
      state.letters = letters
      return state
    })
  }

  async addLetter(
    title: string, content: string, type: LetterType,
    unlockDate: string | null, unlockOnPartnerBind: boolean = false,
  ): Promise<void> {
    let unlockAt: string | null = null
    if (type === LetterType.CAPSULE && !unlockOnPartnerBind && unlockDate) {
      unlockAt = this.localMidnightWithOffset(unlockDate)
    }
    await this.call(() => this.api.createLetter({
      title: title.trim(), content: content.trim(), type, unlockAt, unlockOnPartnerBind,
    } as CreateLetterRequest))
    await this.refreshAll()
  }

  async deleteLetter(id: string): Promise<void> {
    await this.call(() => this.api.deleteLetter(id))
    await this.refreshAll()
  }

  // ─── Unbinding ──────────────────────────────────────

  async requestUnbinding(reason: string | null): Promise<void> {
    const req: CreateUnbindingRequest = {}
    if (reason?.trim()) req.reason = reason.trim()
    await this.call(() => this.api.requestUnbinding(req))
    await this.refreshAll()
  }

  async confirmUnbinding(id: string): Promise<void> {
    await this.call(() => this.api.confirmUnbinding(id))
    await this.refreshAll()
  }

  async cancelUnbinding(id: string): Promise<void> {
    await this.call(() => this.api.cancelUnbinding(id))
    await this.refreshAll()
  }

  async syncPushDevice(): Promise<void> {
    if (!this.tokenStore.snapshot.accessToken) return
    const epoch = this.tokenStore.epoch
    let registrationId = PushBridge.registrationId
    if (registrationId.length === 0) {
      try {
        registrationId = await pushService.getToken()
      } catch (_e) {
        registrationId = ''
      }
    }
    if (epoch !== this.tokenStore.epoch || !registrationId) return
    PushBridge.registrationId = registrationId
    try {
      await this.api.registerPushDevice({ registrationId, platform: 'harmony', vendor: 'harmony' })
    } catch (_e) { /* 推送登记失败不影响使用 */ }
  }

  async logout(): Promise<void> {
    const epoch = this.tokenStore.epoch
    const registrationId = PushBridge.registrationId
    if (registrationId.length > 0) {
      try {
        await this.api.unregisterPushDevice({ registrationId })
      } catch (_e) { /* ignore */ }
    }
    if (epoch !== this.tokenStore.epoch) return
    PushBridge.registrationId = ''
    try { await this.api.logout() } catch (_e) { /* ignore */ }
    if (epoch === this.tokenStore.epoch) await this.tokenStore.clearSession()
  }

  async sendCurrentPhoneCode(): Promise<SendSmsResponse> {
    return this.call(() => this.api.sendCurrentPhoneCode())
  }

  async verifyCurrentPhone(code: string): Promise<string> {
    const response = await this.call(() => this.api.verifyCurrentPhone({ code: code.trim() } as VerifyCurrentPhoneRequest))
    return response.proof
  }

  async sendPhoneCode(phone: string, proof: string): Promise<SendSmsResponse> {
    return this.call(() => this.api.sendPhoneCode({
      phone: phone.trim(),
      proof,
    } as SendNewPhoneCodeRequest))
  }

  async changePhone(phone: string, code: string, proof: string): Promise<void> {
    const patched = await this.call(() => this.api.changePhone({
      phone: phone.trim(),
      code: code.trim(),
      proof,
    } as ChangePhoneRequest))
    const userJson: JsonMap | null | undefined = patched.user
    if (!userJson) {
      throw new BackendException('VALIDATION', '更换失败：服务端未返回用户信息')
    }
    const user = User.fromJson(userJson)
    this.tokenStore.update((s) => {
      s.user = user
      return s
    })
    await this.refreshAll()
  }

  async deleteAccount(): Promise<void> {
    const epoch = this.tokenStore.epoch
    await this.api.deleteAccount()
    if (epoch === this.tokenStore.epoch) await this.tokenStore.clearSession()
  }

  // ─── Activity ───────────────────────────────────────

  async fetchUnreadPartnerActivity(): Promise<PartnerActivityEvent[]> {
    if (!this.tokenStore.snapshot.linked) return []
    try {
      const page = await this.api.partnerActivity(true, 20)
      return page.items
    } catch (_e) {
      return []
    }
  }

  async markPartnerActivityRead(ids: string[] | null = null, all: boolean = false): Promise<void> {
    if (!ids?.length && !all) return
    try {
      const req: MarkActivityReadRequest = {}
      if (all) req.all = true
      else if (ids) req.ids = ids
      await this.api.markActivityRead(req)
    } catch (_e) { console.warn('伴侣动态已读未同步') }
  }

  // ─── Private Helpers ────────────────────────────────

  private async uploadFile(
    file: MediaFileInput, purpose: string, epoch: number,
    onBytes?: (fraction: number) => void,
  ): Promise<string> {
    this.checkSession(epoch)
    const sizeBytes = await MediaFileAccess.size(file)
    this.checkSession(epoch)
    const fileName = file.fileName
    const mimeType = file.mimeType
    const token = await this.call(() =>
      this.api.assetToken({ fileName, mimeType, sizeBytes, purpose } as TokenAssetRequest)
    )
    this.checkSession(epoch)
    if (file.cachePath.length > 0) {
      await this.uploader.uploadPath(token, fileName, file.cachePath, mimeType, onBytes)
    } else {
      const bytes = await MediaFileAccess.bytes(file)
      this.checkSession(epoch)
      await this.uploader.upload(token, fileName, bytes, mimeType, onBytes)
    }
    this.checkSession(epoch)
    await this.call(() => this.api.completeAsset({ assetId: token.assetId } as AssetRequest))
    this.checkSession(epoch)
    return token.assetId
  }

  private sortByDate(items: MediaItem[]): MediaItem[] {
    return items.sort((a, b) => {
      const dateCmp = b.mediaDate.localeCompare(a.mediaDate)
      if (dateCmp !== 0) return dateCmp
      return b.createdAt.localeCompare(a.createdAt)
    })
  }

  private localMidnightWithOffset(date: string): string {
    const d = new Date(`${date}T00:00:00`)
    const offsetMin = -d.getTimezoneOffset()
    const sign = offsetMin >= 0 ? '+' : '-'
    const abs = Math.abs(offsetMin)
    const oh = String(Math.floor(abs / 60)).padStart(2, '0')
    const om = String(abs % 60).padStart(2, '0')
    const y = d.getFullYear()
    const m = String(d.getMonth() + 1).padStart(2, '0')
    const day = String(d.getDate()).padStart(2, '0')
    return `${y}-${m}-${day}T00:00:00${sign}${oh}:${om}`
  }

  /** 后端要求视频必须有封面。先恢复/提取并上传，失败时不要继续传视频本体。 */
  private async uploadCover(file: MediaFileInput, epoch: number): Promise<string | null> {
    this.checkSession(epoch)
    if (!file.isVideo) return null
    await MediaFileAccess.ensureCover(file)
    if (!file.thumbData || !file.thumbData.byteLength) {
      throw new BackendException('VIDEO_COVER_FAILED', '视频封面生成失败，请重新选择视频')
    }
    const cover = new MediaFileInput()
    cover.fileName = file.thumbFileName
    cover.mimeType = 'image/jpeg'
    cover.data = file.thumbData
    try {
      return await this.uploadFile(cover, 'media', epoch)
    } finally {
      if (file.cachePath.length > 0) file.thumbData = null
    }
  }

  private async call<T>(block: () => Promise<T>): Promise<T> {
    const epoch = this.tokenStore.epoch
    try {
      const result = await block()
      this.checkSession(epoch)
      return result
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error))
      const facing = toUserFacing(err)
      return Promise.reject(facing)
    }
  }
}
