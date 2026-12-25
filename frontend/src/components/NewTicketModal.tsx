import { useEffect, useState, type FormEvent } from 'react'
import { Link } from 'react-router-dom'
import { api, errorMessage } from '../api/client'
import type { Booking, ItemsResponse, Ticket } from '../types/api'
import { fmtDateShort } from '../utils/format'
import { BOOKING_STATUS } from '../utils/status'
import { Icon } from './Icon'
import { Modal } from './Modal'
import { ErrorState, LoadingState } from './StateViews'
import { useToast } from './ToastProvider'

interface NewTicketModalProps {
  preselectBookingId?: number | null
  onClose: () => void
  onDone: () => void
}

export function NewTicketModal({ preselectBookingId = null, onClose, onDone }: NewTicketModalProps) {
  const [bookings, setBookings] = useState<Booking[]>([])
  const [loading, setLoading] = useState(true)
  const [loadError, setLoadError] = useState('')
  const [reloadKey, setReloadKey] = useState(0)
  const [bookingId, setBookingId] = useState<number>(preselectBookingId ?? 0)
  const [subject, setSubject] = useState('')
  const [message, setMessage] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const { showToast } = useToast()

  useEffect(() => {
    let cancelled = false
    setLoading(true)
    setLoadError('')
    api<ItemsResponse<Booking>>('/bookings?limit=100')
      .then((response) => {
        if (cancelled) return
        const items = response.items
        setBookings(items)
        if (preselectBookingId && items.some((item) => item.booking_id === preselectBookingId)) {
          setBookingId(preselectBookingId)
        } else if (items.length > 0) {
          setBookingId((current) => (items.some((item) => item.booking_id === current) ? current : items[0].booking_id))
        }
      })
      .catch((err) => {
        if (!cancelled) setLoadError(errorMessage(err, 'Не удалось загрузить бронирования.'))
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })
    return () => {
      cancelled = true
    }
  }, [preselectBookingId, reloadKey])

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    if (!bookingId) {
      setError('Выберите бронирование.')
      return
    }
    if (!subject.trim()) {
      setError('Укажите тему обращения.')
      return
    }
    setError('')
    setBusy(true)
    try {
      await api<Ticket>('/tickets', {
        method: 'POST',
        body: { booking_id: bookingId, subject: subject.trim(), message: message.trim() },
      })
      showToast('Обращение создано и передано в поддержку.', 'success')
      onClose()
      onDone()
    } catch (err) {
      setError(errorMessage(err, 'Не удалось создать обращение.'))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Modal
      title="Новое обращение"
      subtitle="Опишите вопрос по бронированию — обращение попадёт специалисту поддержки."
      onClose={onClose}
    >
      {loading ? <LoadingState text="Загружаем ваши бронирования…" /> : null}
      {!loading && loadError ? (
        <ErrorState message={loadError} onRetry={() => setReloadKey((key) => key + 1)} />
      ) : null}
      {!loading && !loadError && bookings.length === 0 ? (
        <>
          <div className="notice">
            <Icon name="info" />
            <div>
              Чтобы создать обращение, сначала оформите бронирование — обращение всегда привязано к конкретной брони.
            </div>
          </div>
          <div className="modal-foot mt-12">
            <Link className="btn btn-primary" to="/search" onClick={onClose}>
              <Icon name="search" className="icon-sm" />
              Найти жильё
            </Link>
          </div>
        </>
      ) : null}
      {!loading && !loadError && bookings.length > 0 ? (
        <form className="modal-form" onSubmit={submit} noValidate>
          {error ? (
            <div className="form-error" role="alert">
              {error}
            </div>
          ) : null}
          <div className="field">
            <label className="field-label" htmlFor="ticket-booking">
              Бронирование
            </label>
            <select
              className="select"
              id="ticket-booking"
              value={bookingId}
              onChange={(event) => setBookingId(Number(event.target.value))}
              required
            >
              {bookings.map((booking) => (
                <option key={booking.booking_id} value={booking.booking_id}>
                  №{booking.booking_id} · {booking.hotel_name}, номер {booking.room_number} ·{' '}
                  {fmtDateShort(booking.check_in)} — {fmtDateShort(booking.check_out)} ·{' '}
                  {BOOKING_STATUS[booking.status].label}
                </option>
              ))}
            </select>
            <span className="field-hint">Обращение можно создать только по своему бронированию.</span>
          </div>
          <div className="field">
            <label className="field-label" htmlFor="ticket-subject">
              Тема
            </label>
            <input
              className="input"
              id="ticket-subject"
              maxLength={250}
              placeholder="Например, уточнить время заезда"
              value={subject}
              onChange={(event) => setSubject(event.target.value)}
              required
            />
          </div>
          <div className="field">
            <label className="field-label" htmlFor="ticket-message">
              Сообщение
            </label>
            <textarea
              className="textarea"
              id="ticket-message"
              maxLength={2000}
              placeholder="Опишите вопрос или пожелание как можно подробнее"
              value={message}
              onChange={(event) => setMessage(event.target.value)}
            />
          </div>
          <div className="modal-foot">
            <button type="button" className="btn btn-ghost" onClick={onClose}>
              Отмена
            </button>
            <button type="submit" className="btn btn-primary" disabled={busy}>
              {busy ? <span className="spinner-xs" /> : <Icon name="send" className="icon-sm" />}
              <span className="btn-label">{busy ? 'Отправляем…' : 'Отправить обращение'}</span>
            </button>
          </div>
        </form>
      ) : null}
    </Modal>
  )
}
