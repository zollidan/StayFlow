# API справочник

Базовый URL при запуске через Docker Compose: `http://localhost:8080`.

Общие правила:

- Аутентификация пользовательских методов — `Authorization: Bearer <JWT>`.
- Роли: `guest`, `hotel_representative`, `moderator`, `booking_operator`, `support`, `operations_manager`.
- Даты — строки `YYYY-MM-DD`; даты-время — RFC 3339 UTC (`2026-12-24T16:50:00Z`).
- Деньги — числа в рублях с точностью до двух знаков (округление до копеек).
- Успешные списки возвращают `{ "items": [...], "total": N }`.
- Ошибки возвращаются в едином формате:

```json
{
  "error": {
    "code": "room_unavailable",
    "message": "Номер недоступен на выбранные даты."
  }
}
```

Внутренние маршруты `/internal/*` не проксируются API Gateway и защищены заголовком `X-Internal-Token`.

---

## 1. Identity Service (`:8081`, публичный префикс `/api/auth`)

| Метод | Путь | Доступ | Описание |
|---|---|---|---|
| POST | `/api/auth/register` | публичный | Регистрация по логину и паролю (без email/телефона), сразу выдаёт JWT |
| POST | `/api/auth/login` | публичный | Вход по логину и паролю, выдача JWT |
| GET | `/api/auth/me` | любой авторизованный | Текущий пользователь |

Пользователь в ответах содержит поля `user_id`, `login`, `display_name`, `role_code`, `created_at`. Поля email/телефона отсутствуют; для новых аккаунтов `display_name` равен логину.

### POST /api/auth/register

Публичная регистрация гостя. Принимаются **только** `login` и `password`:

```json
{ "login": "ivan_2026", "password": "secret123" }
```

Правила:

- `login`: после `trim` и приведения к нижнему регистру — 3–32 символа, латинские буквы, цифры, `_`, `.`, `-`, первый символ — буква или цифра; уникален без учёта регистра;
- `password`: 6–72 символа (не только пробелы), хранится как bcrypt-хеш;
- новому пользователю назначается роль `guest`.

Ответ `201 Created` — такой же объект, как при входе (`access_token`, `token_type`, `expires_in`, `expires_at`, `user`). Ошибки: `400 validation_error`, `400 invalid_json`, `409 login_taken` (логин уже занят).

### POST /api/auth/login

```json
{ "login": "guest1", "password": "Demo1234!" }
```

Логин не чувствителен к регистру. Ответ `200 OK`:

```json
{
  "access_token": "eyJhbGciOiJIUzI1NiIs...",
  "token_type": "Bearer",
  "expires_in": 86400,
  "expires_at": "2026-12-25T16:50:17Z",
  "user": {
    "user_id": 1,
    "login": "guest1",
    "display_name": "Алексей Орлов",
    "role_code": "guest",
    "created_at": "2026-12-24T16:49:58Z"
  }
}
```

Ошибки: `400 validation_error`, `400 invalid_json`, `401 invalid_credentials`.

### GET /api/auth/me

Ответ `200 OK` — объект пользователя (поля как в `user` выше).

---

## 2. Catalog Service (`:8082`, публичные префиксы `/api/cities`, `/api/hotels`, `/api/rooms`)

| Метод | Путь | Доступ | Описание |
|---|---|---|---|
| GET | `/api/cities?q=` | публичный | Справочник городов России (112 городов: `city_id`, `name`, `region`), фильтр `q` по названию или региону без учёта регистра |
| GET | `/api/hotels?city=` | публичный | Список гостиниц, фильтр по городу без учёта регистра |
| GET | `/api/hotels/{hotelID}` | публичный | Гостиница и её опубликованные номера |
| GET | `/api/rooms/{roomID}` | публичный для `published`; иначе владелец-представитель, модератор, оператор, руководитель | Карточка номера |
| GET | `/api/rooms?hotel_id=&status=` | `hotel_representative` (только свои отели), `moderator`, `booking_operator`, `operations_manager` | Список карточек для управления/модерации |
| POST | `/api/hotels/{hotelID}/rooms` | `hotel_representative` (владелец отеля) | Создать черновик карточки |
| PATCH | `/api/rooms/{roomID}` | `hotel_representative` (владелец отеля) | Изменить черновик или отклонённую карточку |
| DELETE | `/api/rooms/{roomID}` | `hotel_representative` (владелец отеля) | Удалить неиспользованный черновик |
| POST | `/api/rooms/{roomID}/submit` | `hotel_representative` (владелец отеля) | Отправить черновик/отклонённую карточку на модерацию |
| POST | `/api/rooms/{roomID}/approve` | `moderator` | Опубликовать карточку в статусе `pending` |
| POST | `/api/rooms/{roomID}/reject` | `moderator` | Отклонить карточку в статусе `pending` |

