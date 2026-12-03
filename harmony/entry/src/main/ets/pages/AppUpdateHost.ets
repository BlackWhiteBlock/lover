/**
 * 打开 App 后检查已发布版本。鸿蒙安装包在七牛 app-releases 目录，下载后交给系统安装。
 */
import http from '@ohos.net.http'
import { fileIo as fs } from '@kit.CoreFileKit'
import { fileUri } from '@kit.CoreFileKit'
import { common, bundleManager, Want } from '@kit.AbilityKit'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { Constants } from '../common/Constants'
import { Colors, FontSizes } from '../core/design/Theme'
import { Fonts } from '../core/design/Fonts'

class UpdateOffer {
  force: boolean = false
  versionName: string = ''
  versionCode: number = 0
  notes: string = ''
  downloadUrl: string = ''
  fileSize: number = 0
  sha256: string = ''
  storeUrl: string = ''
}

class UpdateGate {
  static checked: boolean = false
  static dismissedCode: number = -1
  static offer: UpdateOffer | null = null
}

@Component
export struct AppUpdateHost {
  @State phase: string = 'hidden'
  @State progress: number = -1
  @State error: string = ''
  @State versionName: string = ''
  @State notes: string = ''
  @State force: boolean = false
  private busy: boolean = false
  private savedPath: string = ''

  aboutToAppear(): void {
    void this.check()
  }

  build() {
    if (this.phase !== 'hidden') {
      Column() {
        Column() {
          Text('发现新版本')
            .fontSize(FontSizes.titleLarge)
            .fontFamily(Fonts.GARAMOND)
            .fontColor(Colors.deepRose)
            .width('100%')
          if (this.versionName.length > 0) {
            Text(this.versionName)
              .fontSize(FontSizes.bodyMedium)
              .fontFamily(Fonts.LATO)
              .fontColor(Colors.rose)
              .margin({ top: 6 })
              .width('100%')
          }
          if (this.notes.length > 0) {
            Text(this.notes)
              .fontSize(FontSizes.bodyMedium)
              .fontFamily(Fonts.LATO)
              .fontColor(Colors.stone)
              .margin({ top: 12 })
              .width('100%')
          }
          if (this.progress >= 0) {
            Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
              .color(Colors.rose)
              .width('100%')
              .margin({ top: 16 })
            Text(this.progress >= 100 ? '正在打开安装' : `正在下载 ${this.progress}%`)
              .fontSize(FontSizes.bodySmall)
              .fontColor(Colors.stone)
              .margin({ top: 8 })
              .width('100%')
          }
          if (this.error.length > 0) {
            Text(this.error)
              .fontSize(FontSizes.bodySmall)
              .fontColor(Colors.deepRose)
              .margin({ top: 12 })
              .width('100%')
          }
          Row() {
            if (!this.force && this.progress < 0) {
              Button('稍后再说')
                .height(44)
                .backgroundColor(Color.Transparent)
                .fontColor(Colors.stone)
                .fontSize(FontSizes.bodyMedium)
                .onClick(() => {
                  const offer = UpdateGate.offer
                  if (offer !== null) {
                    UpdateGate.dismissedCode = offer.versionCode
                  }
                  this.phase = 'hidden'
                })
            }
            Button(this.savedPath.length > 0 ? '继续安装' : '立即更新')
              .height(44)
              .backgroundColor(Color.Transparent)
              .fontColor(Colors.rose)
              .fontSize(16)
              .margin({ left: 8 })
              .onClick(() => { void this.confirm() })
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
          .margin({ top: 8 })
        }
        .width('86%')
        .padding(22)
        .backgroundColor(Colors.warmBackground)
        .borderRadius(28)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor('rgba(74,42,50,0.28)')
    }
  }

  private async check(): Promise<void> {
    if (!UpdateGate.checked) {
      UpdateGate.checked = true
      try {
        const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT)
        UpdateGate.offer = await loadOffer(info.versionCode)
      } catch (_e) {
        UpdateGate.offer = null
      }
    }
    const offer = UpdateGate.offer
    if (offer === null) return
    if (!offer.force && offer.versionCode === UpdateGate.dismissedCode) return
    this.force = offer.force
    this.versionName = offer.versionName
    this.notes = offer.notes
    this.phase = 'offer'
  }

  private async confirm(): Promise<void> {
    if (this.busy) return
    const offer = UpdateGate.offer
    if (offer === null) return
    this.busy = true
    this.error = ''
    try {
      if (this.savedPath.length > 0) {
        await this.openPackage(this.savedPath, offer.storeUrl)
        return
      }
      if (offer.downloadUrl.length === 0) {
        await this.openLink(offer.storeUrl)
        if (!offer.force) this.phase = 'hidden'
        return
      }
      this.progress = 0
      const path = await this.download(offer)
      this.savedPath = path
      this.progress = -1
      await this.openPackage(path, offer.storeUrl)
    } catch (e) {
      this.progress = -1
      this.error = e instanceof Error ? e.message : '下载失败，请稍后再试'
    } finally {
      this.busy = false
    }
  }

  private async download(offer: UpdateOffer): Promise<string> {
    const context = getContext(this) as common.UIAbilityContext
    const req = http.createHttp()
    const total = offer.fileSize
    req.on('dataReceiveProgress', (info: http.DataReceiveProgressInfo) => {
      const size = info.totalSize > 0 ? info.totalSize : total
      if (size > 0) {
        this.progress = Math.min(99, Math.floor(info.receiveSize * 100 / size))
      }
    })
    const response = await req.request(offer.downloadUrl, {
      method: http.RequestMethod.GET,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: 30000,
      readTimeout: 300000,
    })
    req.destroy()
    if (response.responseCode < 200 || response.responseCode >= 300) {
      throw new Error('下载失败')
    }
    const bytes = new Uint8Array(response.result as ArrayBuffer)
    const actual = await sha256Hex(bytes)
    if (actual !== offer.sha256) {
      throw new Error('安装包校验失败')
    }
    const dir = `${context.cacheDir}/update`
    try {
      fs.mkdirSync(dir)
    } catch (_e) {
      // 目录已存在
    }
    const path = `${dir}/lover-update.hap`
    try {
      fs.unlinkSync(path)
    } catch (_e) {
      // 第一次下载
    }
    const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE)
    fs.writeSync(file.fd, bytes.buffer)
    fs.closeSync(file)
    this.progress = 100
    return path
  }

