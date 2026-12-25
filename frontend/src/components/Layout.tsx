import { NavLink, Outlet, useNavigate } from 'react-router-dom'
import { useAuth } from '../auth/AuthContext'
import { useToast } from './ToastProvider'
import { Brand, BrandMark } from './Brand'
import { Icon } from './Icon'
import { ROLE_SHORT, defaultRoute } from '../utils/status'
import { initials } from '../utils/format'
import type { Role } from '../types/api'

interface NavItem {
  to: string
  label: string
  icon: string
}

const NAV: Record<Role, NavItem[]> = {
  guest: [
    { to: '/search', label: 'Поиск жилья', icon: 'search' },
    { to: '/bookings', label: 'Мои бронирования', icon: 'calendar' },
    { to: '/tickets', label: 'Поддержка', icon: 'life' },
  ],
  hotel_representative: [{ to: '/rooms', label: 'Мои номера', icon: 'building' }],
  moderator: [{ to: '/rooms', label: 'Модерация', icon: 'shield' }],
  booking_operator: [
    { to: '/exceptions', label: 'Исключения', icon: 'alert' },
    { to: '/bookings', label: 'Бронирования', icon: 'calendar' },
  ],
  support: [
    { to: '/tickets', label: 'Обращения', icon: 'life' },
    { to: '/bookings', label: 'Бронирования', icon: 'calendar' },
  ],
  operations_manager: [
    { to: '/report', label: 'Отчётность', icon: 'chart' },
    { to: '/exceptions', label: 'Исключения', icon: 'alert' },
    { to: '/bookings', label: 'Бронирования', icon: 'calendar' },
    { to: '/tickets', label: 'Обращения', icon: 'life' },
  ],
}

export function Layout() {
  const { user, logout } = useAuth()
  const navigate = useNavigate()
  const { showToast } = useToast()

  if (!user) return null
  const home = `/${defaultRoute(user.role)}`

  const handleLogout = () => {
    logout()
    navigate('/login', { replace: true })
    showToast('Вы вышли из аккаунта.', 'info')
  }

  return (
    <>
      <header className="topbar">
        <div className="topbar-inner">
          <Brand to={home} />
          <nav className="main-nav" aria-label="Основная навигация">
            {NAV[user.role].map((item) => (
              <NavLink
                key={item.to}
                to={item.to}
                className={({ isActive }) => `nav-link ${isActive ? 'active' : ''}`}
              >
                <Icon name={item.icon} />
                <span>{item.label}</span>
              </NavLink>
            ))}
          </nav>
          <div className="topbar-right">
            <div className="user-chip" title={`Логин: ${user.login}`}>
              <span className={`avatar ${user.role === 'guest' ? 'is-coral' : ''}`}>{initials(user.displayName)}</span>
              <span className="user-meta">
                <span className="user-name">{user.displayName}</span>
                <span className="user-role">{ROLE_SHORT[user.role]}</span>
              </span>
            </div>
            <button
              type="button"
              className="icon-btn logout-btn"
              id="logout-btn"
              aria-label="Выйти из аккаунта"
              title="Выйти"
              onClick={handleLogout}
            >
              <Icon name="logout" />
            </button>
          </div>
        </div>
      </header>
      <main id="main" className="page" tabIndex={-1}>
        <Outlet />
      </main>
      <footer className="site-footer">
        <span className="brand-name footer-brand">
          <BrandMark className="brand-mark" />
          <span>
            Stay<span>Flow</span>
          </span>
        </span>
        <span>StayFlow · учебный проект микросервисного бронирования · демо-стенд</span>
      </footer>
    </>
  )
}