### Города России

`GET /api/cities` возвращает все города, `GET /api/cities?q=Татарстан` — совпадения по названию или региону; сортировка по названию:

```json
{
  "items": [
    { "city_id": 57, "name": "Казань", "region": "Республика Татарстан" },
    { "city_id": 58, "name": "Набережные Челны", "region": "Республика Татарстан" }
  ],
  "total": 2
}
```

В seed-миграции `002_cities.sql` для каждого города создан демо-отель «Отель «{город}»» и три опубликованных номера (101, 102, 201), поэтому поиск по любому городу справочника возвращает предложения. Внешний ключ `hotels.city → cities.name` не позволяет создать отель с городом вне справочника.

### Карточка номера (ответ)

```json
{
  "room_id": 9,
  "hotel_id": 1,
  "hotel_name": "Отель Север",
  "city": "Москва",
  "address": "Учебный адрес, 10",
  "room_number": "D02",
  "capacity": 2,
  "nightly_rate": 6000,
  "status": "draft",
  "rejection_reason": null,
  "created_at": "2026-12-24T16:50:00Z",
  "updated_at": "2026-12-24T16:50:00Z"
}
```

### POST /api/hotels/{hotelID}/rooms

```json
{ "room_number": "D02", "capacity": 2, "nightly_rate": 6000 }
```

Ограничения: `room_number` — 1–20 символов, уникален в пределах отеля; `capacity` — 1–100; `nightly_rate` > 0 и ≤ 1 000 000. Создаётся в статусе `draft`. Ответ `201 Created`.

Ошибки: `403 forbidden` (чужой отель), `404 hotel_not_found`, `409 room_number_taken`, `400 validation_error`.

### PATCH /api/rooms/{roomID}

Любые комбинации полей, минимум одно:

```json
{ "room_number": "D02", "capacity": 3, "nightly_rate": 6200.50 }
```

Редактировать можно только `draft` или `rejected`. Если карточка была `rejected`, после изменения она возвращается в `draft`, а `rejection_reason` очищается.

Ошибки: `403 forbidden`, `404 room_not_found`, `409 room_not_editable`, `409 room_number_taken`.

### POST /api/rooms/{roomID}/reject

```json
{ "reason": "Не указаны удобства номера" }
```

`reason` обязательно, до 500 символов. Статус меняется `pending → rejected`.

### Удаление черновика

`DELETE /api/rooms/{roomID}` разрешён только для `draft`. Catalog Service дополнительно запрашивает у Booking Service количество бронирований номера (`GET /internal/rooms/{roomID}/usage`); при наличии броней возвращается `409 room_in_use`. Успех — `204 No Content`.

Допустимые переходы статусов:

| Из | Действие | В |
|---|---|---|
| `draft` | submit | `pending` |
| `rejected` | submit | `pending` |
| `rejected` | PATCH | `draft` |
| `pending` | approve | `published` |
| `pending` | reject | `rejected` |
| `draft` | DELETE | удалена |

`published` и `archived` не редактируются и не удаляются через публичный API. Статус `archived` зарезервирован в модели.

---

## 3. Booking Service (`:8083`, префиксы `/api/search`, `/api/bookings`, `/api/reports`)

| Метод | Путь | Доступ | Описание |
|---|---|---|---|
| GET | `/api/search` | публичный | Поиск доступных опубликованных номеров |
| POST | `/api/bookings` | `guest` | Создать временный резерв (`pending_payment`) |
| GET | `/api/bookings?status=&limit=` | `guest` (только свои), `booking_operator`, `support`, `operations_manager` | Список бронирований |
| GET | `/api/bookings/{bookingID}` | `guest` (только своё), `booking_operator`, `support`, `operations_manager` | Бронирование |
| POST | `/api/bookings/{bookingID}/cancel` | `support`, `booking_operator` | Отменить бронирование |
| GET | `/api/reports/summary?days=30` | `operations_manager` | Управленческий отчёт |

