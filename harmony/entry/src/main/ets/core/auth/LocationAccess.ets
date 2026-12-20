/**
 * 去哪玩使用定位前申请权限，并对齐安卓：需要精确定位才继续读取当前位置。
 */
import { abilityAccessCtrl, bundleManager, common } from '@kit.AbilityKit'

const PRECISE_LOCATION = 'ohos.permission.LOCATION'
const APPROXIMATE_LOCATION = 'ohos.permission.APPROXIMATELY_LOCATION'

export class LocationAccess {
  static preciseGranted(): boolean {
    try {
      const atManager = abilityAccessCtrl.createAtManager()
      const tokenId = bundleManager
        .getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION)
        .appInfo.accessTokenId
      return atManager.checkAccessTokenSync(tokenId, PRECISE_LOCATION) ===
        abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED
    } catch (_e) {
      return false
    }
  }

  static async requestPrecise(context: common.UIAbilityContext): Promise<boolean> {
    if (LocationAccess.preciseGranted()) {
      return true
    }
    try {
      const atManager = abilityAccessCtrl.createAtManager()
      const result = await atManager.requestPermissionsFromUser(context, [
        APPROXIMATE_LOCATION,
        PRECISE_LOCATION,
      ])
      const names = result.permissions
      const grants = result.authResults
      for (let i = 0; i < names.length && i < grants.length; i++) {
        if (names[i] === PRECISE_LOCATION &&
          grants[i] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
          return true
        }
      }
      return LocationAccess.preciseGranted()
    } catch (_e) {
      return false
    }
  }
}
