# Day 1 — 2026-11-28

## Сверка требований и окружения

Полностью прочитаны AGENTS.md, START_CODEX.md и 01–06. На старте каталог содержал только пакет спецификаций, `git status --short --branch` вернул `not a git repository`. Команда должна подтвердить, куда переносить файлы для совместной работы. Исходные инструкции и README_HANDOFF.md сохранены. Версии инструментов и архитектурные решения закреплены в [ADR 0001](decisions/0001-day1-foundation.md).

| Находка | Решение или открытый вопрос |
|---|---|
| 03 можно было прочитать как обязательный live-адаптер, в 01/05 он условный | Уточнено в 03. Стенд запускается без ключа. A подтверждает у преподавателя формат демо, допустимость синтетического локального mock и обязательность живого AI. Если живой AI обязателен, требуется одобренный бесплатный провайдер и синтетический smoke. |
| 01 требует доступ кандидата к отправленному корпоративному транскрипту, 02 перечислял только recruiter GET | В 02/OpenAPI добавлен отдельный кандидатский маршрут. DTO исключает reviewer notes и reviewer reference. Реализация запланирована на Day 5. |
| 04 требует CSRF при refresh/logout, 02 не описывал получение значения после reload | В 02/04/OpenAPI добавлен проект GET /auth/csrf. Origin и заголовок проверяет будущий сервис, cookie на локальном HTTP — документированное исключение Secure. |
| В 02 общая сортировка по времени, в модели каталога отсутствует created_at | Для публичного каталога согласован стабильный порядок name, id. |
| 01 и 03 допускают любые IT-технологии, mock ограничен fixtures | Принимать валидные пользовательские labels. При отсутствии подходящих вопросов сообщать об ограничении и сохранять возможность изменить конфигурацию. Для репетиции Go + SQL, по три синтетических хода на язык. |
| 01 считает серверную квоту частью P0, 05 описывает исключение при нехватке времени | Реализация квоты остаётся задачей Day 6. Исключение действует только для закрытого локального демо с явно описанным ограничением. Floor и порядок сокращений в [backlog](p0-backlog.md). |
| Java и Maven отсутствовали в PATH, реестры недоступны из sandbox без разрешения | Бесплатный JDK 21 в игнорируемом рабочем каталоге, официальный Maven Wrapper с checksum. Node 24.21.0, npm 11.19.0, PostgreSQL 18.6 уже установлены. |
| Docker CLI 29.7.2 и Compose 5.5.1 установлены, Linux engine исходно недоступен | Compose проверяется отдельно. Локальный PostgreSQL 18.6 служит средой smoke. |

Назначения A–E и наличие времени у команды пока предварительные. Затраты 0 KZT. Авторизация, интервью, mock-провайдер вопросов, квоты и корпоративный поток не входят в реализацию Day 1. Опубликованных и запущенных внешних сред нет.

## Артефакты

- [README](../README.md), `.env.example`, Compose для PostgreSQL + backend с локальным Vite.
- Spring Boot, deny-by-default для HTTP кроме `GET /actuator/health`, Flyway V1/V2 и проверка закрытых маршрутов. React/TypeScript с индикатором health.
- [Проект OpenAPI v1](openapi-v1.json) для P0, [физическая модель и ERD](day1-data-model.md) только для auth/catalog, [backlog](p0-backlog.md) с зависимостями и критериями.


## Предварительные и итоговые проверки

