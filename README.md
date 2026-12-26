# StayFlow — выполнение заданий 1–3 (вариант 4, БД PL_26_4)

Исполнители: Акритас Владимир, Федосов Степан, Иванков Иван.

Пакет содержит актуальные модели, SQL-скрипты, контракт API, результаты выполнения на сервере и отчёты.

## Сервер и база данных

- Сервер: `93.180.33.27:1433`, СУБД MS SQL Server 2019 Standard.
- БД: `PL_26_4`, логин `ivankoviv` (пароль в файлы не сохраняется).
- Схемы БД: `[identity]`, `catalog`, `bookings`, `payments`, `support`, `integration`, `ext_payment`.

## Состав папок

| Папка | Содержимое |
|---|---|
| `diagrams/` | Диаграммы draw.io (+ PNG/SVG для отчётов): `01_role_model`, `02_IDEF0_StayFlow` (6 страниц), `03_infological_model`, `04_deployment`, `05_class_diagram` (2 страницы), `06_modular_architecture` (2 страницы), `07_modified_er_integration`, `08_integration_scheme` |
| `sql/` | `01_PL_26_4_schema.sql`, `02_PL_26_4_seed.sql`, `03_PL_26_4_queries.sql`, `04_integration.sql`, `05_agent_job.sql` (опционально), `06_sync_demo.sql` |
| `api/` | OpenAPI 3.0.3: рабочий API StayFlow, контракт платёжного модуля M1 и проект контракта сервиса авиабилетов |
| `scripts/` | `Invoke-StayFlowSync.ps1` — внешний планировщик вызова `integration.usp_SyncAll` |
| `docs/` | Отчёты по ГОСТ: `Отчет_Задание_1.docx` (14 с.), `Отчет_Задание_2.docx` (13 с.), `Отчет_Задание_3.docx` (10 с.) (+ исходные HTML) |
| `results/` | Логи выполнения на сервере 93.180.33.27: `remote_01_schema.txt`, `remote_02_seed.txt`, `remote_03_queries.txt`, `remote_04_integration.txt`, `remote_06_sync_demo.txt`, `remote_final_check.txt`, `remote_full_run.txt` |
| `tools/` | Генераторы диаграмм (PowerShell + DiagramLib) и конвертер отчётов HTML→DOCX; не обязательны для сдачи, нужны для пересборки |

## Swagger UI для демонстрации

```bash
docker compose up -d swagger-ui
```

Откройте [http://localhost:8087](http://localhost:8087). В верхнем списке можно
переключаться между ручками StayFlow, контрактом платёжного провайдера и
проектом контракта авиабилетов. В разделе **StayFlow — рабочий API** описаны
все семь сервисов, их взаимодействие и принадлежность групп ручек.
Для демонстрации документации достаточно контейнера Swagger UI;
выполнение запросов через него отключено.

[Контракт авиабилетов](api/flight-provider.openapi.yaml) описывает предполагаемые
вызовы от StayFlow к внешнему сервису. Интеграция существует только в OpenAPI.

## Порядок выполнения на PL_26_4 (проверен, без ошибок)

1. `sql/01_PL_26_4_schema.sql` — схемы, таблицы, ограничения, индексы (13 пакетов).
2. `sql/02_PL_26_4_seed.sql` — демонстрационные данные: 7 пользователей, 112 городов, 115 отелей, 344 номера, 2 брони, 3 платежа, 1 обращение (12 пакетов).
3. `sql/04_integration.sql` — схемы `integration`, `ext_payment`, триггер `payments.trg_payments_outbox`, процедуры `usp_SyncPaymentOutbox`, `usp_ReceivePaymentEvents`, `usp_SyncAll`, представления (21 пакет).
4. `sql/06_sync_demo.sql` — демонстрационный сценарий синхронизации: outbox → внешний модуль → событие оплаты → подтверждение брони → повторная доставка (идемпотентность).
5. `sql/03_PL_26_4_queries.sql` — 19 запросов от лица ролей: 6 SELECT, 4 INSERT, 7 UPDATE, 2 DELETE (DML выполняются в транзакциях с ROLLBACK).

## Проверенный результат синхронизации на сервере

- Демо-бронь `booking_id = 3`, платёж `payment_id = 4`, `provider_ref = sync-demo-50795061`.
- После 1-го `usp_SyncAll`: `ext_payment.payment_intents` (intent_id = 1, `idempotency_key = payment:4`, status = pending), `integration.outbox` → sent.
- После события `evt-sync-demo-50795061` и 2-го `usp_SyncAll`: `integration.inbox` processed, `payments.status = succeeded`, `bookings.status = confirmed`, `confirmed_payment_id = 4`.
- После 3-го `usp_SyncAll`: `ext_payment.payment_intents.status = succeeded`.
- Повторная доставка того же `event_id`: повторной обработки нет (идемпотентность), 0 ошибок.
- `integration.sync_log`: 8 записей (4 запуска × 2 направления), все `success`.

Подробности — в отчёте `docs/Отчет_Задание_3.docx` и `results/remote_06_sync_demo.txt`.

## Расписание

- Вариант SQL Server Agent: `sql/05_agent_job.sql` (job `StayFlow_Integration_Sync`, каждую минуту; требуется доступ к msdb/Agent).
- Проверенный альтернативный вариант:
  `powershell -File scripts\Invoke-StayFlowSync.ps1 -Server 93.180.33.27,1433 -Database PL_26_4 -User ivankoviv -Password <пароль> -IntervalSeconds 30 -Iterations 0`

## Прочее

- Исходный черновик `dz2.drawio` заменён итоговой схемой интеграции (`08_integration_scheme.drawio`), оригинал сохранён как `dz2_original.drawio` в корне папки проекта.
- Проект-исходник StayFlow не изменялся; файлы задания лежат в `deliverables/`.
