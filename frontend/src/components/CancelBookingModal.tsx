import { useState, type FormEvent } from 'react'
import { api, errorMessage } from '../api/client'
import { Icon } from './Icon'
import { Modal } from './Modal'
import { useToast } from './ToastProvider'

interface CancelBookingModalProps {
  bookingId: number
  onClose: () => void
  onDone: () => void
}

export function CancelBookingModal({ bookingId, onClose, onDone }: CancelBookingModalProps) {
  const [reason, setReason] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const { showToast } = useToast()

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    const trimmed = reason.trim()
    if (!trimmed) {
      setError('Укажите причину отмены.')
      return
    }
    setError('')
    setBusy(true)
    try {
      await api(`/bookings/${bookingId}/cancel`, { method: 'POST', body: { reason: trimmed } })
      showToast('Бронирование отменено.', 'success')
      onClose()
      onDone()
    } catch (err) {
      setError(errorMessage(err, 'Не удалось отменить бронирование.'))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Modal
      title={`Отменить бронь №${bookingId}?`}
      subtitle="Отмена действует сразу. Если оплата уже прошла, платёж попадёт оператору в очередь на возврат."
      onClose={onClose}
    >
      <form className="modal-form" onSubmit={submit} noValidate>
        {error ? (
          <div className="form-error" role="alert">
            {error}
          </div>
        ) : null}
        <div className="field">
          <label className="field-label" htmlFor="cancel-reason">
            Причина отмены
          </label>
          <textarea
            className="textarea"
            id="cancel-reason"
            name="reason"
            maxLength={300}
            placeholder="Например: гость попросил отменить поездку"
            value={reason}
            onChange={(event) => setReason(event.target.value)}
            required
          />
        </div>
        <div className="notice is-warning">
          <Icon name="alert" />
          <div>
            Отменить можно только бронь в статусе «Ожидает оплаты» или «Подтверждено». Действие нельзя отменить через
            интерфейс.
          </div>
        </div>
        <div className="modal-foot">
          <button type="button" className="btn btn-ghost" onClick={onClose}>
            Не отменять
          </button>
          <button type="submit" className="btn btn-danger" disabled={busy}>
            {busy ? <span className="spinner-xs" /> : <Icon name="x" className="icon-sm" />}
            <span className="btn-label">{busy ? 'Отменяем…' : 'Отменить бронирование'}</span>
          </button>
        </div>
      </form>
    </Modal>
  )
}
