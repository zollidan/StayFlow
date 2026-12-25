import { useState } from 'react'
import { Link } from 'react-router-dom'
import { api, errorMessage } from '../api/client'
import { useAuth } from '../auth/AuthContext'
import type { Ticket, TicketStatus } from '../types/api'
import { fmtDateTimeYear } from '../utils/format'
import { TICKET_STATUS } from '../utils/status'
import { Icon } from './Icon'
import { Modal } from './Modal'
import { StatusBadge } from './StatusBadge'
import { useToast } from './ToastProvider'

interface TicketModalProps {
  ticket: Ticket
  onClose: () => void
  onDone: () => void
}

export function TicketModal({ ticket, onClose, onDone }: TicketModalProps) {
  const { user } = useAuth()
  const { showToast } = useToast()
  const [note, setNote] = useState('')
  const [error, setError] = useState('')
  const [busyAction, setBusyAction] = useState<TicketStatus | null>(null)

  if (!user) return null
  const isSupport = user.role === 'support'
  const isStaff = isSupport || user.role === 'operations_manager'
  const canAct = isSupport && (ticket.status === 'open' || ticket.status === 'in_progress')

  const act = async (status: TicketStatus) => {
    setError('')
    setBusyAction(status)
    try {
      await api(`/tickets/${ticket.ticket_id}`, {
        method: 'PATCH',
        body: { status, resolution_note: note.trim() },
      })
      showToast(`Обращение переведено в статус «${TICKET_STATUS[status].label}».`, 'success')
      onClose()
      onDone()
    } catch (err) {
      setError(errorMessage(err, 'Не удалось изменить статус обращения.'))
    } finally {
      setBusyAction(null)
    }
  }

  return (
    <Modal
      title={ticket.subject}
      subtitle={`Обращение №${ticket.ticket_id} · ${TICKET_STATUS[ticket.status].label}`}
      size="modal-lg"
      onClose={onClose}
    >
      <div className="modal-form">
        <div className="row-between wrap gap-8">
          <div className="row wrap gap-8">
            <StatusBadge info={TICKET_STATUS[ticket.status]} />
            <span className="muted small">Бронь №{ticket.booking_id}</span>
          </div>
          <Link className="btn btn-ghost btn-sm" to={`/bookings/${ticket.booking_id}`} onClick={onClose}>
            <Icon name="calendar" className="icon-sm" />
            Открыть бронирование
          </Link>
        </div>

        <div className="kv-grid cols-3">
          <div className="kv">
            <span className="kv-label">Обращение</span>
            <span className="kv-value">№{ticket.ticket_id}</span>
          </div>
          <div className="kv">
            <span className="kv-label">Бронирование</span>
            <span className="kv-value">№{ticket.booking_id}</span>
          </div>
          {isStaff ? (
            <div className="kv">
              <span className="kv-label">Гость</span>
              <span className="kv-value">Пользователь #{ticket.guest_user_id}</span>
            </div>
          ) : null}
          <div className="kv">
            <span className="kv-label">Специалист</span>
            <span className="kv-value">
              {ticket.assigned_user_id ? `Пользователь #${ticket.assigned_user_id}` : 'Не назначен'}
            </span>
          </div>
          <div className="kv">
            <span className="kv-label">Создано</span>
            <span className="kv-value">{fmtDateTimeYear(ticket.created_at)}</span>
          </div>
          <div className="kv">
            <span className="kv-label">Обновлено</span>
            <span className="kv-value">{fmtDateTimeYear(ticket.updated_at)}</span>
          </div>
          {ticket.resolved_at ? (
            <div className="kv">
              <span className="kv-label">Закрыто</span>
              <span className="kv-value">{fmtDateTimeYear(ticket.resolved_at)}</span>
            </div>
          ) : null}
        </div>

        {ticket.message ? (
          <div className="notice">
            <Icon name="message" />
            <div>
              <strong>Сообщение гостя:</strong>
              <br />
              {ticket.message}
            </div>
          </div>
        ) : null}

        {ticket.resolution_note ? (
          <div className="notice is-success">
            <Icon name="check-circle" />
            <div>
              <strong>Комментарий решения:</strong>
              <br />
              {ticket.resolution_note}
            </div>
          </div>
        ) : null}

        {canAct ? (
          <>
            <div className="field">
              <label className="field-label" htmlFor="ticket-resolution-note">
                Комментарий решения
              </label>
              <textarea
                className="textarea"
                id="ticket-resolution-note"
                maxLength={1000}
                placeholder="Например: заезд после 20:00 возможен, номер забронирован"
                value={note}
                onChange={(event) => setNote(event.target.value)}
              />
              <span className="field-hint">Комментарий увидят гость и руководитель. Для перевода в работу он необязателен.</span>
            </div>
            {error ? (
              <div className="form-error" role="alert">
                {error}
              </div>
            ) : null}
            <div className="modal-foot" style={{ justifyContent: 'space-between' }}>
              <div className="row wrap gap-8">
                {ticket.status === 'open' ? (
                  <button
                    type="button"
                    className="btn btn-ghost btn-sm"
                    disabled={busyAction !== null}
                    onClick={() => void act('in_progress')}
                  >
                    {busyAction === 'in_progress' ? <span className="spinner-xs" /> : <Icon name="clock" className="icon-sm" />}
                    <span className="btn-label">Взять в работу</span>
                  </button>
                ) : null}
                <button
                  type="button"
                  className="btn btn-danger-ghost btn-sm"
                  disabled={busyAction !== null}
                  onClick={() => void act('rejected')}
                >
                  {busyAction === 'rejected' ? <span className="spinner-xs" /> : <Icon name="x" className="icon-sm" />}
                  <span className="btn-label">Отклонить</span>
                </button>
              </div>
              <div className="row wrap gap-8">
                <button type="button" className="btn btn-ghost btn-sm" onClick={onClose}>
                  Закрыть
                </button>
                <button
                  type="button"
                  className="btn btn-success btn-sm"
                  disabled={busyAction !== null}
                  onClick={() => void act('resolved')}
                >
                  {busyAction === 'resolved' ? <span className="spinner-xs" /> : <Icon name="check" className="icon-sm" />}
                  <span className="btn-label">Решить</span>
                </button>
              </div>
            </div>
          </>
        ) : (
          <>
            <div className="notice">
              <Icon name="info" />
              <div>
                Обращение{' '}
                {ticket.status === 'resolved' || ticket.status === 'rejected'
                  ? 'закрыто'
                  : 'доступно только для чтения'}
                {user.role === 'guest' ? '. Специалист поддержки изменит статус после рассмотрения.' : '.'}
              </div>
            </div>
            <div className="modal-foot">
              <button type="button" className="btn btn-primary btn-sm" onClick={onClose}>
                Закрыть
              </button>
            </div>
          </>
        )}
      </div>
    </Modal>
  )
}
