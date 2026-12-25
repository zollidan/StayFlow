import { useEffect, useState, type FormEvent } from 'react'
import { Link } from 'react-router-dom'
import { api, errorMessage } from '../api/client'
import { useAuth } from '../auth/AuthContext'
import { Icon } from '../components/Icon'
import { Modal } from '../components/Modal'
import { StatusBadge } from '../components/StatusBadge'
import { EmptyState, ErrorState, LoadingState, PageHeader } from '../components/StateViews'
import { useToast } from '../components/ToastProvider'
import type { ExceptionItem, ItemsResponse } from '../types/api'
import { fmtDateTimeYear, fmtMoney } from '../utils/format'
import { BOOKING_STATUS, PAYMENT_STATUS, issueInfo } from '../utils/status'

interface ResolveModalProps {
  item: ExceptionItem
  resolution: 'close' | 'refund'
  onClose: () => void
  onDone: () => void
}

function ResolveModal({ item, resolution, onClose, onDone }: ResolveModalProps) {
  const isRefund = resolution === 'refund'
  const info = issueInfo(item.issue)
  const [note, setNote] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const { showToast } = useToast()

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    setError('')
    setBusy(true)
    try {
      await api(`/operator/exceptions/${item.payment_id}/resolve`, {
        method: 'POST',
        body: { resolution, note: note.trim() },
      })
      showToast(isRefund ? 'Возврат оформлен, исключение закрыто.' : 'Исключение закрыто.', 'success')
      onClose()
      onDone()
    } catch (err) {
      setError(errorMessage(err, 'Не удалось обработать исключение.'))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Modal
      title={isRefund ? 'Оформить возврат?' : 'Закрыть исключение?'}
      subtitle={`Платёж #${item.payment_id} · бронь №${item.booking_id} · ${info.label}`}
      onClose={onClose}
    >
      <form className="modal-form" onSubmit={submit} noValidate>
        {error ? (
          <div className="form-error" role="alert">
            {error}
          </div>
        ) : null}
        <div className="card-flat" style={{ padding: '14px 16px', background: 'var(--surface-soft)', boxShadow: 'none' }}>
          <div className="summary-row">
            <span className="lbl">Платёж</span>
            <span className="val">
              #{item.payment_id} · {fmtMoney(item.payment_amount)}
            </span>
          </div>
          <div className="summary-row">
            <span className="lbl">Статус платежа</span>
            <span className="val">{PAYMENT_STATUS[item.payment_status].label}</span>
          </div>
          <div className="summary-row">
            <span className="lbl">Бронирование</span>
            <span className="val">
              №{item.booking_id} · {BOOKING_STATUS[item.booking_status].label}
            </span>
          </div>
        </div>
        <div className="field">
          <label className="field-label" htmlFor="resolve-note">
            Комментарий оператора
          </label>
          <textarea
            className="textarea"
            id="resolve-note"
            maxLength={500}
            placeholder={
              isRefund
                ? 'Например: возврат по отменённой брони'
                : 'Например: гость уведомлён, оплата будет повторена'
            }
            value={note}
            onChange={(event) => setNote(event.target.value)}
          />
        </div>
        <div className={`notice ${isRefund ? 'is-warning' : ''}`.trim()}>
          <Icon name={isRefund ? 'wallet' : 'info'} />
          <div>
            {isRefund
              ? 'Платёж будет переведён в статус «Возврат», исключение — закрыто. В демо-стенде внешний провайдер не вызывается; в реальной системе здесь был бы запрос на возврат.'
              : 'Исключение будет помечено обработанным. Статус платежа и бронирования не изменится.'}
          </div>
        </div>
        <div className="modal-foot">
          <button type="button" className="btn btn-ghost" onClick={onClose}>
            Отмена
          </button>
          <button type="submit" className="btn btn-primary" disabled={busy}>
            {busy ? <span className="spinner-xs" /> : <Icon name={isRefund ? 'wallet' : 'check'} className="icon-sm" />}
            <span className="btn-label">
              {busy ? 'Сохраняем…' : isRefund ? 'Оформить возврат' : 'Закрыть исключение'}
            </span>
          </button>
        </div>
      </form>
    </Modal>
  )
}

