/**
 * In-memory app state + encrypted session-token storage.
 *
 * AppState contains private profile, couple and outing data, so it must never be
 * serialized into Preferences. Only the two session tokens survive process
 * death, protected by Asset Store.
 */
import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'
import { asset } from '@kit.AssetStoreKit'
import { util } from '@kit.ArkTS'
import { BusinessError } from '@kit.BasicServicesKit'
import { AppState, JsonMap } from '../model/Models'

const PREF_NAME = 'lover_session'
const STATE_KEY = 'app_state_v2'
const SESSION_REVOKED_KEY = 'session_revoked_v1'
const TOKEN_ALIAS = 'lover_session_tokens_v1'

export class TokenStore {
  private _state: AppState = new AppState()
  private context: common.ApplicationContext | null = null
  private sessionEpoch: number = 0
  onSessionChanged: (() => void) | null = null

  get epoch(): number { return this.sessionEpoch }

  invalidatePending(): void {
    this.sessionEpoch++
    this.onSessionChanged?.()
  }

  get state(): AppState {
    return this._state
  }

  get snapshot(): AppState {
    return this._state
  }

  init(context: common.UIAbilityContext): void {
    this.context = context.getApplicationContext()
    if (this.isSessionRevoked()) {
      this.removeLegacyPlaintextState(context)
      try {
        this.removeSecureTokens()
        this.markSessionRevoked(false)
      } catch (_e) {
        // Keep the tombstone: encrypted tokens must not restore a logged-out session.
      }
      this._state.sessionLoaded = true
      return
    }
    const secure = this.readSecureTokens()
    const migrated = this.removeLegacyPlaintextState(context)
    this._state.accessToken = secure?.accessToken ?? migrated?.accessToken ?? null
    this._state.refreshToken = secure?.refreshToken ?? migrated?.refreshToken ?? null
    // Best-effort migration. The legacy plaintext has already been removed.
    if (!secure && migrated?.accessToken && migrated.refreshToken) {
      try {
        this.writeSecureTokens(migrated.accessToken, migrated.refreshToken)
      } catch (_e) {
        // Keep this process signed in; a failed secure write may require login next launch.
      }
    }
    this._state.sessionLoaded = true
  }

  update(transform: (state: AppState) => AppState): void {
    const next = transform(this._state)
    next.loading = false
    next.sessionLoaded = true
    this._state = next
  }

  async saveTokens(accessToken: string, refreshToken: string): Promise<void> {
    this.writeSecureTokens(accessToken, refreshToken)
    this.markSessionRevoked(false)
    this._state = new AppState()
    this.invalidatePending()
    this.update((s) => {
      s.accessToken = accessToken
      s.refreshToken = refreshToken
      s.sessionReady = false
      return s
    })
  }

  async rotateTokens(accessToken: string, refreshToken: string): Promise<void> {
    this.writeSecureTokens(accessToken, refreshToken)
    this._state.accessToken = accessToken
    this._state.refreshToken = refreshToken
  }

  async clearSession(): Promise<void> {
    this.markSessionRevoked(true)
    try {
      this.removeSecureTokens()
      this.markSessionRevoked(false)
    } catch (_e) {
      // The persisted tombstone prevents this encrypted token from restoring.
    } finally {
      this._state = new AppState()
      this._state.sessionLoaded = true
      this.invalidatePending()
    }
  }

  private bytes(value: string): Uint8Array {
    return new util.TextEncoder().encodeInto(value)
  }

  private text(value: Uint8Array): string {
    return util.TextDecoder.create('utf-8', { ignoreBOM: true })
      .decodeToString(value, { stream: false })
  }

  private tokenQuery(): asset.AssetMap {
    const query: asset.AssetMap = new Map()
    query.set(asset.Tag.ALIAS, this.bytes(TOKEN_ALIAS))
    return query
  }

  private readSecureTokens(): JsonMap | null {
    const query = this.tokenQuery()
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL)
    let result: asset.AssetMap[]
    try {
      result = asset.querySync(query)
    } catch (error) {
      if ((error as BusinessError).code === 24000002) return null
      // 系统服务暂不可用时交给启动页重试，不能误判成退出登录。
      throw new Error('无法读取登录状态，请稍后重试')
    }
    if (result.length === 0) return null
    try {
      const secret = result[0].get(asset.Tag.SECRET) as Uint8Array
      const record = JSON.parse(this.text(secret)) as JsonMap
      if (typeof record.accessToken !== 'string' || !record.accessToken ||
        typeof record.refreshToken !== 'string' || !record.refreshToken) return null
      return record
    } catch (_e) {
      return null
    }
  }

  private secureAssetExists(): boolean {
    const query = this.tokenQuery()
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ATTRIBUTES)
    try {
      return asset.querySync(query).length > 0
    } catch (_e) {
      return false
    }
  }

  private writeSecureTokens(accessToken: string, refreshToken: string): void {
    const value: JsonMap = {}
    value.accessToken = accessToken
    value.refreshToken = refreshToken
    const secret = this.bytes(JSON.stringify(value))
    if (this.secureAssetExists()) {
      const updates: asset.AssetMap = new Map()
      updates.set(asset.Tag.SECRET, secret)
      asset.updateSync(this.tokenQuery(), updates)
    } else {
      const attributes: asset.AssetMap = new Map()
      attributes.set(asset.Tag.ALIAS, this.bytes(TOKEN_ALIAS))
      attributes.set(asset.Tag.SECRET, secret)
      asset.addSync(attributes)
    }
  }

  private removeSecureTokens(): void {
    try {
      asset.removeSync(this.tokenQuery())
    } catch (error) {
      const err = error as BusinessError
      if (err.code !== 24000002) {
        const message = err.message !== undefined && err.message.length > 0
          ? err.message
          : `删除安全令牌失败（${err.code}）`
        throw new Error(message)
      }
    }
  }

  private isSessionRevoked(): boolean {
    if (this.context === null) return false
    const prefs = preferences.getPreferencesSync(this.context, { name: PREF_NAME })
    return prefs.getSync(SESSION_REVOKED_KEY, false) as boolean
  }

  private markSessionRevoked(revoked: boolean): void {
    if (this.context === null) return
    const prefs = preferences.getPreferencesSync(this.context, { name: PREF_NAME })
    if (revoked) {
      prefs.putSync(SESSION_REVOKED_KEY, true)
    } else {
      prefs.deleteSync(SESSION_REVOKED_KEY)
    }
    prefs.flushSync()
  }

  /**
   * Removes pre-fix plaintext immediately and returns only the tokens needed for
   * one-time migration. Profile, couple, media and outing snapshots are dropped.
   */
  private removeLegacyPlaintextState(context: common.UIAbilityContext): JsonMap | null {
    const prefs = preferences.getPreferencesSync(context, { name: PREF_NAME })
    const raw = prefs.getSync(STATE_KEY, '') as string
    if (!raw) return null
    prefs.deleteSync(STATE_KEY)
    prefs.flushSync()
    try {
      const parsed = JSON.parse(raw) as JsonMap
      const result: JsonMap = {}
      result.accessToken = (parsed.accessToken as string | null) ?? null
      result.refreshToken = (parsed.refreshToken as string | null) ?? null
      return result
    } catch (_e) {
      return null
    }
  }
}