  private async openPackage(path: string, storeUrl: string): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext
    try {
      const want: Want = {
        action: 'ohos.want.action.viewData',
        uri: fileUri.getUriFromPath(path),
        type: 'application/hap',
        flags: 1,
      }
      await context.startAbility(want)
    } catch (_e) {
      await this.openLink(storeUrl.length > 0 ? storeUrl : '')
      if (storeUrl.length === 0) {
        throw new Error('没有打开安装页面')
      }
    }
  }

  private async openLink(url: string): Promise<void> {
    if (!url.startsWith('https://')) return
    const context = getContext(this) as common.UIAbilityContext
    const want: Want = {
      action: 'ohos.want.action.viewData',
      uri: url,
      entities: ['entity.system.browsable'],
    }
    await context.startAbility(want)
  }
}

async function loadOffer(versionCode: number): Promise<UpdateOffer | null> {
  const base = Constants.API_BASE_URL.endsWith('/') ? Constants.API_BASE_URL : `${Constants.API_BASE_URL}/`
  const req = http.createHttp()
  const response = await req.request(
    `${base}api/app-version?platform=harmony&versionCode=${versionCode}`,
    {
      method: http.RequestMethod.GET,
      header: { Accept: 'application/json' },
      connectTimeout: 20000,
      readTimeout: 20000,
    },
  )
  const text = `${response.result ?? ''}`
  req.destroy()
  if (response.responseCode < 200 || response.responseCode >= 300) return null
  const parsed = JSON.parse(text) as Record<string, Object>
  if (parsed.update !== true) return null
  const offer = new UpdateOffer()
  offer.force = parsed.force === true
  offer.versionName = typeof parsed.versionName === 'string' ? parsed.versionName : ''
  offer.versionCode = typeof parsed.versionCode === 'number' ? parsed.versionCode : 0
  offer.notes = typeof parsed.notes === 'string' ? parsed.notes : ''
  offer.downloadUrl = typeof parsed.downloadUrl === 'string' ? parsed.downloadUrl : ''
  offer.fileSize = typeof parsed.fileSize === 'number' ? parsed.fileSize : 0
  offer.sha256 = typeof parsed.sha256 === 'string' ? parsed.sha256 : ''
  offer.storeUrl = typeof parsed.storeUrl === 'string' ? parsed.storeUrl : ''
  return offer
}

async function sha256Hex(bytes: Uint8Array): Promise<string> {
  const md = cryptoFramework.createMd('SHA256')
  await md.update({ data: bytes })
  const result = await md.digest()
  const data = result.data
  let hex = ''
  for (let i = 0; i < data.length; i++) {
    const piece = data[i].toString(16)
    hex += piece.length === 1 ? `0${piece}` : piece
  }
  return hex
}
