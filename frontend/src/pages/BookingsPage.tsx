import { useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { api, errorMessage } from '../api/client'
import { useAuth } from '../auth/AuthContext'
import { CancelBookingModal } from '../components/CancelBookingModal'
import { Icon } from '../components/Icon'
import { StatusBadge } from '../components/StatusBadge'
import { EmptyState, ErrorState, LoadingState, PageHeader } from '../components/StateViews'
import { Deadline } from '../components/Deadline'
import type { Booking, BookingStatus, ItemsResponse } from '../types/api'
import { dateTile, fmtDate, fmtDateShort, fmtMoney, guestsWord, nightsWord } from '../utils/format'
import { BOOKING_STATUS } from '../utils/status'

type FilterKey = 'all' | BookingStatus

const FILTERS: Array<{ key: FilterKey; label: string }> = [
  { key: 'all', label: 'Все' },
  { key: 'pending_payment', label: 'Ожидают оплаты' },
  { key: 'confirmed', label: 'Подтверждённые' },
  { key: 'cancelled', label: 'Отменённые' },
  { key: 'expired', label: 'Истёкшие' },
]

export function BookingsPage() {
  const { user } = useAuth()
  const [bookings, setBookings] = useState<Booking[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [reloadKey, setReloadKey] = useState(0)
  const [filter, setFilter] = useState<FilterKey>('all')
  const [cancelId, setCancelId] = useState<number | null>(null)

  const isGuest = user?.role === 'guest'
  const canCancel = user?.role === 'support' || user?.role === 'booking_operator'

  useEffect(() => {
    let cancelled = false
    setLoading(true)
    setError('')
    api<ItemsResponse<Booking>>('/bookings?limit=500')
      .then((response) => {
        if (!cancelled) setBookings(response.items)
      })
      .catch((err) => {
        if (!cancelled) setError(errorMessage(err, 'Не удалось загрузить бронирования.'))
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })
    return () => {
      cancelled = true
    }
  }, [reloadKey])

  const countFor = (key: FilterKey): number =>
    key === 'all' ? bookings.length : bookings.filter((booking) => booking.status === key).length

  const filtered = filter === 'all' ? bookings : bookings.filter((booking) => booking.status === filter)

  return (
    <>
      <PageHeader
        title={isGuest ? 'Мои бронирования' : 'Бронирования'}
        subtitle={
          isGuest
            ? 'Следите за статусом резервов и оплачивайте проживание, пока действует временный резерв.'
            : 'Все бронирования платформы: статусы, даты проживания, суммы и действия по отмене.'
        }
        actions={
          isGuest ? (
            <Link className="btn btn-primary" to="/search">
              <Icon name="plus" className="icon-sm" />
              Новое бронирование
            </Link>
          ) : null
        }
      />

      {!loading && !error && bookings.length > 0 ? (
        <div className="chip-bar mb-20" aria-label="Фильтр по статусу">
          {FILTERS.map((item) => (
            <button
              key={item.key}
              type="button"
              className={`chip ${filter === item.key ? 'active' : ''}`}
              onClick={() => setFilter(item.key)}
            >
              {item.label} <span className="chip-count">{countFor(item.key)}</span>
            </button>
          ))}
        </div>
      ) : null}

      {loading ? <LoadingState text="Загружаем бронирования…" /> : null}
      {!loading && error ? <ErrorState message={error} onRetry={() => setReloadKey((key) => key + 1)} /> : null}

      {!loading && !error && bookings.length === 0 ? (
        <EmptyState
          iconName="calendar"
          title={isGuest ? 'Пока нет бронирований' : 'Бронирований пока нет'}
          text={
            isGuest
              ? 'Найдите номер в каталоге и создайте первый временный резерв — он появится здесь.'
              : 'Как только гости начнут бронировать номера, бронирования появятся в этом списке.'
          }
          action={
            isGuest ? (
              <Link className="btn btn-primary" to="/search">
                <Icon name="search" className="icon-sm" />
                Найти жильё
              </Link>
            ) : undefined
          }
        />
      ) : null}

      {!loading && !error && bookings.length > 0 && filtered.length === 0 ? (
        <EmptyState
          iconName="filter"
          title="В этом статусе бронирований нет"
          text="Выберите другой фильтр, чтобы увидеть остальные бронирования."
          action={
            <button type="button" className="btn btn-ghost" onClick={() => setFilter('all')}>
              Показать все
            </button>
          }
        />
      ) : null}

      {!loading && !error && filtered.length > 0 ? (
        <div className="booking-list">
          {filtered.map((booking) => {
            const tile = dateTile(booking.check_in)
            const pendingActive = booking.status === 'pending_payment' && booking.hold_active
            const toneClass =
              pendingActive ? 'is-coral' : booking.status === 'confirmed' ? '' : 'is-gray'
            return (
              <article className="booking-card" key={booking.booking_id}>
                <div className={`booking-date ${toneClass}`}>
                  <span className="bd-day">{tile.day}</span>
                  <span className="bd-month">{tile.month}</span>
                </div>
                <div className="booking-main">
                  <div className="booking-top">
                    <span className="booking-title">
                      {booking.hotel_name} · номер {booking.room_number}
                    </span>
                    <StatusBadge info={BOOKING_STATUS[booking.status]} />
                  </div>
                  <div className="booking-hotel">
                    Бронь №{booking.booking_id}
                    {isGuest ? '' : ` · гость #${booking.guest_user_id}`}
                  </div>
                  <div className="booking-meta">
                    <span className="meta-item">
                      <Icon name="calendar" />
                      {fmtDateShort(booking.check_in)} — {fmtDate(booking.check_out)} · {booking.nights}{' '}
                      {nightsWord(booking.nights)}
                    </span>
                    <span className="meta-item">
                      <Icon name="users" />
                      {booking.guest_count} {guestsWord(booking.guest_count)}
                    </span>
                    {pendingActive ? (
                      <span className="booking-hold">
                        <Icon name="clock" />
                        резерв: <Deadline iso={booking.hold_until} />
                      </span>
                    ) : null}
                  </div>
                </div>
                <div className="booking-side">
                  <div className="booking-total">{fmtMoney(booking.total_amount)}</div>
                  <div className="booking-actions">
                    <Link className="btn btn-ghost btn-sm" to={`/bookings/${booking.booking_id}`}>
                      <Icon name="eye" className="icon-sm" />
                      Открыть
                    </Link>
                    {isGuest && pendingActive ? (
                      <Link className="btn btn-primary btn-sm" to={`/bookings/${booking.booking_id}`}>
                        <Icon name="card" className="icon-sm" />
                        Оплатить
                      </Link>
                    ) : null}
                    {canCancel && (booking.status === 'pending_payment' || booking.status === 'confirmed') ? (
                      <button
                        type="button"
                        className="btn btn-danger-ghost btn-sm"
                        onClick={() => setCancelId(booking.booking_id)}
                      >
                        <Icon name="x" className="icon-sm" />
                        Отменить
                      </button>
                    ) : null}
                  </div>
                </div>
              </article>
            )
          })}
        </div>
      ) : null}

      {cancelId !== null ? (
        <CancelBookingModal
          bookingId={cancelId}
          onClose={() => setCancelId(null)}
          onDone={() => setReloadKey((key) => key + 1)}
        />
      ) : null}
    </>
  )
}
