-- ReaScript Name: Импорт субтитров (ASS и SRT)
------------------- OPTIONS ----------------------------------
-- Опция отладки (0 = выключено, 1 = включено)
dbug_flag = 0
function dbug (text) 
    if dbug_flag == 1 then  
        if text then
            reaper.ShowConsoleMsg(text .. '\n')
        else
            reaper.ShowConsoleMsg("nil")
        end
    end
end

-- Утилита для обработки заметок элементов
function Notes (item, newnote)
    retval, s = reaper.GetSetItemState(item, "") -- получить текущий чанк элемента
    has_notes = s:find("<NOTES")  -- есть ли заметки?
    if has_notes then
        chunk, note, chunk2 = s:match("(.*<NOTES\n)(.*)(\n>\nIMGRESOURCEFLAGS.*)")
        newchunk = chunk .. newnote .. chunk2
    else
        chunk, chunk2 = s:match("(.*IID%s%d+)(.*)")
        newchunk = chunk .. "\n<NOTES\n" .. newnote .. "\n>\nIMGRESOURCEFLAGS 8" .. chunk2
    end
    reaper.GetSetItemState(item, newchunk) -- установить новый чанк с заметкой
end

-- Оптимизированная функция для создания текстовых элементов с видимыми заметками
function CreateTextItemsFast(itemDataList, createRegions)
    reaper.PreventUIRefresh(1) -- Отключить обновление интерфейса для ускорения

    local track = reaper.GetSelectedTrack(0, 0) -- Получить выбранную дорожку
    if not track then return end
    
    for i = 1, #itemDataList do
        local data = itemDataList[i]
        local starttime, endtime, notetext = data.starttime, data.endtime, data.text
        
        -- Непосредственно создать элемент
        local item = reaper.AddMediaItemToTrack(track)
        reaper.SetMediaItemInfo_Value(item, "D_POSITION", starttime)
        reaper.SetMediaItemInfo_Value(item, "D_LENGTH", endtime - starttime)

        -- Вставить текст в метаданные элемента с использованием чанка
        Notes(item, notetext)

        -- Добавить текст в элемент как заметку (поле P_NOTES)
        --local take = reaper.AddTakeToMediaItem(item)
        --reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", notetext, true)
        
        -- Добавить заметку с "|" в начале каждой строки
        local noteWithPipe = notetext:gsub("([^\n]+)", "|%1")
        Notes(item, noteWithPipe) -- установить заметку с "|" только в заметке

        -- Создать регион при необходимости
        if createRegions then
            --local color = reaper.ColorToNative(255, 255, 255) | 0x1000000 -- Цвет по умолчанию белый
            --reaper.AddProjectMarker2(0, true, starttime, endtime, notetext, -1, color)
            
            -- Создать регион без символа "|" в имени региона
            reaper.AddProjectMarker2(0, true, starttime, endtime, notetext, -1, 0)
        end
    end

    reaper.PreventUIRefresh(-1) -- Включить обновление интерфейса
    reaper.UpdateArrange() -- Обновить проект
end

-- Функция для чтения файла и возврата его в виде таблицы строк
function ReadFile(which)
    if reaper.file_exists(which) then 
        local f = io.open(which)
        local file = {}
        local k = 1
        for line in f:lines() do
            file[k] = line
            k = k + 1
        end
        f:close()
        return file
    else 
        return nil
    end
end

-- Функция для обработки строк и создания элементов/регионов
function read_lines(filepath, format, createRegions)
    reaper.PreventUIRefresh(1) -- Предотвратить обновление интерфейса для ускорения
    reaper.Undo_BeginBlock() -- Начать блок отмены

    local initialtime = reaper.GetCursorPosition() -- Сохранить начальную позицию курсора
    local items = {} -- Инициализировать таблицу для хранения данных субтитров
    
    local subfile = ReadFile(filepath)
    
    if subfile then 
        if format == "ass" then
            parse_ass(subfile, items)
        elseif format == "srt" then
            parse_srt(subfile, items)
        end

        -- Упаковать данные элементов для быстрой создания
        local itemDataList = {}
        for j, k in ipairs(items) do 
            local textline = k.text:gsub("\\N", "\n") .. "\n"
            table.insert(itemDataList, {starttime = k.positionStart + initialtime, endtime = k.positionEnd + initialtime, text = textline})
        end
        CreateTextItemsFast(itemDataList, createRegions)
    end
    
    reaper.Undo_EndBlock("импорт субтитров", 0) -- Завершить блок отмены
    reaper.PreventUIRefresh(-1) -- Снова разрешить обновление интерфейса
    reaper.UpdateArrange() -- Обновить проект
end