| Команда | Результат |
|---|---|
| `git status --short --branch` | FAIL, в исходном пакете отсутствует .git. |
| `npm.cmd install --save-dev --save-exact vite@8.4.0 --cache ../.day1-local/npm --no-audit --no-fund`, затем `npm.cmd ci --cache ../.day1-local/npm --no-audit --no-fund`, `npm.cmd run typecheck`, `npm.cmd run build` из frontend | PASS. Установлено 23 пакета, сборка выполнена Vite 8.4.0. |
| `npm.cmd audit --cache ../.day1-local/npm --audit-level=high` | Первый запуск с Vite 8.0.16 — FAIL, high severity. После обновления — PASS, 0 уязвимостей в отчёте npm. |
| `npm.cmd exec --offline --cache .day1-local/npm --package @redocly/cli@2.1.4 -- redocly lint docs/openapi-v1.json --extends minimal` | PASS без предупреждений. Отдельная сверка по таблице 02 нашла все 41 операции в OpenAPI. |
| `docker compose --env-file .env.example config --quiet` | PASS. Проверены публичные метаданные всех трёх закреплённых тегов, HTTP 200. |
| `docker info --format '{{.OSType}}'` | Первый запуск — FAIL, отсутствовал pipe Linux engine. После `docker desktop start --timeout 60` — PASS, linux. |
| `.\mvnw.cmd -B "-Dmaven.repo.local=<workspace>/.day1-local/maven-repo" verify` (запущено из backend как `.\mvnw.cmd`) | PASS на пробной Spring Boot 3.5.16, JDK Microsoft OpenJDK 21.0.13.1, Maven 3.9.14. Один тест MockMvc, 0 failures, 0 errors, 0 skipped. В финальном стеке выбрана поддерживаемая 4.1.3. |
| `initdb.exe -D .day1-local/pgdata -U interview -A scram-sha-256 --pwfile=.day1-local/pg-password --encoding=UTF8 --locale=C`; `pg_ctl.exe -D .day1-local/pgdata -l .day1-local/postgres.log -o '-h 127.0.0.1 -p 55432' -w start`; `createdb.exe -h 127.0.0.1 -p 55432 -U interview interview` | PASS для отдельного PostgreSQL 18.6. Из sandbox прямой TCP был отклонён, проверка завершилась с разрешением на loopback. |
| `java -jar backend/target/interview-platform-0.1.0.jar`; `Invoke-RestMethod http://127.0.0.1:58080/actuator/health` | PASS без AI API key, `{"status":"UP"}`. В этой проверке backend слушал 58080 и подключался к БД на 55432 через SPRING_DATASOURCE_URL. Три закрытых маршрута вернули 403. |
| `psql.exe -h 127.0.0.1 -p 55432 -U interview -d interview -At -v ON_ERROR_STOP=1 -c "<query>"`; `pg_ctl.exe -D .day1-local/pgdata -w restart -l .day1-local/postgres.log -o '-h 127.0.0.1 -p 55432'` | PASS. Flyway применил V1/V2 на пустой БД. До и после перезапуска SQL подтвердил 2 миграции, 10 специализаций, 6 технологий, 10 связей и 0 пользователей. |
| `node node_modules/vite/bin/vite.js --port 55173` из frontend, BACKEND_URL=http://127.0.0.1:58080, HTTP GET `/`, `/src/main.tsx`, `/actuator/health` | PASS. HTML и React-модуль вернули 200, прокси вернул UP. |
| `chrome.exe --headless --disable-gpu --no-first-run --no-default-browser-check --disable-background-networking --user-data-dir=<workspace>/.day1-local/chrome-smoke --virtual-time-budget=10000 --dump-dom http://127.0.0.1:55173/` | PASS. React отрисовал режим MOCK и «Сервер и база данных доступны» через настоящий backend. |
| `psql.exe -h 127.0.0.1 -p 55432 -U interview -d interview -At -v ON_ERROR_STOP=1 -f .day1-local/check-schema.sql` | PASS. Без admin по умолчанию, дубликат email отклонён, замена refresh-сессии другого пользователя отклонена, замена внутри семьи проходит. Синтетические записи откачены. |
| Первый `docker compose --env-file .env.example up -d --build` после запуска Desktop | FAIL. В JDK-слое без unzip Wrapper выбрал tar.gz, а SHA-256 закреплена для ZIP. В Dockerfile добавлен unzip, контроль SHA-256 сохранён. |
| Первый итоговый `.\mvnw.cmd -B -ntp "-Dmaven.repo.local=<workspace>/.day1-local/maven-repo" verify` из backend на Spring Boot 4.1.3 | PASS, BUILD SUCCESS, 1 тест MockMvc без ошибок. Первый runtime smoke на 4.1.3 отдельно отклонил ответ health с дополнительными полями. Группы проб явно выключены для согласованного минимального ответа. |
| Повторный `docker compose --env-file .env.example up -d --build` | Образ на Spring Boot 4.1.3 собрался. Запуск PostgreSQL — FAIL, хостовый 5433 занят. Публикация порта БД из Compose удалена, backend подключается по внутренней сети. |
| Финальный `.\mvnw.cmd -B -ntp "-Dmaven.repo.local=<workspace>/.day1-local/maven-repo" verify` и повторный native smoke на Spring Boot 4.1.3 | PASS. 1 тест, 0 ошибок. Точный ответ health `{"status":"UP"}`, три закрытых маршрута 403, PostgreSQL сохраняет данные после рестарта, Chrome отрисовал подключение и MOCK. |
| Финальные `docker compose --env-file .env.example config --quiet` и `docker compose --env-file .env.example up -d --build` | PASS. Контейнер собран с тестом, PostgreSQL поднялся. Spring Boot 4.1.3 вернул только `{"status":"UP"}`. Три закрытых маршрута вернули 403. |
| `docker compose --env-file .env.example exec -T postgres psql -U interview -d interview -At -v ON_ERROR_STOP=1 -c "<query>"`; `docker compose --env-file .env.example restart postgres`; повторный health и запрос | PASS. На пустом томе применены V1/V2, результат `2\|10\|6\|10\|0` сохранился после рестарта. |
| `node node_modules/vite/bin/vite.js --port 55174` из frontend с URL backend по умолчанию, `Invoke-RestMethod http://127.0.0.1:55174/actuator/health` | PASS. Vite проксирует запрос на backend из Compose, ответ UP. |
| `npm run lint`, `npm test`, бизнес-проверки MVP T02–T32 | NOT RUN. Отдельные frontend-скрипты lint и unit-тестов и бизнес-функции запланированы на следующие срезы. Проверки Day 1 перечислены выше. |
| Репетиция со свежего Git checkout другим участником и согласование контракта | NOT RUN. В предоставленной папке нет .git, назначения и согласование остаются у команды. |

