/**
 * Media edit — mirrors Android MediaEditScreen essentials:
 * media grid preview, caption, date (owner), delete (owner).
 */
import { AppNav, AppDialog, MediaDetailParams, PageScope } from '../core/nav/AppNav'
import { AppViewModel } from '../core/data/AppViewModel'
import { CoupleMood, SoleilMood, Colors, FontSizes } from '../core/design/Theme'
import type { MoodPalette } from '../core/design/Theme'
import { Fonts } from '../core/design/Fonts'
import { SoftTextField, SoftPrimaryButton, LoverDateField } from '../core/design/SoftInputs'
import { MediaItem, MediaAssetPart, MediaType, MediaFileInput, MediaEditStep } from '../core/model/Models'
import { DateUtils } from '../core/util/DateUtils'
import { relocateItem } from '../core/util/ListReorder'
import { appendUniqueMedia, duplicateMediaNotice } from '../core/media/MediaDigest'
import { MediaFileAccess } from '../core/media/MediaFileAccess'
import { MediaPicker } from '../core/media/MediaPicker'
import type { common } from '@kit.AbilityKit'
import { LoverNoticeBar, NoticeKind } from '../core/design/LoverNotice'

class EditCell {
  id: string = ''
  url: string = ''
  isVideo: boolean = false
  partId: string = ''
  file: MediaFileInput | null = null
}

@Entry
@Component
struct MediaEditPage {
  @State mood: MoodPalette = CoupleMood
  @State caption: string = ''
  @State date: string = ''
  @State cells: EditCell[] = []
  @State duplicateIds: string[] = []
  @State duplicateFlashOn: boolean = false
  private duplicateFlashTimer: number = -1
  @State saving: boolean = false
  @State deleting: boolean = false
  @State errorMsg: string = ''
  @State isOwner: boolean = false
  @State canEditMedia: boolean = true
  @State canDelete: boolean = false
  @State ready: boolean = false
  @State picking: boolean = false
  @State notice: string = ''
  @State noticeKind: NoticeKind = 'info'
  private noticeTimer: number = -1
  private vm: AppViewModel = AppViewModel.getInstance()
  private mediaId: string = ''
  private originalCaption: string = ''
  private originalDate: string = ''
  private originalOrder: string = ''
  private sourceItem: MediaItem | null = null
  private handedOff: boolean = false
  private active: boolean = false
  private owner: string = ''
  private page: PageScope = new PageScope()

  onPageShow(): void { this.page.show() }
  onPageHide(): void { this.page.hide() }

  aboutToAppear(): void {
    this.active = true
    this.owner = this.vm.data.user?.id ?? ''
    this.mood = this.vm.data.linked ? CoupleMood : SoleilMood
    const params = AppNav.params<MediaDetailParams>()
    this.mediaId = params?.mediaId ?? ''
    this.bootstrap()
  }

  private current(): boolean {
    return this.active && this.owner === (this.vm.data.user?.id ?? '')
  }

  private blocked(): boolean {
    return !this.current() || !this.ready || this.saving || this.deleting || this.picking
  }

  onBackPress(): boolean {
    return this.saving || this.deleting || !this.active
  }

  async bootstrap(): Promise<void> {
    let item: MediaItem | null = this.vm.data.media.find((m: MediaItem) => m.id === this.mediaId) ?? null
    if (!item && this.mediaId.length > 0) {
      item = await this.vm.fetchMediaDetail(this.mediaId)
    }
    if (!this.current()) {
      return
    }
    if (!item) {
      this.mediaId = ''
      this.ready = true
      return
    }
    // Prefer signed originals (same as opening detail)
    try {
      item = await this.vm.openMediaDetail(item)
    } catch (_e) {
      // keep list URLs
    }
    if (!this.current()) {
      return
    }
    this.caption = item.caption
    this.date = item.mediaDate
    this.originalCaption = item.caption
    this.originalDate = item.mediaDate
    const uid = this.vm.data.user?.id ?? ''
    this.isOwner = uid.length > 0 && !!item.uploaderId && item.uploaderId === uid
    this.canEditMedia = true
    this.canDelete = this.isOwner || item.origin === 'outing'
    this.sourceItem = item
    this.cells = this.buildCells(item)
    this.originalOrder = this.orderKey()
    this.ready = true
  }

  private buildCells(item: MediaItem): EditCell[] {
    const assets = MediaItem.sortedAssets(item)
    const out: EditCell[] = []
    for (let i = 0; i < assets.length; i++) {
      const part = assets[i]
      const c = new EditCell()
      c.id = part.id.length > 0 ? part.id : `a_${i}_${part.assetId}`
      c.partId = part.id
      c.isVideo = part.type === MediaType.VIDEO
      c.url = this.partPreview(part)
      out.push(c)
    }
    return out
  }