export function ExceptionsPage() {
  const { user } = useAuth()
  const canResolve = user?.role === 'booking_operator'

  const [items, setItems] = useState<ExceptionItem[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [reloadKey, setReloadKey] = useState(0)
  const [resolveState, setResolveState] = useState<{
    item: ExceptionItem
    resolution: 'close' | 'refund'
  } | null>(null)

  useEffect(() => {
    let cancelled = false
    setLoading(true)
    setError('')
    api<ItemsResponse<ExceptionItem>>('/operator/exceptions')
      .then((response) => {
        if (!cancelled) setItems(response.items)
      })
      .catch((err) => {
        if (!cancelled) setError(errorMessage(err, 'Не удалось загрузить очередь исключений.'))
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })
    return () => {
      cancelled = true
    }
  }, [reloadKey])

  const reload = () => setReloadKey((key) => key + 1)

  const countIssue = (...codes: string[]): number =>
    items.filter((item) => codes.includes(item.issue)).length

  const stats = [
    { label: 'Всего в очереди', value: items.length, icon: 'alert', cls: items.length ? 'is-gold' : 'is-green' },
    { label: 'Требуется возврат', value: countIssue('refund_required'), icon: 'wallet', cls: 'is-blue' },
    { label: 'Поздние оплаты', value: countIssue('late_success'), icon: 'clock', cls: 'is-gold' },
    {
      label: 'Расхождения и ошибки',
      value: countIssue(
        'amount_mismatch',
        'currency_mismatch',
        'payment_failed',
        'conflicting_result',
        'duplicate_payment',
        'success_after_refund',
        'booking_not_found',
        'confirmation_rejected',
      ),
      icon: 'card',
      cls: 'is-coral',
    },
  ]

  return (
    <>
      <PageHeader
        title="Исключения по платежам"
        subtitle="Поздние оплаты, расхождения суммы или валюты, неуспешные попытки и платежи по отменённым броням. Разберите каждое исключение: закройте его или оформите возврат."
        actions={
          <button type="button" className="btn btn-ghost" onClick={reload} disabled={loading}>
            <Icon name="refresh" className="icon-sm" />
            Обновить
          </button>
        }
      />

      {loading && items.length === 0 ? <LoadingState text="Загружаем очередь исключений…" /> : null}
      {!loading && error ? <ErrorState message={error} onRetry={reload} /> : null}

      {!error ? (
        <>
          <div className="stats-row">
            {stats.map((stat) => (
              <div className="stat-card" key={stat.label}>
                <span className={`stat-icon ${stat.cls}`}>
                  <Icon name={stat.icon} className="icon-lg" />
                </span>
                <div>
                  <div className="stat-value">{stat.value}</div>
                  <div className="stat-label">{stat.label}</div>
                </div>
              </div>
            ))}
          </div>

          {!loading && items.length === 0 ? (
            <EmptyState
              iconName="check-circle"
              title="Очередь исключений пуста"
              text="Все платежи обработаны корректно. Новые исключения появятся здесь автоматически после события от провайдера или отмены оплаченной брони."
            />
          ) : (
            <div className="exception-list">
              {items.map((item) => {
                const info = issueInfo(item.issue)
                const borderCls = info.tone === 'danger' ? 'is-danger' : info.tone === 'blue' ? 'is-blue' : 'is-gold'
                return (
                  <article className={`exception-card ${borderCls}`} key={item.payment_id}>
                    <div className="exception-top">
                      <div className="exception-id">
                        <span className={`issue-badge is-${info.tone}`}>
                          <Icon name={info.icon} className="icon-sm" />
                          {info.label}
                        </span>
                        <span>Платёж #{item.payment_id}</span>
                        <StatusBadge info={PAYMENT_STATUS[item.payment_status]} />
                      </div>
                      <Link className="btn btn-ghost btn-sm" to={`/bookings/${item.booking_id}`}>
                        <Icon name="receipt" className="icon-sm" />
                        Бронь №{item.booking_id}
                        <Icon name="chevron-right" className="icon-sm" />
                      </Link>
                    </div>
                    <div className="exception-grid">
                      <div className="kv">
                        <span className="kv-label">Статус брони</span>
                        <span className="kv-value">
                          <StatusBadge info={BOOKING_STATUS[item.booking_status]} />
                        </span>
                      </div>
                      <div className="kv">
                        <span className="kv-label">Сумма брони</span>
                        <span className="kv-value">{fmtMoney(item.total_amount)}</span>
                      </div>
                      <div className="kv">
                        <span className="kv-label">Сумма платежа</span>
                        <span className="kv-value">
                          {fmtMoney(item.payment_amount)} {item.currency}
                        </span>
                      </div>
                      <div className="kv">
                        <span className="kv-label">Резерв до</span>
                        <span className="kv-value">{item.hold_until ? fmtDateTimeYear(item.hold_until) : '—'}</span>
                      </div>
                      <div className="kv kv-span-2">
                        <span className="kv-label">Provider ref</span>
                        <span className="kv-value mono">{item.provider_ref}</span>
                      </div>
                      <div className="kv">
                        <span className="kv-label">Создан платёж</span>
                        <span className="kv-value">{fmtDateTimeYear(item.payment_created_at)}</span>
                      </div>
                      <div className="kv">
                        <span className="kv-label">Код исключения</span>
                        <span className="kv-value mono">{item.exception_code || item.issue || '—'}</span>
                      </div>
                    </div>
                    {item.exception_message ? (
                      <div className="exception-message notice is-warning">
                        <Icon name="info" />
                        <div>{item.exception_message}</div>
                      </div>
                    ) : null}
                    <div className="exception-actions">
                      {canResolve ? (
                        <>
                          <button
                            type="button"
                            className="btn btn-ghost btn-sm"
                            onClick={() => setResolveState({ item, resolution: 'close' })}
                          >
                            <Icon name="check" className="icon-sm" />
                            Закрыть
                          </button>
                          {item.payment_status === 'succeeded' ? (
                            <button
                              type="button"
                              className="btn btn-primary btn-sm"
                              onClick={() => setResolveState({ item, resolution: 'refund' })}
                            >
                              <Icon name="wallet" className="icon-sm" />
                              Оформить возврат
                            </button>
                          ) : null}
                        </>
                      ) : (
                        <span className="muted small">
                          Режим просмотра · действия доступны оператору бронирований
                        </span>
                      )}
                    </div>
                  </article>
                )
              })}
            </div>
          )}
        </>
      ) : null}

      {resolveState ? (
        <ResolveModal
          item={resolveState.item}
          resolution={resolveState.resolution}
          onClose={() => setResolveState(null)}
          onDone={reload}
        />
      ) : null}
    </>
  )
}