Запрос подсчёта для native и Compose:

```sql
select
  (select count(*) from flyway_schema_history where success and version in ('1','2')),
  (select count(*) from specializations),
  (select count(*) from technologies),
  (select count(*) from specialization_technologies),
  (select count(*) from users);
```

## Следующий срез

Auth + catalog. Реализовать регистрацию, вход, refresh/logout с CSRF и проверкой Origin, `/me` и чтение каталога. Критерии выхода — запросы идут через реальный API и PostgreSQL, неверные credentials и повтор старого refresh-токена корректно отклоняются, регистрация не повышает права. Владелец A, B ведёт схему, D подключает минимальный сценарий входа. Допустимость mock для демо остаётся на подтверждении преподавателем.

# Day 2 — auth + catalog

Реализованы регистрация, вход, выдача CSRF, refresh, logout, GET/PATCH /me и публичный каталог. React включает экран входа и регистрации, восстановление аккаунта после перезагрузки и поиск по каталогу. V1/V2 сохранены. Для транзакций ротации и каталога использован параметризованный JdbcClient. Локальный подписывающий ключ генерируется при пустом AUTH_JWT_SECRET только при включённом AUTH_LOCAL_DEMO. [ADR 0002](decisions/0002-auth-catalog.md)

| Команда | Итог |
|---|---|
| `.\mvnw.cmd -B -ntp "-Dmaven.repo.local=<workspace>/.day1-local/maven-repo" verify` в backend | PASS на Windows. 2 теста, 0 ошибок. |
| `npm.cmd ci --offline --cache ../.day1-local/npm --no-audit --no-fund`, `npm.cmd run typecheck`, `npm.cmd run build` в frontend | PASS после исправления разбора страницы каталога. |
| `docker compose --env-file .env.example config --quiet` | PASS. |
| `docker compose --env-file .env.example -p ai-interview-day2-test up -d --build` с BACKEND_PORT=58082 | PASS. Ранний прогон обнаружил null в сериализации type для ответа Spring Security, исправлено. |
| `node scripts/test-auth-catalog.mjs http://127.0.0.1:58082` | PASS на отдельной PostgreSQL 18.6. Проверены запрет admin, нормализация email, сохранение пробелов пароля, ошибки входа, 429, JWT, CSRF и Origin, профиль, ротация и отзыв семейства при двух параллельных запросах, logout, поиск C++ и пагинация. Ранний ответ 400 без code/traceId исправлен. |
| `npm.cmd exec --offline --cache .day1-local/npm --package @redocly/cli@2.1.4 -- redocly lint docs/openapi-v1.json --extends minimal` | PASS, без предупреждений. |
| `& ./.day1-local/run-browser-day2.ps1` | PASS. Chrome открыл форму через Vite, зарегистрировал синтетический аккаунт, восстановил вход после reload, показал каталог, вышел и сохранил состояние выхода после reload. localStorage/sessionStorage пусты. |
| `docker compose --env-file .env.example -p ai-interview-day2-test exec -T postgres psql -U interview -d interview -At` с булевыми SQL-проверками | PASS. Пароли имеют формат BCrypt, refresh хранится как SHA-256, привилегии admin не выданы. Хеши не выводились. |
| `docker compose --env-file .env.example up -d --build`, затем GET health и /api/v1/catalog/technologies на 8080 | PASS. Обычный локальный стенд обновлён, его том сохранён. Отдельные тестовые контейнеры остановлены командой `docker compose --env-file .env.example -p ai-interview-day2-test stop`. |
| Бизнес-сценарии интервью, реальные данные, live AI, production HTTPS | NOT RUN. Сценарии относятся к следующим срезам и согласованиям. |

