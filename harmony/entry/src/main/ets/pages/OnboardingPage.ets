/**
 * Onboarding — aligned with Android OnboardingScreen.
 * 头像可选：空间创建成功后再上传；上传失败不回滚资料。
 */
import { AppNav } from '../core/nav/AppNav'
import { AppViewModel } from '../core/data/AppViewModel'
import { CoupleMood, Colors, FontSizes } from '../core/design/Theme'
import type { MoodPalette } from '../core/design/Theme'
import { Fonts } from '../core/design/Fonts'
import { SoftTextField, SoftChip, SoftPrimaryButton, LoverDateField } from '../core/design/SoftInputs'
import { DateUtils } from '../core/util/DateUtils'
import { MediaFileInput } from '../core/model/Models'
import { MediaPicker } from '../core/media/MediaPicker'
import { AppUpdateHost } from './AppUpdateHost'

@Entry
@Component
struct OnboardingPage {
  @State mood: MoodPalette = CoupleMood
  @State nickname: string = ''
  @State spaceName: string = '我们的小宇宙'
  @State gender: string = 'unspecified'
  @State birthday: string = ''
  @State avatarPreview: string = ''
  @State loading: boolean = false
  @State errorMsg: string = ''
  private vm: AppViewModel = AppViewModel.getInstance()
  private avatarFile: MediaFileInput | null = null

  aboutToAppear(): void {
    if (!this.birthday) {
      const d = new Date()
      d.setFullYear(d.getFullYear() - 20)
      this.birthday = DateUtils.formatDate(d)
    }
  }

  async pickAvatar(): Promise<void> {
    try {
      const picked = await this.vm.pickAvatarPicked()
      if (!picked) {
        return
      }
      const inputs = MediaPicker.toMediaInputs([picked])
      this.avatarFile = inputs.length > 0 ? inputs[0] : null
      if (!this.avatarFile) {
        return
      }
      this.avatarPreview = picked.cachePath.startsWith('file://')
        ? picked.cachePath
        : `file://${picked.cachePath}`
      this.errorMsg = ''
    } catch (e) {
      this.errorMsg = e instanceof Error ? e.message : '选图失败'
    }
  }

  async submit(): Promise<void> {
    this.errorMsg = ''
    if (!this.nickname.trim()) {
      this.errorMsg = '请填写昵称'
      return
    }
    if (!this.birthday) {
      this.errorMsg = '请选择生日'
      return
    }
    const space = this.spaceName.trim().length > 0 ? this.spaceName.trim() : '我们的小宇宙'
    const preview = this.avatarPreview.startsWith('file://') ? this.avatarPreview : ''
    this.loading = true
    try {
      await this.vm.completeOnboarding(
        this.nickname.trim(),
        this.gender,
        this.birthday,
        space,
        this.avatarFile,
        preview,
      )
      AppNav.replace('pages/MainPage')
    } catch (e) {
      this.errorMsg = e instanceof Error ? e.message : '创建失败'
    } finally {
      this.loading = false
    }
  }

  build() {
    Stack() {
    Column() {
      Scroll() {
        Column({ space: 12 }) {
          Text('创建我们的空间')
            .fontSize(FontSizes.headlineMedium)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(this.mood.onSurface)
            .margin({ top: 56 })
            .alignSelf(ItemAlign.Center)

          Text('先完善你的资料，再绑定另一半走进来')
            .fontSize(FontSizes.bodyMedium)
            .fontFamily(Fonts.LATO)
            .fontColor(this.mood.stone)
            .alignSelf(ItemAlign.Center)

          this.avatarPicker()

          SoftTextField({
            mood: this.mood,
            label: '昵称',
            value: $nickname,
            placeholder: '怎么称呼你',
            maxLength: 30,
          })

          Column({ space: 8 }) {
            Text('性别')
              .fontSize(FontSizes.bodySmall)
              .fontFamily(Fonts.LATO)
              .fontColor(this.mood.stone)
              .alignSelf(ItemAlign.Start)
            Row({ space: 8 }) {
              SoftChip({
                mood: this.mood, label: '男', selected: this.gender === 'male',
                onSelect: () => { this.gender = 'male' },
              })
              SoftChip({
                mood: this.mood, label: '女', selected: this.gender === 'female',
                onSelect: () => { this.gender = 'female' },
              })
              SoftChip({
                mood: this.mood, label: '不愿透露', selected: this.gender === 'unspecified',
                onSelect: () => { this.gender = 'unspecified' },
              })
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          LoverDateField({
            mood: this.mood,
            label: '生日',
            value: $birthday,
            maxDate: DateUtils.formatDate(new Date()),
          })

          SoftTextField({
            mood: this.mood,
            label: '空间昵称',
            value: $spaceName,
            placeholder: '我们的小宇宙',
            maxLength: 40,
          })

          if (this.errorMsg) {
            Text(this.errorMsg)
              .fontSize(FontSizes.bodySmall)
              .fontColor(Colors.error)
              .alignSelf(ItemAlign.Start)
          }

          Blank().height(16)

          SoftPrimaryButton({
            mood: this.mood,
            label: this.loading ? '创建中…' : '完成并进入',
            isEnabled: !this.loading && this.nickname.trim().length > 0,
            onTap: () => this.submit(),
          })
          Blank().height(40)
        }
        .width('100%')
        .padding({ left: 24, right: 24, bottom: 24 })
        .constraintSize({ maxWidth: 448 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .linearGradient({
      angle: 180,
      colors: [[this.mood.blush, 0], [this.mood.background, 0.45], [this.mood.background, 1]],
    })
      AppUpdateHost()
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  avatarPicker() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.avatarPreview.length > 0) {
          Image(this.avatarPreview)
            .width(96)
            .height(96)
            .borderRadius(48)
            .objectFit(ImageFit.Cover)
        } else {
          Image($r('app.media.lover_logo'))
            .width(52)
            .height(52)
            .objectFit(ImageFit.Contain)
        }
      }
      .width(96)
      .height(96)
      .borderRadius(48)
      .backgroundColor(this.mood.blush)
      .border({ width: 2, color: this.mood.softOutline })
      .clip(true)

      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.camera'))
          .fontSize(16)
          .fontColor([Colors.white])
      }
      .width(30)
      .height(30)
      .borderRadius(15)
      .backgroundColor(this.mood.soft)
      .border({ width: 2, color: Colors.white })
    }
    .width(96)
    .height(96)
    .margin({ top: 28, bottom: 12 })
    .alignSelf(ItemAlign.Center)
    .onClick(() => this.pickAvatar())
  }
}
