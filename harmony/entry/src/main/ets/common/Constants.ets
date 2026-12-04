/**
 * Application-wide constants.
 * Mirror of Android's BuildConfig fields.
 *
 * API_BASE_URL 对应 Android gradle.properties 的 LOVER_API_BASE_URL。
 * 调试时可改为本地可达地址；发布前确认指向生产 HTTPS。
 */
export class Constants {
  /** Backend API base URL */
  static readonly API_BASE_URL: string = 'https://api.loverlyy.space/'

  /**
   * 为 true 时，网络失败会把接口地址显示在错误文案里，方便排查。
   * 上架包保持 false，避免把地址暴露给用户。
   */
  static readonly DEBUG: boolean = false

  /** Media page size for cursor pagination */
  static readonly MEDIA_PAGE_SIZE: number = 30
}
