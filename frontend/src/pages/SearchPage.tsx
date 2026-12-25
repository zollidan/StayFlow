import { useEffect, useMemo, useRef, useState, type FormEvent } from 'react'
import { useNavigate, useSearchParams } from 'react-router-dom'
import { api, errorMessage } from '../api/client'
import { Icon } from '../components/Icon'
import { StayCover } from '../components/Cover'
import { EmptyState, ErrorState, LoadingState } from '../components/StateViews'
import { Modal } from '../components/Modal'
import { useToast } from '../components/ToastProvider'
import {
  addDaysISO,
  fmtDate,
  fmtDateShort,
  fmtMoney,
  guestsAfterDo,
  guestsWord,
  nightsWord,
  plural,
  todayISO,
  variantsWord,
} from '../utils/format'
import type { Booking, City, ItemsResponse, SearchItem, SearchResponse } from '../types/api'

const POPULAR_CITIES = [
  'Москва',
  'Санкт-Петербург',
  'Казань',
  'Сочи',
  'Екатеринбург',
  'Новосибирск',
  'Владивосток',
  'Калининград',
]

interface SearchForm {
  city: string
  check_in: string
  check_out: string
  guests: number
}

function paramsFromUrl(searchParams: URLSearchParams): SearchForm {
  const guestsRaw = Number(searchParams.get('guests') || 2)
  return {
    city: (searchParams.get('city') || 'Москва').trim() || 'Москва',
    check_in: searchParams.get('check_in') || addDaysISO(7),
    check_out: searchParams.get('check_out') || addDaysISO(10),
    guests: Number.isFinite(guestsRaw) && guestsRaw >= 1 ? guestsRaw : 2,
  }
}

function toQueryString(params: SearchForm): string {
  const query = new URLSearchParams()
  query.set('city', params.city)
  query.set('check_in', params.check_in)
  query.set('check_out', params.check_out)
  query.set('guests', String(params.guests))
  return query.toString()
}

interface BookingModalProps {
  item: SearchItem
  params: SearchForm
  onClose: () => void
}

function BookingModal({ item, params, onClose }: BookingModalProps) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const { showToast } = useToast()
  const navigate = useNavigate()

  const submit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    setError('')
    setBusy(true)
    try {
      const booking = await api<Booking>('/bookings', {
        method: 'POST',
        body: {
          room_id: item.room_id,
          check_in: params.check_in,
          check_out: params.check_out,
          guest_count: params.guests,
        },
      })
      onClose()
      showToast('Бронирование создано. Завершите оплату, пока действует резерв.', 'success')
      navigate(`/bookings/${booking.booking_id}`)
    } catch (err) {
      setError(errorMessage(err, 'Не удалось создать бронирование.'))
    } finally {
      setBusy(false)
    }
  }

  return (
    <Modal title={`Бронирование номера ${item.room_number}`} subtitle={`${item.hotel_name} · ${item.city}`} onClose={onClose}>
      <form className="modal-form" onSubmit={submit} noValidate>
        {error ? (
          <div className="form-error" role="alert">
            {error}
          </div>
        ) : null}
        <div className="card-flat" style={{ padding: '16px 18px', background: 'var(--surface-soft)', boxShadow: 'none' }}>
          <div className="summary-row">
            <span className="lbl">Заезд</span>
            <span className="val">{fmtDate(params.check_in)}</span>
          </div>
          <div className="summary-row">
            <span className="lbl">Выезд</span>
            <span className="val">{fmtDate(params.check_out)}</span>
          </div>
          <div className="summary-row">
            <span className="lbl">Гости</span>
            <span className="val">
              {params.guests} {guestsWord(params.guests)}
            </span>
          </div>
          <div className="summary-row">
            <span className="lbl">Проживание</span>
            <span className="val">
              {item.nights} {nightsWord(item.nights)} × {fmtMoney(item.nightly_rate)}
            </span>
          </div>
          <div className="summary-total">
            <span className="lbl">Итого</span>
            <span className="val">{fmtMoney(item.total_amount)}</span>
          </div>
        </div>
        <div className="notice">
          <Icon name="clock" />
          <div>
            После подтверждения номер будет зарезервирован за вами на 15 минут. Оплатить можно сразу на странице
            бронирования — до истечения резерва.
          </div>
        </div>
        <div className="modal-foot">
          <button type="button" className="btn btn-ghost" onClick={onClose}>
            Отмена
          </button>
          <button type="submit" className="btn btn-primary" disabled={busy}>
            {busy ? <span className="spinner-xs" /> : <Icon name="check" />}
            <span className="btn-label">{busy ? 'Создаём бронь…' : 'Подтвердить бронирование'}</span>
          </button>
        </div>
      </form>
    </Modal>
  )
}

interface SelectedBooking {
  item: SearchItem
  params: SearchForm
}