### GET /api/search

Параметры: `city` (обязателен), `check_in`, `check_out` (`YYYY-MM-DD`, заезд не в прошлом, выезд позже заезда, не более 365 ночей), `guests` (1–100).

Пример:

```
GET /api/search?city=Москва&check_in=2026-12-31&check_out=2027-01-03&guests=2
```

Ответ `200 OK`:

```json
{
  "items": [
    {
      "room_id": 2,
      "hotel_id": 1,
      "hotel_name": "Отель Север",
      "city": "Москва",
      "address": "Учебный адрес, 10",
      "room_number": "102",
      "capacity": 2,
      "nightly_rate": 7200,
      "nights": 3,
      "total_amount": 21600,
      "currency": "RUB"
    }
  ],
  "total": 1,
  "query": {
    "city": "Москва",
    "check_in": "2026-12-31",
    "check_out": "2027-01-03",
    "guests": 2,
    "nights": 3
  }
}
```

Номер попадает в выдачу, если карточка `published`, вместимость ≥ `guests` и нет пересекающейся активной брони: `confirmed` либо `pending_payment` с `hold_until > SYSUTCDATETIME()`. Сортировка — по итоговой стоимости, затем по отелю и номеру.

### POST /api/bookings

```json
{
  "room_id": 9,
  "check_in": "2027-02-22",
  "check_out": "2027-02-25",
  "guest_count": 2
}
```

Алгоритм: проверка параметров → получение карточки из Catalog Service → проверка `published` и вместимости → транзакция с application lock на комнату → повторная проверка пересечений → вставка `pending_payment` с `hold_until = now + BOOKING_HOLD_MINUTES` (по умолчанию 15 минут) и зафиксированной ценой.

Ответ `201 Created`:

```json
{
  "booking_id": 3,
  "guest_user_id": 1,
  "room_id": 9,
  "hotel_id": 1,
  "hotel_name": "Отель Север",
  "room_number": "E1sy661rc",
  "check_in": "2027-02-22",
  "check_out": "2027-02-25",
  "nights": 3,
  "guest_count": 2,
  "nightly_rate": 6300.25,
  "total_amount": 18900.75,
  "currency": "RUB",
  "status": "pending_payment",
  "created_at": "2026-12-24T16:52:21Z",
  "hold_until": "2026-12-24T17:07:21Z",
  "hold_active": true,
  "updated_at": "2026-12-24T16:52:21Z",
  "cancelled_at": null,
  "cancellation_reason": null,
  "confirmed_payment_id": null
}
```

Ошибки: `404 room_not_found`, `409 room_not_available` (не опубликован), `400 room_capacity_exceeded`, `409 room_unavailable` (пересечение), `409 room_busy` (не удалось взять блокировку), `400 validation_error`, `502 catalog_service_unavailable`.

### GET /api/bookings

`guest` всегда получает только свои брони. Сотрудники (`booking_operator`, `support`, `operations_manager`) видят все. Фильтры: `status` (`pending_payment`, `confirmed`, `cancelled`, `expired`, `completed`), `limit` (1–500, по умолчанию 100). Сортировка: новые сверху.

### POST /api/bookings/{bookingID}/cancel

Доступно `support` и `booking_operator`.

```json
{ "reason": "Гость попросил отменить бронирование" }
```

Отменить можно `pending_payment` или `confirmed`; статус становится `cancelled`, заполняются `cancelled_at` и `cancellation_reason`. Повторная отмена или отмена `expired`/`cancelled`/`completed` — `409 booking_not_cancellable`. Если по подтверждённой брони уже есть успешный платёж, он попадёт в очередь оператора как `refund_required` (см. раздел 4).

### Фоновое истечение резервов

Booking Service каждые `EXPIRY_SWEEP_INTERVAL` (по умолчанию 5 секунд) переводит `pending_payment` с `hold_until <= SYSUTCDATETIME()` в `expired`. Это освобождает номер для поиска и новых броней.

### GET /api/reports/summary?days=30

Доступно `operations_manager`; `days` — 1–365, по умолчанию 30. Показатели броней считаются за последние `days` дней по `created_at`; строки формируются по всем отелям каталога (включая нулевые). Дополнительно агрегируются обращения и платежи; если Support или Payments Service недоступны, отчёт всё равно возвращается с `null` в соответствующем поле и предупреждением в `warnings`.

Ответ `200 OK`:

