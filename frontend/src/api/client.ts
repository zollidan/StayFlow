const API_BASE = '/api'

let authToken: string | null = null

export function setApiToken(token: string | null): void {
  authToken = token
}

export class ApiError extends Error {
  status: number
  code: string

  constructor(message: string, status: number, code: string) {
    super(message)
    this.name = 'ApiError'
    this.status = status
    this.code = code
  }
}

export interface ApiOptions {
  method?: string
  body?: unknown
  auth?: boolean
  silent401?: boolean
}

export async function api<T>(path: string, options: ApiOptions = {}): Promise<T> {
  const { method = 'GET', body, auth = true, silent401 = false } = options
  const headers: Record<string, string> = { Accept: 'application/json' }
  if (body !== undefined) headers['Content-Type'] = 'application/json'
  if (auth && authToken) headers.Authorization = `Bearer ${authToken}`

  let response: Response
  try {
    response = await fetch(API_BASE + path, {
      method,
      headers,
      body: body !== undefined ? JSON.stringify(body) : undefined,
    })
  } catch {
    throw new ApiError('Не удалось связаться с сервером. Проверьте, что стек запущен.', 0, 'network_error')
  }

  const text = await response.text()
  let data: unknown = null
  if (text) {
    try {
      data = JSON.parse(text)
    } catch {
      data = null
    }
  }

  if (!response.ok) {
    const envelope = data as { error?: { code?: string; message?: string } } | null
    if (response.status === 401 && auth && !silent401) {
      window.dispatchEvent(new Event('stayflow:unauthorized'))
    }
    throw new ApiError(
      envelope?.error?.message || `Ошибка запроса (${response.status})`,
      response.status,
      envelope?.error?.code || 'error',
    )
  }

  return data as T
}

export function errorMessage(error: unknown, fallback = 'Что-то пошло не так.'): string {
  if (error instanceof Error && error.message) return error.message
  return fallback
}