Ближайший срез — создание приватной тренировочной сессии и первый вопрос из детерминированного mock. Сохранение ответа и восстановление текущего вопроса после reload составляют следующий критерий выхода Day 3.

# Day 3 — первая приватная практика

Реализованы создание, старт, GET сессии и отправка ответа. Браузер восстанавливает вопрос по URL, старт не пересчитывает дедлайн при повторном запросе. Добавлены V3 для приватной сессии и V4 для обязательного дедлайна активной сессии. На момент усиления ограничения V3 уже была применена на отдельном стенде, поэтому её контрольная сумма сохранена. [ADR 0003](decisions/0003-practice-session.md)

| Команда | Итог |
|---|---|
| `.\mvnw.cmd -B -o -ntp "-Dmaven.repo.local=<workspace>/.day1-local/maven-repo" verify` в backend | PASS. Windows JDK 21, 2 теста, 0 ошибок. |
| `npm.cmd run typecheck`, `npm.cmd run build` из frontend | PASS. |
| `docker compose --env-file .env.example config --quiet` | PASS. |
| `docker compose --env-file .env.example -p ai-interview-day3-test up -d --build` с BACKEND_PORT=58083 | PASS. Контейнер собран с тестами, PostgreSQL готов. |
| `node scripts/test-practice.mjs http://127.0.0.1:58083 --compose-deadline` | PASS. Четыре языка, нормализация технологий, отсутствие доступа к чужой сессии, параллельный старт и параллельная отправка, конфликт при изменении текста, восстановление, завершение и сохранение EXPIRED после отказа позднего ответа. |
| `& ./.day1-local/run-browser-day3.ps1` | PASS. Chrome создал приватную сессию через Vite, отправил ответ и восстановил второй вопрос после reload. localStorage/sessionStorage пусты. |
| `npm.cmd exec --offline --cache .day1-local/npm --package @redocly/cli@2.1.4 -- redocly lint docs/openapi-v1.json --extends minimal` | PASS, без предупреждений. |
| `docker compose --env-file .env.example -p ai-interview-day3-test restart backend`, затем `node scripts/test-auth-catalog.mjs http://127.0.0.1:58083` | PASS. Регрессия auth и catalog прошла. SQL подтвердил сохранение пробелов и перевода строки в отправленном ответе после перезапуска backend. |
| `docker compose --env-file .env.example up -d --build`, GET health на 8080 и SQL-проверка flyway_schema_history | PASS. Основной стенд обновлён, Flyway V1–V4 применены. Тестовые контейнеры остановлены. |
| Отчёт, история, skip, досрочное завершение, квоты, live AI и корпоративные сценарии | NOT RUN. Эти части остаются следующими срезами. |