```json
{
  "period_days": 30,
  "generated_at": "2026-12-24T16:55:00Z",
  "hotels": [
    {
      "hotel_id": 1,
      "hotel_name": "Отель Север",
      "bookings_total": 4,
      "confirmed_count": 2,
      "cancelled_count": 1,
      "confirmed_booking_value": 51001.25,
      "active_holds": 0
    }
  ],
  "support": {
    "period_days": 30,
    "total_tickets": 2,
    "open_tickets": 1,
    "in_progress_tickets": 0,
    "resolved_tickets": 1,
    "rejected_tickets": 0
  },
  "payments": {
    "period_days": 30,
    "succeeded_count": 4,
    "succeeded_amount": 71001.25,
    "failed_count": 3,
    "refunded_count": 2,
    "pending_count": 1,
    "unresolved_exceptions": 0
  },
  "warnings": []
}
```

---

## 4. Payments Service (`:8084`, префиксы `/api/payments`, `/api/operator`, `/api/webhooks/payments`)

| Метод | Путь | Доступ | Описание |
|---|---|---|---|
| POST | `/api/payments` | `guest` (владелец брони) | Создать (или получить существующую) попытку оплаты |
| GET | `/api/payments?booking_id=` | `guest` (своё бронирование), `booking_operator`, `support`, `operations_manager` | Платежи бронирования |
| GET | `/api/payments/{paymentID}` | те же роли | Платёж |
| POST | `/api/payments/{paymentID}/simulate` | `guest` (владелец), только при `DEMO_PAYMENTS_ENABLED=true` | Демо-завершение платежа через mock-провайдера |
| GET | `/api/operator/exceptions` | `booking_operator`, `operations_manager` | Очередь исключений |
| POST | `/api/operator/exceptions/{paymentID}/resolve` | `booking_operator` | Закрыть исключение или оформить возврат |
| POST | `/api/webhooks/payments` | подпись провайдера | Вебхук результата оплаты |

### POST /api/payments

```json
{ "booking_id": 3 }
```

Требования: бронирование принадлежит гостю, статус `pending_payment`, `hold_active = true`. Если по брони уже есть `pending`-платёж, возвращается он же (`200 OK`); новая попытка создаётся только после `failed` (`201 Created`). В БД есть фильтруемый уникальный индекс, не допускающий двух `pending`-платежей на одну бронь.

Ответ — объект платежа:

```json
{
  "payment_id": 11,
  "booking_id": 3,
  "provider_ref": "pay_ef0efb592e52bf5b25baf248",
  "amount": 18900.75,
  "currency": "RUB",
  "status": "pending",
  "failure_code": null,
  "failure_message": null,
  "exception_code": null,
  "exception_message": null,
  "exception_resolved_at": null,
  "resolution_note": null,
  "resolved_by_user_id": null,
  "created_at": "2026-12-24T16:52:21Z",
  "updated_at": "2026-12-24T16:52:21Z"
}
```

Ошибки: `403 forbidden`, `404 booking_not_found`, `409 booking_not_payable`, `409 hold_expired`, `409 payment_busy`, `502 payment_provider_unavailable`.

### POST /api/payments/{paymentID}/simulate

Только для демонстрационного стенда с mock-провайдером. Тело:

```json
{ "outcome": "succeeded" }
```

Для проверки сценариев расхождений можно переопределить сумму/валюту, отправляемую провайдером в вебхуке:

```json
{ "outcome": "succeeded", "amount": 1.00 }
{ "outcome": "succeeded", "currency": "USD" }
{ "outcome": "failed" }
```

Сервис вызывает mock-провайдера, тот меняет статус платежа и синхронно отправляет подписанный вебхук в Payments Service. После обработки вебхука возвращается актуальный объект платежа. Если `DEMO_PAYMENTS_ENABLED=false`, маршрут отвечает `404 not_found`. Ошибки: `409 payment_not_pending`, `403 forbidden`, `502 payment_provider_unavailable`.

### Вебхук провайдера

`POST /api/webhooks/payments` (через Gateway) → внутри Payments Service `POST /webhooks/payments`.

Заголовок:

```
X-Provider-Signature: sha256=<hex(HMAC-SHA256(raw_body, PAYMENT_WEBHOOK_SECRET))>
```

Тело:

