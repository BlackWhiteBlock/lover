/**
 * AppViewModel — global state management singleton.
 */
import { AppRepository } from './AppRepository'
import { ApiService } from '../network/ApiService'
import { AssetUploader } from '../network/AssetUploader'
import { HttpClient } from '../network/HttpClient'
import { TokenStore } from './TokenStore'
import { isUnauthorized } from '../network/NetworkErrors'
import { MediaPicker, PickedMediaFile } from '../media/MediaPicker'
import { TimelineDraftStore } from '../media/TimelineDraftStore'
import { MediaFileAccess } from '../media/MediaFileAccess'
import { appendUniqueMedia } from '../media/MediaDigest'
import {
  AppState, AnniversaryType, Letter, LetterType, MediaItem, MediaFileInput, PartnerActivityEvent, SameDayMediaHint,
  UserLookupResponse, MediaAssetOrderItem, MediaEditStep, MediaUnreadPage,
} from '../model/Models'
import { common } from '@kit.AbilityKit'
import { DateUtils } from '../util/DateUtils'

/** Matches Android MainTab / MainPage capsule nav (5 tabs). */
export enum MainTab {
  HOME = 0,
  TIMELINE = 1,
  ANNIVERSARY = 2,
  LETTERS = 3,
  PROFILE = 4,
}

export class PendingMediaUpload {
  id: string = ''
  caption: string = ''
  mediaDate: string = ''
  /** Local preview path/uri for timeline uploading card (first asset). */
  previewUri: string = ''
  assetCount: number = 0
  completed: number = 0
  total: number = 0
  fileFraction: number = 0
  phase: string = '正在存下'
  failed: boolean = false
  errorText: string = ''

  get progress(): number {
    if (this.total <= 0) {
      return 0
    }
    return Math.min(1, Math.max(0, (this.completed + Math.min(this.fileFraction, 1)) / this.total))
  }
}

/** 编辑时光保存中的详情预览。成功前详情页展示这份本地结果。 */
export class PendingMediaEdit {
  mediaId: string = ''
  epoch: number = 0
  preview: MediaItem = new MediaItem()
  caption: string = ''
  date: string | null = null
  steps: MediaEditStep[] = []
  canEditAssets: boolean = true
  files: MediaFileInput[] = []
  completed: number = 0
  total: number = 1
  fileFraction: number = 0
  failed: boolean = false
  errorText: string = ''

  get progress(): number {
    if (this.total <= 0) {
      return 0
    }
    return Math.min(1, Math.max(0, (this.completed + Math.min(this.fileFraction, 1)) / this.total))
  }
}

class HeldTimelineUpload {
  id: string = ''
  ownerId: string = ''
  requestId: string = ''
  epoch: number = 0
  files: MediaFileInput[] = []
  caption: string = ''
  date: string = ''
}

@Observed
export class AppViewModel {
  private static instance: AppViewModel | null = null

  repository: AppRepository
  private tokenStore: TokenStore
  private appContext: common.ApplicationContext
  private context: common.UIAbilityContext | null = null
  private mediaPicker: MediaPicker | null = null

  selectedTab: MainTab = MainTab.HOME
  restoreComplete: boolean = false
  promptTogetherDate: boolean = false
  pendingMediaUploads: PendingMediaUpload[] = []
  pendingMediaEdit: PendingMediaEdit | null = null
  mediaEditSaved: MediaItem | null = null
  private mediaEditRunning: boolean = false
  private heldUploads: HeldTimelineUpload[] = []
  private runningUploads: string[] = []
  letterHistoryFilter: string = 'all'
  errorMessage: string | null = null
  successMessage: string | null = null
  /** Partner activity / info notices (not errors). */
  noticeMessage: string | null = null
  coupleRevealEvent: string | null = null
  /** Bumped after data mutations so UI can @Watch and refresh. */
  uiEpoch: number = 0
  /** 上传进度单独计数，避免每次进度都刷新整页时光。 */
  uploadEpoch: number = 0
  /** Files waiting for MediaComposePage. */
  pendingComposeFiles: MediaFileInput[] = []
  composePickSkipped: number = 0
  /** Unread sheet / cross-list open: detail page may not be in current media cache. */
  pendingOpenMedia: MediaItem | null = null
  /** Auto-clear top notices (已保存 / 已删除 / errors). Matches Android LoverNotice 3.6s. */
  private noticeClearTimer: number = -1
  private static readonly NOTICE_DISMISS_MS: number = 3600
  /** null = 还没见过本次登录的绑定状态；false→true 才播揭幕。 */
  private previousLinked: boolean | null = null
  /** 冷启动要等会话恢复后才采样。恢复前 linked 默认是 false，不能当成「刚刚解绑」。 */
  private revealBaselineReady: boolean = false
  private bindPollTimer: number = -1
  private bindPollInFlight: boolean = false
  private foreground: boolean = false
  private loggingIn: boolean = false
  private leaving: boolean = false
  private composeGeneration: number = 0
  private static readonly BIND_POLL_MS: number = 4000

  private constructor(
    repository: AppRepository,
    tokenStore: TokenStore,
    appContext: common.ApplicationContext,
  ) {
    this.repository = repository
    this.tokenStore = tokenStore
    this.appContext = appContext
    tokenStore.onSessionChanged = () => this.resetSession()
  }

  setForeground(visible: boolean): void {
    this.foreground = visible
    this.syncBindPoll()
  }

