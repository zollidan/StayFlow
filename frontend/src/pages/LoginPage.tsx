import { useState, type FormEvent } from 'react'
import { useNavigate } from 'react-router-dom'
import { errorMessage } from '../api/client'
import { useAuth } from '../auth/AuthContext'
import { BrandMark } from '../components/Brand'
import { Icon } from '../components/Icon'
import { useToast } from '../components/ToastProvider'
import { firstName, initials } from '../utils/format'
import { defaultRoute } from '../utils/status'

const DEMO_PASSWORD = 'Demo1234!'

const DEMO_ACCOUNTS = [
  { login: 'guest1', name: 'Алексей Орлов', label: 'Гость', tone: 'guest' },
  { login: 'guest2', name: 'Мария Волкова', label: 'Второй гость', tone: 'guest' },
  { login: 'hotel', name: 'Иван Соколов', label: 'Представитель отеля', tone: 'rep' },
  { login: 'moderator', name: 'Анна Морозова', label: 'Модератор', tone: 'mod' },
  { login: 'operator', name: 'Максим Кузнецов', label: 'Оператор бронирований', tone: 'op' },
  { login: 'support', name: 'Ольга Смирнова', label: 'Специалист поддержки', tone: 'support' },
  { login: 'manager', name: 'Дмитрий Новиков', label: 'Руководитель', tone: 'manager' },
]

type Mode = 'login' | 'register'

