/**
 * Media compose — mirrors Android MediaComposeScreen.
 * FAB opens this page first; picker runs inside (empty-state / continue add).
 */
import { AppDialog, AppNav, MediaDetailParams, PageScope } from '../core/nav/AppNav'
import { AppViewModel } from '../core/data/AppViewModel'
import { CoupleMood, SoleilMood, Colors, FontSizes, Radii } from '../core/design/Theme'
import type { MoodPalette } from '../core/design/Theme'
import { Fonts } from '../core/design/Fonts'
import { SoftTextField, SoftPrimaryButton, LoverDateField } from '../core/design/SoftInputs'
import { MediaFileInput } from '../core/model/Models'
import { DateUtils } from '../core/util/DateUtils'
import { MediaTakenDateReader } from '../core/media/MediaTakenDateReader'
import { TimelineDraftStore } from '../core/media/TimelineDraftStore'
import { appendUniqueMedia, duplicateMediaNotice } from '../core/media/MediaDigest'
import { MediaPicker } from '../core/media/MediaPicker'
import { MediaFileAccess } from '../core/media/MediaFileAccess'
import { LoverNoticeBar, NoticeKind } from '../core/design/LoverNotice'
import type { common } from '@kit.AbilityKit'
import { relocateItem } from '../core/util/ListReorder'

const MAX_MEDIA_PICK: number = 20

@Entry
@Component
struct MediaComposePage {
  @State mood: MoodPalette = CoupleMood
  @State @Watch('textChanged') caption: string = ''
  @State @Watch('textChanged') date: string = ''
  @State loading: boolean = true
  @State loadFailed: boolean = false
  @State writing: boolean = false
  @State saving: boolean = false
  @State picking: boolean = false
  @State errorMsg: string = ''
  @State drafts: MediaFileInput[] = []
  @State resumed: boolean = false
  @State confirmAbandon: boolean = false
  @State sameDayOpen: boolean = false
  @State sameDayId: string = ''
  @State sameDayCaption: string = ''
  @State sameDayCount: number = 0
  @State problemId: string = ''
  @State duplicateIds: string[] = []
  @State duplicateFlashOn: boolean = false
  private duplicateFlashTimer: number = -1
  @State notice: string = ''
  @State noticeKind: NoticeKind = 'info'
  private owner: string = ''
  private ownerEpoch: number = -1
  private active: boolean = false
  private page: PageScope = new PageScope()
  private draftTimer: number = -1
  private sameDaySnapshot: string = ''
  private noticeTimer: number = -1
  private vm: AppViewModel = AppViewModel.getInstance()

  onPageShow(): void { this.page.show() }
  onPageHide(): void { this.page.hide() }

  aboutToAppear(): void {
    this.active = true
    this.owner = this.vm.data.user?.id ?? 'local'
    this.ownerEpoch = this.vm.sessionEpoch
    this.mood = this.vm.data.linked ? CoupleMood : SoleilMood
    this.date = this.vm.todayIso()
    void this.restore()
  }

  private current(): boolean {
    return this.active && this.ownerEpoch === this.vm.sessionEpoch && this.owner === (this.vm.data.user?.id ?? 'local')
  }

  private blocked(): boolean {
    return !this.current() || this.loading || this.picking || this.writing || this.saving
  }

  private async restore(): Promise<void> {
    this.loading = true
    this.loadFailed = false
    this.errorMsg = ''
    try {
      const saved = await TimelineDraftStore.load(getContext(this) as common.UIAbilityContext, this.owner)
      if (this.current() && saved !== null) {
        this.caption = saved.caption
        this.date = saved.date || this.date
        this.drafts = saved.files
        this.resumed = true
      }
    } catch (e) {
      if (this.current()) {
        this.loadFailed = true
        this.errorMsg = e instanceof Error ? e.message : '草稿读取失败，请重试'
      }
    } finally {
      if (this.current()) {
        this.loading = false
      }
    }
  }

