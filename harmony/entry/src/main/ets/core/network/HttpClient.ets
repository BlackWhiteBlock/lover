/**
 * HTTP client wrapper using @ohos.net.http.
 * Provides token injection and automatic 401 refresh (with retry cap).
 */
import http from '@ohos.net.http'
import { Constants } from '../../common/Constants'
import { BackendException } from './NetworkErrors'
import type { TokenResponse, JsonObject } from '../model/Models'

export type TokenProvider = () => string | null
export type TokenRefresher = (refreshToken: string) => Promise<TokenResponse>
export type TokenSaver = (accessToken: string, refreshToken: string) => Promise<void>
export type SessionClearer = () => Promise<void>

const MAX_AUTH_RETRY = 1

export class HttpClient {
  private tokenProvider: TokenProvider
  private getRefreshToken: () => string | null = () => null
  private tokenRefresher: TokenRefresher | null = null
  private tokenSaver: TokenSaver | null = null
  private sessionClearer: SessionClearer | null = null
  private refreshing: boolean = false
  private refreshQueue: Array<(token: string | null, permanent: boolean) => void> = []

  constructor(tokenProvider: TokenProvider, getRefreshToken: () => string | null) {
    this.tokenProvider = tokenProvider
    this.getRefreshToken = getRefreshToken
  }

  setRefreshHandlers(
    refresher: TokenRefresher,
    saver: TokenSaver,
    clearer: SessionClearer,
  ): void {
    this.tokenRefresher = refresher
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
    const headers = this.buildAuthHeaders(extraHeaders, withJsonContentType)
    try {
      const httpRequest = http.createHttp()
      const options: http.HttpRequestOptions = {
        method: method as http.RequestMethod,
        header: headers,
        connectTimeout: 30000,
        readTimeout: 30000,
      }
      if (body !== undefined) {
        options.extraData = body
      }
      const response = await httpRequest.request(fullUrl, options)
      httpRequest.destroy()

      const respData = response.result as string
      if (response.responseCode === 401) {
        if (authRetry >= MAX_AUTH_RETRY) {
          throw new BackendException('UNAUTHORIZED', '访问令牌无效或已过期')
        }
        let newToken: string | null = null
        try {
          newToken = await this.tryRefresh()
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

  private finishRefreshQueue(token: string | null, permanent: boolean): void {
    const waiters = this.refreshQueue
    this.refreshQueue = []
    waiters.forEach((cb) => cb(token, permanent))
  }

  private async tryRefresh(): Promise<string | null> {
    const refreshToken = this.getRefreshToken()
    if (!refreshToken) return null
    if (!this.tokenRefresher || !this.tokenSaver) return null

    if (this.refreshing) {
      return new Promise<string | null>((resolve, reject) => {
        this.refreshQueue.push((token: string | null, permanent: boolean) => {
          if (token !== null && token.length > 0) {
            resolve(token)
            return
          }
          if (permanent) {
            reject(new BackendException('REFRESH_REJECTED', '会话已失效，请重新登录'))
            return
          }
          reject(new BackendException('REFRESH_UNAVAILABLE', '暂时无法刷新会话，请稍后再试'))
        })
      })
    }

    this.refreshing = true
    try {
      const body: JsonObject = {}
      body.refreshToken = refreshToken
      const bodyStr = JSON.stringify(body)

      const httpRequest = http.createHttp()
      const refreshHeaders: Record<string, string> = {}
      refreshHeaders['Content-Type'] = 'application/json'
      const response = await httpRequest.request(`${Constants.API_BASE_URL}api/auth/refresh`, {
        method: http.RequestMethod.POST,
        header: refreshHeaders as Object,
        extraData: bodyStr,
        connectTimeout: 30000,
        readTimeout: 30000,
      })
      httpRequest.destroy()

      const status = response.responseCode
      if (status === 401 || status === 403) {
        await this.sessionClearer?.()
        this.finishRefreshQueue(null, true)
        throw new BackendException('REFRESH_REJECTED', '会话已失效，请重新登录')
      }
      if (status < 200 || status >= 300) {
        this.finishRefreshQueue(null, false)
        throw new BackendException('REFRESH_UNAVAILABLE', '暂时无法刷新会话，请稍后再试')
      }

      const respData = response.result as string
      if (!respData || respData.length === 0) {
        this.finishRefreshQueue(null, false)
        throw new BackendException('REFRESH_UNAVAILABLE', '暂时无法刷新会话，请稍后再试')
      }
      const data = JSON.parse(respData) as JsonObject
      const accessToken = (data.accessToken as string) ?? ''
      const newRefreshToken = (data.refreshToken as string) ?? ''
      if (!accessToken) {
        this.finishRefreshQueue(null, false)
        throw new BackendException('REFRESH_UNAVAILABLE', '暂时无法刷新会话，请稍后再试')
      }
      await this.tokenSaver(accessToken, newRefreshToken)
      this.finishRefreshQueue(accessToken, false)
      return accessToken
    } catch (error) {
      if (error instanceof BackendException) throw error
      this.finishRefreshQueue(null, false)
      throw new BackendException('REFRESH_UNAVAILABLE', '暂时无法刷新会话，请稍后再试')
    } finally {
      this.refreshing = false
    }
  }

  async get<T>(url: string, queryParams?: Map<string, string>): Promise<T> {
    let finalUrl = url
    if (queryParams && queryParams.size > 0) {
      finalUrl = `${url}?${this.encodeQuery(queryParams)}`
    }
    const result = await this.doRequest(finalUrl, http.RequestMethod.GET)
    return result as T
  }

  async post<T>(url: string, data?: Object): Promise<T> {
    // Harmony 的请求会带上 Content-Type: application/json。
    // 没有 body 时 Fastify 抛出 FST_ERR_CTP_EMPTY_JSON_BODY，错误处理会把它变成 500「服务器内部错误」。
    // 接受/拒绝邀约这类无业务字段的 POST 也要带一个空对象。
    const body = data ? JSON.stringify(data) : '{}'
    const result = await this.doRequest(url, http.RequestMethod.POST, body)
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
