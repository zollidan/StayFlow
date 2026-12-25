import { useEffect, useState } from 'react'
import { api, errorMessage } from '../api/client'
import { Icon } from '../components/Icon'
import { ErrorState, LoadingState, PageHeader } from '../components/StateViews'
import type { SummaryReport } from '../types/api'
import { fmtMoney, plural } from '../utils/format'

const PERIODS = [7, 30, 90]

export function ReportPage() {
  const [days, setDays] = useState(30)
  const [report, setReport] = useState<SummaryReport | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [reloadKey, setReloadKey] = useState(0)

  useEffect(() => {
    let cancelled = false
    setLoading(true)
    setError('')
    api<SummaryReport>(`/reports/summary?days=${days}`)
      .then((response) => {
        if (!cancelled) setReport(response)
      })
      .catch((err) => {
        if (!cancelled) setError(errorMessage(err, 'Не удалось сформировать отчёт.'))
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })
    return () => {
      cancelled = true
    }
  }, [days, reloadKey])

  const reload = () => setReloadKey((key) => key + 1)

  const header = (
    <PageHeader
      title="Отчётность"
      subtitle="Показатели бронирований, платежей и качества поддержки за выбранный период. Отчёт формируется по данным всех сервисов платформы."
      actions={
        <>
          <div className="chip-bar" aria-label="Период отчёта">
            {PERIODS.map((period) => (
              <button
                key={period}
                type="button"
                className={`chip ${days === period ? 'active' : ''}`}
                onClick={() => setDays(period)}
              >
                {period} дней
              </button>
            ))}
          </div>
          <button type="button" className="btn btn-ghost" onClick={reload} disabled={loading}>
            <Icon name="refresh" className="icon-sm" />
            Обновить
          </button>
        </>
      }
    />
  )

  if (loading && !report) {
    return (
      <>
        {header}
        <LoadingState text="Формируем отчёт…" />
      </>
    )
  }

  if (!report) {
    return (
      <>
        {header}
        <ErrorState message={error || 'Не удалось сформировать отчёт.'} onRetry={reload} />
      </>
    )
  }

  const hotels = report.hotels
  const support = report.support
  const payments = report.payments
  const warnings = report.warnings || []

  const totalBookings = hotels.reduce((sum, hotel) => sum + hotel.bookings_total, 0)
  const totalConfirmed = hotels.reduce((sum, hotel) => sum + hotel.confirmed_count, 0)
  const totalCancelled = hotels.reduce((sum, hotel) => sum + hotel.cancelled_count, 0)
  const totalValue = hotels.reduce((sum, hotel) => sum + hotel.confirmed_booking_value, 0)
  const maxValue = Math.max(1, ...hotels.map((hotel) => hotel.confirmed_booking_value))
  const unresolved = payments?.unresolved_exceptions ?? 0
  const supportOpen = support ? support.open_tickets + support.in_progress_tickets : 0

  const kpis = [
    {
      label: 'Подтверждённая стоимость',
      value: fmtMoney(totalValue),
      sub: `подтверждено: ${totalConfirmed} из ${totalBookings}`,
      icon: 'wallet',
      cls: 'is-green',
      badge: 'is-green',
    },
    {
      label: 'Всего бронирований',
      value: String(totalBookings),
      sub: `за ${report.period_days} дней · отменено: ${totalCancelled}`,
      icon: 'calendar',
      cls: '',
      badge: 'is-teal',
    },
    {
      label: 'Успешные платежи',
      value: fmtMoney(payments?.succeeded_amount ?? 0),
      sub: payments
        ? `успешных: ${payments.succeeded_count} · возвратов: ${payments.refunded_count}`
        : 'статистика платежей недоступна',
      icon: 'card',
      cls: 'is-coral',
      badge: 'is-coral',
    },
    {
      label: 'Обращения в поддержку',
      value: support ? String(support.total_tickets) : '—',
      sub: support
        ? `в работе и открыто: ${supportOpen} · решено: ${support.resolved_tickets}`
        : 'статистика обращений недоступна',
      icon: 'life',
      cls: 'is-gold',
      badge: 'is-amber',
    },
  ]

  const dotColors = ['var(--primary)', 'var(--teal)', '#b98222', '#5a6fb0']

  return (
    <>
      {header}

      {warnings.length > 0 ? (
        <div className="alert alert-warning mb-20">
          <Icon name="alert" />
          <div>
            <strong>Отчёт сформирован частично:</strong> {warnings.join(' ')}
          </div>
        </div>
      ) : null}

      {error ? (
        <div className="alert alert-warning mb-20">
          <Icon name="alert" />
          <div>{error}</div>
        </div>
      ) : null}

      {loading ? (
        <div className="muted small mb-12">
          <Icon name="refresh" className="icon-sm" /> Обновляем данные…
        </div>
      ) : null}

      <div className="kpi-grid">
        {kpis.map((kpi) => (
          <div className="kpi-card" key={kpi.label}>
            <div className="kpi-top">
              <span className={`kpi-icon ${kpi.cls}`}>
                <Icon name={kpi.icon} className="icon-lg" />
              </span>
              <span className={`status-badge no-dot ${kpi.badge}`}>{report.period_days} дн.</span>
            </div>
            <div className="kpi-value">{kpi.value}</div>
            <div className="kpi-label">{kpi.label}</div>
            <div className="kpi-sub">{kpi.sub}</div>
          </div>
        ))}
      </div>

      <div className="report-grid">
        <div className="report-col">
          <section className="report-card">
            <div className="report-card-head">
              <div>
                <h3>Показатели по отелям</h3>
                <div className="muted small mt-8">
                  Бронирования, созданные за период · активные резервы на текущий момент
                </div>
              </div>
              <span className="status-badge is-teal no-dot">
                {hotels.length} {plural(hotels.length, ['отель', 'отеля', 'отелей'])}
              </span>
            </div>
            {hotels.length > 0 ? (
              <div className="table-wrap">
                <table className="table">
                  <thead>
                    <tr>
                      <th>Отель</th>
                      <th className="num">Всего</th>
                      <th className="num">Подтв.</th>
                      <th className="num">Отмен</th>
                      <th className="num">Резервы</th>
                      <th>Подтв. стоимость</th>
                    </tr>
                  </thead>
                  <tbody>
                    {hotels.map((hotel, index) => {
                      const pct = Math.max(0, Math.min(100, (hotel.confirmed_booking_value / maxValue) * 100))
                      return (
                        <tr key={hotel.hotel_id}>
                          <td>
                            <div className="hotel-cell">
                              <span
                                className="hotel-dot"
                                style={{ background: dotColors[index % dotColors.length] }}
                              />
                              {hotel.hotel_name}
                            </div>
                          </td>
                          <td className="num">{hotel.bookings_total}</td>
                          <td className="num">{hotel.confirmed_count}</td>
                          <td className="num">{hotel.cancelled_count}</td>
                          <td className="num">{hotel.active_holds}</td>
                          <td style={{ minWidth: 150 }}>
                            <div className="strong nowrap">{fmtMoney(hotel.confirmed_booking_value)}</div>
                            <div className="bar">
                              <div
                                className={`bar-fill ${index % 2 === 0 ? '' : 'is-coral'}`.trim()}
                                style={{ width: `${pct.toFixed(1)}%` }}
                              />
                            </div>
                          </td>
                        </tr>
                      )
                    })}
                  </tbody>
                </table>
              </div>
            ) : (
              <div className="notice">
                <Icon name="info" />
                <div>За выбранный период данных по отелям нет.</div>
              </div>
            )}
          </section>

          <section className="report-card">
            <div className="report-card-head">
              <div>
                <h3>Как читать отчёт</h3>
              </div>
            </div>
            <div className="notice">
              <Icon name="info" />
              <div>
                <strong>Подтверждённая стоимость</strong> — сумма подтверждённых броней за период.{' '}
                <strong>Активные резервы</strong> — неоплаченные брони с действующим сроком резерва.{' '}
                <strong>Неразобранные исключения</strong> — платежи, ожидающие решения оператора (поздние оплаты,
                возвраты, расхождения).
              </div>
            </div>
          </section>
        </div>

        <div className="report-col">
          <section className="report-card">
            <div className="report-card-head">
              <div>
                <h3>Обращения</h3>
                <div className="muted small mt-8">
                  Созданы за период · всего: {support ? support.total_tickets : '—'}
                </div>
              </div>
              <span className="kpi-icon is-gold">
                <Icon name="life" className="icon-lg" />
              </span>
            </div>
            {!support ? (
              <div className="notice is-warning">
                <Icon name="alert" />
                <div>Статистика обращений временно недоступна — Support Service не ответил на запрос.</div>
              </div>
            ) : (
              <>
                <div className="seg-bar" aria-hidden="true">
                  <span
                    style={{
                      width: `${((support.open_tickets / Math.max(1, support.total_tickets)) * 100).toFixed(1)}%`,
                      background: 'var(--primary)',
                    }}
                  />
                  <span
                    style={{
                      width: `${((support.in_progress_tickets / Math.max(1, support.total_tickets)) * 100).toFixed(1)}%`,
                      background: 'var(--blue)',
                    }}
                  />
                  <span
                    style={{
                      width: `${((support.resolved_tickets / Math.max(1, support.total_tickets)) * 100).toFixed(1)}%`,
                      background: 'var(--green)',
                    }}
                  />
                  <span
                    style={{
                      width: `${((support.rejected_tickets / Math.max(1, support.total_tickets)) * 100).toFixed(1)}%`,
                      background: '#aeb6b0',
                    }}
                  />
                </div>
                <div className="tiles">
                  <div className="tile">
                    <div className="tile-value">{support.open_tickets}</div>
                    <div className="tile-label">
                      <span className="dot is-amber" />
                      Открыто
                    </div>
                  </div>
                  <div className="tile">
                    <div className="tile-value">{support.in_progress_tickets}</div>
                    <div className="tile-label">
                      <span className="dot is-blue" />
                      В работе
                    </div>
                  </div>
                  <div className="tile">
                    <div className="tile-value">{support.resolved_tickets}</div>
                    <div className="tile-label">
                      <span className="dot is-green" />
                      Решено
                    </div>
                  </div>
                  <div className="tile">
                    <div className="tile-value">{support.rejected_tickets}</div>
                    <div className="tile-label">
                      <span className="dot is-red" />
                      Отклонено
                    </div>
                  </div>
                </div>
              </>
            )}
          </section>

          <section className="report-card">
            <div className="report-card-head">
              <div>
                <h3>Платежи</h3>
                <div className="muted small mt-8">Попытки оплаты за период</div>
              </div>
              <span className="kpi-icon is-coral">
                <Icon name="card" className="icon-lg" />
              </span>
            </div>
            {!payments ? (
              <div className="notice is-warning">
                <Icon name="alert" />
                <div>Статистика платежей временно недоступна — Payments Service не ответил на запрос.</div>
              </div>
            ) : (
              <div className="tiles">
                <div className="tile">
                  <div className="tile-value">{payments.succeeded_count}</div>
                  <div className="tile-label">
                    <span className="dot is-green" />
                    Успешных платежей
                  </div>
                </div>
                <div className="tile">
                  <div className="tile-value">{fmtMoney(payments.succeeded_amount)}</div>
                  <div className="tile-label">
                    <span className="dot is-green" />
                    Сумма успешных
                  </div>
                </div>
                <div className="tile">
                  <div className="tile-value">{payments.failed_count}</div>
                  <div className="tile-label">
                    <span className="dot is-red" />
                    Неуспешных попыток
                  </div>
                </div>
                <div className="tile">
                  <div className="tile-value">{payments.refunded_count}</div>
                  <div className="tile-label">
                    <span className="dot is-blue" />
                    Оформлено возвратов
                  </div>
                </div>
                <div className="tile">
                  <div className="tile-value">{payments.pending_count}</div>
                  <div className="tile-label">
                    <span className="dot is-amber" />
                    Ожидают завершения
                  </div>
                </div>
                <div
                  className="tile"
                  style={{
                    gridColumn: '1 / -1',
                    borderColor: unresolved ? '#efdcc0' : 'var(--line)',
                    background: unresolved ? 'var(--gold-soft)' : 'var(--surface-soft)',
                  }}
                >
                  <div className="tile-value" style={{ color: unresolved ? '#8b5a10' : 'var(--green)' }}>
                    {unresolved}
                  </div>
                  <div className="tile-label">
                    <span className={`dot ${unresolved ? 'is-amber' : 'is-green'}`} />
                    {unresolved
                      ? 'Неразобранных исключений — требуется внимание оператора'
                      : 'Неразобранных исключений нет'}
                  </div>
                </div>
              </div>
            )}
          </section>
        </div>
      </div>
    </>
  )
}
