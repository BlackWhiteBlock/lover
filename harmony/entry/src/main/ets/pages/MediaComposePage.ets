/**
 * Media compose — mirrors Android MediaComposeScreen.
 * FAB opens this page first; picker runs inside (empty-state / continue add).
 */
import { AppDialog, AppNav } from '../core/nav/AppNav'
import { AppViewModel } from '../core/data/AppViewModel'
import { CoupleMood, SoleilMood, Colors, FontSizes, Radii } from '../core/design/Theme'
import type { MoodPalette } from '../core/design/Theme'
import { Fonts } from '../core/design/Fonts'
import { SoftTextField, SoftPrimaryButton, LoverDateField } from '../core/design/SoftInputs'
import { MediaFileInput } from '../core/model/Models'
import { DateUtils } from '../core/util/DateUtils'
import { MediaTakenDateReader } from '../core/media/MediaTakenDateReader'
import { TimelineDraftStore } from '../core/media/TimelineDraftStore'
import { duplicateMediaNotice } from '../core/media/MediaDigest'
import { LoverNoticeBar, NoticeKind } from '../core/design/LoverNotice'
import type { common } from '@kit.AbilityKit'
import { relocateItem } from '../core/util/ListReorder'

const MAX_MEDIA_PICK: number = 20

@Entry
@Component
struct MediaComposePage {
  @State mood: MoodPalette = CoupleMood
  @State caption: string = ''
  @State date: string = ''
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
  @State notice: string = ''
  @State noticeKind: NoticeKind = 'info'
  private dropped: boolean = false
  private noticeTimer: number = -1
  private vm: AppViewModel = AppViewModel.getInstance()

  aboutToAppear(): void {
    this.mood = this.vm.data.linked ? CoupleMood : SoleilMood
    this.date = this.vm.todayIso()
    const context = getContext(this) as common.UIAbilityContext
    const userId = this.vm.data.user?.id ?? 'local'
    const saved = TimelineDraftStore.load(context, userId)
    if (saved !== null) {
      this.caption = saved.caption
      if (saved.date.length > 0) {
        this.date = saved.date
      }
      this.vm.pendingComposeFiles = saved.files
      this.resumed = true
    }
    this.syncDrafts()
    if (this.drafts.length > 0 && !this.resumed) {
      this.prefillDateFromFirst()
    }
  }

  aboutToDisappear(): void {
    if (this.noticeTimer >= 0) {
      clearTimeout(this.noticeTimer)
      this.noticeTimer = -1
    }
    if (!this.dropped) {
      this.persist()
    }
  }

  private syncDrafts(): void {
    this.drafts = [...this.vm.pendingComposeFiles]
    if (!this.dropped) {
      this.persist()
    }
  }

