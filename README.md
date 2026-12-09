# REAPER Tools (by barsmacadams)

Набор расширений, эффектов и скриптов для **REAPER**.

## Установка набора через ReaPack (рекомендуется)
1. В REAPER откройте **`Extensions → ReaPack → Import repositories...`**
2. Вставьте ссылку на общий индекс набора:
   ```
   https://github.com/barsmacadams/REAPER-Tools/raw/main/index.xml
   ```
3. Нажмите **OK**, затем откройте **`Extensions → ReaPack → Browse packages`**, найдите нужные плагины из списка ниже → ПКМ → **Install** → **Apply**.
4. Перезапустите REAPER.

---

## Плагины и инструменты в наборе

### 🎙 Запись и расширения (Extensions & Audio)
| Название | Тип | Описание | Инструкция |
|---|---|---|---|
| **REAPER QuickPunch** | Extension + JSFX | Аналог Pro Tools **QuickPunch**: фоновая запись с момента Play (WAV + FLAC), вытягивание левого края айтема, совместимость с `Input FX`, нулевая нагрузка в простое | [Открыть →](plugins/QuickPunch/README.md) |
| **REAPER LiveWaveScale** | Extension | Масштаб живой волны при записи 1-в-1 с проектом (`PEAKGAIN`) и автокалибровкой задержки (как в Pro Tools), тумблер в `Options` | [Открыть →](plugins/LiveWaveScale/README.md) |

### 🎬 Субтитры, озвучка и видео (Subtitles & Voiceover)
| Название | Тип | Описание | Инструкция |
|---|---|---|---|
| **SubMaster** (`SubPrompter`, `SubOverlay`, `SubActors`) | Lua Suite (ReaImGui) | Комплекс для озвучки и дубляжа: телесуфлёр, оверлей поверх видеоокна и менеджер ролей/актёров | [Открыть →](scripts/SubMaster/README.md) |
| **Subtitle Manager** | Lua Script (ReaImGui) | Менеджер субтитров и реплик с поддержкой горячих клавиш (`SubtitleManagerKeys.cfg`) | [Открыть →](scripts/Subtitle%20Manager/README.md) |
| **Import SRT or ASS** | Lua Script | Быстрый импорт субтитров `.srt` и `.ass` на выбранную дорожку в виде текстовых айтемов (с поддержкой имён актёров в ASS) | [Открыть →](scripts/Import%20SRT%20or%20ASS/README.md) |
| **Note items to Video processor** | Lua Script | Переносит заметки айтемов в текстовый оверлей Video processor с автопереносом и разносом по высоте | [Открыть →](scripts/Note%20items%20to%20Video%20processor/README.md) |

### ✂️ Монтаж, треки и навигация (Editing, Tracks & Navigation)
| Название | Тип | Описание | Инструкция |
|---|---|---|---|
| **Strip Silence** | Lua Script (ReaImGui) | Умное удаление тишины в айтемах с современным ReaImGui-интерфейсом (на базе `Arc` от Archie) | [Открыть →](scripts/Strip%20Silence/README.md) |
| **Sync Stretch Selected Items** | Lua Script | Синхронизирует растяжение выделенных медиа-айтемов | [Открыть →](scripts/Sync%20Stretch%20Selected%20Items/README.md) |
| **Delete Empty Tracks** | Lua Script | Удаляет все пустые дорожки без айтемов в проекте | [Открыть →](scripts/Delete%20Empty%20Tracks/README.md) |
| **Go To Timecode** | Lua Script | Графический переход к таймкоду `HH:MM:SS` с режимами `+`/`-` (доработанная вариация на основе скрипта от **AZ**) | [Открыть →](scripts/Go%20To%20Timecode/README.md) |
