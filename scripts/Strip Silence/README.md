# Strip Silence (Удаление тишины с GUI на ReaImGui)

Lua-скрипт для быстрой нарезки тишины в аудиоайтемах REAPER с современным интерфейсом на **ReaImGui** и кнопкой сброса настроек.

> Построен на базе аудиодвижка `Arc` (Archie-ReaScripts), доработан под ReaImGui-интерфейс.

## Требования
- **ReaImGui** (устанавливается через ReaPack из стандартного репозитория `ReaTeam Extensions`).

## Установка через ReaPack
1. Подключите общий репозиторий набора (см. [главную страницу](../../README.md)).
2. Откройте **`Extensions → ReaPack → Browse packages`**, найдите **`Strip Silence (barsmacadams).lua`** → ПКМ → **Install** → **Apply**.

## Использование
1. Выделите один или несколько аудиоайтемов на дорожке.
2. Запустите **`Strip Silence (barsmacadams).lua`** из Actions.
3. Настройте порог тишины и отступы в окне ReaImGui (или сбросьте кнопкой **`R`**).