  detach(context: common.UIAbilityContext): void {
    if (this.context !== context) return
    this.setForeground(false)
    this.context = null
    this.mediaPicker = null
    this.composeGeneration++
  }

  private resetSession(): void {
    this.repository.resetSessionLists()
    for (const job of this.heldUploads) {
      TimelineDraftStore.markIdle(this.appContext, job.ownerId, job.id)
    }
    this.heldUploads = []
    this.runningUploads = []
    this.pendingMediaUploads = []
    this.clearMediaEdit(true)
    this.mediaEditSaved = null
    this.pendingOpenMedia = null
    this.clearComposePending()
    this.promptTogetherDate = false
    this.selectedTab = MainTab.HOME
    this.coupleRevealEvent = null
    this.revealBaselineReady = false
    this.previousLinked = null
    this.uploadEpoch++
    this.uiEpoch++
    this.syncBindPoll()
  }

  /** Show banner then auto-dismiss after 3.6 seconds. */
  private armNoticeAutoDismiss(): void {
    if (this.noticeClearTimer >= 0) {
      clearTimeout(this.noticeClearTimer)
      this.noticeClearTimer = -1
    }
    const hasSuccess = this.successMessage !== null && this.successMessage.length > 0
    const hasError = this.errorMessage !== null && this.errorMessage.length > 0
    const hasNotice = this.noticeMessage !== null && this.noticeMessage.length > 0
    if (!hasSuccess && !hasError && !hasNotice) {
      return
    }
    this.noticeClearTimer = setTimeout(() => {
      this.noticeClearTimer = -1
      this.errorMessage = null
      this.successMessage = null
      this.noticeMessage = null
      this.bumpUi()
    }, AppViewModel.NOTICE_DISMISS_MS)
  }

  static init(context: common.UIAbilityContext): AppViewModel {
    if (AppViewModel.instance) {
      AppViewModel.instance.context = context
      AppViewModel.instance.mediaPicker = new MediaPicker(context)
      return AppViewModel.instance
    }

    const tokenStore = new TokenStore()
    tokenStore.init(context)

    const httpClient = new HttpClient(
      () => tokenStore.snapshot.accessToken,
      () => tokenStore.snapshot.refreshToken,
      () => tokenStore.epoch,
    )

    const api = new ApiService(httpClient)
    const uploader = new AssetUploader()
    const repository = new AppRepository(api, uploader, tokenStore)

    httpClient.setRefreshHandlers(
      async (accessToken, refreshToken) => tokenStore.rotateTokens(accessToken, refreshToken),
      async () => tokenStore.clearSession(),
    )

    AppViewModel.instance = new AppViewModel(repository, tokenStore, context.getApplicationContext())
    AppViewModel.instance.context = context
    AppViewModel.instance.mediaPicker = new MediaPicker(context)
    repository.setSecondaryReadyListener(() => {
      AppViewModel.instance?.bumpUi()
    })
    return AppViewModel.instance
  }

  static getInstance(): AppViewModel {
    if (!AppViewModel.instance) throw new Error('AppViewModel not initialized. Call init() first.')
    return AppViewModel.instance
  }

  get data(): AppState {
    return this.tokenStore.state
  }

  bumpUi(): void {
    this.noteCoupleTransition()
    this.syncBindPoll()
    this.uiEpoch = this.uiEpoch + 1
  }

  /**
   * 对齐安卓 MainViewModel：冷启动已经是情侣则静默记下 linkId；
   * 本次会话里从未绑定变为已绑定才发出 coupleRevealEvent。
   * 鸿蒙不把绑定状态落盘，恢复完成前 linked 一直是 false，不能拿来触发揭幕。
   */
  private noteCoupleTransition(): void {
    const state = this.data
    if (!state.accessToken) {
      this.previousLinked = null
      this.revealBaselineReady = false
      this.coupleRevealEvent = null
      this.selectedTab = MainTab.HOME
      return
    }
    if (!this.restoreComplete) {
      return
    }
    const linkId = this.currentLinkId()
    const shown = state.coupleThemeRevealShownLinkId ?? ''
    if (!this.revealBaselineReady) {
      this.revealBaselineReady = true
      this.previousLinked = state.linked
      if (state.linked && linkId.length > 0 && shown !== linkId) {
        this.repository.markCoupleThemeRevealShown(linkId)
      }
      return
    }
    const prev = this.previousLinked
    this.previousLinked = state.linked
    if (prev === false && state.linked && linkId.length > 0 && shown !== linkId) {
      this.coupleRevealEvent = linkId
    }
  }

  private currentLinkId(): string {
    const direct = this.data.coupleLinkId ?? ''
    if (direct.length > 0) {
      return direct
    }
    return this.data.couple?.coupleLinkId ?? ''
  }

  private outgoingBindId(): string {
    const direct = this.data.pendingOutgoingBind?.id ?? ''
    if (direct.length > 0) {
      return direct
    }
    return this.data.couple?.pendingOutgoingBind?.id ?? ''
  }

  /** 发起人有未完成出站请求时，每 4 秒刷新，对方同意后立刻进入揭幕。 */
  private syncBindPoll(): void {
    const shouldPoll = this.shouldPollOutgoingBind()
    if (shouldPoll && this.bindPollTimer < 0) {
      this.bindPollTimer = setInterval(() => {
        this.pollOutgoingBind()
      }, AppViewModel.BIND_POLL_MS)
    } else if (!shouldPoll && this.bindPollTimer >= 0) {
      clearInterval(this.bindPollTimer)
      this.bindPollTimer = -1
    }
  }

