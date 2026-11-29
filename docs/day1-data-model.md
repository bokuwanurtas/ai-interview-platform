# Физическая модель Day 1

Миграции V1 и V2 подготавливают следующий срез auth + catalog. PostgreSQL хранит время как timestamptz. UUID пользователей и refresh-сессий выдаёт приложение. Каталог получает стабильные UUID в миграции. Начальные записи каталога — общедоступные справочные данные. Аккаунты и credentials при миграции не создаются.

```mermaid
erDiagram
    USERS ||--o{ AUTH_REFRESH_SESSIONS : owns
    AUTH_REFRESH_SESSIONS o|--o| AUTH_REFRESH_SESSIONS : rotates_to
    SPECIALIZATIONS ||--o{ SPECIALIZATION_TECHNOLOGIES : maps
    TECHNOLOGIES ||--o{ SPECIALIZATION_TECHNOLOGIES : maps
```

| Таблица | Ключи и инварианты |
|---|---|
| users | UUID PK, уникальный нормализованный email, закрытые enum, is_admin=false по умолчанию, optimistic version |
| auth_refresh_sessions | UUID PK, FK user_id, уникальный хеш токена, индекс family_id, ссылка замены ограничена тем же пользователем и семейством |
| specializations | UUID PK, уникальный code, active |
| technologies | UUID PK, уникальный slug, category, active |
| specialization_technologies | Составной PK и два FK, обратный индекс по технологии |

День 2 добавляет транзакционную ротацию и отзыв семейства при повторном использовании. Ограничения SQL обеспечивают целостность ссылок, а авторизацию, сроки жизни и защиту от конкурентной ротации реализует сервис. Связи с компаниями, вопросы, AI-операции и квоты получают собственные миграции в соответствующих срезах.
