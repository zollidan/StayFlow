import { useEffect, useState } from 'react'
import { api, errorMessage } from '../api/client'
import { useAuth } from '../auth/AuthContext'
import { useConfirm } from '../components/ConfirmProvider'
import { Icon } from '../components/Icon'
import { RejectRoomModal, RoomFormModal } from '../components/RoomModals'
import { StatusBadge } from '../components/StatusBadge'
import { EmptyState, ErrorState, LoadingState, PageHeader } from '../components/StateViews'
import { useToast } from '../components/ToastProvider'
import { coverClass } from '../components/Cover'
import type { Hotel, ItemsResponse, Room, RoomStatus } from '../types/api'
import { fmtDateTime, fmtMoney, plural } from '../utils/format'
import { ROOM_STATUS } from '../utils/status'

type FilterKey = 'all' | RoomStatus

const REP_FILTERS: Array<{ key: FilterKey; label: string }> = [
  { key: 'all', label: 'Все' },
  { key: 'draft', label: 'Черновики' },
  { key: 'pending', label: 'На модерации' },
  { key: 'published', label: 'Опубликованные' },
  { key: 'rejected', label: 'Отклонённые' },
]

const MOD_FILTERS: Array<{ key: FilterKey; label: string }> = [
  { key: 'pending', label: 'На модерации' },
  { key: 'all', label: 'Все карточки' },
  { key: 'rejected', label: 'Отклонённые' },
  { key: 'published', label: 'Опубликованные' },
  { key: 'draft', label: 'Черновики' },
]

const STATUS_ORDER: Record<RoomStatus, number> = {
  pending: 0,
  rejected: 1,
  draft: 2,
  published: 3,
  archived: 4,
}

function guestsLabel(capacity: number): string {
  return `${capacity} ${plural(capacity, ['гость', 'гостя', 'гостей'])}`
}

