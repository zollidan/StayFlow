import { useState, type FormEvent } from 'react'
import { api, errorMessage } from '../api/client'
import type { Hotel, Room } from '../types/api'
import { Icon } from './Icon'
import { Modal } from './Modal'
import { useToast } from './ToastProvider'

interface RoomFormModalProps {
  room: Room | null
  hotels: Hotel[]
  onClose: () => void
  onDone: () => void
}

export function RoomFormModal({ room, hotels, onClose, onDone }: RoomFormModalProps) {
  const isEdit = Boolean(room)
  const [hotelId, setHotelId] = useState<number>(room?.hotel_id ?? hotels[0]?.hotel_id ?? 0)
  const [roomNumber, setRoomNumber] = useState(room?.room_number ?? '')
  const [capacity, setCapacity] = useState(String(room?.capacity ?? 2))
  const [nightlyRate, setNightlyRate] = useState(room ? String(room.nightly_rate) : '')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const { showToast } = useToast()

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    const numberValue = roomNumber.trim()
    const capacityValue = Number(capacity)
    const rateValue = Number(nightlyRate)
    if (!numberValue) {
      setError('Укажите номер.')
      return
    }
    if (!Number.isInteger(capacityValue) || capacityValue < 1 || capacityValue > 100) {
      setError('Вместимость должна быть целым числом от 1 до 100.')
      return
    }
    if (!Number.isFinite(rateValue) || rateValue <= 0) {
      setError('Укажите тариф больше нуля.')
      return
    }
    setError('')
    setBusy(true)
    try {
      if (room) {
        await api<Room>(`/rooms/${room.room_id}`, {
          method: 'PATCH',
          body: { room_number: numberValue, capacity: capacityValue, nightly_rate: rateValue },
        })
        showToast('Карточка номера обновлена.', 'success')
      } else {
        await api<Room>(`/hotels/${hotelId}/rooms`, {
          method: 'POST',
          body: { room_number: numberValue, capacity: capacityValue, nightly_rate: rateValue },
        })
        showToast('Черновик создан. Его можно отправить на модерацию.', 'success')
      }
      onClose()
      onDone()
    } catch (err) {
      setError(errorMessage(err, 'Не удалось сохранить карточку.'))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Modal
      title={room ? `Редактировать номер ${room.room_number}` : 'Новый черновик номера'}
      subtitle={
        room
          ? `${room.hotel_name} · ${room.city}`
          : 'Черновик появится в разделе «Мои номера» и будет доступен для отправки на модерацию.'
      }
      onClose={onClose}
    >
      <form className="modal-form" onSubmit={submit} noValidate>
        {error ? (
          <div className="form-error" role="alert">
            {error}
          </div>
        ) : null}
        <div className="form-grid">
          {!isEdit ? (
            <div className="field span-2">
              <label className="field-label" htmlFor="room-hotel">
                Гостиница
              </label>
              <select
                className="select"
                id="room-hotel"
                value={hotelId}
                onChange={(event) => setHotelId(Number(event.target.value))}
                required
              >
                {hotels.map((hotel) => (
                  <option key={hotel.hotel_id} value={hotel.hotel_id}>
                    {hotel.name} · {hotel.city}
                  </option>
                ))}
              </select>
            </div>
          ) : null}
          <div className="field">
            <label className="field-label" htmlFor="room-number">
              Номер
            </label>
            <input
              className="input"
              id="room-number"
              maxLength={20}
              placeholder="например, 104"
              value={roomNumber}
              onChange={(event) => setRoomNumber(event.target.value)}
              required
            />
          </div>
          <div className="field">
            <label className="field-label" htmlFor="room-capacity">
              Вместимость, гостей
            </label>
            <input
              className="input"
              id="room-capacity"
              type="number"
              min={1}
              max={100}
              step={1}
              value={capacity}
              onChange={(event) => setCapacity(event.target.value)}
              required
            />
          </div>
          <div className="field span-2">
            <label className="field-label" htmlFor="room-rate">
              Тариф за ночь, ₽
            </label>
            <input
              className="input"
              id="room-rate"
              type="number"
              min={0.01}
              max={1000000}
              step={0.01}
              placeholder="например, 6500"
              value={nightlyRate}
              onChange={(event) => setNightlyRate(event.target.value)}
              required
            />
            <span className="field-hint">Тариф фиксируется в бронировании на момент её создания.</span>
          </div>
        </div>
        {room?.status === 'rejected' ? (
          <div className="notice is-warning">
            <Icon name="info" />
            <div>
              После сохранения отклонённая карточка вернётся в статус «Черновик» — её можно будет снова отправить на
              модерацию.
            </div>
          </div>
        ) : null}
        <div className="modal-foot">
          <button type="button" className="btn btn-ghost" onClick={onClose}>
            Отмена
          </button>
          <button type="submit" className="btn btn-primary" disabled={busy}>
            {busy ? <span className="spinner-xs" /> : <Icon name="check" className="icon-sm" />}
            <span className="btn-label">
              {busy ? 'Сохраняем…' : isEdit ? 'Сохранить изменения' : 'Создать черновик'}
            </span>
          </button>
        </div>
      </form>
    </Modal>
  )
}

interface RejectRoomModalProps {
  room: Room
  onClose: () => void
  onDone: () => void
}

export function RejectRoomModal({ room, onClose, onDone }: RejectRoomModalProps) {
  const [reason, setReason] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const { showToast } = useToast()

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    const value = reason.trim()
    if (!value) {
      setError('Укажите причину отклонения.')
      return
    }
    setError('')
    setBusy(true)
    try {
      await api<Room>(`/rooms/${room.room_id}/reject`, { method: 'POST', body: { reason: value } })
      showToast('Карточка отклонена. Представитель увидит причину.', 'success')
      onClose()
      onDone()
    } catch (err) {
      setError(errorMessage(err, 'Не удалось отклонить карточку.'))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Modal
      title="Отклонить карточку номера"
      subtitle={`Номер ${room.room_number} · ${room.hotel_name}, ${room.city}`}
      onClose={onClose}
    >
      <form className="modal-form" onSubmit={submit} noValidate>
        {error ? (
          <div className="form-error" role="alert">
            {error}
          </div>
        ) : null}
        <div className="field">
          <label className="field-label" htmlFor="reject-reason-input">
            Причина отклонения
          </label>
          <textarea
            className="textarea"
            id="reject-reason-input"
            maxLength={500}
            placeholder="Что нужно исправить представителю отеля?"
            value={reason}
            onChange={(event) => setReason(event.target.value)}
            required
          />
          <span className="field-hint">
            Представитель увидит причину и сможет исправить карточку и отправить её повторно.
          </span>
        </div>
        <div className="modal-foot">
          <button type="button" className="btn btn-ghost" onClick={onClose}>
            Отмена
          </button>
          <button type="submit" className="btn btn-danger" disabled={busy}>
            {busy ? <span className="spinner-xs" /> : <Icon name="x" className="icon-sm" />}
            <span className="btn-label">{busy ? 'Отклоняем…' : 'Отклонить карточку'}</span>
          </button>
        </div>
      </form>
    </Modal>
  )
}
