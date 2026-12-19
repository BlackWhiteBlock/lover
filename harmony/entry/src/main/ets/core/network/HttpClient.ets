/**
 * HTTP client wrapper using @ohos.net.http.
 * Provides token injection and automatic 401 refresh (with retry cap).
 */
import http from '@ohos.net.http'
import { Constants } from '../../common/Constants'
import { BackendException } from './NetworkErrors'
import type { JsonObject } from '../model/Models'

export type TokenProvider = () => string | null
export type TokenSaver = (accessToken: string, refreshToken: string) => Promise<void>
export type SessionClearer = () => Promise<void>

const MAX_AUTH_RETRY = 1

export class HttpClient {
  private tokenProvider: TokenProvider
  private getRefreshToken: () => string | null = () => null
  private sessionEpoch: () => number
  private tokenSaver: TokenSaver | null = null
  private sessionClearer: SessionClearer | null = null
  private refreshEpoch: number = -1
  private refreshTask: Promise<string> | null = null

  constructor(tokenProvider: TokenProvider, getRefreshToken: () => string | null, sessionEpoch: () => number) {
    this.tokenProvider = tokenProvider
    this.getRefreshToken = getRefreshToken
    this.sessionEpoch = sessionEpoch
  }

  setRefreshHandlers(
    saver: TokenSaver,
    clearer: SessionClearer,
  ): void {
    this.tokenSaver = saver
    this.sessionClearer = clearer
  }

  private buildAuthHeaders(
    extra?: Record<string, string>,
    withJsonContentType: boolean = true,
  ): Record<string, string> {
    const headers: Record<string, string> = {}
    if (withJsonContentType) {
      headers['Content-Type'] = 'application/json'
    }
    headers['Accept'] = 'application/json, text/plain, */*'
    const token = this.tokenProvider()
    if (token && token.length > 0) {
      headers['Authorization'] = `Bearer ${token}`
    }
    if (extra) {
      const keys = Object.keys(extra)
      for (const k of keys) {
        headers[k] = extra[k]
      }
    }
    return headers
  }

  private encodeQuery(queryParams: Map<string, string>): string {
    const parts: string[] = []
    queryParams.forEach((value: string, key: string) => {
      parts.push(`${encodeURIComponent(key)}=${encodeURIComponent(value)}`)
    })
    return parts.join('&')
  }

