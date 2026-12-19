/**
 * Anniversary compose — Soft form shell aligned with Android.
 */
import { AppNav, AppDialog, AnniversaryComposeParams, finishAction, PageScope } from '../core/nav/AppNav'
import { AppViewModel } from '../core/data/AppViewModel'
import { CoupleMood, SoleilMood, Colors, FontSizes, Radii } from '../core/design/Theme'
import type { MoodPalette } from '../core/design/Theme'
import { Fonts } from '../core/design/Fonts'
import { SoftTextField, SoftChip, SoftPrimaryButton, LoverDateField } from '../core/design/SoftInputs'
import { AnniversaryType } from '../core/model/Models'
import { DateUtils } from '../core/util/DateUtils'

@Entry
@Component
struct AnniversaryComposePage {
  @State mood: MoodPalette = CoupleMood
  @State title: string = ''
  @State date: string = ''
  @State type: AnniversaryType = AnniversaryType.YEARLY
  @State saving: boolean = false
  @State errorMsg: string = ''
  private vm: AppViewModel = AppViewModel.getInstance()
  private editId: string = ''
  private page: PageScope = new PageScope()

  onPageShow(): void { this.page.show() }
  onPageHide(): void { this.page.hide() }
  aboutToDisappear(): void { this.page.dispose() }

  aboutToAppear(): void {
    this.mood = this.vm.data.linked ? CoupleMood : SoleilMood
    const params = AppNav.params<AnniversaryComposeParams>()
    this.editId = params?.id ?? ''
    if (this.editId) {
      const found = this.vm.data.anniversaries.find((a) => a.id === this.editId)
      if (found) {
        this.title = found.title
        this.date = found.date
        this.type = found.type
      }
    } else {
      const d = new Date()
      d.setMonth(d.getMonth() + 1)
      this.date = DateUtils.formatDate(d)
    }
  }

  build() {
    Column() {
      Row() {
        Text('‹')
          .fontSize(28)
          .fontColor(this.mood.accent)
          .width(40)
          .onClick(() => this.page.back())
        Column({ space: 2 }) {
          Text(this.editId ? '编辑纪念日' : '新建纪念日')
            .fontSize(FontSizes.titleLarge)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(this.mood.accent)
          Text(this.editId ? '修改这个重要的日子' :
            (this.mood.solo ? '把重要的日子好好放进日历' : '把重要的日子好好放进我们的日历'))
            .fontSize(FontSizes.labelSmall)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Text('保存')
          .fontSize(FontSizes.bodyMedium)
          .fontFamily(Fonts.LATO)
          .fontColor(this.title.trim().length > 0 && !this.saving ? this.mood.soft : this.mood.stone)
          .opacity(this.title.trim().length > 0 && !this.saving ? 1 : 0.4)
          .padding({ left: 12, right: 4, top: 10, bottom: 10 })
          .onClick(() => {
            if (this.title.trim().length > 0 && !this.saving) {
              finishAction(this.save())
            }
          })
      }
      .width('100%')
      .padding({ left: 12, right: 16, top: 12, bottom: 8 })
      .linearGradient({
        angle: 180,
        colors: [[this.mood.blush, 0], [this.mood.background, 1]],
      })

      Scroll() {
        Column({ space: 18 }) {
          Row({ space: 14 }) {
            Text('♥')
              .fontSize(24)
              .fontColor(this.mood.soft)
              .width(52)
              .height(52)
              .textAlign(TextAlign.Center)
              .backgroundColor('rgba(255,255,255,0.7)')
              .borderRadius(26)
            Column({ space: 4 }) {
              Text('纪念类型')
                .fontSize(FontSizes.bodyLarge)
                .fontFamily(Fonts.LATO)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.mood.accent)
            }
            .alignItems(HorizontalAlign.Start)
          }
            .width('100%')
            .padding(20)
            .backgroundColor(this.mood.blush)
            .borderRadius(28)

          Row({ space: 10 }) {
            SoftChip({
              mood: this.mood, label: '年度纪念',
              selected: this.type === AnniversaryType.YEARLY,
              onSelect: () => { this.type = AnniversaryType.YEARLY },
            })
            SoftChip({
              mood: this.mood, label: '里程碑',
              selected: this.type === AnniversaryType.MILESTONE,
              onSelect: () => { this.type = AnniversaryType.MILESTONE },
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          SoftTextField({
            mood: this.mood,
            label: '纪念日名称',
            value: $title,
            placeholder: '例如：正式在一起',
            maxLength: 30,
          })

          LoverDateField({ mood: this.mood, label: '纪念日期', value: $date })

          if (this.errorMsg) {
            Text(this.errorMsg)
              .fontSize(FontSizes.bodySmall)
              .fontColor(Colors.error)
              .alignSelf(ItemAlign.Start)
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      Column({ space: 10 }) {
        SoftPrimaryButton({
          mood: this.mood,
          label: this.saving ? '保存中…' : '保存',
          isEnabled: !this.saving && this.title.trim().length > 0,
          onTap: () => finishAction(this.save()),
        })
        if (this.editId) {
          Button('删除此纪念日')
            .width('100%')
            .height(48)
            .backgroundColor(Colors.white)
            .fontColor(Colors.error)
            .border({ width: 1, color: Colors.error })
            .borderRadius(Radii.small)
            .enabled(!this.saving)
            .onClick(() => finishAction(this.remove()))
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, bottom: 24, top: 8 })
      .backgroundColor(this.mood.background)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.mood.background)
  }

  async save(): Promise<void> {
    if (!this.page.visible || this.saving || this.title.trim().length === 0) return
    const epoch = this.page.epoch
    this.saving = true
    this.errorMsg = ''
    try {
      if (this.editId) {
        await this.vm.updateAnniversary(this.editId, this.title, this.date, this.type)
      } else {
        await this.vm.addAnniversary(this.title, this.date, this.type)
      }
      this.page.back(epoch)
    } catch (e) {
      if (this.page.disposed) return
      this.errorMsg = e instanceof Error ? e.message : '保存失败'
    } finally {
      if (!this.page.disposed) this.saving = false
    }
  }

  async remove(): Promise<void> {
    if (!this.page.visible || this.saving || !this.editId) return
    const epoch = this.page.epoch
    this.saving = true
    try {
      const ok = await AppDialog.confirm('确认删除', `删除后无法恢复，确定要删除「${this.title}」吗？`)
      if (!ok || !this.page.current(epoch)) return
      await this.vm.deleteAnniversary(this.editId)
      this.page.back(epoch)
    } catch (e) {
      if (this.page.disposed) return
      this.errorMsg = e instanceof Error ? e.message : '删除失败'
    } finally {
      if (!this.page.disposed) this.saving = false
    }
  }
}
