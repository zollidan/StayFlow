export type Role =
  | 'guest'
  | 'hotel_representative'
  | 'moderator'
  | 'booking_operator'
  | 'support'
  | 'operations_manager'

export interface ApiUser {
  user_id: number
  login: string
  display_name: string
  role_code: Role
  created_at: string
}

export interface AuthUser {
  id: number
  login: string
  displayName: string
  role: Role
}

export interface LoginResponse {
  access_token: string
  token_type: string
  expires_in: number
  expires_at: string
  user: ApiUser
}

export interface ItemsResponse<T> {
  items: T[]
  total: number
}

export interface City {
  city_id: number
  name: string
  region: string
}

export interface Hotel {
  hotel_id: number
  name: string
  city: string
  address: string
  created_at: string
}

export type RoomStatus = 'draft' | 'pending' | 'published' | 'rejected' | 'archived'

export interface Room {
  room_id: number
  hotel_id: number
  hotel_name: string
  city: string
  address: string
  room_number: string
  capacity: number
  nightly_rate: number
  status: RoomStatus
  rejection_reason: string | null
  created_at: string
  updated_at: string
}

export interface SearchItem {
  room_id: number
  hotel_id: number
  hotel_name: string
  city: string
  address: string
  room_number: string
  capacity: number
  nightly_rate: number
  nights: number
  total_amount: number
  currency: string
}

export interface SearchResponse {
  items: SearchItem[]
  total: number
  query: {
    city: string
    check_in: string
    check_out: string
    guests: number
    nights: number
  }
}

export type BookingStatus = 'pending_payment' | 'confirmed' | 'cancelled' | 'expired' | 'completed'

export interface Booking {
  booking_id: number
  guest_user_id: number
  room_id: number
  hotel_id: number
  hotel_name: string
  room_number: string
  check_in: string
  check_out: string
  nights: number
  guest_count: number
  nightly_rate: number
  total_amount: number
  currency: string
  status: BookingStatus
  created_at: string
  hold_until: string
  hold_active: boolean
  updated_at: string
  cancelled_at: string | null
  cancellation_reason: string | null
  confirmed_payment_id: number | null
}

export type PaymentStatus = 'pending' | 'succeeded' | 'failed' | 'refunded'

export interface Payment {
  payment_id: number
  booking_id: number
  provider_ref: string
  amount: number
  currency: string
  status: PaymentStatus
  failure_code: string | null
  failure_message: string | null
  exception_code: string | null
  exception_message: string | null
  exception_resolved_at: string | null
  resolution_note: string | null
  resolved_by_user_id: number | null
  created_at: string
  updated_at: string
}

export interface ExceptionItem {
  payment_id: number
  booking_id: number
  booking_status: BookingStatus
  total_amount: number
  hold_until: string | null
  provider_ref: string
  payment_status: PaymentStatus
  payment_amount: number
  currency: string
  failure_code: string | null
  exception_code: string | null
  exception_message: string | null
  issue: string
  payment_created_at: string
}

export type TicketStatus = 'open' | 'in_progress' | 'resolved' | 'rejected'

export interface Ticket {
  ticket_id: number
  booking_id: number
  guest_user_id: number
  assigned_user_id: number | null
  subject: string
  message: string | null
  status: TicketStatus
  resolution_note: string | null
  created_at: string
  updated_at: string
  resolved_at: string | null
}

export interface HotelMetric {
  hotel_id: number
  hotel_name: string
  bookings_total: number
  confirmed_count: number
  cancelled_count: number
  confirmed_booking_value: number
  active_holds: number
}

export interface TicketStats {
  period_days: number
  total_tickets: number
  open_tickets: number
  in_progress_tickets: number
  resolved_tickets: number
  rejected_tickets: number
}

export interface PaymentStats {
  period_days: number
  succeeded_count: number
  succeeded_amount: number
  failed_count: number
  refunded_count: number
  pending_count: number
  unresolved_exceptions: number
}

export interface SummaryReport {
  period_days: number
  generated_at: string
  hotels: HotelMetric[]
  support: TicketStats | null
  payments: PaymentStats | null
  warnings: string[]
}