  private async doRequest(
    url: string,
    method: http.RequestMethod | string,
    body?: string,
    extraHeaders?: Record<string, string>,
    authRetry: number = 0,
    withJsonContentType: boolean = true,
  ): Promise<JsonObject> {
    const fullUrl = url.startsWith('http') ? url : `${Constants.API_BASE_URL}${url}`
    const epoch = this.sessionEpoch()
    const sentToken = this.tokenProvider()
    const headers = this.buildAuthHeaders(extraHeaders, withJsonContentType)
    try {
      const options: http.HttpRequestOptions = {
        method: method as http.RequestMethod,
        header: headers,
        connectTimeout: 30000,
        readTimeout: 30000,
      }
      if (body !== undefined) {
        options.extraData = body
      }
      const response = await this.requestOnce(fullUrl, options)
      this.checkEpoch(epoch)

      const respData = response.result as string
      if (response.responseCode === 401) {
        if (authRetry >= MAX_AUTH_RETRY) {
          throw new BackendException('UNAUTHORIZED', '访问令牌无效或已过期')
        }
        let newToken: string | null = null
        try {
          newToken = sentToken !== this.tokenProvider() ? this.tokenProvider() : await this.tryRefresh(epoch)
        } catch (refreshError) {
          if (refreshError instanceof BackendException && refreshError.code === 'REFRESH_UNAVAILABLE') {
            throw new BackendException('NETWORK_ERROR', '暂时无法刷新会话，请稍后再试')
          }
          if (refreshError instanceof BackendException && refreshError.code === 'REFRESH_REJECTED') {
            throw new BackendException('UNAUTHORIZED', '会话已失效，请重新登录')
          }
          if (refreshError instanceof BackendException) {
            throw refreshError
          }
          throw new BackendException('NETWORK_ERROR', '暂时无法刷新会话，请稍后再试')
        }
        if (newToken) {
          this.checkEpoch(epoch)
          return this.doRequest(url, method, body, extraHeaders, authRetry + 1, withJsonContentType)
        }
        throw new BackendException('UNAUTHORIZED', '访问令牌无效或已过期')
      }
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw this.parseError(respData, response.responseCode, this.methodName(method), this.requestTarget(url))
      }
      if (!respData || respData.length === 0) {
        return {} as JsonObject
      }
      return JSON.parse(respData) as JsonObject
    } catch (e) {
      if (e instanceof BackendException) throw e
      throw new BackendException('NETWORK_ERROR', '无法连接服务器，请检查网络')
    }
  }

  private parseError(respData: string, statusCode: number, method: string, target: string): BackendException {
    const detail = this.failureDetail(method, target, respData)
    try {
      const parsed = JSON.parse(respData) as JsonObject
      const apiError = parsed.error as JsonObject
      if (apiError) {
        const headline = (apiError.message as string) ?? `服务器请求失败（${statusCode}）`
        return new BackendException(
          (apiError.code as string) ?? `HTTP_${statusCode}`,
          detail.length > 0 ? `${headline}\n${detail}` : headline
        )
      }
    } catch (_e) {
      // ignore parse error
    }
    const headline = `服务器请求失败（${statusCode}）`
    return new BackendException(
      `HTTP_${statusCode}`,
      detail.length > 0 ? `${headline}\n${detail}` : headline
    )
  }

  private methodName(method: http.RequestMethod | string): string {
    if (method === http.RequestMethod.GET) return 'GET'
    if (method === http.RequestMethod.POST) return 'POST'
    if (method === http.RequestMethod.PUT) return 'PUT'
    if (method === http.RequestMethod.DELETE) return 'DELETE'
    return 'HTTP'
  }

  private requestTarget(url: string): string {
    const noQuery = url.split('?')[0]
    return noQuery
  }

  private failureDetail(method: string, target: string, body: string): string {
    const where = `${method} ${target}`.trim()
    let text = body.replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim()
    if (text.length > 120) {
      text = text.substring(0, 120)
    }
    if (where.length === 0) return text
    if (text.length === 0) return where
    return `${where}\n${text}`
  }

  private async requestOnce(url: string, options: http.HttpRequestOptions): Promise<http.HttpResponse> {
    const req = http.createHttp()
    try {
      return await req.request(url, options)
    } finally {
      try { req.destroy() } catch (_e) { console.warn('HTTP 请求资源释放失败') }
    }
  }

  private checkEpoch(epoch: number): void {
    if (epoch !== this.sessionEpoch()) {
      throw new BackendException('SESSION_CHANGED', '登录状态已变更')
    }
  }

  /** 同一登录代次共享一次刷新，所有调用方共享成功、失败和取消。 */
  private async tryRefresh(epoch: number): Promise<string | null> {
    this.checkEpoch(epoch)
    const refreshToken = this.getRefreshToken()
    if (!refreshToken || !this.tokenSaver) return null
    if (this.refreshTask && this.refreshEpoch === epoch) return this.refreshTask
    const task = this.rotate(epoch, refreshToken, this.tokenSaver)
    this.refreshTask = task
    this.refreshEpoch = epoch
    try {
      return await task
    } finally {
      if (this.refreshTask === task) this.refreshTask = null
    }
  }

  private async rotate(epoch: number, refreshToken: string, save: TokenSaver): Promise<string> {
    const body: JsonObject = { refreshToken }
    const headers: Record<string, string> = { 'Content-Type': 'application/json' }
    const response = await this.requestOnce(`${Constants.API_BASE_URL}api/auth/refresh`, {
      method: http.RequestMethod.POST,
      header: headers,
      extraData: JSON.stringify(body),
      connectTimeout: 30000,
      readTimeout: 30000,
    })
    this.checkEpoch(epoch)
    if (this.getRefreshToken() !== refreshToken) {
      throw new BackendException('SESSION_CHANGED', '登录状态已变更')
    }
    if (response.responseCode === 401 || response.responseCode === 403) {
      await this.sessionClearer?.()
      throw new BackendException('REFRESH_REJECTED', '会话已失效，请重新登录')
    }
    if (response.responseCode < 200 || response.responseCode >= 300) {
      throw new BackendException('REFRESH_UNAVAILABLE', '暂时无法刷新会话，请稍后再试')
    }
    const data = JSON.parse(response.result as string) as JsonObject
    const access = data.accessToken
    const refresh = data.refreshToken
    if (typeof access !== 'string' || !access || typeof refresh !== 'string' || !refresh) {
      throw new BackendException('REFRESH_UNAVAILABLE', '暂时无法刷新会话，请稍后再试')
    }
    await save(access, refresh)
    return access
  }

  async get<T>(url: string, queryParams?: Map<string, string>): Promise<T> {
    let finalUrl = url
    if (queryParams && queryParams.size > 0) {
      finalUrl = `${url}?${this.encodeQuery(queryParams)}`
    }
    const result = await this.doRequest(finalUrl, http.RequestMethod.GET)
    return result as T
  }

  async post<T>(url: string, data?: Object, headers?: Record<string, string>): Promise<T> {
    // Harmony 的请求会带上 Content-Type: application/json。
    // 没有 body 时 Fastify 抛出 FST_ERR_CTP_EMPTY_JSON_BODY，错误处理会把它变成 500「服务器内部错误」。
    // 接受/拒绝邀约这类无业务字段的 POST 也要带一个空对象。
    const body = data ? JSON.stringify(data) : '{}'
    const result = await this.doRequest(url, http.RequestMethod.POST, body, headers)
    return result as T
  }

  async patch<T>(url: string, data?: Object): Promise<T> {
    const body = data ? JSON.stringify(data) : undefined
    // 部分 Harmony SDK 的 RequestMethod.PATCH 为 undefined，会退化成 GET，
    // 并把 JSON body 拼进 query（日志：GET /api/me?{"avatarAssetId":"..."}），且仍返回 200。
    // 因此鸿蒙更新接口统一走 POST；后端对同路径同时挂载了 POST 别名。
    const result = await this.doRequest(url, http.RequestMethod.POST, body)
    return result as T
  }

  async put<T>(url: string, data?: Object): Promise<T> {
    const body = data ? JSON.stringify(data) : undefined
    const result = await this.doRequest(url, http.RequestMethod.PUT, body)
    return result as T
  }

  async delete<T>(url: string): Promise<T> {
    // Harmony @ohos.net.http often still attaches Content-Type: application/json on DELETE.
    // Fastify then throws FST_ERR_CTP_EMPTY_JSON_BODY when the body is empty.
    // Send a no-op JSON object (backend DELETE handlers ignore the body).
    const result = await this.doRequest(
      url,
      http.RequestMethod.DELETE,
      '{}',
      undefined,
      0,
      true,
    )
    return result as T
  }
}