  private shouldPollOutgoingBind(): boolean {
    const token = this.data.accessToken ?? ''
    return this.foreground && !this.leaving && token.length > 0 &&
      this.outgoingBindId().length > 0 &&
      !this.data.linked
  }

  private async pollOutgoingBind(): Promise<void> {
    if (this.bindPollInFlight || !this.shouldPollOutgoingBind()) {
      this.syncBindPoll()
      return
    }
    this.bindPollInFlight = true
    try {
      await this.repository.refreshAll()
      await this.refreshMediaUnreadBadge()
      await this.refreshLetterUnreadBadge()
    } catch (_e) {
      // 轮询失败留到下一次；前台刷新仍会兜底
    } finally {
      this.bindPollInFlight = false
      this.bumpUi()
    }
  }

  finishCoupleReveal(linkId: string): void {
    this.coupleRevealEvent = null
    if (linkId.length > 0) {
      this.repository.markCoupleThemeRevealShown(linkId)
    }
    this.bumpUi()
  }

  // ─── Session ────────────────────────────────────────

  get sessionEpoch(): number {
    return this.tokenStore.epoch
  }

  async restoreSession(): Promise<void> {
    if (!this.tokenStore.snapshot.accessToken) {
      this.restoreComplete = true
      this.bumpUi()
      return
    }
    try {
      await this.repository.restoreSession()
      await this.refreshMediaUnreadBadge()
      await this.refreshLetterUnreadBadge()
      this.uploadPushDevice()
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error))
      if (isUnauthorized(err) || !this.tokenStore.snapshot.accessToken) {
        this.clearMessages()
      } else {
        this.errorMessage = err.message ?? '刷新失败，已显示缓存'
        this.armNoticeAutoDismiss()
      }
    }
    this.restoreComplete = true
    this.bumpUi()
  }

  uploadPushDevice(): void {
    void this.repository.syncPushDevice()
  }

  async refreshSessionQuietly(): Promise<void> {
    if (!this.tokenStore.snapshot.accessToken) return
    try {
      await this.repository.refreshAll()
      await this.refreshMediaUnreadBadge()
      await this.refreshLetterUnreadBadge()
      await this.surfacePartnerNotices()
      this.bumpUi()
      await this.repository.syncPushDevice()
    } catch (_e) { /* quiet */ }
  }

  get mediaUnreadCount(): number {
    return this.repository.mediaUnreadCount
  }

  get letterUnreadCount(): number {
    return this.repository.letterUnreadCount
  }

  get mediaHasMore(): boolean {
    return this.repository.mediaHasMore
  }

  get mediaYears(): number[] {
    return this.repository.mediaYears
  }

  get mediaYearFilter(): number | null {
    return this.repository.mediaYearFilterState
  }

  private async refreshMediaUnreadBadge(): Promise<void> {
    try {
      await this.repository.refreshMediaUnreadSummary()
    } catch (_e) { /* ignore */ }
  }

  private async refreshLetterUnreadBadge(): Promise<void> {
    try {
      await this.repository.refreshLetterUnreadSummary()
    } catch (_e) { /* ignore */ }
  }

  async openLetter(id: string): Promise<Letter | null> {
    try {
      const letter = await this.repository.openLetter(id)
      this.bumpUi()
      return letter
    } catch (_e) {
      return null
    }
  }

  async fetchLetterDetail(id: string): Promise<Letter | null> {
    try {
      return await this.repository.fetchLetterDetail(id)
    } catch (_e) {
      return null
    }
  }

  async setMediaYearFilter(year: number | null): Promise<void> {
    try {
      await this.repository.setMediaYearFilter(year)
      this.bumpUi()
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error))
      if (!isUnauthorized(err)) {
        this.errorMessage = err.message ?? '筛选失败'
        this.armNoticeAutoDismiss()
        this.bumpUi()
      }
    }
  }

  async partnerTimelinesOnDate(date: string): Promise<SameDayMediaHint[]> {
    try {
      return await this.repository.partnerMediaOnDate(date)
    } catch (_e) {
      return []
    }
  }

  async refreshMediaYears(): Promise<void> {
    try {
      await this.repository.refreshMediaYears()
      this.bumpUi()
    } catch (_e) { /* ignore */ }
  }

  async loadUnreadMediaPage(cursor: string | null): Promise<MediaUnreadPage | null> {
    try {
      return await this.repository.fetchUnreadMedia(cursor)
    } catch (_e) {
      return null
    }
  }

  async markAllUnreadMediaRead(): Promise<void> {
    try {
      await this.repository.markAllUnreadMediaRead()
      this.bumpUi()
    } catch (_e) { /* ignore */ }
  }

  selectTab(tab: MainTab): void {
    this.selectedTab = tab
    if (tab === MainTab.TIMELINE) {
      void this.refreshMediaYears()
      void this.refreshMediaUnreadBadge().then(() => this.bumpUi())
    }
    if (tab === MainTab.LETTERS) {
      void this.refreshLetterUnreadBadge().then(() => this.bumpUi())
    }
    this.bumpUi()
  }

  // ─── Auth ───────────────────────────────────────────

  async sendSms(phone: string): Promise<void> {
    await this.repository.sendSms(phone)
  }

  async login(phone: string, code: string): Promise<void> {
    await this.loginOnce(() => this.repository.login(phone, code))
  }

  async loginWithPnvsToken(loginToken: string): Promise<void> {
    await this.loginOnce(() => this.repository.loginWithPnvsToken(loginToken))
  }

  private async loginOnce(action: () => Promise<void>): Promise<void> {
    if (this.loggingIn || this.leaving) throw new Error('登录状态正在更新，请稍后重试')
    this.loggingIn = true
    try {
      await action()
      this.letterHistoryFilter = 'all'
      this.uploadPushDevice()
      this.bumpUi()
    } finally {
      this.loggingIn = false
    }
  }

  async logout(): Promise<void> {
    if (this.leaving) return
    this.leaving = true
    this.tokenStore.invalidatePending()
    this.clearMessages()
    try {
      await this.repository.logout()
      this.letterHistoryFilter = 'all'
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error))
      if (!isUnauthorized(err) && this.tokenStore.snapshot.accessToken) {
        this.errorMessage = err.message ?? '退出失败'
        this.armNoticeAutoDismiss()
      }
    } finally {
      this.leaving = false
      this.bumpUi()
    }
  }

  async deleteAccount(): Promise<void> {
    if (this.leaving) throw new Error('正在退出，请稍后重试')
    this.leaving = true
    this.tokenStore.invalidatePending()
    try {
      this.clearMessages()
      await this.repository.deleteAccount()
      this.letterHistoryFilter = 'all'
    } finally {
      this.leaving = false
      this.bumpUi()
    }
  }

  async completeOnboarding(
    nickname: string,
    gender: string,
    birthday: string,
    spaceName: string,
    avatarFile: MediaFileInput | null = null,
    localPreviewUrl: string = '',
  ): Promise<void> {
    await this.repository.completeOnboarding(nickname, gender, birthday, spaceName)
    this.bumpUi()
    // 空间已建好后再传头像；失败不回滚资料，提示稍后在「我」里重试（对齐安卓）
    if (avatarFile) {
      try {
        await this.repository.updateAvatar(avatarFile, localPreviewUrl)
        this.bumpUi()
      } catch (_e) {
        this.errorMessage = '头像上传失败，可稍后在资料里重试'
        this.armNoticeAutoDismiss()
        this.bumpUi()
      }
    }
  }

  // ─── Binding ────────────────────────────────────────

  async requestBind(phone: string): Promise<void> {
    await this.launchAction('已发送绑定请求', async () => {
      if (phone.trim().length !== 11) throw new Error('请输入对方手机号')
      await this.repository.requestBind(phone)
    })
  }

  async acceptBind(id: string): Promise<void> {
    await this.launchAction('绑定成功', async () => {
      const result = await this.repository.acceptBind(id)
      if (result.needsTogetherDate) {
        this.promptTogetherDate = true
      }
    })
  }

  async rejectBind(id: string): Promise<void> {
    await this.launchAction('已拒绝', () => this.repository.rejectBind(id))
  }

  async cancelBind(id: string): Promise<void> {
    await this.launchAction('已取消', () => this.repository.cancelBind(id))
  }

  async saveTogetherDate(date: string | null): Promise<void> {
    await this.launchAction(date ? '已保存' : null, async () => {
      await this.repository.updateTogetherDate(date)
      this.promptTogetherDate = false
    })
  }

  dismissTogetherDatePrompt(): void {
    this.promptTogetherDate = false
    this.bumpUi()
  }

  // ─── Media ──────────────────────────────────────────

  /** 仅等待草稿交接，传输跟随账号而不是页面。 */
  async addMedia(files: Array<MediaFileInput>, caption: string, date: string): Promise<void> {
    const ownerId = this.data.user?.id
    const epoch = this.tokenStore.epoch
    if (this.leaving || !this.data.profileCompleted || !ownerId) throw new Error('请先完成空间创建')
    if (!files.length) throw new Error('请选择至少一张照片或视频')
    const jobId = this.generateId()
    const context = this.context
    if (context === null) throw new Error('页面已关闭')
    const requestId = await TimelineDraftStore.adopt(context, ownerId, jobId, files)
    if (epoch !== this.tokenStore.epoch || this.leaving) {
      TimelineDraftStore.markIdle(this.appContext, ownerId, jobId)
      throw new Error('登录状态已变更')
    }
    const pending = new PendingMediaUpload()
    pending.id = jobId
    pending.caption = caption.trim()
    pending.mediaDate = date
    pending.assetCount = files.length
    pending.total = files.length
    pending.phase = '正在存下'
    const first = files[0]
    if (first.previewPath.length > 0) {
      pending.previewUri = first.previewPath
    } else if (first.cachePath.length > 0) {
      pending.previewUri = first.cachePath
    }
    const held = new HeldTimelineUpload()
    held.id = jobId
    held.requestId = requestId
    held.ownerId = ownerId
    held.epoch = epoch
    held.files = files
    held.caption = caption
    held.date = date
    this.heldUploads = [held, ...this.heldUploads]
    this.pendingMediaUploads = [pending, ...this.pendingMediaUploads]
    this.selectedTab = MainTab.TIMELINE
    this.clearComposePending()
    this.bumpUi()
    void this.runAddMediaJob(held)
  }

  retryTimelineUpload(jobId: string): void {
    let held: HeldTimelineUpload | null = null
    for (let i = 0; i < this.heldUploads.length; i++) {
      if (this.heldUploads[i].id === jobId) {
        held = this.heldUploads[i]
      }
    }
    if (!held || !this.owns(held) || !this.pendingMediaUploads.some((u) => u.id === jobId && u.failed)) {
      return
    }
    const next: PendingMediaUpload[] = []
    for (let i = 0; i < this.pendingMediaUploads.length; i++) {
      const u = this.pendingMediaUploads[i]
      if (u.id !== jobId || !u.failed) {
        next.push(u)
        continue
      }
      const updated = this.copyPending(u)
      updated.failed = false
      updated.errorText = ''
      updated.phase = '正在存下'
      updated.completed = 0
      updated.fileFraction = 0
      next.push(updated)
    }
    this.pendingMediaUploads = next
    this.bumpUi()
    void this.runAddMediaJob(held)
  }

  abandonTimelineUpload(jobId: string): void {
    const held = this.heldUploads.find((job) => job.id === jobId)
    if (!held || !this.owns(held) || this.runningUploads.includes(jobId)) return
    void this.releaseUpload(held)
    this.removeHeld(jobId)
    this.removePendingUpload(jobId)
    this.bumpUi()
  }

  private owns(job: HeldTimelineUpload): boolean {
    return !this.leaving && job.epoch === this.tokenStore.epoch && job.ownerId === this.data.user?.id
  }

  private async releaseUpload(job: HeldTimelineUpload): Promise<void> {
    try {
      await TimelineDraftStore.release(this.appContext, job.ownerId, job.id)
    } catch (_e) {
      console.warn('清理本地上传任务失败')
    }
  }

  private copyPending(u: PendingMediaUpload): PendingMediaUpload {
    const updated = new PendingMediaUpload()
    updated.id = u.id
    updated.caption = u.caption
    updated.mediaDate = u.mediaDate
    updated.previewUri = u.previewUri
    updated.assetCount = u.assetCount
    updated.completed = u.completed
    updated.total = u.total
    updated.fileFraction = u.fileFraction
    updated.phase = u.phase
    updated.failed = u.failed
    updated.errorText = u.errorText
    return updated
  }

  private async runAddMediaJob(job: HeldTimelineUpload): Promise<void> {
    const jobId = job.id
    if (!this.owns(job) || this.runningUploads.indexOf(jobId) >= 0) {
      return
    }
    this.runningUploads.push(jobId)
    try {
      await this.repository.addMediaBatch(job.files, job.caption, job.date, job.requestId, job.epoch,
        (completed: number, total: number, fraction: number, phase: string) => {
          if (!this.owns(job)) return
          const next: PendingMediaUpload[] = []
          for (let i = 0; i < this.pendingMediaUploads.length; i++) {
            const u = this.pendingMediaUploads[i]
            if (u.id !== jobId) {
              next.push(u)
              continue
            }
            const updated = new PendingMediaUpload()
            updated.id = u.id
            updated.caption = u.caption
            updated.mediaDate = u.mediaDate
            updated.previewUri = u.previewUri
            updated.assetCount = u.assetCount
            updated.completed = completed
            updated.total = total
            updated.fileFraction = fraction
            updated.phase = phase || '正在存下'
            updated.failed = false
            updated.errorText = ''
            next.push(updated)
          }
          this.pendingMediaUploads = next
          this.uploadEpoch = this.uploadEpoch + 1
        }
      )
    } catch (error) {
      if (!this.owns(job)) return
      const err = error instanceof Error ? error : new Error(String(error))
      const message = err.message ?? '上传失败'
      let stillThere = false
      const next: PendingMediaUpload[] = []
      for (let i = 0; i < this.pendingMediaUploads.length; i++) {
        const u = this.pendingMediaUploads[i]
        if (u.id !== jobId) {
          next.push(u)
          continue
        }
        stillThere = true
        const updated = this.copyPending(u)
        updated.failed = true
        updated.phase = '没有存下'
        updated.errorText = message
        next.push(updated)
      }
      this.pendingMediaUploads = next
      if (stillThere) {
        if (isUnauthorized(err) || !this.tokenStore.snapshot.accessToken) {
          this.clearMessages()
        } else {
          this.errorMessage = message
          this.successMessage = null
          this.armNoticeAutoDismiss()
        }
      }
      this.bumpUi()
      return
    } finally {
      const kept: string[] = []
      for (let i = 0; i < this.runningUploads.length; i++) {
        if (this.runningUploads[i] !== jobId) {
          kept.push(this.runningUploads[i])
        }
      }
      this.runningUploads = kept
    }
    if (!this.owns(job)) return
    this.removeHeld(jobId)
    this.removePendingUpload(jobId)
    void this.releaseUpload(job)
    this.successMessage = '已保存'
    this.errorMessage = null
    this.armNoticeAutoDismiss()
    this.bumpUi()
    try {
      await this.repository.refreshMedia()
    } catch (_e) {
      if (!this.owns(job)) return
      this.noticeMessage = '已保存，列表刷新失败，请稍后刷新'
      this.armNoticeAutoDismiss()
    }
    if (this.owns(job)) this.bumpUi()
  }

  private removeHeld(jobId: string): void {
    const kept: HeldTimelineUpload[] = []
    for (let i = 0; i < this.heldUploads.length; i++) {
      if (this.heldUploads[i].id !== jobId) {
        kept.push(this.heldUploads[i])
      }
    }
    this.heldUploads = kept
  }

  private removePendingUpload(jobId: string): void {
    const kept: PendingMediaUpload[] = []
    for (let i = 0; i < this.pendingMediaUploads.length; i++) {
      if (this.pendingMediaUploads[i].id !== jobId) {
        kept.push(this.pendingMediaUploads[i])
      }
    }
    this.pendingMediaUploads = kept
  }

  async updateMedia(id: string, caption: string, date: string | null,
    assetOrder: MediaAssetOrderItem[] | null = null): Promise<void> {
    await this.launchAction('已保存', () => this.repository.updateMedia(id, caption, date, assetOrder))
  }

  async updateMediaOrdered(
    id: string, caption: string, date: string | null, steps: MediaEditStep[],
  ): Promise<void> {
    await this.launchAction('已保存', () => this.repository.updateMediaOrdered(id, caption, date, steps))
  }

  /** 编辑保存立刻返回。详情页先展示本地结果，上传和同步在后台继续。 */
  startMediaEdit(
    preview: MediaItem,
    caption: string,
    date: string | null,
    steps: MediaEditStep[],
    canEditAssets: boolean,
    files: MediaFileInput[],
  ): void {
    if (this.pendingMediaEdit) {
      throw new Error(this.pendingMediaEdit.failed ? '请先重试保存' : '这段时光正在保存')
    }
    const pending = new PendingMediaEdit()
    pending.mediaId = preview.id
    pending.epoch = this.sessionEpoch
    pending.preview = preview
    pending.caption = caption
    pending.date = date
    pending.steps = steps
    pending.canEditAssets = canEditAssets
    pending.files = files
    let total = 0
    for (let i = 0; i < steps.length; i++) {
      if (steps[i].file) {
        total += 1
      }
    }
    pending.total = Math.max(total, 1)
    this.pendingMediaEdit = pending
    this.bumpUi()
    void this.runMediaEdit(pending)
  }

  retryMediaEdit(mediaId: string): void {
    const current = this.pendingMediaEdit
    if (!current || current.mediaId !== mediaId || !current.failed || this.mediaEditRunning) {
      return
    }
    if (current.epoch !== this.sessionEpoch) {
      return
    }
    current.failed = false
    current.errorText = ''
    current.completed = 0
    current.fileFraction = 0
    this.pendingMediaEdit = current
    this.bumpUi()
    void this.runMediaEdit(current)
  }

  consumeMediaEditSaved(): MediaItem | null {
    const saved = this.mediaEditSaved
    this.mediaEditSaved = null
    return saved
  }

  private async runMediaEdit(task: PendingMediaEdit): Promise<void> {
    this.mediaEditRunning = true
    try {
      if (task.canEditAssets) {
        await this.repository.updateMediaOrdered(
          task.mediaId,
          task.caption,
          task.date,
          task.steps,
          (completed: number, total: number, fileFraction: number) => {
            if (!this.pendingMediaEdit || this.pendingMediaEdit.mediaId !== task.mediaId || this.pendingMediaEdit.failed) {
              return
            }
            this.pendingMediaEdit.completed = completed
            this.pendingMediaEdit.total = Math.max(total, 1)
            this.pendingMediaEdit.fileFraction = fileFraction
            this.bumpUi()
          },
        )
      } else {
        await this.repository.updateMedia(task.mediaId, task.caption, task.date, null)
      }
      if (task.epoch !== this.sessionEpoch) {
        return
      }
      let fresh = this.data.media.find((item: MediaItem) => item.id === task.mediaId) ?? null
      if (!fresh) {
        fresh = await this.fetchMediaDetail(task.mediaId)
      }
      if (fresh) {
        try {
          fresh = await this.openMediaDetail(fresh)
        } catch (_e) {
          // 保留列表里已有的预览地址
        }
      }
      if (task.epoch !== this.sessionEpoch) {
        return
      }
      this.mediaEditSaved = fresh
      this.clearMediaEdit(true)
      this.successMessage = '已保存'
      this.errorMessage = null
      this.armNoticeAutoDismiss()
      this.bumpUi()
    } catch (error) {
      if (task.epoch !== this.sessionEpoch) {
        return
      }
      const err = error instanceof Error ? error : new Error(String(error))
      if (this.pendingMediaEdit && this.pendingMediaEdit.mediaId === task.mediaId) {
        this.pendingMediaEdit.failed = true
        this.pendingMediaEdit.errorText = err.message && err.message.length > 0 ? err.message : '保存失败，请重试'
      }
      this.bumpUi()
    } finally {
      this.mediaEditRunning = false
    }
  }

  private clearMediaEdit(releaseFiles: boolean): void {
    const pending = this.pendingMediaEdit
    this.pendingMediaEdit = null
    this.mediaEditRunning = false
    if (releaseFiles && pending) {
      for (let i = 0; i < pending.files.length; i++) {
        void MediaFileAccess.removePicked(pending.files[i])
      }
    }
  }

  /** 选图，不写入创作页队列。编辑时光「继续添加」用。 */
  async pickMediaFiles(maxItems: number): Promise<MediaFileInput[]> {
    if (!this.mediaPicker || maxItems <= 0) {
      return []
    }
    try {
      const picked = await this.mediaPicker.pickMedia(maxItems, true)
      return MediaPicker.toMediaInputs(picked)
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error))
      this.errorMessage = err.message ?? '选择媒体失败'
      this.armNoticeAutoDismiss()
      this.bumpUi()
      return []
    }
  }

  async deleteMedia(id: string): Promise<void> {
    await this.launchAction('已删除', () => this.repository.deleteMedia(id))
  }

  async loadMoreMedia(): Promise<void> {
    try {
      await this.repository.loadMoreMedia()
      this.bumpUi()
    } catch (_e) { /* ignore */ }
  }

  async openMediaDetail(item: MediaItem): Promise<MediaItem> {
    // 打开即视为已读（对方发布/修改的时光）
    try {
      await this.repository.markMediaRead(item.id)
      this.bumpUi()
    } catch (_e) { /* ignore */ }
    try {
      const signed = await this.repository.ensureMediaOriginals(item)
      if (signed.assets.some((part) => !part.url || part.url.length === 0)) {
        this.errorMessage = '原图加载失败'
        this.armNoticeAutoDismiss()
        this.bumpUi()
      }
      return signed
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error))
      if (isUnauthorized(err) || !this.tokenStore.snapshot.accessToken) {
        this.clearMessages()
      } else {
        this.errorMessage = err.message.length > 0 ? err.message : '原图加载失败'
        this.armNoticeAutoDismiss()
        this.bumpUi()
      }
      return item
    }
  }

  async fetchMediaDetail(id: string): Promise<MediaItem | null> {
    try {
      return await this.repository.fetchMediaDetail(id)
    } catch (_e) {
      return null
    }
  }

  prepareOpenMedia(item: MediaItem): void {
    this.pendingOpenMedia = item
  }

  consumePendingOpenMedia(id: string): MediaItem | null {
    const pending = this.pendingOpenMedia
    if (pending && pending.id === id) {
      this.pendingOpenMedia = null
      return pending
    }
    return null
  }

  async signAssetUrl(assetId: string): Promise<string> {
    return this.repository.signAssetOriginalUrl(assetId)
  }

  clearComposePending(): void {
    this.composeGeneration++
    this.pendingComposeFiles = []
  }

  /**
   * Append media via PhotoViewPicker into pendingComposeFiles (for MediaComposePage).
   * Returns newly added count. Skipped duplicates are left in composePickSkipped.
   */
  async pickForCompose(maxItems: number = 20, allowVideo: boolean = true): Promise<number> {
    if (!this.mediaPicker) {
      this.errorMessage = '媒体选择器未初始化'
      this.armNoticeAutoDismiss()
      this.bumpUi()
      return 0
    }
    this.composePickSkipped = 0
    const generation = this.composeGeneration
    const room = maxItems - this.pendingComposeFiles.length
    if (room <= 0) {
      return 0
    }
    try {
      const picked = await this.mediaPicker.pickMedia(room, allowVideo)
      if (picked.length === 0) {
        return 0
      }
      const extras = MediaPicker.toMediaInputs(picked)
      if (generation !== this.composeGeneration) {
        for (const item of extras) await MediaFileAccess.removePicked(item)
        return 0
      }
      const before = this.pendingComposeFiles.length
      const merged = appendUniqueMedia(this.pendingComposeFiles, extras, maxItems)
      this.pendingComposeFiles = merged.files
      this.composePickSkipped = merged.skipped
      return merged.files.length - before
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error))
      this.errorMessage = err.message ?? '选择媒体失败'
      this.armNoticeAutoDismiss()
      this.bumpUi()
      return 0
    }
  }

  removeComposeFileAt(index: number): void {
    if (index < 0 || index >= this.pendingComposeFiles.length) {
      return
    }
    const next: MediaFileInput[] = []
    for (let i = 0; i < this.pendingComposeFiles.length; i++) {
      if (i !== index) {
        next.push(this.pendingComposeFiles[i])
      }
    }
    this.pendingComposeFiles = next
  }

  async pickAvatarFile(): Promise<MediaFileInput | null> {
    const picked = await this.pickAvatarPicked()
    if (!picked) return null
    return MediaPicker.toMediaInputs([picked])[0]
  }

  async pickAvatarPicked(): Promise<PickedMediaFile | null> {
    if (!this.mediaPicker) return null
    const picked = await this.mediaPicker.pickImages(1)
    if (picked.length === 0) return null
    return picked[0]
  }

  // ─── Anniversaries ──────────────────────────────────

  async addAnniversary(title: string, date: string, type: AnniversaryType): Promise<void> {
    if (!title.trim()) throw new Error('请填写纪念日名称')
    await this.launchAction('已保存', () => this.repository.addAnniversary(title, date, type))
  }

  async updateAnniversary(id: string, title: string, date: string, type: AnniversaryType): Promise<void> {
    if (!title.trim()) throw new Error('请填写纪念日名称')
    await this.launchAction('已保存', () => this.repository.updateAnniversary(id, title, date, type))
  }

  async deleteAnniversary(id: string): Promise<void> {
    await this.launchAction('已删除', () => this.repository.deleteAnniversary(id))
  }

  // ─── Letters ────────────────────────────────────────

  async addLetter(
    title: string, content: string, type: LetterType,
    unlockDate: string | null, unlockOnPartnerBind: boolean = false,
  ): Promise<void> {
    await this.launchAction('已保存', async () => {
      AppViewModel.validateLetter(title, content, type, unlockDate, unlockOnPartnerBind, this.tokenStore.snapshot.linked)
      await this.repository.addLetter(title, content, type, unlockDate, unlockOnPartnerBind)
    })
  }

  async deleteLetter(id: string): Promise<void> {
    await this.launchAction('已删除', () => this.repository.deleteLetter(id))
  }

  async setLetterHistoryFilter(filter: string): Promise<boolean> {
    try {
      await this.repository.refreshLetters(filter)
      this.letterHistoryFilter = filter
      this.bumpUi()
      return true
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error))
      if (!isUnauthorized(err)) {
        this.errorMessage = err.message ?? '筛选失败'
        this.armNoticeAutoDismiss()
        this.bumpUi()
      }
      return false
    }
  }

  // ─── Couple ─────────────────────────────────────────

  async updateCoupleCard(
    name: string,
    togetherDate: string | null,
    coverFile: MediaFileInput | null = null,
    clearCover: boolean = false,
  ): Promise<void> {
    await this.launchAction('已保存', async () => {
      if (!name.trim()) throw new Error('请填写空间名称')
      await this.repository.updateCoupleCard(name.trim(), togetherDate, coverFile, clearCover)
    })
  }

  async updatePersonalCard(spaceName: string, avatarFile: MediaFileInput | null = null): Promise<void> {
    await this.launchAction('已保存', async () => {
      if (!spaceName.trim()) throw new Error('请填写空间名称')
      await this.repository.updatePersonalCard(spaceName, avatarFile)
    })
  }

  async updateAvatar(avatarFile: MediaFileInput, localPreviewUrl: string = ''): Promise<void> {
    await this.launchAction('头像已更新', async () => {
      await this.repository.updateAvatar(avatarFile, localPreviewUrl)
    })
  }

  async lookupUser(phone: string): Promise<UserLookupResponse> {
    return this.repository.lookupUser(phone)
  }

  async requestUnbinding(reason: string | null): Promise<void> {
    await this.launchAction('已提交', () => this.repository.requestUnbinding(reason))
  }

  async confirmUnbinding(id: string): Promise<void> {
    await this.launchAction(null, () => this.repository.confirmUnbinding(id))
  }

  async cancelUnbinding(id: string): Promise<void> {
    await this.launchAction('已取消', () => this.repository.cancelUnbinding(id))
  }

  markCoupleThemeRevealShown(linkId: string): void {
    this.finishCoupleReveal(linkId)
  }

  clearMessages(): void {
    if (this.noticeClearTimer >= 0) {
      clearTimeout(this.noticeClearTimer)
      this.noticeClearTimer = -1
    }
    this.errorMessage = null
    this.successMessage = null
    this.noticeMessage = null
  }

  private async surfacePartnerNotices(): Promise<boolean> {
    const items = await this.repository.fetchUnreadPartnerActivity()
    const outing = items.filter((item: PartnerActivityEvent) =>
      item.type.startsWith('outing_') && item.title.length > 0)
    if (outing.length === 0) return false
    // 对齐安卓：对方动态只走系统通知；回前台仍静默标记已读 + 刷新邀约状态。
    const ids: string[] = []
    for (const item of outing) {
      if (item.id.length > 0) ids.push(item.id)
    }
    await this.repository.markPartnerActivityRead(ids)
    await this.repository.refreshOutingState(true)
    return true
  }

  clearNotice(): void {
    this.noticeMessage = null
    if (this.successMessage === null && this.errorMessage === null) {
      if (this.noticeClearTimer >= 0) {
        clearTimeout(this.noticeClearTimer)
        this.noticeClearTimer = -1
      }
    }
  }

  todayIso(): string {
    return DateUtils.formatDate(new Date())
  }

  private async launchAction(successMsg: string | null, block: () => Promise<void>): Promise<void> {
    const epoch = this.sessionEpoch
    try {
      await block()
      if (epoch !== this.sessionEpoch) throw new Error('登录状态已变更')
      if (successMsg) {
        this.successMessage = successMsg
        this.errorMessage = null
        this.armNoticeAutoDismiss()
      }
      this.bumpUi()
    } catch (error) {
      const err = error instanceof Error ? error : new Error(String(error))
      if (epoch !== this.sessionEpoch) throw err
      if (isUnauthorized(err) || !this.tokenStore.snapshot.accessToken) {
        this.clearMessages()
      } else {
        this.errorMessage = err.message ?? '操作失败'
        this.successMessage = null
        this.armNoticeAutoDismiss()
      }
      this.bumpUi()
      throw err
    }
  }

  private generateId(): string {
    return Date.now().toString(36) + Math.random().toString(36).substring(2, 10)
  }

  static validateLetter(
    title: string, content: string, type: LetterType,
    unlockDate: string | null, unlockOnPartnerBind: boolean, linked: boolean,
  ): void {
    if (!title.trim()) throw new Error('请填写标题')
    if (!content.trim()) throw new Error('请写下想说的话')
    if (type === LetterType.INSTANT && !linked) throw new Error('绑定另一半后才能发送即时信')
    if (type === LetterType.CAPSULE && !unlockOnPartnerBind) {
      if (!unlockDate) throw new Error('请选择解锁日期，或勾选绑定后开启')
      const d = new Date(unlockDate)
      const today = new Date()
      today.setHours(0, 0, 0, 0)
      if (d <= today) throw new Error('解锁日期必须晚于今天')
    }
  }
}