  /**
   * Android: only when list was empty before pick — use first asset taken date.
   * User can still change LoverDateField manually.
   */
  private async prefillDateFromFirst(): Promise<void> {
    const first = this.vm.pendingComposeFiles.length > 0
      ? this.vm.pendingComposeFiles[0]
      : null
    if (!first || first.cachePath.length === 0) {
      return
    }
    try {
      const iso = await MediaTakenDateReader.readIsoDate(first.cachePath, first.isVideo)
      if (iso && iso.length >= 8) {
        this.date = iso
      }
    } catch (_e) {
      // keep current date (usually today)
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
          if (this.drafts.length === 0) {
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
                  }
                  .width('100%')
                  .aspectRatio(1)
                  .clip(true)
                  .border(this.problemId.length > 0 && this.problemId === item.draftId
                    ? { width: 2, color: '#E25C5C', radius: 16 }
                    : { width: 0, color: '#00000000', radius: 16 })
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

      Column() {
        SoftPrimaryButton({
          mood: this.mood,
          label: this.saving ? '上传中…' : '存下这段时光',
          isEnabled: !this.saving && !this.picking && this.drafts.length > 0,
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
            if (!this.saving) {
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
    if (!isSuccess || insertIndex < 0 || from === insertIndex) {
      return
    }
    this.vm.pendingComposeFiles = relocateItem(this.vm.pendingComposeFiles, from, insertIndex)
    this.syncDrafts()
  }

  private userId(): string {
    return this.vm.data.user?.id ?? 'local'
  }

  private persist(): void {
    const context = getContext(this) as common.UIAbilityContext
    TimelineDraftStore.save(context, this.userId(), this.caption, this.date, this.vm.pendingComposeFiles)
  }

  private close(): void {
    if (this.saving) {
      return
    }
    this.persist()
    this.dropped = true
    this.vm.clearComposePending()
    AppNav.back()
  }

  private abandon(): void {
    this.dropped = true
    const context = getContext(this) as common.UIAbilityContext
    TimelineDraftStore.discard(context, this.userId())
    this.vm.clearComposePending()
    this.confirmAbandon = false
    AppNav.back()
  }

  private removeById(draftId: string): void {
    const list = this.vm.pendingComposeFiles
    let idx = -1
    for (let i = 0; i < list.length; i++) {
      if (list[i].draftId === draftId) {
        idx = i
        break
      }
    }
    if (idx >= 0) {
      this.vm.removeComposeFileAt(idx)
      this.syncDrafts()
    }
  }

  async pickMore(): Promise<void> {
    if (this.picking || this.remaining() <= 0) {
      return
    }
    this.picking = true
    this.errorMsg = ''
    const wasEmpty = this.drafts.length === 0
    try {
      const n = await this.vm.pickForCompose(MAX_MEDIA_PICK, true)
      this.syncDrafts()
      const duplicate = duplicateMediaNotice(this.vm.composePickSkipped)
      if (duplicate.length > 0) {
        this.showNotice(duplicate)
      }
      if (n === 0 && this.vm.errorMessage) {
        this.errorMsg = this.vm.errorMessage
        this.vm.errorMessage = null
      }
      // Align Android MediaComposeScreen.mergePicked: prefill only on first batch
      if (wasEmpty && n > 0) {
        await this.prefillDateFromFirst()
      }
    } catch (e) {
      this.errorMsg = e instanceof Error ? e.message : '选择媒体失败'
    } finally {
      this.picking = false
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

  async save(): Promise<void> {
    if (this.drafts.length === 0 || this.saving) {
      return
    }
    const files = [...this.vm.pendingComposeFiles]
    const caption = this.caption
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
    if (this.vm.data.linked) {
      this.saving = true
      const items = await this.vm.partnerTimelinesOnDate(date)
      if (items.length > 0 && items[0].id.length > 0) {
        this.sameDayId = items[0].id
        this.sameDayCaption = items[0].caption
        this.sameDayCount = items.length
        this.sameDayOpen = true
        this.saving = false
        return
      }
      this.saving = false
    }
    this.commitSave(files, caption, date)
  }

  private commitSave(files: MediaFileInput[], caption: string, date: string): void {
    this.problemId = ''
    this.errorMsg = ''
    this.sameDayOpen = false
    this.persist()
    const before = this.vm.pendingMediaUploads.length
    this.vm.addMedia(files, caption, date)
    if (this.vm.pendingMediaUploads.length === before) {
      this.errorMsg = this.vm.errorMessage ?? '上传失败'
      return
    }
    this.dropped = true
    AppNav.back()
  }

  private createAnyway(): void {
    const files = [...this.vm.pendingComposeFiles]
    const caption = this.caption
    const date = this.date.length > 0 ? this.date : this.vm.todayIso()
    this.sameDayOpen = false
    this.commitSave(files, caption, date)
  }

  private browsePartner(): void {
    const id = this.sameDayId
    if (id.length === 0) {
      this.sameDayOpen = false
      return
    }
    this.persist()
    this.dropped = true
    this.sameDayOpen = false
    AppNav.replaceMediaDetail(id)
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
    return item.cachePath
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