  aboutToDisappear(): void {
    this.active = false
    this.page.dispose()
    this.cancelDraftTimer()
    if (this.noticeTimer >= 0) {
      clearTimeout(this.noticeTimer)
      this.noticeTimer = -1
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

  onBackPress(): boolean {
    if (this.confirmAbandon || this.sameDayOpen) {
      this.confirmAbandon = false
      this.sameDayOpen = false
    } else {
      void this.close()
    }
    return true
  }

  private cancelDraftTimer(): void {
    if (this.draftTimer >= 0) {
      clearTimeout(this.draftTimer)
      this.draftTimer = -1
    }
  }

  private textChanged(): void {
    this.cancelDraftTimer()
    if (this.blocked() || this.loadFailed) {
      return
    }
    this.draftTimer = setTimeout(() => {
      this.draftTimer = -1
      if (!this.blocked() && !this.confirmAbandon && !this.sameDayOpen) {
        void this.saveText()
      }
    }, 700)
  }

  /** 仅落盘，不在输入过程中禁用控件或回填已过期的日期。显式操作由同一存储队列接续。 */
  private async saveText(): Promise<void> {
    const snapshot = this.snapshotKey()
    try {
      await this.persist(this.drafts.slice(), this.date)
    } catch (e) {
      if (!this.blocked() && snapshot === this.snapshotKey()) {
        this.errorMsg = e instanceof Error ? e.message : '草稿保存失败，请重试'
      }
    }
  }

  private remaining(): number {
    return Math.max(0, MAX_MEDIA_PICK - this.drafts.length)
  }

  private subtitle(): string {
    if (this.resumed && (this.caption.trim().length > 0 || this.drafts.length > 0)) {
      return '继续上次未完成的时光'
    }
    if (this.drafts.length === 0) {
      return '添加照片或视频'
    }
    if (this.drafts.length > 1) {
      return `已选 ${this.drafts.length} 项 · 点击预览 · 长按排序`
    }
    return `已选 ${this.drafts.length} 项 · 点击预览`
  }

  private title(): string {
    return this.mood.solo ? '存下这一刻的时光' : '存下这些属于我们的时光'
  }

  build() {
    Stack() {
    Column() {
      // Top bar — ComposerScaffold style
      Column() {
        Row() {
          Text('‹')
            .fontSize(28)
            .fontColor(this.mood.accent)
            .width(40)
            .onClick(() => this.close())
          Column({ space: 2 }) {
            Text(this.title())
              .fontSize(FontSizes.titleLarge)
              .fontFamily(Fonts.GARAMOND)
              .fontColor(this.mood.accent)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.subtitle())
              .fontSize(FontSizes.labelSmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          .padding({ left: 4, right: 4 })
        }
        .width('100%')
        // Match AnniversaryComposePage title bar inset from status bar / top edge
        .padding({ left: 12, right: 16, top: 12, bottom: 8 })
      }
      .width('100%')
      .linearGradient({
        angle: 180,
        colors: [[this.withAlpha(this.mood.blush, 0.85), 0], [this.mood.background, 1]],
      })

      Scroll() {
        Column({ space: 18 }) {
          if (this.loading) {
            LoadingProgress().width(40).height(40).color(this.mood.soft)
          } else if (this.loadFailed) {
            Button('重新读取草稿').onClick(() => { void this.restore() })
          } else if (this.drafts.length === 0) {
            // Empty pick surface
            Column({ space: 12 }) {
              Stack({ alignContent: Alignment.Center }) {
                Text('+')
                  .fontSize(28)
                  .fontColor(this.mood.soft)
              }
              .width(56)
              .height(56)
              .borderRadius(28)
              .backgroundColor(this.mood.blush)

              Text('添加照片或视频')
                .fontSize(FontSizes.bodyLarge)
                .fontFamily(Fonts.LATO)
                .fontColor(this.mood.accent)
                .fontWeight(FontWeight.Medium)
              Text(`最多 ${MAX_MEDIA_PICK} 项，支持混选`)
                .fontSize(FontSizes.bodySmall)
                .fontFamily(Fonts.LATO)
                .fontColor(this.mood.stone)
            }
            .width('100%')
            .height(180)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .borderRadius(28)
            .backgroundColor(this.mood.softSurface)
            .border({ width: 1, color: this.mood.softOutline })
            .onClick(() => this.pickMore())
          } else {
            Grid() {
              ForEach(this.drafts, (item: MediaFileInput) => {
                GridItem() {
                  Stack({ alignContent: Alignment.TopEnd }) {
                    if (this.draftPreview(item).length > 0) {
                      Image(this.previewSrc(this.draftPreview(item)))
                        .width('100%')
                        .height('100%')
                        .objectFit(ImageFit.Cover)
                        .borderRadius(16)
                    } else {
                      Column() {
                        Text(item.isVideo ? '视频' : '')
                          .fontSize(FontSizes.labelSmall)
                          .fontColor(this.mood.stone)
                      }
                      .width('100%')
                      .height('100%')
                      .borderRadius(16)
                      .backgroundColor(this.mood.blush)
                      .justifyContent(FlexAlign.Center)
                    }
                    if (item.isVideo) {
                      Text('▶')
                        .fontSize(14)
                        .fontColor(Colors.white)
                        .padding(6)
                        .borderRadius(14)
                        .backgroundColor('rgba(0,0,0,0.35)')
                        .position({ x: '38%', y: '38%' })
                    }
                    Text(`${this.draftIndex(item.draftId)}`)
                      .fontSize(11)
                      .fontColor(Colors.white)
                      .padding({ left: 5, right: 5, top: 1, bottom: 1 })
                      .borderRadius(6)
                      .backgroundColor(this.mood.soft)
                      .position({ x: 6, y: '78%' })
                    Text('×')
                      .fontSize(14)
                      .fontColor(Colors.white)
                      .width(24)
                      .height(24)
                      .textAlign(TextAlign.Center)
                      .borderRadius(12)
                      .backgroundColor('rgba(0,0,0,0.45)')
                      .margin({ top: 6, right: 6 })
                      .onClick(() => this.removeById(item.draftId))
                    if (this.problemId.length > 0 && this.problemId === item.draftId) {
                      Text('过大')
                        .fontSize(FontSizes.labelSmall)
                        .fontColor('#E25C5C')
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(8)
                        .backgroundColor('rgba(255,255,255,0.92)')
                        .position({ x: '32%', y: '42%' })
                    }
                    if (this.duplicateIds.includes(item.draftId)) {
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
                  .scale(this.isDuplicateFlashing(item.draftId) ? { x: 1.03, y: 1.03 } : { x: 1, y: 1 })
                  .animation({ duration: 160, curve: Curve.EaseInOut })
                  .border(this.problemId.length > 0 && this.problemId === item.draftId
                    ? { width: 2, color: '#E25C5C', radius: 16 }
                    : (this.isDuplicateFlashing(item.draftId)
                      ? { width: 2.5, color: this.mood.accent, radius: 16 }
                      : { width: 0, color: '#00000000', radius: 16 }))
                }
              }, (item: MediaFileInput) => item.draftId.length > 0 ? item.draftId : item.fileName)
            }
            .columnsTemplate('1fr 1fr 1fr')
            .columnsGap(8)
            .rowsGap(8)
            .width('100%')
            .editMode(this.drafts.length > 1)
            .supportAnimation(true)
            .onItemDragStart((_event: ItemDragInfo, itemIndex: number) => {
              return this.composeDragPreview(itemIndex)
            })
            .onItemDrop((_event: ItemDragInfo, itemIndex: number, insertIndex: number, isSuccess: boolean) => {
              this.onComposeDrop(itemIndex, insertIndex, isSuccess)
            })

            if (this.drafts.length > 1) {
              Text('长按拖动可调整顺序')
                .fontSize(FontSizes.bodySmall)
                .fontFamily(Fonts.LATO)
                .fontColor(this.mood.stone)
                .width('100%')
            } else {
              Text('点击右上角 × 可移除')
                .fontSize(FontSizes.bodySmall)
                .fontFamily(Fonts.LATO)
                .fontColor(this.mood.stone)
                .width('100%')
            }

            if (this.remaining() > 0) {
              Text(this.picking ? '选择中…' : `继续添加（还可 ${this.remaining()} 项）`)
                .fontSize(FontSizes.bodyMedium)
                .fontFamily(Fonts.LATO)
                .fontColor(this.mood.soft)
                .padding({ top: 4, bottom: 4 })
                .onClick(() => this.pickMore())
            }
          }

          if (!this.loading && !this.loadFailed) {
            SoftTextField({
              mood: this.mood,
              label: '这一刻想说…',
              value: $caption,
              placeholder: '写给这段时光的一句话',
              maxLength: 200,
              multiline: true,
              areaHeight: 110,
            })

            LoverDateField({
              mood: this.mood,
              label: '记录日期',
              value: $date,
              maxDate: DateUtils.formatDate(new Date()),
            })

            Text('优先使用第一张照片的拍摄日期，可手动修改')
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .width('100%')
          }

          if (this.errorMsg.length > 0) {
            Text(this.errorMsg)
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(Colors.error)
              .width('100%')
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 20, top: 8 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .enabled(!this.saving && !this.writing && !this.picking && !this.sameDayOpen && !this.confirmAbandon)

      Column() {
        SoftPrimaryButton({
          mood: this.mood,
          label: this.saving ? '上传中…' : '存下这段时光',
          isEnabled: !this.blocked() && !this.loadFailed && this.drafts.length > 0,
          onTap: () => {
            this.save()
          },
        })
        Text('放弃')
          .fontSize(FontSizes.bodyMedium)
          .fontFamily(Fonts.LATO)
          .fontColor(this.mood.stone)
          .width('100%')
          .height(40)
          .textAlign(TextAlign.Center)
          .margin({ top: 4 })
          .onClick(() => {
            if (!this.blocked()) {
              this.confirmAbandon = true
            }
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 24, top: 8 })
      .backgroundColor(this.withAlpha(this.mood.background, 0.96))
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.mood.background)

    if (this.confirmAbandon) {
      Column() {
        Column({ space: 12 }) {
          Text('放弃这次创建？')
            .fontSize(FontSizes.titleMedium)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(this.mood.accent)
          Text('已选的照片、视频和文字会从这台手机上删除。')
            .fontSize(FontSizes.bodySmall)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
          Row({ space: 12 }) {
            Text('继续编辑')
              .fontSize(FontSizes.bodyMedium)
              .fontColor(this.mood.accent)
              .layoutWeight(1)
              .height(44)
              .textAlign(TextAlign.Center)
              .borderRadius(22)
              .backgroundColor(this.mood.blush)
              .onClick(() => { this.confirmAbandon = false })
            Text('放弃')
              .fontSize(FontSizes.bodyMedium)
              .fontColor(Colors.white)
              .layoutWeight(1)
              .height(44)
              .textAlign(TextAlign.Center)
              .borderRadius(22)
              .backgroundColor('#E25C5C')
              .onClick(() => { this.abandon() })
          }
          .width('100%')
        }
        .width('86%')
        .padding(22)
        .borderRadius(24)
        .backgroundColor(this.mood.background)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor('rgba(0,0,0,0.45)')
    }

    if (this.sameDayOpen) {
      Column() {
        Column({ space: 12 }) {
          Text('这一天，已经有 TA 的时光')
            .fontSize(FontSizes.titleMedium)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(this.mood.accent)
          Text(this.sameDayMessage())
            .fontSize(FontSizes.bodySmall)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
          Button('去 TA 的时光里')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(Colors.white)
            .width('100%')
            .height(44)
            .borderRadius(22)
            .backgroundColor(this.mood.accent)
            .onClick(() => { this.browsePartner() })
          Button('仍然新建一条')
            .fontSize(FontSizes.bodyMedium)
            .fontColor(this.mood.accent)
            .width('100%')
            .height(44)
            .borderRadius(22)
            .backgroundColor(this.mood.blush)
            .onClick(() => { this.createAnyway() })
          Text('先留在这里')
            .fontSize(FontSizes.bodySmall)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .width('100%')
            .height(36)
            .textAlign(TextAlign.Center)
            .onClick(() => { this.sameDayOpen = false })
        }
        .width('86%')
        .padding(22)
        .borderRadius(24)
        .backgroundColor(this.mood.background)
        .hitTestBehavior(HitTestMode.Block)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor('rgba(0,0,0,0.45)')
      .onClick(() => { this.sameDayOpen = false })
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

  private showNotice(text: string): void {
    if (this.noticeTimer >= 0) {
      clearTimeout(this.noticeTimer)
    }
    this.noticeKind = 'info'
    this.notice = text
    this.noticeTimer = setTimeout(() => {
      this.noticeTimer = -1
      this.notice = ''
    }, 3600)
  }

  @Builder
  composeDragPreview(index: number) {
    Stack() {
      if (index >= 0 && index < this.drafts.length && this.draftPreview(this.drafts[index]).length > 0) {
        Image(this.previewSrc(this.draftPreview(this.drafts[index])))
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

  private draftIndex(draftId: string): number {
    for (let i = 0; i < this.drafts.length; i++) {
      if (this.drafts[i].draftId === draftId) {
        return i + 1
      }
    }
    return 1
  }

  private onComposeDrop(from: number, insertIndex: number, isSuccess: boolean): void {
    if (this.blocked() || !isSuccess || insertIndex < 0 || from === insertIndex) {
      return
    }
    void this.replaceDrafts(relocateItem(this.drafts, from, insertIndex), this.date)
  }

  private async persist(files: MediaFileInput[], date: string): Promise<MediaFileInput[]> {
    this.cancelDraftTimer()
    const context = getContext(this) as common.UIAbilityContext
    return await TimelineDraftStore.save(context, this.owner, this.caption, date, files)
  }

  private async replaceDrafts(files: MediaFileInput[], date: string): Promise<void> {
    this.writing = true
    this.errorMsg = ''
    try {
      const stored = await this.persist(files, date)
      if (this.current()) {
        this.drafts = stored
        this.date = date
        this.problemId = ''
      }
    } catch (e) {
      for (const file of files) {
        await MediaFileAccess.removePicked(file)
      }
      if (this.current()) {
        this.errorMsg = e instanceof Error ? e.message : '草稿保存失败，请重试'
        AppDialog.toast(this.errorMsg)
      }
    } finally {
      if (this.current()) {
        this.writing = false
      }
    }
  }

  private async close(discard: boolean = false, detailId: string = ''): Promise<void> {
    if (this.blocked() || !this.page.visible) {
      return
    }
    const epoch = this.page.epoch
    this.writing = true
    this.confirmAbandon = false
    this.sameDayOpen = false
    this.cancelDraftTimer()
    try {
      if (discard) {
        await TimelineDraftStore.discard(getContext(this) as common.UIAbilityContext, this.owner)
      } else if (!this.loadFailed) {
        await this.persist(this.drafts.slice(), this.date)
      }
      if (!this.current()) {
        return
      }
      if (!this.page.current(epoch)) {
        if (discard) {
          this.clearCommitted()
        }
        this.writing = false
        return
      }
      this.vm.clearComposePending()
      if (detailId.length > 0) {
        const opened = await AppNav.replaceChecked('pages/MediaDetailPage', new MediaDetailParams(detailId))
        if (!opened && this.current()) {
          this.errorMsg = '打开时光失败，请重试'
          this.writing = false
        }
      } else {
        this.active = false
        this.page.back(epoch)
      }
    } catch (e) {
      if (this.current()) {
        this.errorMsg = discard ? '草稿删除失败，请重试' : (e instanceof Error ? e.message : '草稿保存失败，请重试')
        this.writing = false
        AppDialog.toast(this.errorMsg)
      }
    }
  }

  private abandon(): void {
    void this.close(true)
  }

  private removeById(draftId: string): void {
    if (this.blocked()) {
      return
    }
    void this.replaceDrafts(this.drafts.filter((file: MediaFileInput) => file.draftId !== draftId), this.date)
  }

  async pickMore(): Promise<void> {
    if (this.blocked() || this.loadFailed || this.remaining() <= 0) {
      return
    }
    this.picking = true
    this.errorMsg = ''
    const before = this.drafts.slice()
    const previousDate = this.date
    let inputs: MediaFileInput[] = []
    try {
      const picker = new MediaPicker(getContext(this) as common.UIAbilityContext)
      inputs = MediaPicker.toMediaInputs(await picker.pickMedia(this.remaining()))
      if (!this.current()) {
        return
      }
      const merged = appendUniqueMedia(before, inputs, MAX_MEDIA_PICK)
      if (merged.duplicateIds.length > 0) {
        this.triggerDuplicateFlash(merged.duplicateIds)
      }
      const notice = picker.warning || duplicateMediaNotice(merged.skipped)
      if (notice.length > 0) {
        this.showNotice(notice)
      }
      if (before.length === merged.files.length) {
        return
      }
      let date = this.date
      if (before.length === 0) {
        const first = merged.files[0]
        const iso = await MediaTakenDateReader.readIsoDate(first.cachePath, first.isVideo)
        if (!this.current()) {
          return
        }
        date = iso && this.date === previousDate ? iso : this.date
      }
      await this.replaceDrafts(merged.files, date)
      inputs = []
    } catch (e) {
      if (this.current()) {
        this.errorMsg = e instanceof Error ? e.message : '选择媒体失败'
      }
    } finally {
      for (const input of inputs) {
        await MediaFileAccess.removePicked(input)
      }
      if (this.current()) {
        this.picking = false
      }
    }
  }

  private oversizeNotice(imageOver: boolean, videoOver: boolean): string {
    if (imageOver && videoOver) {
      return '有照片或视频尺寸过大。照片请上传 30MB 以下，视频请上传 200MB 以下'
    }
    if (videoOver) {
      return '有视频尺寸过大，请上传 200MB 以下的视频'
    }
    return '有照片尺寸过大，请上传 30MB 以下的图片'
  }

  private snapshotKey(): string {
    return JSON.stringify([this.caption, this.date, this.vm.data.coupleLinkId ?? '',
      this.drafts.map((item: MediaFileInput) => item.draftId).join('|')])
  }

  private clearCommitted(): void {
    this.drafts = []
    this.caption = ''
    this.date = this.vm.todayIso()
    this.resumed = false
  }

  async save(confirmed: boolean = false): Promise<void> {
    if (this.drafts.length === 0 || this.blocked() || this.loadFailed || !this.page.visible) {
      return
    }
    const files = this.drafts.slice()
    const caption = this.caption.trim()
    const date = this.date.length > 0 ? this.date : this.vm.todayIso()
    const parsedDate = DateUtils.parseDate(date)
    if (Number.isNaN(parsedDate.getTime())) {
      this.errorMsg = '日期无效'
      return
    }
    let imageOver = false
    let videoOver = false
    let firstId = ''
    for (let i = 0; i < files.length; i++) {
      const problem = TimelineDraftStore.problem(files[i])
      if (problem !== null) {
        if (firstId.length === 0) {
          firstId = files[i].draftId
        }
        if (files[i].isVideo) {
          videoOver = true
        } else {
          imageOver = true
        }
      }
    }
    if (imageOver || videoOver) {
      this.problemId = firstId
      const summary = this.oversizeNotice(imageOver, videoOver)
      this.errorMsg = summary
      AppDialog.toast(summary)
      return
    }
    this.saving = true
    this.problemId = ''
    this.errorMsg = ''
    this.sameDayOpen = false
    const snapshot = this.snapshotKey()
    const epoch = this.page.epoch
    try {
      const stored = await this.persist(files, date)
      if (!this.current() || !this.page.current(epoch) || snapshot !== this.snapshotKey()) {
        return
      }
      if (this.vm.data.linked && (!confirmed || this.sameDaySnapshot !== snapshot)) {
        const items = await this.vm.partnerTimelinesOnDate(date)
        if (!this.current() || !this.page.current(epoch) || snapshot !== this.snapshotKey()) {
          return
        }
        if (items.length > 0 && items[0].id.length > 0) {
          this.sameDaySnapshot = snapshot
          this.sameDayId = items[0].id
          this.sameDayCaption = items[0].caption
          this.sameDayCount = items.length
          this.sameDayOpen = true
          return
        }
      }
      await this.vm.addMedia(stored, caption, date)
      if (this.current()) {
        if (this.page.current(epoch)) {
          this.active = false
          this.page.back(epoch)
        } else {
          this.clearCommitted()
        }
      }
    } catch (e) {
      if (this.current()) {
        this.errorMsg = e instanceof Error ? e.message : '无法创建上传任务，请重试'
        AppDialog.toast(this.errorMsg)
      }
    } finally {
      if (this.current()) {
        this.saving = false
      }
    }
  }

  private createAnyway(): void {
    void this.save(true)
  }

  private browsePartner(): void {
    const id = this.sameDayId
    if (id.length === 0) {
      this.sameDayOpen = false
      return
    }
    void this.close(false, id)
  }

  private sameDayMessage(): string {
    const lead = this.sameDayCount > 1
      ? `这一天，TA 一共轻轻留下了 ${this.sameDayCount} 段时光。先带你去最近的一段。`
      : '这一天，TA 已经轻轻留下了一段时光。'
    const raw = this.sameDayCaption.trim()
    let quote = ''
    if (raw.length > 0) {
      const shown = raw.length <= 36 ? raw : `${raw.substring(0, 36)}…`
      quote = `\n「${shown}」`
    }
    return `${lead}${quote}\n可以直接走进那一段，把你的照片和想说的话补进去。也可以另起一条，把这一天再写一遍。`
  }

  private draftPreview(item: MediaFileInput): string {
    if (item.previewPath.length > 0) {
      return item.previewPath
    }
    return item.isVideo ? '' : item.cachePath
  }

  private previewSrc(path: string): string {
    if (path.startsWith('file://') || path.startsWith('data:')) {
      return path
    }
    return `file://${path}`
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