export function RoomsPage() {
  const { user } = useAuth()
  const { showToast } = useToast()
  const confirm = useConfirm()
  const isRep = user?.role === 'hotel_representative'

  const [rooms, setRooms] = useState<Room[]>([])
  const [hotels, setHotels] = useState<Hotel[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [reloadKey, setReloadKey] = useState(0)
  const [filter, setFilter] = useState<FilterKey>(isRep ? 'all' : 'pending')
  const [formRoom, setFormRoom] = useState<{ room: Room | null } | null>(null)
  const [rejectRoom, setRejectRoom] = useState<Room | null>(null)

  useEffect(() => {
    let cancelled = false
    setLoading(true)
    setError('')
    Promise.all([api<ItemsResponse<Room>>('/rooms'), api<ItemsResponse<Hotel>>('/hotels')])
      .then(([roomsResponse, hotelsResponse]) => {
        if (cancelled) return
        setRooms(roomsResponse.items)
        setHotels(hotelsResponse.items)
      })
      .catch((err) => {
        if (!cancelled) setError(errorMessage(err, 'Не удалось загрузить карточки номеров.'))
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })
    return () => {
      cancelled = true
    }
  }, [reloadKey])

  const reload = () => setReloadKey((key) => key + 1)

  const countByStatus = (status: RoomStatus): number => rooms.filter((room) => room.status === status).length

  const submitRoom = async (room: Room) => {
    const ok = await confirm({
      title: 'Отправить номер на модерацию?',
      message: (
        <>
          Карточка «Номер {room.room_number}» ({room.hotel_name}) станет доступна модератору. До публикации она не видна
          гостям.
        </>
      ),
      confirmText: 'Отправить на модерацию',
    })
    if (!ok) return
    try {
      await api<Room>(`/rooms/${room.room_id}/submit`, { method: 'POST' })
      showToast('Карточка отправлена на модерацию.', 'success')
      reload()
    } catch (err) {
      showToast(errorMessage(err, 'Не удалось отправить карточку.'), 'error')
      reload()
    }
  }

  const approveRoom = async (room: Room) => {
    const ok = await confirm({
      title: 'Опубликовать номер?',
      message: (
        <>
          Карточка «Номер {room.room_number}» в отеле «{room.hotel_name}» станет доступна гостям в поиске и
          бронировании.
        </>
      ),
      confirmText: 'Опубликовать',
    })
    if (!ok) return
    try {
      await api<Room>(`/rooms/${room.room_id}/approve`, { method: 'POST' })
      showToast('Карточка опубликована и доступна в поиске.', 'success')
      reload()
    } catch (err) {
      showToast(errorMessage(err, 'Не удалось опубликовать карточку.'), 'error')
      reload()
    }
  }

  const deleteRoom = async (room: Room) => {
    const ok = await confirm({
      title: 'Удалить черновик?',
      message: (
        <>
          Черновик «Номер {room.room_number}» будет удалён без возможности восстановления. Удалить можно только черновик
          без броней.
        </>
      ),
      confirmText: 'Удалить',
      tone: 'danger',
    })
    if (!ok) return
    try {
      await api(`/rooms/${room.room_id}`, { method: 'DELETE' })
      showToast('Черновик удалён.', 'success')
      reload()
    } catch (err) {
      showToast(errorMessage(err, 'Не удалось удалить черновик.'), 'error')
      reload()
    }
  }

  const filters = isRep ? REP_FILTERS : MOD_FILTERS
  const activeFilter: FilterKey = filters.some((item) => item.key === filter) ? filter : isRep ? 'all' : 'pending'
  const filtered = (activeFilter === 'all' ? rooms : rooms.filter((room) => room.status === activeFilter)).slice()
  if (!isRep && activeFilter === 'all') {
    filtered.sort((a, b) => STATUS_ORDER[a.status] - STATUS_ORDER[b.status] || b.room_id - a.room_id)
  }

  const stats = isRep
    ? [
        { label: 'Всего номеров', value: rooms.length, icon: 'building', cls: '' },
        { label: 'Опубликовано', value: countByStatus('published'), icon: 'check-circle', cls: 'is-green' },
        { label: 'На модерации', value: countByStatus('pending'), icon: 'clock', cls: 'is-gold' },
        { label: 'Черновики и отклонённые', value: countByStatus('draft') + countByStatus('rejected'), icon: 'edit', cls: 'is-coral' },
      ]
    : [
        { label: 'На модерации', value: countByStatus('pending'), icon: 'shield', cls: 'is-gold' },
        { label: 'Опубликовано', value: countByStatus('published'), icon: 'check-circle', cls: 'is-green' },
        { label: 'Отклонено', value: countByStatus('rejected'), icon: 'x-circle', cls: 'is-coral' },
        { label: 'Всего карточек', value: rooms.length, icon: 'building', cls: '' },
      ]

  const renderActions = (room: Room) => {
    if (isRep) {
      const editBtn = (
        <button type="button" className="btn btn-ghost btn-sm" onClick={() => setFormRoom({ room })}>
          <Icon name="edit" className="icon-sm" />
          {room.status === 'rejected' ? 'Исправить' : 'Редактировать'}
        </button>
      )
      if (room.status === 'draft') {
        return (
          <>
            {editBtn}
            <button type="button" className="btn btn-primary btn-sm" onClick={() => void submitRoom(room)}>
              <Icon name="send" className="icon-sm" />
              На модерацию
            </button>
            <button type="button" className="btn btn-danger-ghost btn-sm" onClick={() => void deleteRoom(room)}>
              <Icon name="trash" className="icon-sm" />
              Удалить
            </button>
          </>
        )
      }
      if (room.status === 'rejected') {
        return (
          <>
            {editBtn}
            <button type="button" className="btn btn-primary btn-sm" onClick={() => void submitRoom(room)}>
              <Icon name="send" className="icon-sm" />
              На модерацию
            </button>
          </>
        )
      }
      if (room.status === 'pending') return <span className="muted small">Ожидает проверки модератором</span>
      if (room.status === 'published') {
        return (
          <span className="status-badge is-green no-dot">
            <Icon name="check" className="icon-sm" /> В поиске
          </span>
        )
      }
      return null
    }

    if (room.status === 'pending') {
      return (
        <>
          <button type="button" className="btn btn-success btn-sm" onClick={() => void approveRoom(room)}>
            <Icon name="check" className="icon-sm" />
            Опубликовать
          </button>
          <button type="button" className="btn btn-danger-ghost btn-sm" onClick={() => setRejectRoom(room)}>
            <Icon name="x" className="icon-sm" />
            Отклонить
          </button>
        </>
      )
    }
    if (room.status === 'published') {
      return (
        <span className="status-badge is-green no-dot">
          <Icon name="check" className="icon-sm" /> В каталоге
        </span>
      )
    }
    return null
  }

  const renderCard = (room: Room) => {
    const cardClass =
      room.status === 'pending' ? 'is-pending' : room.status === 'rejected' ? 'is-rejected' : ''
    return (
      <article className={`room-card ${cardClass}`.trim()} key={room.room_id}>
        <div className="room-card-main">
          <div className="room-title-line">
            <span className="room-number">Номер {room.room_number}</span>
            <StatusBadge info={ROOM_STATUS[room.status]} />
            {!isRep ? (
              <span className="muted small">
                {room.hotel_name} · {room.city}
              </span>
            ) : null}
          </div>
          <div className="room-meta">
            <span>
              <Icon name="users" className="icon-sm" /> {guestsLabel(room.capacity)}
            </span>
            {isRep ? (
              <span>
                <Icon name="pin" className="icon-sm" /> {room.hotel_name}, {room.city}
              </span>
            ) : null}
            <span>
              <Icon name="calendar" className="icon-sm" /> создан {fmtDateTime(room.created_at)}
            </span>
          </div>
          {room.rejection_reason ? (
            <div className="reject-reason">
              <strong>Причина отклонения:</strong> {room.rejection_reason}
            </div>
          ) : null}
        </div>
        <div className="room-actions-col">
          <div className="room-rate">
            {fmtMoney(room.nightly_rate)} <small>/ ночь</small>
          </div>
          <div className="room-actions">{renderActions(room)}</div>
        </div>
      </article>
    )
  }

  return (
    <>
      <PageHeader
        title={isRep ? 'Мои номера' : 'Модерация предложений'}
        subtitle={
          isRep
            ? 'Управляйте карточками номеров и тарифами: создавайте черновики, редактируйте и отправляйте на модерацию.'
            : 'Проверяйте карточки от представителей отелей: публикуйте в каталоге или отклоняйте с указанием причины.'
        }
        actions={
          isRep ? (
            <button type="button" className="btn btn-primary" onClick={() => setFormRoom({ room: null })}>
              <Icon name="plus" className="icon-sm" />
              Новый черновик
            </button>
          ) : null
        }
      />

      {loading ? <LoadingState text="Загружаем карточки номеров…" /> : null}
      {!loading && error ? <ErrorState message={error} onRetry={reload} /> : null}

      {!loading && !error ? (
        <>
          <div className="stats-row">
            {stats.map((item) => (
              <div className="stat-card" key={item.label}>
                <span className={`stat-icon ${item.cls}`}>
                  <Icon name={item.icon} className="icon-lg" />
                </span>
                <div>
                  <div className="stat-value">{item.value}</div>
                  <div className="stat-label">{item.label}</div>
                </div>
              </div>
            ))}
          </div>

          <div className="chip-bar mb-20" aria-label="Фильтр по статусу">
            {filters.map((item) => {
              const count = item.key === 'all' ? rooms.length : rooms.filter((room) => room.status === item.key).length
              return (
                <button
                  key={item.key}
                  type="button"
                  className={`chip ${activeFilter === item.key ? 'active' : ''}`}
                  onClick={() => setFilter(item.key)}
                >
                  {item.label} <span className="chip-count">{count}</span>
                </button>
              )
            })}
          </div>

          {filtered.length === 0 ? (
            <EmptyState
              iconName={isRep ? 'building' : 'shield'}
              title={!isRep && activeFilter === 'pending' ? 'Очередь модерации пуста' : 'Карточек нет'}
              text={
                isRep
                  ? activeFilter === 'all'
                    ? 'Создайте первый черновик номера, укажите вместимость и тариф — затем отправьте его на модерацию.'
                    : 'В этом статусе карточек нет. Выберите другой фильтр или создайте новый черновик.'
                  : activeFilter === 'pending'
                    ? 'Все карточки проверены. Новые предложения появятся здесь, как только представители отправят их на модерацию.'
                    : 'В этом статусе карточек нет.'
              }
            />
          ) : isRep ? (
            <>
              {hotels.map((hotel) => {
                const hotelRooms = filtered.filter((room) => room.hotel_id === hotel.hotel_id)
                if (hotelRooms.length === 0) return null
                return (
                  <section className="hotel-section" key={hotel.hotel_id}>
                    <div className="hotel-head">
                      <div className="hotel-title-wrap">
                        <span className={`hotel-mark ${coverClass(hotel.hotel_id, hotel.name)}`}>
                          <Icon name="building" className="icon-lg" />
                        </span>
                        <div>
                          <div className="hotel-title">{hotel.name}</div>
                          <div className="hotel-meta">
                            {hotel.city} · {hotel.address} · {hotelRooms.length}{' '}
                            {plural(hotelRooms.length, ['номер', 'номера', 'номеров'])}
                          </div>
                        </div>
                      </div>
                    </div>
                    <div className="room-list">{hotelRooms.map(renderCard)}</div>
                  </section>
                )
              })}
              {(() => {
                const orphanRooms = filtered.filter(
                  (room) => !hotels.some((hotel) => hotel.hotel_id === room.hotel_id),
                )
                return orphanRooms.length > 0 ? (
                  <section className="hotel-section">
                    <div className="room-list">{orphanRooms.map(renderCard)}</div>
                  </section>
                ) : null
              })()}
            </>
          ) : (
            <div className="room-list">{filtered.map(renderCard)}</div>
          )}
        </>
      ) : null}

      {formRoom ? (
        <RoomFormModal
          room={formRoom.room}
          hotels={hotels}
          onClose={() => setFormRoom(null)}
          onDone={reload}
        />
      ) : null}
      {rejectRoom ? (
        <RejectRoomModal room={rejectRoom} onClose={() => setRejectRoom(null)} onDone={reload} />
      ) : null}
    </>
  )
}
