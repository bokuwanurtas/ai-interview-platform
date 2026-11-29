# ADR 0001 — Локальная основа Day 1

Дата 2026-11-28. Владельцы A/C, инфраструктура E. Статус — принято для локального прототипа. Фактические проверки в [журнале](../progress.md).

## Контекст и решение

- Java 21, Spring Boot 4.1.3, Maven 3.9.14 через официальный Wrapper 3.3.4. Первая пробная сборка использовала Boot 3.5.16. После сверки срока OSS-поддержки выбрали актуальную поддерживаемую ветку 4.1. Java 21 совместима с ней, Maven 3.9 превышает минимум 3.6.3. Приложение использует модули Spring MVC/Security/JPA и JUnit Jupiter из BOM. [Spring Boot](https://docs.spring.io/spring-boot/4.1/system-requirements.html), [Окончание OSS-поддержки 3.5](https://spring.io/blog/2026/06/25/spring-boot-3-5-16-available-now/), [Выпуск 4.1.3](https://spring.io/blog/2026/11/20/spring-boot-4-1-3-available-now/), [Maven](https://maven.apache.org/docs/history.html), [Wrapper](https://maven.apache.org/tools/wrapper/)
- PostgreSQL 18.6 совпадает с установленной локальной версией. BOM Boot закрепляет Flyway 12.4.0 вместе с модулем PostgreSQL, а также Hibernate, Spring и JDBC. Проверка реального запуска важна, поскольку поддержка major в документации Flyway сама по себе не подтверждает конкретную комбинацию. [PostgreSQL](https://www.postgresql.org/support/versioning/), [Flyway](https://documentation.red-gate.com/flyway/reference/database-driver-reference/postgresql-database)
- Node 24 LTS (установлен 24.21.0), npm 11.19.0, React 19.2.7, TypeScript 5.9.3, Vite 8.4.0. Версии фиксированы в package.json и lockfile. [Node.js](https://nodejs.org/en/about/previous-releases), [React](https://react.dev/versions), [TypeScript](https://devblogs.microsoft.com/typescript/announcing-typescript-5-9/), [Vite](https://v8.vite.dev/blog/announcing-vite8)
- Spring AI и SDK откладываются до решения по live-провайдеру. Mock на Day 1 задаёт допустимый режим запуска без ключа. Реальный MockAiProvider для вопросов и ответов входит в Day 2–3. Предлагаем детерминированные локальные fixtures Go + SQL, версия каждого набора и три хода на каждый из четырёх языков. Иллюстративная обратная связь должна быть помечена MOCK. Содержимое fixtures требует проверки команды.
- Compose запускает PostgreSQL и backend, Vite локально проксирует запросы. Закреплены контейнеры Temurin 21.0.11_10 (JDK для сборки, JRE для запуска). Локальный smoke выполнен на Microsoft OpenJDK 21.0.13.1. Backend и Vite доступны на loopback. PostgreSQL доступен внутри сети Compose, отдельный порт на Windows ему не требуется. Для проверки без Docker возможен отдельный локальный PostgreSQL. H2 как замена PostgreSQL не подходит для проверки миграций.
- OpenAPI v1 описывает операции P0. Health реализован на Day 1, auth + catalog идут следующими. Перед каждой реализацией уточняем канонический файл и синхронизируем DTO и тесты.

## Последствия

Потребуются JDK 21 для локальной сборки, сетевой доступ при первичном получении зависимостей и PostgreSQL для runtime. Пакет спецификаций поступил без Git. Команда выбирает рабочий репозиторий и подтверждает контракт перед параллельной разработкой. Преподаватель должен подтвердить допустимость mock на защите.