-- Парсер формата ASS
function parse_ass(assfile, items)
    for f, s in ipairs(assfile) do
        if s:find("^Dialogue:") then
            -- Пример: Dialogue: 0,0:00:07.98,0:00:09.98
            local sh, sm, ss, sms, eh, em, es, ems, actor, text = s:match(
                "Dialogue:%s*[^,]*,%s*(%d*)%:?(%d%d):(%d%d)%.(%d%d%d?)%s*,%s*(%d*)%:?(%d%d):(%d%d)%.(%d%d%d?)%s*,[^,]*,([^,]*),[^,]*,[^,]*,[^,]*,[^,]*,(.*)"
            )
            
            if sh then
                -- Приводим к стандартному формату: без ведущих нулей в часах и 2 знака после точки
                sh = tostring(tonumber(sh) or 0) -- Убираем ведущие нули
                eh = tostring(tonumber(eh) or 0)
                sms = string.sub(sms, 1, 2) -- Оставляем только 2 знака после точки
                ems = string.sub(ems, 1, 2)
                
                local positionStart = tonumber(sh) * 3600 + tonumber(sm) * 60 + tonumber(ss) + (tonumber(sms) / 100)
                local positionEnd = tonumber(eh) * 3600 + tonumber(em) * 60 + tonumber(es) + (tonumber(ems) / 100)
                
                local actor = actor and actor ~= "" and "[" .. actor .. "]\n" or ""
                text = text:gsub("{[^}]*}", "") -- Удалить форматирующие теги {}
                
                table.insert(items, {positionStart = positionStart, positionEnd = positionEnd, text = actor .. text})
            end
        end
    end
end

-- Парсер формата SRT
function parse_srt(srtfile, items) -- Добавлено "items" как аргумент
    local num = 0
    for f, s in ipairs(srtfile) do
        if s ~= nil and string.find(s, '-->') then
            local sh, sm, ss, sms, eh, em, es, ems = s:match("(%d%d):(%d%d):(%d%d),(%d%d%d) %-%-> (%d%d):(%d%d):(%d%d),(%d%d%d)")
            if sh then
                local positionStart = tonumber(sh) * 3600 + tonumber(sm) * 60 + tonumber(ss) + (tonumber(sms) / 1000)
                local positionEnd = tonumber(eh) * 3600 + tonumber(em) * 60 + tonumber(es) + (tonumber(ems) / 1000)
                table.insert(items, {["positionStart"] = positionStart, ["positionEnd"] = positionEnd, ["lines"] = {}})
                num = num + 1
                local endsub = nil
                local i = 0
                while not endsub and i < 10 do
                    i = i + 1
                    local line = srtfile[f + i]
                    if line and line ~= "\r" and line ~= "\n" and line ~= "" and line ~= "\r\n" then
                        line = line:gsub("{[^}]*}", "") -- Удалить весь текст внутри {}
                        table.insert(items[num].lines, line)
                    else
                        endsub = true
                    end
                end
            end
        end
    end

    -- Объединить строки для каждой записи субтитров
    for j, k in ipairs(items) do 
        local textline = ""
        for a, line in ipairs(k.lines) do 
            textline = textline .. line .. "\n"
        end
        k.text = textline
    end
end

-- Диалоговое окно для запроса о создании регионов
--function AskToCreateRegions()
--    local answer = reaper.ShowMessageBox("Создать регионы вместе с текстовыми элементами?", "Создать регионы?", 4)
--    return answer == 6 -- Да = 6, Нет = 7
--end

-- Главная функция запуска
if reaper.APIExists("JS_Dialog_BrowseForOpenFiles") then 
    --retval, filetxt = reaper.JS_Dialog_BrowseForOpenFiles("Выберите файл субтитров для импорта", "", "", "Файлы субтитров (*.ass; *.srt)|*.ass;*.srt|Все файлы (*.*)|*.*", false)
    retval, filetxt = reaper.JS_Dialog_BrowseForOpenFiles("Выберите файл субтитров для импорта", "", "", "Файлы субтитров (*.ass; *.srt)\0*.ass; *.srt\0Все файлы (*.*)\0*.*\0\0", false)
else
    retval, filetxt = reaper.GetUserFileNameForRead("", "Выберите файл субтитров для импорта", "*.ass; *.srt")
end

if retval and filetxt ~= "" then 
    local format = filetxt:match("^.+%.([^%.]+)$"):lower()
    if format == "ass" or format == "srt" then
--        local createRegions = AskToCreateRegions() -- Спросить пользователя о регионах
        read_lines(filetxt, format, createRegions)
    else 
        reaper.ShowMessageBox("Неподдерживаемый формат файла", "Ошибка", 0)
    end
end

