import { useEffect, useState } from 'react'
import { api, errorMessage } from '../api/client'
import { useAuth } from '../auth/AuthContext'
import { Icon } from '../components/Icon'
import { NewTicketModal } from '../components/NewTicketModal'
import { StatusBadge } from '../components/StatusBadge'
import { TicketModal } from '../components/TicketModal'
import { EmptyState, ErrorState, LoadingState, PageHeader } from '../components/StateViews'
import type { ItemsResponse, Ticket, TicketStatus } from '../types/api'
import { fmtDateTimeYear } from '../utils/format'
import { TICKET_STATUS } from '../utils/status'

type FilterKey = 'all' | TicketStatus

const FILTERS: Array<{ key: FilterKey; label: string }> = [
  { key: 'all', label: 'Все' },
  { key: 'open', label: 'Открытые' },
  { key: 'in_progress', label: 'В работе' },
  { key: 'resolved', label: 'Решённые' },
  { key: 'rejected', label: 'Отклонённые' },
]

function ticketIcon(status: TicketStatus): { name: string; cls: string } {
  if (status === 'resolved') return { name: 'check-circle', cls: 'is-resolved' }
  if (status === 'rejected') return { name: 'x-circle', cls: 'is-rejected' }
  if (status === 'in_progress') return { name: 'clock', cls: 'is-progress' }
  return { name: 'message', cls: '' }
}

export function TicketsPage() {
  const { user } = useAuth()
  const [tickets, setTickets] = useState<Ticket[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [reloadKey, setReloadKey] = useState(0)
  const [filter, setFilter] = useState<FilterKey>('all')
  const [selectedTicket, setSelectedTicket] = useState<Ticket | null>(null)
  const [newOpen, setNewOpen] = useState(false)

  const isGuest = user?.role === 'guest'
  const isSupport = user?.role === 'support'

  useEffect(() => {
    let cancelled = false
    setLoading(true)
    setError('')
    api<ItemsResponse<Ticket>>('/tickets')
      .then((response) => {
        if (!cancelled) setTickets(response.items)
      })
      .catch((err) => {
        if (!cancelled) setError(errorMessage(err, 'Не удалось загрузить обращения.'))
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })
    return () => {
      cancelled = true
    }
  }, [reloadKey])

  const reload = () => setReloadKey((key) => key + 1)
  const filtered = filter === 'all' ? tickets : tickets.filter((ticket) => ticket.status === filter)

  return (
    <>
      <PageHeader
        title={isGuest ? 'Поддержка' : 'Обращения'}
        subtitle={
          isGuest
            ? 'Обращения по вашим бронированиям: уточнения, переносы, отмены. Специалист поддержки ответит и изменит статус.'
            : isSupport
              ? 'Берите обращения в работу, отвечайте гостям и закрывайте их с комментарием. Для отмены брони откройте её карточку.'
              : 'Контроль качества обслуживания: все обращения гостей, назначенные специалисты и статусы решения.'
        }
        actions={
          isGuest ? (
            <button type="button" className="btn btn-primary" onClick={() => setNewOpen(true)}>
              <Icon name="plus" className="icon-sm" />
              Новое обращение
            </button>
          ) : null
        }
      />

      {!loading && !error && tickets.length > 0 ? (
        <div className="chip-bar mb-20" aria-label="Фильтр по статусу">
          {FILTERS.map((item) => {
            const count =
              item.key === 'all' ? tickets.length : tickets.filter((ticket) => ticket.status === item.key).length
            return (
              <button
                key={item.key}
                type="button"
                className={`chip ${filter === item.key ? 'active' : ''}`}
                onClick={() => setFilter(item.key)}
              >
                {item.label} <span className="chip-count">{count}</span>
              </button>
            )
          })}
        </div>
      ) : null}

      {loading ? <LoadingState text="Загружаем обращения…" /> : null}
      {!loading && error ? <ErrorState message={error} onRetry={reload} /> : null}

      {!loading && !error && tickets.length === 0 ? (
        <EmptyState
          iconName="life"
          title="Обращений пока нет"
          text={
            isGuest
              ? 'Если возник вопрос по бронированию, создайте обращение — поддержка увидит его в своей очереди.'
              : 'Обращения гостей будут появляться в этом списке.'
          }
          action={
            isGuest ? (
              <button type="button" className="btn btn-primary" onClick={() => setNewOpen(true)}>
                <Icon name="plus" className="icon-sm" />
                Новое обращение
              </button>
            ) : undefined
          }
        />
      ) : null}

      {!loading && !error && tickets.length > 0 && filtered.length === 0 ? (
        <EmptyState
          iconName="filter"
          title="В этом статусе обращений нет"
          text="Выберите другой фильтр, чтобы увидеть остальные обращения."
          action={
            <button type="button" className="btn btn-ghost" onClick={() => setFilter('all')}>
              Показать все
            </button>
          }
        />
      ) : null}

      {!loading && !error && filtered.length > 0 ? (
        <div className="ticket-list">
          {filtered.map((ticket) => {
            const ic = ticketIcon(ticket.status)
            return (
              <article
                className="ticket-card"
                key={ticket.ticket_id}
                role="button"
                tabIndex={0}
                aria-label={`Открыть обращение №${ticket.ticket_id}`}
                onClick={() => setSelectedTicket(ticket)}
                onKeyDown={(event) => {
                  if (event.key === 'Enter' || event.key === ' ') {
                    event.preventDefault()
                    setSelectedTicket(ticket)
                  }
                }}
              >
                <span className={`ticket-icon ${ic.cls}`}>
                  <Icon name={ic.name} className="icon-lg" />
                </span>
                <div className="ticket-main">
                  <div className="ticket-subject">{ticket.subject}</div>
                  <div className="ticket-meta">
                    <span>№{ticket.ticket_id}</span>
                    <span>
                      <Icon name="calendar" className="icon-sm" /> Бронь №{ticket.booking_id}
                    </span>
                    {!isGuest ? <span>Гость #{ticket.guest_user_id}</span> : null}
                    <span>
                      <Icon name="clock" className="icon-sm" /> {fmtDateTimeYear(ticket.created_at)}
                    </span>
                    <span>
                      <Icon name="user" className="icon-sm" />{' '}
                      {ticket.assigned_user_id
                        ? `Специалист #${ticket.assigned_user_id}`
                        : 'Не назначен'}
                    </span>
                  </div>
                  {ticket.message ? <div className="ticket-excerpt">{ticket.message}</div> : null}
                </div>
                <div className="ticket-side">
                  <StatusBadge info={TICKET_STATUS[ticket.status]} />
                  <Icon name="chevron-right" className="icon-sm muted" />
                </div>
              </article>
            )
          })}
        </div>
      ) : null}

      {selectedTicket ? (
        <TicketModal
          ticket={selectedTicket}
          onClose={() => setSelectedTicket(null)}
          onDone={reload}
        />
      ) : null}
      {newOpen ? (
        <NewTicketModal
          onClose={() => setNewOpen(false)}
          onDone={() => {
            if (isGuest) reload()
          }}
        />
      ) : null}
    </>
  )
}