Следующий срез — завершение практики, детерминированный приватный отчёт и история. Mock Day 3 использует общие шаблоны. Оценивание ответов пока отсутствует.

## Голосовой прототип для семидневного демо

По согласованию камера используется только для локального превью. Микрофон запускается по кнопке. Используется только on-device распознавание, браузер при необходимости предлагает локальный языковой пакет. Озвучивание выбирает только локальный голос. На сервер уходит подтверждённый текст. MOCK выбирает вариант следующего вопроса по простому правилу для короткого ответа. В смешанном режиме язык аудио выбирается отдельно.

- PASS: `npm.cmd run typecheck`, `npm.cmd run build`, проверка OpenAPI через Redocly.
- PASS: `docker compose --env-file .env.example -p ai-interview-day3-test up -d --build` и `node scripts/test-practice.mjs http://127.0.0.1:58083 --compose-deadline`.
- PASS: `& ./.day1-local/run-browser-voice.ps1` на порту 5174. Изолированный сценарий Chrome проверил камеру с синтетическим видеопотоком без аудиодорожки, передачу текста из тестового распознавателя в редактор, уточняющий MOCK-вопрос и восстановление после перезагрузки.
- PASS: основной стенд обновлён через `docker compose --env-file .env.example up -d --build`. На 5173 проверены health и загрузка голосового компонента. Отдельный стенд остановлен.
- NOT RUN: распознавание с физического микрофона, озвучивание установленными голосами и языковая точность на устройстве участника. Смешанная речь требует отдельной проверки.

## Day 4 — приватный отчёт, кабинет компании и Free

- V5 добавляет причины завершения и сохранение отчёта. Отчёт собирается при первом чтении терминальной сессии, последующие GET возвращают тот же снимок. MOCK даёт рекомендации без оценки ответов. Добавлены пропуск, отмена, подтверждённое досрочное завершение и история по статусу и технологии.
- V6 добавляет компании, членство, вакансии и шаблоны. Владелец создаётся транзакционно, чтение и изменение проверяют членство, чужая компания скрывается за 404. Вакансия проверяет версию при записи. У опубликованного шаблона нет доступной операции редактирования.
- V7 добавляет месячный Free для личной практики. На старте обновление счётчика и запись использования фиксируются в одной транзакции с первым вопросом. Исторические сессии до V7 не расходуют новый лимит. Платные планы только информационные.
- PASS: Docker Maven package с 2 тестами, npm typecheck/build, lint OpenAPI через Redocly.
- PASS: node scripts/test-practice-report.mjs, node scripts/test-company-workspace.mjs и node scripts/test-practice.mjs с базовым URL http://127.0.0.1:58084. Проверены приватность, состояния, текст отчёта, порядок опубликованных вопросов и ограничение Free.
- PASS: повторный node scripts/test-practice.mjs после перезапуска backend. Два одновременных старта за последнее место дали 200 и 429 QUOTA_EXHAUSTED.
- PASS: & ./.day1-local/run-browser-day4.ps1 на 5174. Chrome проверил пропуск, отчёт, историю, форму компании и тарифы. Ранний прогон выявил одинаковые React-ключи двух панелей, исправлено.
- PASS: docker compose --env-file .env.example up -d --build, health и пять планов через Vite на 5173. Отдельный тестовый стенд остановлен.
- Следующий срез: приглашение с привязкой к кандидату и согласием, фиксированное корпоративное интервью, доступ к отправленному транскрипту и заметки рекрутера. Квота компаний относится к этому потоку. Удаление приватных сессий и полная репетиция всего P0 также остаются открыты.

## Day 5 — приглашение и корпоративное интервью

