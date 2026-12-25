import type { BookingStatus, PaymentStatus, Role, RoomStatus, TicketStatus } from '../types/api'

export type Tone = 'gray' | 'green' | 'amber' | 'red' | 'blue' | 'teal' | 'coral'

export interface StatusInfo {
  label: string
  tone: Tone
}

export const BOOKING_STATUS: Record<BookingStatus, StatusInfo> = {
  pending_payment: { label: 'Ожидает оплаты', tone: 'amber' },
  confirmed: { label: 'Подтверждено', tone: 'green' },
  cancelled: { label: 'Отменено', tone: 'red' },
  expired: { label: 'Резерв истёк', tone: 'gray' },
  completed: { label: 'Завершено', tone: 'blue' },
}

export const ROOM_STATUS: Record<RoomStatus, StatusInfo> = {
  draft: { label: 'Черновик', tone: 'gray' },
  pending: { label: 'На модерации', tone: 'amber' },
  published: { label: 'Опубликовано', tone: 'green' },
  rejected: { label: 'Отклонено', tone: 'red' },
  archived: { label: 'В архиве', tone: 'gray' },
}

export const PAYMENT_STATUS: Record<PaymentStatus, StatusInfo> = {
  pending: { label: 'Ожидает', tone: 'amber' },
  succeeded: { label: 'Оплачен', tone: 'green' },
  failed: { label: 'Ошибка', tone: 'red' },
  refunded: { label: 'Возврат', tone: 'blue' },
}

export const TICKET_STATUS: Record<TicketStatus, StatusInfo> = {
  open: { label: 'Открыто', tone: 'coral' },
  in_progress: { label: 'В работе', tone: 'blue' },
  resolved: { label: 'Решено', tone: 'green' },
  rejected: { label: 'Отклонено', tone: 'gray' },
}

export const ROLE_LABEL: Record<Role, string> = {
  guest: 'Гость',
  hotel_representative: 'Представитель отеля',
  moderator: 'Модератор',
  booking_operator: 'Оператор бронирований',
  support: 'Специалист поддержки',
  operations_manager: 'Руководитель',
}

export const ROLE_SHORT: Record<Role, string> = {
  guest: 'Гость',
  hotel_representative: 'Отельер',
  moderator: 'Модератор',
  booking_operator: 'Оператор',
  support: 'Поддержка',
  operations_manager: 'Руководитель',
}

export function defaultRoute(role: Role): string {
  switch (role) {
    case 'guest':
      return '/search'
    case 'hotel_representative':
    case 'moderator':
      return '/rooms'
    case 'booking_operator':
      return '/exceptions'
    case 'support':
      return '/tickets'
    case 'operations_manager':
      return '/report'
  }
}

export interface IssueInfo {
  label: string
  tone: 'warning' | 'danger' | 'blue'
  icon: string
  cls: string
}

const ISSUE_META: Record<string, IssueInfo> = {
  payment_failed: { label: 'Платёж не прошёл', tone: 'warning', icon: 'card', cls: 'is-warning' },
  refund_required: { label: 'Требуется возврат', tone: 'blue', icon: 'wallet', cls: 'is-blue' },
  late_success: { label: 'Поздняя оплата', tone: 'warning', icon: 'clock', cls: 'is-warning' },
  duplicate_payment: { label: 'Дубль оплаты', tone: 'warning', icon: 'receipt', cls: 'is-warning' },
  amount_mismatch: { label: 'Сумма не совпадает', tone: 'danger', icon: 'alert', cls: 'is-danger' },
  currency_mismatch: { label: 'Валюта не совпадает', tone: 'danger', icon: 'alert', cls: 'is-danger' },
  conflicting_result: { label: 'Противоречивый результат', tone: 'danger', icon: 'alert', cls: 'is-danger' },
  success_after_refund: { label: 'Успех после возврата', tone: 'danger', icon: 'alert', cls: 'is-danger' },
  booking_not_found: { label: 'Бронь не найдена', tone: 'danger', icon: 'alert', cls: 'is-danger' },
  confirmation_rejected: { label: 'Подтверждение отклонено', tone: 'warning', icon: 'alert', cls: 'is-warning' },
}

export function issueInfo(code: string | null | undefined): IssueInfo {
  return (
    (code && ISSUE_META[code]) || {
      label: code || 'Исключение',
      tone: 'warning',
      icon: 'alert',
      cls: 'is-warning',
    }
  )
}
