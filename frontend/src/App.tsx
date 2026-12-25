import type { ReactNode } from 'react'
import { Navigate, Route, Routes } from 'react-router-dom'
import { useAuth } from './auth/AuthContext'
import { Layout } from './components/Layout'
import { BookingDetailPage } from './pages/BookingDetailPage'
import { BookingsPage } from './pages/BookingsPage'
import { ExceptionsPage } from './pages/ExceptionsPage'
import { LoginPage } from './pages/LoginPage'
import { ReportPage } from './pages/ReportPage'
import { RoomsPage } from './pages/RoomsPage'
import { SearchPage } from './pages/SearchPage'
import { TicketsPage } from './pages/TicketsPage'
import type { Role } from './types/api'
import { defaultRoute } from './utils/status'

const ALL_ROLES: Role[] = [
  'guest',
  'hotel_representative',
  'moderator',
  'booking_operator',
  'support',
  'operations_manager',
]

function FullPageLoader() {
  return (
    <div className="loading-state" style={{ minHeight: '100vh' }}>
      <span className="spinner" aria-hidden="true" />
      <span>Загружаем StayFlow…</span>
    </div>
  )
}

function RoleGate({ roles, children }: { roles: Role[]; children: ReactNode }) {
  const { user, ready } = useAuth()
  if (!ready) return <FullPageLoader />
  if (!user) return <Navigate to="/login" replace />
  if (!roles.includes(user.role)) return <Navigate to={`/${defaultRoute(user.role)}`} replace />
  return <>{children}</>
}

function PublicOnly({ children }: { children: ReactNode }) {
  const { user, ready } = useAuth()
  if (!ready) return <FullPageLoader />
  if (user) return <Navigate to={`/${defaultRoute(user.role)}`} replace />
  return <>{children}</>
}

function RootRedirect() {
  const { user, ready } = useAuth()
  if (!ready) return <FullPageLoader />
  return <Navigate to={user ? `/${defaultRoute(user.role)}` : '/login'} replace />
}

export default function App() {
  return (
    <Routes>
      <Route
        path="/login"
        element={
          <PublicOnly>
            <LoginPage />
          </PublicOnly>
        }
      />
      <Route
        element={
          <RoleGate roles={ALL_ROLES}>
            <Layout />
          </RoleGate>
        }
      >
        <Route
          path="/search"
          element={
            <RoleGate roles={['guest']}>
              <SearchPage />
            </RoleGate>
          }
        />
        <Route
          path="/bookings"
          element={
            <RoleGate roles={['guest', 'booking_operator', 'support', 'operations_manager']}>
              <BookingsPage />
            </RoleGate>
          }
        />
        <Route
          path="/bookings/:bookingId"
          element={
            <RoleGate roles={['guest', 'booking_operator', 'support', 'operations_manager']}>
              <BookingDetailPage />
            </RoleGate>
          }
        />
        <Route
          path="/tickets"
          element={
            <RoleGate roles={['guest', 'support', 'operations_manager']}>
              <TicketsPage />
            </RoleGate>
          }
        />
        <Route
          path="/rooms"
          element={
            <RoleGate roles={['hotel_representative', 'moderator']}>
              <RoomsPage />
            </RoleGate>
          }
        />
        <Route
          path="/exceptions"
          element={
            <RoleGate roles={['booking_operator', 'operations_manager']}>
              <ExceptionsPage />
            </RoleGate>
          }
        />
        <Route
          path="/report"
          element={
            <RoleGate roles={['operations_manager']}>
              <ReportPage />
            </RoleGate>
          }
        />
      </Route>
      <Route path="*" element={<RootRedirect />} />
    </Routes>
  )
}
