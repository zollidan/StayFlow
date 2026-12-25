import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from 'react'
import { api, setApiToken } from '../api/client'
import type { ApiUser, AuthUser, LoginResponse } from '../types/api'
import { useToast } from '../components/ToastProvider'

const STORAGE_KEY = 'stayflow_auth_v2'

interface StoredAuth {
  token: string
  user: AuthUser
}

function normalizeUser(user: ApiUser): AuthUser {
  return {
    id: user.user_id,
    login: user.login,
    displayName: user.display_name || user.login,
    role: user.role_code,
  }
}

function loadStoredAuth(): StoredAuth | null {
  try {
    const raw = window.localStorage.getItem(STORAGE_KEY)
    if (!raw) return null
    const parsed = JSON.parse(raw) as Partial<StoredAuth>
    if (parsed.token && parsed.user && parsed.user.role && parsed.user.login) {
      return { token: parsed.token, user: parsed.user }
    }
  } catch {
    // Corrupted storage is ignored; the user will simply log in again.
  }
  return null
}

const initialAuth = loadStoredAuth()
setApiToken(initialAuth?.token ?? null)

interface AuthContextValue {
  user: AuthUser | null
  ready: boolean
  login: (login: string, password: string) => Promise<AuthUser>
  register: (login: string, password: string) => Promise<AuthUser>
  logout: () => void
}

const AuthContext = createContext<AuthContextValue | null>(null)

export function AuthProvider({ children }: { children: ReactNode }) {
  const [auth, setAuth] = useState<StoredAuth | null>(initialAuth)
  const [ready, setReady] = useState(!initialAuth)
  const authRef = useRef<StoredAuth | null>(initialAuth)
  const { showToast } = useToast()

  const applyAuth = useCallback((next: StoredAuth | null) => {
    authRef.current = next
    setAuth(next)
    setApiToken(next?.token ?? null)
    try {
      if (next) window.localStorage.setItem(STORAGE_KEY, JSON.stringify(next))
      else window.localStorage.removeItem(STORAGE_KEY)
    } catch {
      // Storage can be unavailable in private mode; the in-memory session still works.
    }
  }, [])

  useEffect(() => {
    let cancelled = false
    if (initialAuth) {
      api<ApiUser>('/auth/me', { silent401: true })
        .then((me) => {
          if (cancelled) return
          const refreshed = normalizeUser(me)
          if (authRef.current) applyAuth({ token: authRef.current.token, user: refreshed })
        })
        .catch(() => {
          if (!cancelled) applyAuth(null)
        })
        .finally(() => {
          if (!cancelled) setReady(true)
        })
    }
    return () => {
      cancelled = true
    }
  }, [applyAuth])

  useEffect(() => {
    const onUnauthorized = () => {
      if (!authRef.current) return
      applyAuth(null)
      showToast('Сессия истекла. Войдите снова.', 'info')
    }
    window.addEventListener('stayflow:unauthorized', onUnauthorized)
    return () => window.removeEventListener('stayflow:unauthorized', onUnauthorized)
  }, [applyAuth, showToast])

  const authenticate = useCallback(
    async (path: '/auth/login' | '/auth/register', login: string, password: string): Promise<AuthUser> => {
      const data = await api<LoginResponse>(path, {
        method: 'POST',
        body: { login, password },
        auth: false,
        silent401: true,
      })
      const user = normalizeUser(data.user)
      applyAuth({ token: data.access_token, user })
      return user
    },
    [applyAuth],
  )

  const login = useCallback((login: string, password: string) => authenticate('/auth/login', login, password), [authenticate])
  const register = useCallback((login: string, password: string) => authenticate('/auth/register', login, password), [authenticate])
  const logout = useCallback(() => applyAuth(null), [applyAuth])

  const value = useMemo<AuthContextValue>(
    () => ({ user: auth?.user ?? null, ready, login, register, logout }),
    [auth, ready, login, register, logout],
  )

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}

export function useAuth(): AuthContextValue {
  const ctx = useContext(AuthContext)
  if (!ctx) throw new Error('useAuth must be used within AuthProvider')
  return ctx
}