  private partPreview(part: MediaAssetPart): string {
    return MediaItem.partUrl(part)
  }

  private orderKey(): string {
    const parts: string[] = []
    for (let i = 0; i < this.cells.length; i++) {
      const cell = this.cells[i]
      parts.push(cell.partId.length > 0 ? `p:${cell.partId}` : `n:${cell.id}`)
    }
    return parts.join('|')
  }

  private mediaDirty(): boolean {
    return this.orderKey() !== this.originalOrder
  }

  private dirty(): boolean {
    if (this.caption.trim() !== this.originalCaption.trim()) {
      return true
    }
    if (this.canEditMedia && this.date !== this.originalDate) {
      return true
    }
    if (this.canEditMedia && this.mediaDirty()) {
      return true
    }
    return false
  }

  private remaining(): number {
    return Math.max(0, 20 - this.cells.length)
  }

  private removeCell(cellId: string): void {
    if (this.blocked()) {
      return
    }
    let target: EditCell | null = null
    for (let i = 0; i < this.cells.length; i++) {
      if (this.cells[i].id === cellId) {
        target = this.cells[i]
        break
      }
    }
    if (target === null || !this.canRemove(target)) {
      return
    }
    const next: EditCell[] = []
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

  aboutToDisappear(): void {
    this.active = false
    this.page.dispose()
    if (!this.saving && !this.handedOff) {
      this.cleanup()
    }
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

  private cleanup(): void {
    for (const cell of this.cells) {
      if (cell.file) {
        void MediaFileAccess.removePicked(cell.file)
      }
    }
  }

  build() {
    Stack() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(28)
          .fontColor(this.mood.accent)
          .width(40)
          .onClick(() => {
            if (!this.saving && !this.deleting && this.active && this.page.visible) {
              this.active = false
              this.page.back()
            }
          })
        Column({ space: 2 }) {
          Text('编辑时光')
            .fontSize(FontSizes.titleLarge)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(this.mood.accent)
          Text(this.canEditMedia ? '可修改描述与媒体 · 长按拖动排序' : '仅可修改文字描述')
            .fontSize(FontSizes.labelSmall)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        .padding({ left: 4 })
      }
      .width('100%')
      .padding({ left: 8, right: 8, top: 6, bottom: 6 })

      if (!this.ready) {
        Column() {
          LoadingProgress().width(36).height(36).color(this.mood.soft)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.mediaId.length === 0) {
        Text('找不到这段时光')
          .fontSize(FontSizes.bodyMedium)
          .fontColor(this.mood.stone)
          .margin({ top: 80 })
      } else {
        Scroll() {
          Column({ space: 18 }) {
            // Media grid — Android ReorderableMediaDraftGrid (preview; remove for owner)
            if (this.cells.length === 0) {
              Text('至少需要保留一张照片或视频')
                .fontSize(FontSizes.bodyMedium)
                .fontFamily(Fonts.LATO)
                .fontColor(Colors.error)
                .width('100%')
            } else {
              Column({ space: 8 }) {
                Grid() {
                  ForEach(this.cells, (cell: EditCell) => {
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
                        if (this.canRemove(cell)) {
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
                  }, (cell: EditCell) => cell.id)
                }
                .columnsTemplate('1fr 1fr 1fr')
                .columnsGap(8)
                .rowsGap(8)
                .width('100%')
                .editMode(this.canEditMedia && this.cells.length > 1)
                .supportAnimation(true)
                .onItemDragStart((_event: ItemDragInfo, itemIndex: number) => {
                  return this.editDragPreview(itemIndex)
                })
                .onItemDrop((_event: ItemDragInfo, itemIndex: number, insertIndex: number, isSuccess: boolean) => {
                  this.onEditDrop(itemIndex, insertIndex, isSuccess)
                })

                if (this.canEditMedia && this.cells.length > 1) {
                  Text('长按拖动可调整顺序')
                    .fontSize(FontSizes.bodySmall)
                    .fontFamily(Fonts.LATO)
                    .fontColor(this.mood.stone)
                    .width('100%')
                }
                if (this.canEditMedia && this.remaining() > 0) {
                  Text(this.picking ? '选择中…' : `继续添加（还可 ${this.remaining()} 项）`)
                    .fontSize(FontSizes.bodyMedium)
                    .fontFamily(Fonts.LATO)
                    .fontColor(this.mood.soft)
                    .padding({ top: 4, bottom: 4 })
                    .onClick(() => this.pickMore())
                }
              }
              .width('100%')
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

            if (this.canEditMedia) {
              LoverDateField({
                mood: this.mood,
                label: '记录日期',
                value: $date,
                maxDate: DateUtils.formatDate(new Date()),
              })
              Text('双方都可以修改记录日期')
                .fontSize(FontSizes.bodySmall)
                .fontFamily(Fonts.LATO)
                .fontColor(this.mood.stone)
                .width('100%')
            } else {
              Row() {
                Text('记录日期')
                  .fontSize(FontSizes.bodyMedium)
                  .fontFamily(Fonts.LATO)
                  .fontColor(this.mood.stone)
                Blank()
                Text(this.date)
                  .fontSize(FontSizes.bodyMedium)
                  .fontFamily(Fonts.LATO)
                  .fontColor(this.mood.accent)
                  .fontWeight(FontWeight.Medium)
              }
              .width('100%')
              .padding({ left: 18, right: 18, top: 16, bottom: 16 })
              .backgroundColor(this.mood.softSurface)
              .borderRadius(22)
            }

            if (this.errorMsg.length > 0) {
              Text(this.errorMsg)
                .fontSize(FontSizes.bodySmall)
                .fontColor(Colors.error)
                .width('100%')
            }

            SoftPrimaryButton({
              mood: this.mood,
              label: this.saving ? '保存中…' : '保存',
              isEnabled: !this.blocked() && this.dirty() && this.cells.length > 0,
              onTap: () => {
                this.save()
              },
            })

            if (this.canDelete) {
              Button(this.deleting ? '删除中…' : '删除这段时光')
                .width('100%')
                .height(48)
                .borderRadius(22)
                .backgroundColor(Colors.white)
                .fontColor(Colors.error)
                .border({ width: 1, color: Colors.error })
                .fontFamily(Fonts.LATO)
                .enabled(!this.blocked())
                .onClick(() => this.confirmDelete())
            }
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 12, bottom: 40 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .enabled(!this.blocked())
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.mood.background)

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

  private canRemove(cell: EditCell): boolean {
    if (cell.file !== null) {
      return true
    }
    return this.canEditMedia && this.cells.length > 1
  }

  private cellIndex(id: string): number {
    for (let i = 0; i < this.cells.length; i++) {
      if (this.cells[i].id === id) {
        return i + 1
      }
    }
    return 1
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
  editDragPreview(index: number) {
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

  private onEditDrop(from: number, insertIndex: number, isSuccess: boolean): void {
    if (this.blocked() || !this.canEditMedia || !isSuccess || insertIndex < 0 || from === insertIndex) {
      return
    }
    this.cells = relocateItem(this.cells, from, insertIndex)
  }

  async pickMore(): Promise<void> {
    if (!this.canEditMedia || this.blocked() || this.remaining() <= 0) {
      return
    }
    this.picking = true
    this.errorMsg = ''
    try {
      const picker = new MediaPicker(getContext(this) as common.UIAbilityContext)
      const files = MediaPicker.toMediaInputs(await picker.pickMedia(this.remaining()))
      if (!this.current()) {
        for (const file of files) {
          await MediaFileAccess.removePicked(file)
        }
        return
      }
      if (files.length === 0) {
        return
      }
      const existing: MediaFileInput[] = []
      for (let i = 0; i < this.cells.length; i++) {
        const file = this.cells[i].file
        if (file !== null) {
          existing.push(file)
        }
      }
      const merged = appendUniqueMedia(existing, files, existing.length + this.remaining())
      const next: EditCell[] = []
      for (let i = 0; i < this.cells.length; i++) {
        next.push(this.cells[i])
      }
      const start = existing.length
      for (let i = start; i < merged.files.length; i++) {
        const file = merged.files[i]
        const cell = new EditCell()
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
        this.showNotice(notice)
      }
    } catch (e) {
      if (this.current()) {
        this.errorMsg = e instanceof Error ? e.message : '选择媒体失败'
      }
    } finally {
      if (this.current()) {
        this.picking = false
      }
    }
  }

  private localPreview(file: MediaFileInput): string {
    const path = file.previewPath.length > 0 ? file.previewPath : file.cachePath
    if (path.startsWith('file://') || path.startsWith('http') || path.startsWith('data:')) {
      return path
    }
    return path.length > 0 ? `file://${path}` : ''
  }

  async save(): Promise<void> {
    if (this.blocked() || !this.page.visible || !this.dirty() || this.cells.length === 0) {
      return
    }
    this.saving = true
    this.errorMsg = ''
    const epoch = this.page.epoch
    try {
      const dateToSave = (this.canEditMedia && this.date !== this.originalDate) ? this.date : null
      const canEditAssets = this.canEditMedia && this.mediaDirty()
      const preview = this.buildPreview(dateToSave)
      const files: MediaFileInput[] = []
      for (let i = 0; i < this.cells.length; i++) {
        const file = this.cells[i].file
        if (file) {
          files.push(file)
        }
      }
      this.vm.startMediaEdit(
        preview,
        this.caption.trim(),
        dateToSave,
        canEditAssets ? this.editSteps() : [],
        canEditAssets,
        files,
      )
      this.handedOff = true
      if (this.current() && this.page.current(epoch)) {
        this.active = false
        this.page.back(epoch)
      }
    } catch (e) {
      if (this.current()) {
        this.errorMsg = e instanceof Error ? e.message : '保存失败'
      }
    } finally {
      if (this.current()) {
        this.saving = false
      }
    }
  }

  private buildPreview(dateToSave: string | null): MediaItem {
    const source = this.sourceItem ?? new MediaItem()
    const preview = new MediaItem()
    preview.id = this.mediaId
    preview.caption = this.caption.trim()
    preview.mediaDate = dateToSave ?? this.originalDate
    preview.uploaderId = source.uploaderId
    preview.createdAt = source.createdAt
    preview.updatedAt = source.updatedAt
    preview.origin = source.origin
    preview.outingMeetAt = source.outingMeetAt
    preview.outingCompletedAt = source.outingCompletedAt
    const assets: MediaAssetPart[] = []
    for (let i = 0; i < this.cells.length; i++) {
      const cell = this.cells[i]
      const part = new MediaAssetPart()
      part.sortOrder = i
      if (cell.file) {
        const file = cell.file
        part.id = `local-${i}`
        part.assetId = `local-${i}`
        part.type = file.isVideo ? MediaType.VIDEO : MediaType.IMAGE
        part.url = this.localFileUrl(file.cachePath.length > 0 ? file.cachePath : file.previewPath)
        part.thumbnailUrl = this.localPreview(file)
      } else {
        const remote = this.findRemote(cell.partId)
        part.id = cell.partId
        part.assetId = remote?.assetId ?? cell.partId
        part.type = cell.isVideo ? MediaType.VIDEO : MediaType.IMAGE
        part.thumbnailAssetId = remote?.thumbnailAssetId ?? null
        part.url = (remote?.url && remote.url.length > 0) ? remote.url : cell.url
        part.thumbnailUrl = (remote?.thumbnailUrl && remote.thumbnailUrl.length > 0) ? remote.thumbnailUrl : cell.url
      }
      assets.push(part)
    }
    preview.assets = assets
    return preview
  }

  private findRemote(partId: string): MediaAssetPart | null {
    const assets = this.sourceItem?.assets ?? []
    for (let i = 0; i < assets.length; i++) {
      if (assets[i].id === partId) {
        return assets[i]
      }
    }
    return null
  }

  private localFileUrl(path: string): string {
    if (path.startsWith('file://') || path.startsWith('http') || path.startsWith('data:')) {
      return path
    }
    return path.length > 0 ? `file://${path}` : ''
  }

  async confirmDelete(): Promise<void> {
    if (this.blocked() || !this.page.visible || !this.canDelete || this.mediaId.length === 0) {
      return
    }
    this.deleting = true
    this.errorMsg = ''
    const epoch = this.page.epoch
    try {
      const ok = await AppDialog.confirm(
        '删除这段时光？',
        '将删除整条时光及其中的全部照片/视频，确认删除吗？',
        '删除',
        '取消',
      )
      if (!ok || !this.current() || !this.page.current(epoch)) {
        return
      }
      await this.vm.deleteMedia(this.mediaId)
      if (!this.current() || !this.page.current(epoch)) {
        return
      }
      // 仅在相邻上一页确实是此条详情时跨过它，一次导航完成。
      const router = this.getUIContext().getRouter()
      const top = router.getState()
      if (top.name !== 'MediaEditPage') {
        return
      }
      const previous = top.index > 2 ? router.getStateByIndex(top.index - 1) : undefined
      if (previous?.name === 'MediaDetailPage' && (previous.params as MediaDetailParams)?.mediaId === this.mediaId) {
        router.back(top.index - 2)
      } else {
        this.page.back(epoch)
      }
      this.active = false
    } catch (e) {
      if (this.current()) {
        this.errorMsg = e instanceof Error ? e.message : '删除失败'
        AppDialog.toast(this.errorMsg)
      }
    } finally {
      if (this.current()) {
        this.deleting = false
      }
    }
  }
}
