# Go To Timecode (модифицированная версия для REAPER)

Графический Lua-скрипт для быстрого перехода к нужному таймкоду (`HH:MM:SS`) и смещения edit-курсора в REAPER.

> **Автор оригинального скрипта:** **AZ** (`Go To Timecode`, ReaPack / категория `Cursor`).  
> Данная версия — доработанная вариация от `barsmacadams`.

## Возможности
- Крупное наглядное окно (`HH:MM:SS`) с автоматическим масштабированием шрифта под macOS и Windows.
- Редактирование часов, минут и секунд по отдельности (кликом мыши, цифрами с клавиатуры или стрелками).
- Режимы относительного смещения (`+` / `-`) и учёт `Project Time Offset`.
- Сохранение позиции окна между запусками (`GetExtState` / `SetExtState`).
- Не требует сторонних расширений.

---

## Установка через ReaPack
1. Подключите общий репозиторий набора (см. [главную страницу](../../README.md)).
2. Откройте **`Extensions → ReaPack → Browse packages`**, найдите **`Go To Timecode (barsmacadams).lua`** → ПКМ → **Install** → **Apply**.

## Ручная установка (macOS / Windows)
1. Скопируйте `Go To Timecode.lua` в папку скриптов REAPER:
   - **macOS:** `~/Library/Application Support/REAPER/Scripts/`
   - **Windows:** `%APPDATA%\REAPER\Scripts\`
2. В REAPER откройте **Actions** (`?`) → **New action... → Load ReaScript...** и выберите `Go To Timecode.lua`.
3. Назначьте удобную горячую клавишу.
