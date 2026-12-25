const MONTHS_SHORT = ['янв', 'фев', 'мар', 'апр', 'мая', 'июн', 'июл', 'авг', 'сен', 'окт', 'ноя', 'дек']
const MONTHS_FULL_GEN = [
  'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
  'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
]

const pad2 = (n: number): string => String(n).padStart(2, '0')

function dateOnlyToLocal(value: string): Date {
  const parts = value.split('-').map(Number)
  if (parts.length !== 3 || parts.some((n) => !Number.isFinite(n))) return new Date(NaN)
  return new Date(parts[0], parts[1] - 1, parts[2], 12, 0, 0)
}

export function addDaysISO(days: number): string {
  const now = new Date()
  const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + days, 12, 0, 0)
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`
}

export const todayISO = (): string => addDaysISO(0)

export function fmtDate(value: string): string {
  if (!value) return '—'
  const d = dateOnlyToLocal(value)
  if (Number.isNaN(d.getTime())) return value
  return `${d.getDate()} ${MONTHS_FULL_GEN[d.getMonth()]} ${d.getFullYear()}`
}

export function fmtDateShort(value: string): string {
  if (!value) return '—'
  const d = dateOnlyToLocal(value)
  if (Number.isNaN(d.getTime())) return value
  return `${d.getDate()} ${MONTHS_SHORT[d.getMonth()]}`
}

export function fmtDateRange(a: string, b: string): string {
  return `${fmtDateShort(a)} — ${fmtDate(b)}`
}

export function dateTile(value: string): { day: string; month: string } {
  const d = dateOnlyToLocal(value)
  if (Number.isNaN(d.getTime())) return { day: '—', month: '' }
  return { day: String(d.getDate()), month: MONTHS_SHORT[d.getMonth()] }
}

export function fmtDateTime(iso: string): string {
  if (!iso) return '—'
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return '—'
  return `${d.getDate()} ${MONTHS_SHORT[d.getMonth()]}, ${pad2(d.getHours())}:${pad2(d.getMinutes())}`
}

export function fmtDateTimeYear(iso: string | null | undefined): string {
  if (!iso) return '—'
  const d = new Date(iso)
  if (Number.isNaN(d.getTime())) return '—'
  return `${d.getDate()} ${MONTHS_FULL_GEN[d.getMonth()]} ${d.getFullYear()}, ${pad2(d.getHours())}:${pad2(d.getMinutes())}`
}

export function fmtMoney(value: number | null | undefined): string {
  const n = Number(value) || 0
  const hasFraction = Math.abs(n - Math.round(n)) > 0.004
  const formatted = new Intl.NumberFormat('ru-RU', {
    minimumFractionDigits: hasFraction ? 2 : 0,
    maximumFractionDigits: 2,
  }).format(n)
  return `${formatted} ₽`
}

export function plural(n: number, forms: [string, string, string]): string {
  const abs = Math.abs(Math.trunc(n))
  const mod10 = abs % 10
  const mod100 = abs % 100
  if (mod10 === 1 && mod100 !== 11) return forms[0]
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return forms[1]
  return forms[2]
}

export const nightsWord = (n: number): string => plural(n, ['ночь', 'ночи', 'ночей'])
export const guestsWord = (n: number): string => plural(n, ['гость', 'гостя', 'гостей'])
export const guestsAfterDo = (n: number): string => plural(n, ['гостя', 'гостей', 'гостей'])
export const attemptsWord = (n: number): string => plural(n, ['попытка', 'попытки', 'попыток'])
export const variantsWord = (n: number): string => plural(n, ['вариант', 'варианта', 'вариантов'])

export function fmtDuration(ms: number): string {
  const total = Math.max(0, Math.floor(ms / 1000))
  const h = Math.floor(total / 3600)
  const m = Math.floor((total % 3600) / 60)
  const s = total % 60
  if (h > 0) return `${h}:${pad2(m)}:${pad2(s)}`
  return `${m}:${pad2(s)}`
}

export function deadlineText(iso: string): string {
  const diff = new Date(iso).getTime() - Date.now()
  if (!Number.isFinite(diff) || diff <= 0) return 'срок истёк'
  return fmtDuration(diff)
}

export function initials(name: string): string {
  return String(name || '?')
    .trim()
    .split(/\s+/)
    .slice(0, 2)
    .map((word) => word[0])
    .join('')
    .toUpperCase()
}

export function firstName(name: string): string {
  return String(name || '').trim().split(/\s+/)[0] || ''
}