```json
{
  "event_id": "evt_8eb185db24699c0cd2b0e696",
  "type": "payment.succeeded",
  "provider_ref": "pay_55ed4f4970e3fdda6d094e26",
  "status": "succeeded",
  "amount": 12600.50,
  "currency": "RUB",
  "occurred_at": "2026-12-24T16:52:21Z"
}
```

Правила обработки:

1. Проверка HMAC-подписи по сырому телу; неверная подпись — `401 invalid_signature`.
2. Валидация полей; ошибка — `400 invalid_webhook`.
3. Идемпотентность по `event_id`: повторный `event_id` возвращает `200` с `result: "duplicate"` и не меняет состояние.
4. Поиск платежа по `provider_ref`; неизвестный — `404 payment_not_found`.
5. Сверка суммы (до копеек) и валюты. Для `pending`-платежа расхождение переводит его в `failed` с исключением `amount_mismatch`/`currency_mismatch` и не подтверждает бронь.
6. `succeeded`: вызывается внутренний `POST /internal/bookings/{id}/payment-result`. Бронь подтверждается только если она всё ещё `pending_payment` и `hold_until > now`. Если срок истёк, бронь переводится в `expired`, а платёж — в `succeeded` с исключением `late_success`. Если бронь уже подтверждена другим платежом — `duplicate_payment`; если отменена/завершена — `late_success`.
7. `failed`: для `pending`-платежа фиксируется `status=failed`, `failure_code=provider_declined`; бронь остаётся `pending_payment` до истечения холда, гость может создать новую попытку.
8. Конфликтующие результаты (например, `failed` после `succeeded`) помечаются исключением `conflicting_result`.

Ответ `200 OK`: `{ "status": "ok", "result": "confirmed" }` (значения `result`: `confirmed`, `failed`, `duplicate`, `rejected:amount_mismatch`, `succeeded_with_exception:late_success` и т. п.). На `5xx` провайдер должен повторить доставку с тем же `event_id`.

### Очередь исключений оператора

`GET /api/operator/exceptions` возвращает плоские элементы «платёж + бронирование», отсортированные по `hold_until`:

```json
{
  "items": [
    {
      "payment_id": 10,
      "booking_id": 6,
      "booking_status": "cancelled",
      "total_amount": 12600.50,
      "hold_until": "2026-12-24T17:07:21Z",
      "provider_ref": "pay_8a2c1b789261bf8275cca409",
      "payment_status": "succeeded",
      "payment_amount": 12600.50,
      "currency": "RUB",
      "failure_code": null,
      "exception_code": "late_success",
      "exception_message": "Оплата поступила, когда бронирование уже находилось в статусе cancelled.",
      "issue": "late_success",
      "payment_created_at": "2026-12-24T16:52:21Z"
    }
  ],
  "total": 1
}
```

Значения `issue`:

| issue | Когда попадает в очередь |
|---|---|
| `payment_failed` | обычный `failed`-платёж, пока бронь ещё `pending_payment` |
| `refund_required` | успешный платёж по брони, отменённой поддержкой/оператором |
| `late_success` | успешная оплата после истечения холда или отмены/завершения брони |
| `duplicate_payment` | успешная оплата по уже подтверждённой другим платежом брони |
| `amount_mismatch`, `currency_mismatch` | провайдер прислал сумму/валюту, не совпадающую с платежом |
| `conflicting_result`, `success_after_refund` | противоречивые события провайдера |
| `booking_not_found` | платёж ссылается на отсутствующую бронь |
| `confirmation_rejected` | прочие отказы подтверждения |

### POST /api/operator/exceptions/{paymentID}/resolve

```json
{ "resolution": "refund", "note": "Возврат по отменённой брони" }
```

- `close` — пометить исключение обработанным без изменения статуса платежа (например, для `payment_failed` или расхождения суммы).
- `refund` — допустимо только для платежа в статусе `succeeded`: статус становится `refunded`. Для `failed`/`pending` — `409 refund_not_allowed`.

Заполняются `exception_resolved_at`, `resolution_note`, `resolved_by_user_id`. Повторное закрытие — `409 already_resolved`. Возврат в демо-стенде фиксируется только в Payments Service (внешний mock-провайдер не вызывается).

---

## 5. Support Service (`:8086`, префикс `/api/tickets`)

