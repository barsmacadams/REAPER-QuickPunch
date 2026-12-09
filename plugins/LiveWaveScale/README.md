# REAPER LiveWaveScale

Самостоятельный плагин-дополнение для REAPER (macOS & Windows x64), который рисует живую волну во время записи в точном масштабе проекта (`PEAKGAIN`) и с автоматической калибровкой задержки (аудиоинтерфейс + плагины) — как в Pro Tools.

Полностью независим от `REAPER QuickPunch` — можно ставить отдельно или вместе без каких-либо конфликтов.

## Включение и выключение
- В меню: **`Options → Live waveform scale (Pro Tools style)`** (галочка ВКЛ/ВЫКЛ).
- Или через Action List: **`REAPER LiveWaveScale: Toggle`** (можно повесить на кнопку тулбара или хоткей).

## Установка (вручную)

### macOS (Universal arm64 + x86_64)
1. Скопируйте `macos/reaper_livewavescale.dylib` в `~/Library/Application Support/REAPER/UserPlugins/`.
2. Если macOS попросит разрешение при запуске REAPER, выполните в терминале:
   ```bash
   codesign -s - --force ~/Library/Application\ Support/REAPER/UserPlugins/reaper_livewavescale.dylib
   ```
3. Перезапустите REAPER.

### Windows (x64)
1. Скопируйте `windows/reaper_livewavescale-x64.dll` в `%APPDATA%\REAPER\UserPlugins\`.
2. Перезапустите REAPER.
