import { useEffect, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router-dom'
import { api, errorMessage } from '../api/client'
import { useAuth } from '../auth/AuthContext'
import { CancelBookingModal } from '../components/CancelBookingModal'
import { CoverArt, coverClass } from '../components/Cover'
import { Deadline } from '../components/Deadline'
import { Icon } from '../components/Icon'
import { NewTicketModal } from '../components/NewTicketModal'
import { StatusBadge } from '../components/StatusBadge'
import { ErrorState, LoadingState } from '../components/StateViews'
import { useToast } from '../components/ToastProvider'
import type { Booking, ItemsResponse, Payment } from '../types/api'
import {
  attemptsWord,
  fmtDate,
  fmtDateRange,
  fmtDateShort,
  fmtDateTimeYear,
  fmtMoney,
  guestsWord,
  nightsWord,
} from '../utils/format'
import { PAYMENT_STATUS, issueInfo } from '../utils/status'

interface SimulateBody {
  outcome: 'succeeded' | 'failed'
  amount?: number
  currency?: string
}

function StatusHero({ booking }: { booking: Booking }) {
  const pendingActive = booking.status === 'pending_payment' && booking.hold_active

  if (booking.status === 'pending_payment') {
    if (pendingActive) {
      return (
        <div className="status-hero is-amber">
          <div className="status-hero-icon">
            <Icon name="clock" className="icon-lg" />
          </div>
          <div>
            <div className="status-hero-title">Ожидает оплаты</div>
            <div className="status-hero-text">
              Временный резерв действует ещё <Deadline iso={booking.hold_until} />. После успешной оплаты бронь
              подтвердится автоматически.
            </div>
          </div>
        </div>
      )
    }
    return (
      <div className="status-hero is-gray">
        <div className="status-hero-icon">
          <Icon name="clock" className="icon-lg" />
        </div>
        <div>
          <div className="status-hero-title">Срок резерва истёк</div>
          <div className="status-hero-text">
            Временный резерв больше не действует. Обновите страницу — фоновая задача переведёт бронирование в статус
            «Резерв истёк».
          </div>
        </div>
      </div>
    )
  }
  if (booking.status === 'confirmed') {
    return (
      <div className="status-hero is-green">
        <div className="status-hero-icon">
          <Icon name="check-circle" className="icon-lg" />
        </div>
        <div>
          <div className="status-hero-title">Бронирование подтверждено</div>
          <div className="status-hero-text">
            Оплата получена, номер закреплён за вами на выбранные даты. Желаем приятной поездки!
          </div>
        </div>
      </div>
    )
  }
  if (booking.status === 'cancelled') {
    return (
      <div className="status-hero is-red">
        <div className="status-hero-icon">
          <Icon name="x-circle" className="icon-lg" />
        </div>
        <div>
          <div className="status-hero-title">Бронирование отменено</div>
          <div className="status-hero-text">
            Отменено {fmtDateTimeYear(booking.cancelled_at)}.
            {booking.cancellation_reason ? ` Причина: ${booking.cancellation_reason}.` : ''}
          </div>
        </div>
      </div>
    )
  }
  if (booking.status === 'expired') {
    return (
      <div className="status-hero is-gray">
        <div className="status-hero-icon">
          <Icon name="clock" className="icon-lg" />
        </div>
        <div>
          <div className="status-hero-title">Резерв истёк</div>
          <div className="status-hero-text">
            Временный резерв не был оплачен вовремя и автоматически снят. Вы можете создать новое бронирование на эти
            или другие даты.
          </div>
        </div>
      </div>
    )
  }
  return (
    <div className="status-hero is-blue">
      <div className="status-hero-icon">
        <Icon name="check-circle" className="icon-lg" />
      </div>
      <div>
        <div className="status-hero-title">Проживание завершено</div>
        <div className="status-hero-text">Бронирование закрыто.</div>
      </div>
    </div>
  )
}

export function BookingDetailPage() {
  const { bookingId: bookingIdParam } = useParams<{ bookingId: string }>()
  const bookingId = Number(bookingIdParam)
  const { user } = useAuth()
  const { showToast } = useToast()
  const navigate = useNavigate()

  const [booking, setBooking] = useState<Booking | null>(null)
  const [payments, setPayments] = useState<Payment[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [reloadKey, setReloadKey] = useState(0)
  const [createBusy, setCreateBusy] = useState(false)
  const [simulateBusy, setSimulateBusy] = useState<string | null>(null)
  const [cancelOpen, setCancelOpen] = useState(false)
  const [ticketOpen, setTicketOpen] = useState(false)

  const isGuest = user?.role === 'guest'
  const canCancel = user?.role === 'support' || user?.role === 'booking_operator'

  useEffect(() => {
    if (!Number.isInteger(bookingId) || bookingId <= 0) {
      setError('Некорректный идентификатор бронирования.')
      setLoading(false)
      return
    }
    let cancelled = false
    setLoading(true)
    setError('')
    Promise.all([
      api<Booking>(`/bookings/${bookingId}`),
      api<ItemsResponse<Payment>>(`/payments?booking_id=${bookingId}`),
    ])
      .then(([bookingData, paymentsData]) => {
        if (cancelled) return
        setBooking(bookingData)
        setPayments(paymentsData.items)
      })
      .catch((err) => {
        if (!cancelled) setError(errorMessage(err, 'Не удалось загрузить бронирование.'))
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })
    return () => {
      cancelled = true
    }
  }, [bookingId, reloadKey])

  const reload = () => setReloadKey((key) => key + 1)

  const createPayment = async () => {
    setCreateBusy(true)
    try {
      await api<Payment>('/payments', { method: 'POST', body: { booking_id: bookingId } })
      showToast('Платёж создан. Выберите сценарий демо-оплаты.', 'success')
      reload()
    } catch (err) {
      showToast(errorMessage(err, 'Не удалось создать платёж.'), 'error')
      reload()
    } finally {
      setCreateBusy(false)
    }
  }

  const simulate = async (paymentId: number, body: SimulateBody, busyKey: string) => {
    setSimulateBusy(busyKey)
    try {
      const result = await api<Payment>(`/payments/${paymentId}/simulate`, { method: 'POST', body })
      if (result.status === 'succeeded' && !result.exception_code) {
        showToast('Платёж прошёл успешно. Бронирование подтверждено!', 'success')
      } else if (result.status === 'failed') {
        showToast(result.exception_message || result.failure_message || 'Платёж отклонён. Попробуйте ещё раз.', 'info')
      } else if (result.exception_code) {
        showToast(
          `Платёж обработан с исключением: ${issueInfo(result.exception_code).label}. Оператор увидит его в очереди.`,
          'info',
        )
      } else {
        showToast('Статус платежа обновлён.', 'success')
      }
      reload()
    } catch (err) {
      showToast(errorMessage(err, 'Не удалось завершить платёж.'), 'error')
      reload()
    } finally {
      setSimulateBusy(null)
    }
  }

  if (!user) return null

  if (loading && !booking) {
    return (
      <>
        <Link className="back-link" to="/bookings">
          <Icon name="arrow-left" className="icon-sm" />К списку бронирований
        </Link>
        <LoadingState text="Загружаем бронирование…" />
      </>
    )
  }

  if (!booking) {
    return (
      <>
        <Link className="back-link" to="/bookings">
          <Icon name="arrow-left" className="icon-sm" />К списку бронирований
        </Link>
        <ErrorState message={error || 'Бронирование не найдено.'} onRetry={reload} />
      </>
    )
  }

  const pendingActive = booking.status === 'pending_payment' && booking.hold_active
  const hasPendingPayment = payments.some((payment) => payment.status === 'pending')
  const guestCanPay = isGuest && pendingActive && !hasPendingPayment
  const canCancelNow = canCancel && (booking.status === 'pending_payment' || booking.status === 'confirmed')
  const coverCls = coverClass(booking.hotel_id, booking.hotel_name)

  return (
    <>
      <Link className="back-link" to="/bookings">
        <Icon name="arrow-left" className="icon-sm" />К списку бронирований
      </Link>
      <div className="page-head">
        <div>
          <h1 className="page-title">Бронь №{booking.booking_id}</h1>
          <p className="page-sub">
            {booking.hotel_name} · номер {booking.room_number} · {fmtDateRange(booking.check_in, booking.check_out)}
          </p>
        </div>
        <div className="page-actions">
          <button type="button" className="btn btn-ghost btn-sm" onClick={reload} disabled={loading}>
            <Icon name="refresh" className="icon-sm" />
            Обновить
          </button>
        </div>
      </div>

      {error ? (
        <div className="alert alert-warning mb-20">
          <Icon name="alert" />
          <div>{error}</div>
        </div>
      ) : null}

      <div className="detail-grid">
        <div className="detail-main">
          <StatusHero booking={booking} />

          <section className="detail-card">
            <h3>Детали проживания</h3>
            <div className="kv-grid cols-3">
              <div className="kv">
                <span className="kv-label">Отель</span>
                <span className="kv-value">{booking.hotel_name}</span>
              </div>
              <div className="kv">
                <span className="kv-label">Номер</span>
                <span className="kv-value">{booking.room_number}</span>
              </div>
              <div className="kv">
                <span className="kv-label">Гостей</span>
                <span className="kv-value">
                  {booking.guest_count} {guestsWord(booking.guest_count)}
                </span>
              </div>
              <div className="kv">
                <span className="kv-label">Заезд</span>
                <span className="kv-value">{fmtDate(booking.check_in)}</span>
              </div>
              <div className="kv">
                <span className="kv-label">Выезд</span>
                <span className="kv-value">{fmtDate(booking.check_out)}</span>
              </div>
              <div className="kv">
                <span className="kv-label">Ночей</span>
                <span className="kv-value">
                  {booking.nights} {nightsWord(booking.nights)}
                </span>
              </div>
              <div className="kv">
                <span className="kv-label">Тариф за ночь</span>
                <span className="kv-value">{fmtMoney(booking.nightly_rate)}</span>
              </div>
              <div className="kv">
                <span className="kv-label">Создано</span>
                <span className="kv-value">{fmtDateTimeYear(booking.created_at)}</span>
              </div>
              <div className="kv">
                <span className="kv-label">Резерв до</span>
                <span className="kv-value">{fmtDateTimeYear(booking.hold_until)}</span>
              </div>
              {booking.confirmed_payment_id ? (
                <div className="kv">
                  <span className="kv-label">Подтверждающий платёж</span>
                  <span className="kv-value">#{booking.confirmed_payment_id}</span>
                </div>
              ) : null}
              {!isGuest ? (
                <div className="kv">
                  <span className="kv-label">Гость</span>
                  <span className="kv-value">Пользователь #{booking.guest_user_id}</span>
                </div>
              ) : null}
            </div>
          </section>

          <section className="detail-card">
            <div className="row-between mb-12">
              <h3 style={{ marginBottom: 0 }}>Платежи</h3>
              <span className="muted small">
                {payments.length} {attemptsWord(payments.length)}
              </span>
            </div>
            {payments.length === 0 ? (
              <div className="notice">
                <Icon name="info" />
                <div>
                  Платежей пока нет.
                  {isGuest && pendingActive ? ' Нажмите «Перейти к оплате», чтобы создать платёж.' : ''}
                </div>
              </div>
            ) : (
              <div className="payment-list">
                {payments.map((payment) => {
                  const toneClass =
                    payment.status === 'succeeded' ? 'is-success' : payment.status === 'failed' ? 'is-error' : ''
                  const exception = payment.exception_code ? issueInfo(payment.exception_code) : null
                  const notes: string[] = []
                  if (payment.failure_message) notes.push(payment.failure_message)
                  if (payment.exception_message && payment.exception_message !== payment.failure_message) {
                    notes.push(payment.exception_message)
                  }
                  const canSimulate =
                    isGuest &&
                    payment.status === 'pending' &&
                    (booking.status === 'pending_payment' || booking.status === 'expired')
                  const notActive = !(booking.status === 'pending_payment' && booking.hold_active)
                  return (
                    <div className={`payment-item ${toneClass}`.trim()} key={payment.payment_id}>
                      <div className="payment-head">
                        <div className="payment-title">
                          <Icon name="card" className="icon-sm" />
                          Платёж #{payment.payment_id} <StatusBadge info={PAYMENT_STATUS[payment.status]} />
                          {exception ? <span className={`issue-badge ${exception.cls}`}>{exception.label}</span> : null}
                        </div>
                        <div className="strong">{fmtMoney(payment.amount)}</div>
                      </div>
                      <div className="payment-meta">
                        <span>
                          <Icon name="clock" className="icon-sm" /> {fmtDateTimeYear(payment.created_at)}
                        </span>
                        <span className="mono">{payment.provider_ref}</span>
                        {payment.failure_code ? <span>код: {payment.failure_code}</span> : null}
                        {payment.exception_code ? <span>исключение: {payment.exception_code}</span> : null}
                      </div>

                      {notes.length > 0 ? (
                        <div className={`payment-note ${payment.exception_resolved_at ? 'is-info' : ''}`.trim()}>
                          {notes.map((line) => (
                            <div key={line}>{line}</div>
                          ))}
                          {payment.exception_resolved_at ? (
                            <div style={{ marginTop: 4 }}>
                              Исключение обработано {fmtDateTimeYear(payment.exception_resolved_at)}
                              {payment.resolution_note ? ` · ${payment.resolution_note}` : ''}
                            </div>
                          ) : null}
                        </div>
                      ) : payment.resolution_note ? (
                        <div className="payment-note is-info">Решение оператора: {payment.resolution_note}</div>
                      ) : null}

                      {canSimulate ? (
                        <div className="demo-pay-panel">
                          <div className="demo-pay-head">
                            <Icon name="sparkles" />
                            Демо-оплата
                          </div>
                          <p>
                            В учебном стенде платёж завершает mock-провайдер: он пришлёт в Payments Service подписанный
                            вебхук. Выберите сценарий.
                          </p>
                          {notActive ? (
                            <div className="notice is-warning mt-8">
                              <Icon name="alert" />
                              <div>
                                Резерв уже неактивен: успешная оплата не подтвердит бронь, а попадёт оператору как
                                поздний платёж.
                              </div>
                            </div>
                          ) : null}
                          <div className="demo-buttons">
                            <button
                              type="button"
                              className="btn btn-success btn-sm"
                              disabled={simulateBusy !== null}
                              onClick={() => void simulate(payment.payment_id, { outcome: 'succeeded' }, `ok-${payment.payment_id}`)}
                            >
                              {simulateBusy === `ok-${payment.payment_id}` ? (
                                <span className="spinner-xs" />
                              ) : (
                                <Icon name="check" className="icon-sm" />
                              )}
                              <span className="btn-label">Оплатить успешно</span>
                            </button>
                            <button
                              type="button"
                              className="btn btn-danger-ghost btn-sm"
                              disabled={simulateBusy !== null}
                              onClick={() => void simulate(payment.payment_id, { outcome: 'failed' }, `fail-${payment.payment_id}`)}
                            >
                              {simulateBusy === `fail-${payment.payment_id}` ? (
                                <span className="spinner-xs" />
                              ) : (
                                <Icon name="x" className="icon-sm" />
                              )}
                              <span className="btn-label">Имитировать отказ</span>
                            </button>
                          </div>
                          <details className="demo-advanced">
                            <summary>Проверка расхождений для оператора</summary>
                            <div className="demo-advanced-body">
                              <button
                                type="button"
                                className="btn btn-ghost btn-sm"
                                disabled={simulateBusy !== null}
                                onClick={() =>
                                  void simulate(
                                    payment.payment_id,
                                    { outcome: 'succeeded', amount: 1 },
                                    `amount-${payment.payment_id}`,
                                  )
                                }
                              >
                                {simulateBusy === `amount-${payment.payment_id}` ? (
                                  <span className="spinner-xs" />
                                ) : (
                                  <Icon name="alert" className="icon-sm" />
                                )}
                                <span className="btn-label">Сумма 1 ₽</span>
                              </button>
                              <button
                                type="button"
                                className="btn btn-ghost btn-sm"
                                disabled={simulateBusy !== null}
                                onClick={() =>
                                  void simulate(
                                    payment.payment_id,
                                    { outcome: 'succeeded', currency: 'USD' },
                                    `currency-${payment.payment_id}`,
                                  )
                                }
                              >
                                {simulateBusy === `currency-${payment.payment_id}` ? (
                                  <span className="spinner-xs" />
                                ) : (
                                  <Icon name="alert" className="icon-sm" />
                                )}
                                <span className="btn-label">Валюта USD</span>
                              </button>
                            </div>
                          </details>
                        </div>
                      ) : null}
                    </div>
                  )
                })}
              </div>
            )}
          </section>
        </div>

        <aside className="detail-side">
          <div className="summary-card">
            <div className={`summary-cover ${coverCls}`}>
              <CoverArt hotelId={booking.hotel_id} hotelName={booking.hotel_name} />
              <div className="summary-cover-title">{booking.hotel_name}</div>
              <div className="summary-cover-sub">
                Номер {booking.room_number} · {booking.nights} {nightsWord(booking.nights)}
              </div>
            </div>
            <div className="summary-body">
              <div className="summary-row">
                <span className="lbl">Заезд</span>
                <span className="val">{fmtDateShort(booking.check_in)}</span>
              </div>
              <div className="summary-row">
                <span className="lbl">Выезд</span>
                <span className="val">{fmtDateShort(booking.check_out)}</span>
              </div>
              <div className="summary-row">
                <span className="lbl">Гости</span>
                <span className="val">
                  {booking.guest_count} {guestsWord(booking.guest_count)}
                </span>
              </div>
              <div className="summary-row">
                <span className="lbl">
                  {fmtMoney(booking.nightly_rate)} × {booking.nights} {nightsWord(booking.nights)}
                </span>
                <span className="val">{fmtMoney(booking.total_amount)}</span>
              </div>
              <div className="summary-total">
                <span className="lbl">Итого</span>
                <span className="val">{fmtMoney(booking.total_amount)}</span>
              </div>

              {guestCanPay ? (
                <div className="mt-12">
                  <button
                    type="button"
                    className="btn btn-primary btn-block"
                    disabled={createBusy}
                    onClick={() => void createPayment()}
                  >
                    {createBusy ? <span className="spinner-xs" /> : <Icon name="card" className="icon-sm" />}
                    <span className="btn-label">
                      {payments.length > 0 ? 'Попробовать оплатить снова' : 'Перейти к оплате'}
                    </span>
                  </button>
                </div>
              ) : null}

              {canCancelNow || isGuest || (!guestCanPay && !canCancelNow) ? (
                <div className="mt-12" style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                  {canCancelNow ? (
                    <button type="button" className="btn btn-danger-ghost btn-block" onClick={() => setCancelOpen(true)}>
                      <Icon name="x" className="icon-sm" />
                      Отменить бронирование
                    </button>
                  ) : null}
                  {isGuest ? (
                    <button type="button" className="btn btn-ghost btn-block" onClick={() => setTicketOpen(true)}>
                      <Icon name="message" className="icon-sm" />
                      Создать обращение
                    </button>
                  ) : null}
                  {!guestCanPay && !canCancelNow && !isGuest ? (
                    <div className="notice">
                      <Icon name="info" />
                      <div>Действий по этой брони не требуется.</div>
                    </div>
                  ) : null}
                </div>
              ) : null}

              {canCancelNow ? (
                <div className="mt-12">
                  <div className="notice">
                    <Icon name="info" />
                    <div>
                      Отмена доступна сотруднику. Если оплата уже прошла, платёж появится у оператора как «Требуется
                      возврат».
                    </div>
                  </div>
                </div>
              ) : null}
            </div>
          </div>

          <div className="notice">
            <Icon name="life" />
            <div>
              {isGuest
                ? 'Возник вопрос по бронированию? Создайте обращение — специалист поддержки увидит его в очереди.'
                : 'Для отмены оплаченной брони оператор оформит возврат через очередь исключений.'}
            </div>
          </div>
        </aside>
      </div>

      {cancelOpen ? (
        <CancelBookingModal
          bookingId={booking.booking_id}
          onClose={() => setCancelOpen(false)}
          onDone={reload}
        />
      ) : null}
      {ticketOpen ? (
        <NewTicketModal
          preselectBookingId={booking.booking_id}
          onClose={() => setTicketOpen(false)}
          onDone={() => navigate('/tickets')}
        />
      ) : null}
    </>
  )
}