| Метод | Путь | Доступ | Описание |
|---|---|---|---|
| POST | `/api/tickets` | `guest` | Создать обращение по своему бронированию |
| GET | `/api/tickets?status=&booking_id=` | `guest` (только свои), `support`, `operations_manager` | Список обращений |
| GET | `/api/tickets/{ticketID}` | `guest` (только своё), `support`, `operations_manager` | Обращение |
| PATCH | `/api/tickets/{ticketID}` | `support` (назначенный или нераспределённое) | Изменить статус обращения |

### POST /api/tickets

```json
{
  "booking_id": 3,
  "subject": "Уточнить время заезда",
  "message": "Можно ли заехать после 20:00?"
}
```

`subject` — 1–250 символов, `message` — до 2000 символов. Бронирование должно принадлежать гостю (`403 forbidden` для чужого, `404 booking_not_found` для несуществующего). Обращение создаётся в статусе `open` и автоматически назначается первому найденному специалисту с ролью `support` (в демо-данных — `user_id=6`). Если Identity Service недоступен, обращение остаётся нераспределённым и может быть взято специалистом при первом изменении статуса.

Ответ `201 Created`:

```json
{
  "ticket_id": 2,
  "booking_id": 3,
  "guest_user_id": 1,
  "assigned_user_id": 6,
  "subject": "Уточнить время заезда",
  "message": "Можно ли заехать после 20:00?",
  "status": "open",
  "resolution_note": null,
  "created_at": "2026-12-24T16:52:21Z",
  "updated_at": "2026-12-24T16:52:21Z",
  "resolved_at": null
}
```

### PATCH /api/tickets/{ticketID}

```json
{ "status": "resolved", "resolution_note": "Заезд после 20:00 возможен" }
```

Допустимые целевые статусы: `in_progress`, `resolved`, `rejected`. Переходы:

| Из | В |
|---|---|
| `open` | `in_progress`, `resolved`, `rejected` |
| `in_progress` | `resolved`, `rejected` |
| `resolved` / `rejected` | терминальные, изменения запрещены (`409 invalid_status_transition`) |

Если обращение назначено другому специалисту — `403 ticket_assigned_to_other`. При переходе в `resolved`/`rejected` заполняется `resolved_at`.

---

## 6. Внутренние маршруты

Доступны только внутри Docker-сети, требуют `X-Internal-Token`; Gateway возвращает на `/internal/*` `404`.

| Сервис | Метод и путь | Назначение |
|---|---|---|
| identity | `GET /internal/users/{id}` | Карточка пользователя |
| identity | `GET /internal/users?role_code=&limit=` | Поиск пользователей по роли (автоназначение обращений) |
| catalog | `GET /internal/rooms/{id}` | Полная карточка номера для бронирования |
| catalog | `GET /internal/rooms/search?city=&guests=` | Опубликованные кандидаты для поиска |
| catalog | `GET /internal/hotels` | Все отели для отчёта |
| bookings | `GET /internal/bookings/{id}` | Бронирование для Payments/Support |
| bookings | `POST /internal/bookings/{id}/payment-result` | Идемпотентное применение результата оплаты |
| bookings | `GET /internal/rooms/{id}/usage` | Число броней номера (проверка удаления черновика) |
| payments | `GET /internal/stats/payments?days=` | Агрегаты платежей для отчёта |
| support | `GET /internal/stats/tickets?days=` | Агрегаты обращений для отчёта |

---

## 7. Основные коды ошибок

| HTTP | Коды |
|---|---|
| 400 | `validation_error`, `invalid_json`, `invalid_webhook`, `room_capacity_exceeded` |
| 401 | `unauthorized`, `invalid_credentials`, `invalid_signature`, `invalid_internal_token` |
| 403 | `forbidden`, `ticket_assigned_to_other` |
| 404 | `not_found`, `room_not_found`, `hotel_not_found`, `booking_not_found`, `payment_not_found`, `ticket_not_found`, `user_not_found` |
| 409 | `login_taken`, `room_number_taken`, `room_not_editable`, `room_not_deletable`, `room_in_use`, `room_not_available`, `room_unavailable`, `room_busy`, `room_status_conflict`, `booking_not_payable`, `booking_not_cancellable`, `hold_expired`, `payment_busy`, `payment_not_pending`, `already_resolved`, `refund_not_allowed`, `invalid_status_transition` |
| 502 | `catalog_service_unavailable`, `bookings_service_unavailable`, `payment_provider_unavailable`, `upstream_unavailable` |
| 503 | `webhook_busy` |
| 500 | `internal_error` |