export function SearchPage() {
  const [searchParams, setSearchParams] = useSearchParams()
  const queryKey = searchParams.toString()
  const urlParams = useMemo(() => paramsFromUrl(searchParams), [searchParams])
  const [form, setForm] = useState<SearchForm>(urlParams)
  const [cities, setCities] = useState<City[]>([])
  const [result, setResult] = useState<SearchResponse | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [formError, setFormError] = useState('')
  const [reloadKey, setReloadKey] = useState(0)
  const [selected, setSelected] = useState<SelectedBooking | null>(null)
  const resultsRef = useRef<HTMLElement>(null)

  useEffect(() => {
    setForm(urlParams)
  }, [urlParams])

  useEffect(() => {
    let cancelled = false
    api<ItemsResponse<City>>('/cities', { auth: false })
      .then((response) => {
        if (!cancelled) setCities(response.items)
      })
      .catch(() => {
        if (!cancelled) {
          setCities(POPULAR_CITIES.map((name, index) => ({ city_id: -(index + 1), name, region: '' })))
        }
      })
    return () => {
      cancelled = true
    }
  }, [])

  useEffect(() => {
    let cancelled = false
    setLoading(true)
    setError('')
    const query = toQueryString(urlParams)
    api<SearchResponse>(`/search?${query}`, { auth: false })
      .then((response) => {
        if (cancelled) return
        setResult(response)
      })
      .catch((err) => {
        if (cancelled) return
        setResult(null)
        setError(errorMessage(err, 'Не удалось выполнить поиск.'))
      })
      .finally(() => {
        if (!cancelled) setLoading(false)
      })
    return () => {
      cancelled = true
    }
  }, [urlParams, queryKey, reloadKey])

  const startSearch = (values: SearchForm) => {
    const next: SearchForm = {
      city: values.city.trim(),
      check_in: values.check_in,
      check_out: values.check_out,
      guests: Number(values.guests),
    }
    if (!next.city) {
      setFormError('Укажите город.')
      return
    }
    if (!next.check_in || !next.check_out) {
      setFormError('Выберите даты заезда и выезда.')
      return
    }
    if (next.check_out <= next.check_in) {
      setFormError('Дата выезда должна быть позже даты заезда.')
      return
    }
    if (next.check_in < todayISO()) {
      setFormError('Дата заезда не может быть в прошлом.')
      return
    }
    if (!Number.isFinite(next.guests) || next.guests < 1) {
      setFormError('Укажите количество гостей.')
      return
    }
    setFormError('')
    const query = toQueryString(next)
    if (query === queryKey) {
      setReloadKey((key) => key + 1)
    } else {
      setSearchParams(new URLSearchParams(query))
    }
    window.setTimeout(() => {
      resultsRef.current?.scrollIntoView({ behavior: 'smooth', block: 'start' })
    }, 60)
  }

  const handleSubmit = (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault()
    startSearch(form)
  }

  const handlePopularCity = (city: string) => {
    const next = { ...form, city }
    setForm(next)
    startSearch(next)
  }

  const meta = `${urlParams.city} · ${fmtDateShort(urlParams.check_in)} — ${fmtDate(urlParams.check_out)} · ${urlParams.guests} ${plural(urlParams.guests, ['гость', 'гостя', 'гостей'])}`

  return (
    <>
      <section className="hero">
        <div className="hero-inner">
          <div className="eyebrow">
            <Icon name="sparkles" /> StayFlow · бронирование без лишних шагов
          </div>
          <h1>
            Найдите номер для <em>следующей</em> поездки
          </h1>
          <p className="hero-sub">
            Отели в 112 городах России — от Калининграда до Владивостока: честная цена за ночь и временный резерв на 15
            минут, чтобы спокойно завершить оплату.
          </p>
          <div className="hero-points">
            <span className="hero-point">
              <Icon name="check-circle" /> Только проверенные предложения
            </span>
            <span className="hero-point">
              <Icon name="shield" /> Оплата через защищённый шлюз
            </span>
            <span className="hero-point">
              <Icon name="life" /> Поддержка по каждому бронированию
            </span>
          </div>
          <form className="search-panel" onSubmit={handleSubmit} noValidate aria-label="Поиск номеров">
            <label className="search-field">
              <span className="sf-label">
                <Icon name="pin" /> Город
              </span>
              <input
                name="city"
                list="city-options"
                value={form.city}
                placeholder="Начните вводить город"
                autoComplete="off"
                onChange={(event) => setForm({ ...form, city: event.target.value })}
                required
              />
            </label>
            <datalist id="city-options">
              {cities.map((city) => (
                <option key={city.city_id} value={city.name}>
                  {city.region}
                </option>
              ))}
            </datalist>
            <label className="search-field">
              <span className="sf-label">
                <Icon name="calendar" /> Заезд
              </span>
              <input
                name="check_in"
                type="date"
                value={form.check_in}
                min={todayISO()}
                onChange={(event) => setForm({ ...form, check_in: event.target.value })}
                required
              />
            </label>
            <label className="search-field">
              <span className="sf-label">
                <Icon name="calendar" /> Выезд
              </span>
              <input
                name="check_out"
                type="date"
                value={form.check_out}
                min={addDaysISO(1)}
                onChange={(event) => setForm({ ...form, check_out: event.target.value })}
                required
              />
            </label>
            <label className="search-field">
              <span className="sf-label">
                <Icon name="users" /> Гости
              </span>
              <select
                name="guests"
                aria-label="Количество гостей"
                value={form.guests}
                onChange={(event) => setForm({ ...form, guests: Number(event.target.value) })}
              >
                {[1, 2, 3, 4, 5, 6].map((n) => (
                  <option key={n} value={n}>
                    {n} {plural(n, ['гость', 'гостя', 'гостей'])}
                  </option>
                ))}
              </select>
            </label>
            <button type="submit" className="btn btn-primary btn-search">
              <Icon name="search" />
              <span className="btn-label">Найти</span>
            </button>
          </form>
          <div className="hero-cities" aria-label="Популярные города России">
            <span>Популярные города:</span>
            {POPULAR_CITIES.map((city) => (
              <button key={city} type="button" className="hero-city" onClick={() => handlePopularCity(city)}>
                {city}
              </button>
            ))}
          </div>
          {formError ? (
            <div className="search-error" role="alert">
              <Icon name="alert" className="icon-sm" />
              <span>{formError}</span>
            </div>
          ) : null}
        </div>
      </section>

      <section id="search-results" ref={resultsRef} aria-live="polite" style={{ scrollMarginTop: 86 }}>
        {loading ? <LoadingState text="Ищем свободные номера…" /> : null}
        {!loading && error ? <ErrorState message={error} onRetry={() => setReloadKey((key) => key + 1)} /> : null}
        {!loading && !error && result ? (
          result.items.length === 0 ? (
            <>
              <div className="results-head">
                <div>
                  <div className="results-title">Свободных номеров нет</div>
                  <div className="results-meta">{meta}</div>
                </div>
              </div>
              <EmptyState
                iconName="search"
                title="На эти даты ничего не нашлось"
                text="Попробуйте изменить даты проживания, выбрать другой город или уменьшить количество гостей."
              />
            </>
          ) : (
            <>
              <div className="results-head">
                <div>
                  <div className="results-title">
                    Найдено {result.items.length} {variantsWord(result.items.length)}
                  </div>
                  <div className="results-meta">{meta}</div>
                </div>
                <div className="results-note">
                  <Icon name="shield" className="icon-sm" /> Цена фиксируется на момент бронирования
                </div>
              </div>
              <div className="cards-grid">
                {result.items.map((item) => (
                  <article className="stay-card" key={item.room_id}>
                    <StayCover
                      hotelId={item.hotel_id}
                      hotelName={item.hotel_name}
                      city={item.city}
                      badge={`Номер ${item.room_number}`}
                      subtitle={item.address || ''}
                    />
                    <div className="stay-body">
                      <div className="stay-name-row">
                        <div>
                          <div className="stay-name">Номер {item.room_number}</div>
                          <div className="stay-address">
                            <Icon name="pin" />
                            {item.hotel_name} · {item.city}
                          </div>
                        </div>
                      </div>
                      <div className="stay-features">
                        <span className="feature-pill">
                          <Icon name="users" />
                          до {item.capacity} {guestsAfterDo(item.capacity)}
                        </span>
                        <span className="feature-pill">
                          <Icon name="bed" />
                          {item.nights} {nightsWord(item.nights)}
                        </span>
                        <span className="feature-pill">
                          <Icon name="shield" />
                          Онлайн-оплата
                        </span>
                      </div>
                      <div className="stay-price-row">
                        <div>
                          <div className="price-main">{fmtMoney(item.total_amount)}</div>
                          <div className="price-sub">
                            за {item.nights} {nightsWord(item.nights)}
                          </div>
                          <div className="price-breakdown">
                            {fmtMoney(item.nightly_rate)} / ночь · итого {fmtMoney(item.total_amount)}
                          </div>
                        </div>
                        <button
                          type="button"
                          className="btn btn-primary"
                          onClick={() => setSelected({ item, params: urlParams })}
                        >
                          Забронировать
                        </button>
                      </div>
                    </div>
                  </article>
                ))}
              </div>
            </>
          )
        ) : null}
      </section>

      {selected ? (
        <BookingModal item={selected.item} params={selected.params} onClose={() => setSelected(null)} />
      ) : null}
    </>
  )
}