export function LoginPage() {
  const { login, register } = useAuth()
  const { showToast } = useToast()
  const navigate = useNavigate()

  const [mode, setMode] = useState<Mode>('login')
  const [busy, setBusy] = useState(false)
  const [loginValue, setLoginValue] = useState('')
  const [loginPassword, setLoginPassword] = useState('')
  const [registerLogin, setRegisterLogin] = useState('')
  const [registerPassword, setRegisterPassword] = useState('')
  const [loginError, setLoginError] = useState('')
  const [registerError, setRegisterError] = useState('')

  const switchMode = (next: Mode) => {
    setMode(next)
    setLoginError('')
    setRegisterError('')
  }

  const finish = (user: { login: string; displayName: string; role: Parameters<typeof defaultRoute>[0] }, message: string) => {
    showToast(message, 'success')
    navigate(`/${defaultRoute(user.role)}`, { replace: true })
  }

  const doLogin = async (loginName: string, password: string) => {
    setLoginError('')
    setBusy(true)
    try {
      const user = await login(loginName, password)
      finish(user, `Добро пожаловать, ${firstName(user.displayName)}!`)
    } catch (error) {
      setLoginError(errorMessage(error, 'Не удалось войти. Попробуйте ещё раз.'))
    } finally {
      setBusy(false)
    }
  }

  const handleLoginSubmit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    const loginName = loginValue.trim()
    if (!loginName || !loginPassword) {
      setLoginError('Введите логин и пароль.')
      return
    }
    void doLogin(loginName, loginPassword)
  }

  const handleRegisterSubmit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    const loginName = registerLogin.trim()
    if (!loginName || !registerPassword) {
      setRegisterError('Придумайте логин и пароль.')
      return
    }
    if (!/^[A-Za-z0-9][A-Za-z0-9_.-]{2,31}$/.test(loginName)) {
      setRegisterError('Логин: от 3 до 32 символов, латинские буквы, цифры, «_», «.», «-»; начинается с буквы или цифры.')
      return
    }
    if (registerPassword.length < 6 || registerPassword.length > 72) {
      setRegisterError('Пароль должен содержать от 6 до 72 символов.')
      return
    }
    setRegisterError('')
    setBusy(true)
    register(loginName, registerPassword)
      .then((user) => finish(user, `Аккаунт «${user.login}» создан. Добро пожаловать!`))
      .catch((error) => setRegisterError(errorMessage(error, 'Не удалось создать аккаунт. Попробуйте ещё раз.')))
      .finally(() => setBusy(false))
  }

  const handleDemo = (loginName: string) => {
    setLoginValue(loginName)
    setLoginPassword(DEMO_PASSWORD)
    void doLogin(loginName, DEMO_PASSWORD)
  }

  return (
    <div className="auth-shell">
      <section className="auth-brand">
        <div>
          <a className="auth-logo" href="#/" aria-label="StayFlow">
            <BrandMark />
            <span className="brand-name">
              Stay<span>Flow</span>
            </span>
          </a>
        </div>
        <div className="auth-hero">
          <div className="auth-eyebrow">
            <Icon name="sparkles" className="icon-sm" /> Онлайн-бронирование гостиничных номеров
          </div>
          <h1>
            Жильё, которое хочется <em>бронировать</em>
          </h1>
          <p>
            Найдите номер в одном из 112 городов России — от Калининграда до Владивостока, зарезервируйте его на 15
            минут и оплатите онлайн. Регистрация — только по логину и паролю, без email и телефона.
          </p>
          <div className="auth-features">
            <span className="auth-feature">
              <Icon name="search" /> 112 городов России
            </span>
            <span className="auth-feature">
              <Icon name="clock" /> Резерв на 15 минут
            </span>
            <span className="auth-feature">
              <Icon name="shield" /> Защищённая оплата
            </span>
            <span className="auth-feature">
              <Icon name="life" /> Поддержка гостей
            </span>
          </div>
        </div>
        <div className="auth-preview" aria-hidden="true">
          <div className="auth-preview-float">
            <Icon name="check-circle" className="icon-sm" /> Оплата подтверждена
          </div>
          <div className="auth-preview-card">
            <span className="auth-preview-icon">
              <Icon name="bed" />
            </span>
            <div>
              <div className="auth-preview-title">Отель «Казань» · номер 102</div>
              <div className="auth-preview-sub">3 ночи · 2 гостя · заезд через неделю</div>
            </div>
            <div className="auth-preview-price">14 550 ₽</div>
          </div>
        </div>
        <div className="auth-brand-footer">
          <span>7 микросервисов на Go</span>
          <span>SQL Server 2022</span>
          <span>JWT + RBAC</span>
          <span>Демо-стенд</span>
        </div>
      </section>

      <section className="auth-panel">
        <div className="auth-card">
          <h2>{mode === 'login' ? 'Вход в StayFlow' : 'Регистрация в StayFlow'}</h2>
          <p className="auth-sub">
            {mode === 'login'
              ? 'Войдите по логину и паролю, чтобы управлять бронированиями, предложениями или поддержкой.'
              : 'Создайте аккаунт гостя: понадобятся только логин и пароль — без email, телефона и других данных.'}
          </p>

          {mode === 'login' ? (
            <form className="auth-form" id="login-form" onSubmit={handleLoginSubmit} noValidate>
              {loginError ? (
                <div className="form-error" role="alert">
                  {loginError}
                </div>
              ) : null}
              <div className="field">
                <label className="field-label" htmlFor="login-login">
                  Логин
                </label>
                <div className="input-wrap">
                  <Icon name="user" className="input-icon" />
                  <input
                    className="input"
                    id="login-login"
                    name="login"
                    type="text"
                    maxLength={64}
                    autoComplete="username"
                    autoCapitalize="none"
                    spellCheck={false}
                    placeholder="например, guest1"
                    value={loginValue}
                    onChange={(event) => setLoginValue(event.target.value)}
                    required
                  />
                </div>
              </div>
              <div className="field">
                <label className="field-label" htmlFor="login-password">
                  Пароль
                </label>
                <div className="input-wrap">
                  <Icon name="lock" className="input-icon" />
                  <input
                    className="input"
                    id="login-password"
                    name="password"
                    type="password"
                    autoComplete="current-password"
                    placeholder="••••••••"
                    value={loginPassword}
                    onChange={(event) => setLoginPassword(event.target.value)}
                    required
                  />
                </div>
              </div>
              <button type="submit" className="btn btn-primary btn-lg btn-block" disabled={busy}>
                {busy ? <span className="spinner-xs" /> : <Icon name="arrow-right" />}
                <span className="btn-label">{busy ? 'Входим…' : 'Войти'}</span>
              </button>
            </form>
          ) : (
            <form className="auth-form" id="register-form" onSubmit={handleRegisterSubmit} noValidate>
              {registerError ? (
                <div className="form-error" role="alert">
                  {registerError}
                </div>
              ) : null}
              <div className="field">
                <label className="field-label" htmlFor="register-login">
                  Логин
                </label>
                <div className="input-wrap">
                  <Icon name="user" className="input-icon" />
                  <input
                    className="input"
                    id="register-login"
                    name="login"
                    type="text"
                    maxLength={32}
                    autoComplete="username"
                    autoCapitalize="none"
                    spellCheck={false}
                    placeholder="например, ivan_2026"
                    value={registerLogin}
                    onChange={(event) => setRegisterLogin(event.target.value)}
                    required
                  />
                </div>
                <span className="field-hint">3–32 символа: латинские буквы, цифры, «_», «.», «-».</span>
              </div>
              <div className="field">
                <label className="field-label" htmlFor="register-password">
                  Пароль
                </label>
                <div className="input-wrap">
                  <Icon name="lock" className="input-icon" />
                  <input
                    className="input"
                    id="register-password"
                    name="password"
                    type="password"
                    maxLength={72}
                    autoComplete="new-password"
                    placeholder="не менее 6 символов"
                    value={registerPassword}
                    onChange={(event) => setRegisterPassword(event.target.value)}
                    required
                  />
                </div>
                <span className="field-hint">Только логин и пароль — без email, телефона и других личных данных.</span>
              </div>
              <button type="submit" className="btn btn-primary btn-lg btn-block" disabled={busy}>
                {busy ? <span className="spinner-xs" /> : <Icon name="plus" />}
                <span className="btn-label">{busy ? 'Создаём аккаунт…' : 'Создать аккаунт'}</span>
              </button>
            </form>
          )}

          {mode === 'login' ? (
            <p className="auth-switch">
              Нет аккаунта?{' '}
              <button type="button" className="btn-link" onClick={() => switchMode('register')}>
                Зарегистрироваться
              </button>
            </p>
          ) : (
            <p className="auth-switch">
              Уже есть аккаунт?{' '}
              <button type="button" className="btn-link" onClick={() => switchMode('login')}>
                Войти
              </button>
            </p>
          )}

          {mode === 'login' ? (
            <div>
              <div className="auth-divider">Демо-доступ</div>
              <p className="demo-hint">
                Один клик — и вы войдёте под нужной ролью. Пароль всех демо-аккаунтов: <strong>Demo1234!</strong>
              </p>
              <div className="demo-accounts">
                {DEMO_ACCOUNTS.map((account) => (
                  <button
                    key={account.login}
                    type="button"
                    className="demo-account"
                    disabled={busy}
                    onClick={() => handleDemo(account.login)}
                  >
                    <span className={`demo-avatar is-${account.tone}`}>{initials(account.name)}</span>
                    <span className="demo-info">
                      <span className="demo-role">{account.label}</span>
                      <span className="demo-login">
                        {account.login} · {account.name}
                      </span>
                    </span>
                    <Icon name="chevron-right" className="icon-sm demo-arrow" />
                  </button>
                ))}
              </div>
            </div>
          ) : null}
        </div>
      </section>
    </div>
  )
}