- V8 хранит хеш приглашения, версию и время согласия, отдельную корпоративную сессию, фиксированные ответы и заметки. V9 добавляет аудит успешных действий с метаданными. Токен и тексты интервью в аудит не записываются.
- Ссылку копируют вручную из кабинета. Секрет находится во фрагменте, который браузер удаляет из URL после чтения. API принимает токен только в теле запроса. Повтор принятия тем же кандидатом восстанавливает один сеанс. Другой кандидат получает 404.
- До отправки или истечения времени ответы доступны только кандидату. После отправки участник компании может открыть транскрипт и добавить заметку. Кандидат видит свой транскрипт без заметок и эталонных ответов. Корпоративный поток текстовый, без оценки и вызовов AI.
- Лимит компаний — 30 стартов за календарный месяц по Asia/Almaty. Личная квота не затрагивается. Строка компании сериализует старты. История аккаунта показывает собственные корпоративные и приватные сессии.
- PASS: Docker Maven package, npm typecheck/build, lint OpenAPI через Redocly. HTTP: node scripts/test-company-workspace.mjs http://127.0.0.1:58085. Проверены одновременное принятие, отсутствие доступа до отправки, отказ другому tenant, закрытая вакансия, отзыв, фиксированные вопросы, история, транскрипт и заметки.
- PASS: Chrome на отдельном Vite 5174 через & ./.day1-local/run-browser-day5.ps1. Открытие фрагмента, регистрация, согласие, фиксированный вопрос, отправка и транскрипт кандидата.
- PASS: регрессия node scripts/test-practice-report.mjs и node scripts/test-practice.mjs на 58085.
- PASS: node scripts/test-company-workspace.mjs http://127.0.0.1:58085 --compose-quota. Изолированная SQL-фикстура довела расход до 29. Из двух параллельных стартов один прошёл, второй получил 429; личная квота осталась нулевой. Проверены записи аудита.
- PASS: основной Compose обновлён, health проверен через Vite на 5173, Flyway применил V9. Тестовые контейнеры остановлены.
- Остаются удаление приватных сессий, проверка полного демо на чистом checkout и репетиция физического микрофона. В папке по-прежнему нет .git.

## Удаление приватной практики и репетиция — 2026-11-30

- V10 скрывает завершённую, отменённую или просроченную приватную сессию немедленно. Через 24 часа фоновая задача очищает отчёт, ответы, вопросы, снимки технологий и ключи запросов пакетами до 50. Корпоративные записи живут отдельно. Лимит сохраняется по псевдонимному ключу учёта с отвязанной ссылкой на сессию.
- PASS: docker compose --env-file .env.example -p ai-interview-day4-test up -d --build с BACKEND_PORT=58084 и PRACTICE_PURGE_DELAY_MS=1000, затем node scripts/test-practice-report.mjs http://127.0.0.1:58084 --compose-purge. Проверены 401 без входа, 404 для чужой сессии и для скрытой своей сессии, 409 для черновика, исчезновение из истории, очистка SQL и сохранение использованного старта. Регрессия корпоративного сценария на этом же стенде прошла, включая запрет удаления корпоративного интервью через приватный маршрут.
- PASS: npm.cmd run typecheck, npm.cmd run build, Redocly lint OpenAPI, Maven package в Docker. Основной стенд снова доступен через Vite на 5173, Flyway V10 подтверждён. Первичная попытка проверить основной стенд прервалась. Повторный запуск Compose и проверка Vite успешны.
- PASS: docker compose --env-file .env.example -p ai-interview-rehearsal-20261130 up -d --build с BACKEND_PORT=58086. До тестов на новом томе подтверждены V1–V10 и 0 пользователей. На http://127.0.0.1:58086 прошли node scripts/test-auth-catalog.mjs, node scripts/test-practice.mjs, node scripts/test-practice-report.mjs и node scripts/test-company-workspace.mjs. Между парами сценариев backend перезапущен для сброса минутного лимита регистрации. Тестовые контейнеры остановлены.
- NOT RUN: ручная репетиция с физическим микрофоном и локальными голосами на компьютере для показа, запуск из чистого Git checkout. В рабочем каталоге нет .git.

## ????????? ??????? backend ? 2026-12-08

- Java-?????? ?????????? ? `controllers`, `services`, `security`, `dto`, `models`, `repositories` ? `config`. ????????, ???? API ? ???????? ?????????.
- PASS: `.\mvnw.cmd -o clean verify` ? `backend` (2 ????? Spring Security, JDK 26.0.1, ??????? ?????? Java 21). PASS: `npm.cmd ci` ? `npm.cmd run build` ? `frontend`.
- PASS: `node scripts/test-auth-catalog.mjs http://127.0.0.1:58197`, `node scripts/test-practice.mjs http://127.0.0.1:58197`, `node scripts/test-practice-report.mjs http://127.0.0.1:58198` ? `node scripts/test-company-workspace.mjs http://127.0.0.1:58198` ?? ????????? ????????? PostgreSQL 18.4 ? ?????????????? ???????. ?????????????? ???????? ? ??????? Compose ?? ???????????.

## Mobile practice — 2026-12-14

Flutter uses authenticated POST /api/v1/live/turn with the local Ollama interviewer model. Device speech services handle optional dictation and playback. History stays in device preferences and is resubmitted for each turn. No employer access or hiring score. See mobile/README.md.

## Private practice coaching — 2026-12-14

V11 adds one opt-in profile per authenticated owner. Flutter extracts text locally, prompts for review and requests Ollama line classification. Practice suggestions are a separate request from interview turns. Simulation defaults to no suggestions. No change to company submissions. See mobile/README.md.

## Private RAG — 2026-12-14

Optional Compose overlay adds pgvector to PostgreSQL 18.6. PracticeKnowledge uses local BGE-M3 and development-only question prompts. No raw answer keys, personal data or applicant selection records enter the shared index. See ../ai/rag/README.md from the platform root.

## Архитектурное решение: AI worker — 2026-12-14

Принят [ADR 0004](decisions/0004-ai-worker.md): модульный монолит и один отдельный AI worker без доступа к БД. Адрес и профиль задают `AI_WORKER_URL` и `AI_PROFILE` (`laptop` для защиты, `server` для арендованного сервера). Очередь заданий — таблицы PostgreSQL, брокер не нужен. Голос обрабатывается локальным Whisper с детерминированными метриками, внешние голосовые сервисы остаются за GATE. Обновлены AGENTS.md (v2.1), 01, 02, 03, 04, 05 и system.md.

Это изменение только документации. Код, миграции и конфигурация не менялись, никакие проверки не запускались. Арендованный сервер не выбран, место размещения и стоимость не проверены. Качество распознавания казахско-русской речи не измерено. В записи за 2026-12-08 («Рефакторинг backend») кодировка текста повреждена, её нужно переписать по исходному смыслу.

## Чистка backend и Swagger — 2026-12-14

- Конструкторы из присваиваний заменены на Lombok `@RequiredArgsConstructor` в 10 классах services и repositories. Рукописные остались там, где есть логика: AuthService, LocalInterviewer, PracticeKnowledge.
- Логика вынесена из контроллеров: выбор практики или корпоративного интервью, проверка текста ответа, подтверждение завершения и ошибка дедлайна теперь в `InterviewActions`. Планы и проверка аудитории — в `PricingService`. Проверка сайта компании — в `CompanyWorkspace`. Проверка пароля и PATCH профиля — в `AuthService` (метод `patchProfile` помечен `@Transactional`). Маршруты и тела ответов не менялись. Rate limit, проверка Origin и cookie остаются в контроллере как задачи HTTP.
- Добавлен springdoc 3.3.0, Swagger UI и `/v3/api-docs` открыты только при `API_DOCS_ENABLED=true`, по умолчанию закрыты (403). Схема безопасности — Bearer JWT.
- PASS: `.\mvnw.cmd -B -ntp verify` в backend на JDK 26.0.1 (цель компиляции Java 21), 15 тестов, 0 ошибок, 2 пропущено (опциональные тесты с Ollama). Новые тесты: закрытие и открытие маршрутов документации, `PricingService`, проверки `InterviewActions`.
- NOT RUN: Docker не запущен, поэтому интеграционные сценарии `scripts/test-*.mjs` и открытие Swagger UI в браузере не выполнялись. До слияния нужно прогнать их на стенде, особенно `test-practice.mjs`, `test-company-workspace.mjs` и `test-auth-catalog.mjs`. Совместимость springdoc 3.3.0 со Spring Boot 4.1.3 подтверждена только сборкой и срезовыми тестами.
