-- Based on "Go To Timecode" by AZ (ReaPack). Modified by barsmacadams.
-----------------------------
-- ГЛОБАЛЬНЫЕ НАСТРОЙКИ --
-----------------------------
last_mouse_cap = 0

local GUI = {
    colors = {
        background = {0, 0, 0, 1},
        text = {0.85, 0.85, 0.85, 1},
        highlight = {0.4, 0.6, 0.9, 0.8},
        warning = {0.9, 0.4, 0.4, 0.8},
        success = {0.4, 0.9, 0.4, 0.8},
        accent = {0.6, 0.6, 0.6, 0.8},
        selection = {0.6, 0.6, 0.6, 0.2},
        offset = {0.6, 0.6, 1.0, 0.8},
        selection_yellow = {1.0, 1.0, 0.0, 0.8},
        selection_line = {0.4, 0.6, 0.9, 0.8}
    },
    
    font = {
        name = 'Calibri',
        size = 50,
        small_size = 15
    },
    
    window = {
        padding = 15,
        min_width = 250
    },
    
    selection = {
        underline_thickness = 3,
        underline_offset = 5
    }
}

local CONFIG = {
    cur_shift = -2,
    init_format = 5,
    time_step = 2
}

-----------------------------
-- КОНСТАНТЫ И ПЕРЕМЕННЫЕ --
-----------------------------

local leftArrow = 1818584692
local upArrow = 30064
local rightArrow = 1919379572
local downArrow = 1685026670
local deleteKey = 6579564
local backspace = 8
local minus = 45
local plus = 43
local spacebar = 32
local enter = 13
local esc = 27
local asterisk = 42

local time_mode = 116
local beat_mode = 98
local ruler_mode = 114
local toggle_offset = 111

-- Глобальные переменные
local offset = 1
local real_cur_shift = 0
local parse_mode = 5
local textbox_t = {}
local field_positions = {}
local TC_Xplace = 0
local last_cursor_pos = 0

-- Состояние интерфейса
local selected_field = nil
local last_input_time = 0
local input_buffer = ""
local current_time = {h=0, m=0, s=0}
local minusMode = false
local plusMode = false
local user_has_input = false
local last_input_buffer = ""
local user_modified_fields = {h=false, m=false, s=false}
local input_history = {}
local original_time = {h=0, m=0, s=0}

-- Корректировка для MacOS
local gui_OS = reaper.GetOS()
if gui_OS == "OSX32" or gui_OS == "OSX64" then 
    GUI.font.size = GUI.font.size - 7 
end

-----------------------------
-- ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ --
-----------------------------

function msg(s) reaper.ShowConsoleMsg(tostring(s)..'\n') end

function calculateWindowSize()
    gfx.setfont(1, GUI.font.name, GUI.font.size)
    
    local hours_width = gfx.measurestr("00")
    local colon_width = gfx.measurestr(":")
    local minutes_width = gfx.measurestr("00")
    local seconds_width = gfx.measurestr("00")
    
    local content_width = hours_width + colon_width + minutes_width + colon_width + seconds_width
    local window_width = math.max(content_width + GUI.window.padding * 4, GUI.window.min_width)
    local window_height = GUI.font.size + GUI.window.padding * 3
    
    return window_width, window_height
end

function initWindow()
    local win_w, win_h = calculateWindowSize()
    local x = tonumber(reaper.GetExtState("GoToTimecode_AZ", "x")) or -1
    local y = tonumber(reaper.GetExtState("GoToTimecode_AZ", "y")) or -1
    
    local valid_pos = false
    if x > 0 and y > 0 then
        local __, __, screen_w, screen_h = reaper.my_getViewport(0, 0, 0, 0, 0, 0, 0, 0, 1)
        if x < screen_w and y < screen_h then
            valid_pos = true
        end
    end
    
    if not valid_pos then
        local __, __, screen_w, screen_h = reaper.my_getViewport(0, 0, 0, 0, 0, 0, 0, 0, 1)
        x = (screen_w - win_w) / 2
        y = (screen_h - win_h) / 2
    end
    
    gfx.init("Go To Timecode", win_w, win_h, 0, x, y)
end

function saveWindowPosition()
    local _, x_pos, y_pos = gfx.dock(-1, 0, 0)
    if x_pos > 0 and y_pos > 0 then
        reaper.SetExtState("GoToTimecode_AZ", "x", tostring(x_pos), true)
        reaper.SetExtState("GoToTimecode_AZ", "y", tostring(y_pos), true)
    end
end

function getProjectTimeFormat()
    local format = reaper.GetProjectTimeOffset2(0, false, "")
    return format
end

function getEditCurInfo(proj)
    local editCurInfo = {}
    editCurInfo.projOffset = reaper.GetProjectTimeOffset(proj, false)
    editCurInfo.relPosition = reaper.GetCursorPositionEx(proj)
    editCurInfo.absPosition = editCurInfo.relPosition + editCurInfo.projOffset 
    parse_mode = reaper.gmem_read(1)
    
    local time_pos = editCurInfo.relPosition
    local total_seconds = math.floor(time_pos)
    
    local hours = math.floor(total_seconds / 3600)
    local remaining = total_seconds % 3600
    local minutes = math.floor(remaining / 60)
    local seconds = remaining % 60
    
    editCurInfo.posString = string.format("%02d:%02d:%02d", hours, minutes, seconds)
    
    return editCurInfo
end

function updateTimeFromCursor(force_update)
    local posInfo = getEditCurInfo(0)
    local h, m, s = posInfo.posString:match("(%d+):(%d+):(%d+)")
    h = tonumber(h) or 0
    m = tonumber(m) or 0
    s = tonumber(s) or 0
    
    if force_update or not user_modified_fields.h then
        current_time.h = h
    end
    if force_update or not user_modified_fields.m then
        current_time.m = m
    end
    if force_update or not user_modified_fields.s then
        current_time.s = s
    end
    
    textbox_t.text = formatTimeString(current_time.h, current_time.m, current_time.s)
end

function formatTimeString(h, m, s)
    return string.format("%02d:%02d:%02d", h, m, s)
end

function goToTimecode(inputInSeconds)
    reaper.SetEditCurPos2(0, inputInSeconds, true, false)
end

function onSuccessfulInput(inputInSeconds) 
    if inputInSeconds then
        goToTimecode(inputInSeconds + real_cur_shift)
    end
end

function modifySelectedField(increment, bigStep)
    table.insert(input_history, {h=current_time.h, m=current_time.m, s=current_time.s})
    
    user_has_input = true
    local step = bigStep and 10 or 1
    
    if selected_field == 1 then -- hours
        current_time.h = current_time.h + increment * step
        user_modified_fields.h = true
        if current_time.h < 0 then current_time.h = 0 elseif current_time.h > 99 then current_time.h = 99 end
    elseif selected_field == 2 then -- minutes
        current_time.m = current_time.m + increment * step
        user_modified_fields.m = true
        if current_time.m < 0 then
            current_time.h = current_time.h - 1
            current_time.m = 59
            if current_time.h < 0 then current_time.h = 0 current_time.m = 0 end
        elseif current_time.m >= 60 then
            current_time.h = current_time.h + 1
            current_time.m = 0
            if current_time.h > 99 then current_time.h = 99 end
        end
    elseif selected_field == 3 then -- seconds
        current_time.s = current_time.s + increment * step
        user_modified_fields.s = true
        if current_time.s < 0 then
            current_time.m = current_time.m - 1
            current_time.s = 59
            if current_time.m < 0 then
                current_time.h = current_time.h - 1
                current_time.m = 59
                if current_time.h < 0 then current_time.h = 0 current_time.m = 0 current_time.s = 0 end
            end
        elseif current_time.s >= 60 then
            current_time.m = current_time.m + 1
            current_time.s = 0
            if current_time.m >= 60 then
                current_time.h = current_time.h + 1
                current_time.m = 0
                if current_time.h > 99 then current_time.h = 99 end
            end
        end
    end
    
    textbox_t.text = formatTimeString(current_time.h, current_time.m, current_time.s)
    input_buffer = ""
end

function selectField(direction)
    if not selected_field then
        selected_field = (direction > 0) and 1 or 3
    else
        selected_field = selected_field + direction
        if selected_field < 1 then selected_field = 3 end
        if selected_field > 3 then selected_field = 1 end
    end
    input_buffer = ""
end

function handleNumericInput(char)
    table.insert(input_history, {h=current_time.h, m=current_time.m, s=current_time.s})
    
    user_has_input = true
    local current_time_precise = reaper.time_precise()
    if current_time_precise - last_input_time > 0.5 then
        input_buffer = ""
    end
    last_input_time = current_time_precise
    
    last_input_buffer = input_buffer
    input_buffer = input_buffer .. string.char(char)
    if #input_buffer > 2 then
        input_buffer = input_buffer:sub(-2)
    end
    
    if selected_field == 1 then
        current_time.h = tonumber(input_buffer) or current_time.h
        user_modified_fields.h = true
        if current_time.h > 99 then current_time.h = current_time.h % 100 end
    elseif selected_field == 2 then
        current_time.m = tonumber(input_buffer) or current_time.m
        user_modified_fields.m = true
        if current_time.m > 59 then current_time.m = current_time.m % 60 end
    elseif selected_field == 3 then
        current_time.s = tonumber(input_buffer) or current_time.s
        user_modified_fields.s = true
        if current_time.s > 59 then current_time.s = current_time.s % 60 end
    end
    
    textbox_t.text = formatTimeString(current_time.h, current_time.m, current_time.s)
end

function handleUnselectedNumericInput(char)
    table.insert(input_history, {h=current_time.h, m=current_time.m, s=current_time.s})
    
    user_has_input = true
    local digit = string.char(char)
    input_buffer = input_buffer .. digit

    if #input_buffer > 6 then
        input_buffer = input_buffer:sub(-6)
    end

    local padded_buffer = input_buffer
    if #input_buffer % 2 == 1 then
        padded_buffer = "0" .. padded_buffer
    end

    local s = tonumber(padded_buffer:sub(-2)) or current_time.s
    local m = tonumber(padded_buffer:sub(-4, -3)) or current_time.m
    local h = tonumber(padded_buffer:sub(-6, -5)) or current_time.h

    if #input_buffer == 1 then
        current_time.s = tonumber(padded_buffer:sub(-2))
        user_modified_fields.s = true
    elseif #input_buffer == 2 then
        current_time.s = s
        user_modified_fields.s = true
    elseif #input_buffer == 3 then
        current_time.m = tonumber(padded_buffer:sub(-4, -3))
        current_time.s = tonumber(padded_buffer:sub(-2))
        user_modified_fields.m = true
        user_modified_fields.s = true
    elseif #input_buffer == 4 then
        current_time.m = m
        current_time.s = s
        user_modified_fields.m = true
        user_modified_fields.s = true
    elseif #input_buffer == 5 then
        current_time.h = tonumber(padded_buffer:sub(-6, -5))
        current_time.m = tonumber(padded_buffer:sub(-4, -3))
        current_time.s = tonumber(padded_buffer:sub(-2))
        user_modified_fields.h = true
        user_modified_fields.m = true
        user_modified_fields.s = true
    elseif #input_buffer == 6 then
        current_time.h = h
        current_time.m = m
        current_time.s = s
        user_modified_fields.h = true
        user_modified_fields.m = true
        user_modified_fields.s = true
    end

    if current_time.s >= 60 then
        current_time.m = current_time.m + math.floor(current_time.s / 60)
        current_time.s = current_time.s % 60
    end
    if current_time.m >= 60 then
        current_time.h = current_time.h + math.floor(current_time.m / 60)
        current_time.m = current_time.m % 60
    end

    textbox_t.text = formatTimeString(current_time.h, current_time.m, current_time.s)
end

function handleBackspace()
    if #input_buffer > 0 then
        input_buffer = input_buffer:sub(1, -2)
        
        if selected_field then
            if input_buffer == "" then
                local posInfo = getEditCurInfo(0)
                local h, m, s = posInfo.posString:match("(%d+):(%d+):(%d+)")
                if selected_field == 1 then current_time.h = tonumber(h) or 0
                elseif selected_field == 2 then current_time.m = tonumber(m) or 0
                elseif selected_field == 3 then current_time.s = tonumber(s) or 0 end
            else
                if selected_field == 1 then current_time.h = tonumber(input_buffer) or 0
                elseif selected_field == 2 then current_time.m = tonumber(input_buffer) or 0
                elseif selected_field == 3 then current_time.s = tonumber(input_buffer) or 0 end
            end
        else
            if input_buffer == "" then
                local posInfo = getEditCurInfo(0)
                local h, m, s = posInfo.posString:match("(%d+):(%d+):(%d+)")
                current_time.h = tonumber(h) or 0
                current_time.m = tonumber(m) or 0
                current_time.s = tonumber(s) or 0
            else
                local padded_buffer = input_buffer
                if #input_buffer % 2 == 1 then
                    padded_buffer = "0" .. padded_buffer
                end

                if #input_buffer == 1 then
                    current_time.s = tonumber(padded_buffer:sub(-2)) or current_time.s
                elseif #input_buffer == 2 then
                    current_time.s = tonumber(padded_buffer:sub(-2)) or current_time.s
                elseif #input_buffer == 3 then
                    current_time.m = tonumber(padded_buffer:sub(-4, -3)) or current_time.m
                    current_time.s = tonumber(padded_buffer:sub(-2)) or current_time.s
                elseif #input_buffer == 4 then
                    current_time.m = tonumber(padded_buffer:sub(-4, -3)) or current_time.m
                    current_time.s = tonumber(padded_buffer:sub(-2)) or current_time.s
                elseif #input_buffer == 5 then
                    current_time.h = tonumber(padded_buffer:sub(-6, -5)) or current_time.h
                    current_time.m = tonumber(padded_buffer:sub(-4, -3)) or current_time.m
                    current_time.s = tonumber(padded_buffer:sub(-2)) or current_time.s
                end
            end
        end
        
        textbox_t.text = formatTimeString(current_time.h, current_time.m, current_time.s)
    else
        local posInfo = getEditCurInfo(0)
        local h, m, s = posInfo.posString:match("(%d+):(%d+):(%d+)")
        current_time.h = tonumber(h) or 0
        current_time.m = tonumber(m) or 0
        current_time.s = tonumber(s) or 0
        textbox_t.text = formatTimeString(current_time.h, current_time.m, current_time.s)
        user_has_input = false
    end
end

function exitSelectionMode()
    selected_field = nil
    input_buffer = ""
end

function adjustTimeBySeconds(seconds)
    table.insert(input_history, {h=current_time.h, m=current_time.m, s=current_time.s})
    
    local total_seconds = current_time.h * 3600 + current_time.m * 60 + current_time.s + seconds
    
    if total_seconds < 0 then total_seconds = 0 end
    
    current_time.h = math.floor(total_seconds / 3600)
    local remaining = total_seconds % 3600
    current_time.m = math.floor(remaining / 60)
    current_time.s = remaining % 60
    
    if current_time.h > 99 then
        current_time.h = 99
        current_time.m = 59
        current_time.s = 59
    end
    
    textbox_t.text = formatTimeString(current_time.h, current_time.m, current_time.s)
    user_has_input = true
    user_modified_fields = {h=true, m=true, s=true}
end

function calculateFieldPositions(timeStr)
    field_positions = {}
    gfx.setfont(1, GUI.font.name, GUI.font.size)
    
    local win_w = gfx.w
    local hours = timeStr:sub(1, 2)
    local colon1 = ":"
    local minutes = timeStr:sub(4, 5)
    local colon2 = ":"
    local seconds = timeStr:sub(7, 8)

    -- Сначала считаем ширины
    local hours_width = gfx.measurestr(hours)
    local colon1_width = gfx.measurestr(colon1)
    local minutes_width = gfx.measurestr(minutes)
    local colon2_width = gfx.measurestr(colon2)
    local seconds_width = gfx.measurestr(seconds)

    -- Общая ширина строки и стартовая координата
    local total_text_width = hours_width + colon1_width + minutes_width + colon2_width + seconds_width
    local start_x = (win_w - total_text_width) / 2
    field_positions.start_x = start_x

    -- Запоминаем позиции
    local x = start_x
    field_positions[1] = {x = x, width = hours_width}
    
    x = x + hours_width
    field_positions.colon1 = {x = x, width = colon1_width}
    
    x = x + colon1_width
    field_positions[2] = {x = x, width = minutes_width}
    
    x = x + minutes_width
    field_positions.colon2 = {x = x, width = colon2_width}
    
    x = x + colon2_width
    field_positions[3] = {x = x, width = seconds_width}
end

function drawSelectedFieldHighlight(start_x)
    if selected_field and field_positions[selected_field] then
        local field = field_positions[selected_field]
        local underline_y = GUI.window.padding * 1.5 + GUI.font.size + GUI.selection.underline_offset
        
        local field_x = start_x
        if selected_field == 2 then
            field_x = start_x + field_positions[1].width + field_positions.colon1.width
        elseif selected_field == 3 then
            field_x = start_x + field_positions[1].width + field_positions.colon1.width + 
                     field_positions[2].width + field_positions.colon2.width
        end
        
        gfx.set(table.unpack(GUI.colors.selection_line))
        
        for i = 0, GUI.selection.underline_thickness - 1 do
            gfx.line(field_x, underline_y + i, field_x + field.width, underline_y + i)
        end
    end
end

function drawParseMode(parse_mode, start_x) 
    -- ничего не рисуем
end

function drawModeSymbol(minusMode,plusMode)
    local y_offset = 5
    local symbol_size = GUI.font.size - 4

    if minusMode then
        gfx.setfont(1, GUI.font.name, symbol_size)
        gfx.x = TC_Xplace - gfx.texth/2.8
        gfx.y = GUI.window.padding + GUI.font.size/2 - gfx.texth/2 + y_offset
        gfx.set(table.unpack(GUI.colors.warning))
        gfx.drawstr("-")
    end 

    if plusMode then
        gfx.setfont(1, GUI.font.name, 25)
        gfx.x = TC_Xplace - gfx.texth/1.5
        gfx.y = GUI.window.padding + GUI.font.size/2 - gfx.texth/2 + y_offset
        gfx.set(table.unpack(GUI.colors.highlight))
        gfx.drawstr("+")
    end
end

function drawTimeInputPreview(preview)
    gfx.setfont(1, GUI.font.name, GUI.font.size)
    if preview then
        local timeStr = preview:match("^%d%d:%d%d:%d%d") or "00:00:00"
        calculateFieldPositions(timeStr)
        
        local win_w, win_h = gfx.w, gfx.h
        local total_text_width = field_positions[3].x + field_positions[3].width - field_positions[1].x
        local start_x = (win_w - total_text_width) / 2
        
        gfx.x = start_x
        gfx.y = GUI.window.padding * 1.5
        TC_Xplace = gfx.x

        -- Основной цвет цифр (обычный, если не вводится)
        local mainColor = GUI.colors.text

        -- Функция для рисования компонента времени
        local function drawComponent(text, x, isColon)
            if isColon then
                gfx.set(table.unpack(GUI.colors.accent))
            else
                gfx.set(table.unpack(mainColor))
            end
            gfx.x = x
            gfx.drawstr(text)
        end

        -- Рисуем все компоненты
        drawComponent(preview:sub(1,2), start_x, false) -- часы
        drawComponent(":", start_x + field_positions[1].width, true) -- двоеточие 1
        drawComponent(preview:sub(4,5), start_x + field_positions[1].width + field_positions.colon1.width, false) -- минуты
        drawComponent(":", start_x + field_positions[1].width + field_positions.colon1.width + field_positions[2].width, true) -- двоеточие 2
        drawComponent(preview:sub(7,8), start_x + field_positions[1].width + field_positions.colon1.width + field_positions[2].width + field_positions.colon2.width, false) -- секунды

        -- Подсвечиваем измененные поля
        if user_has_input then
            local highlight_color = (minusMode or (real_cur_shift ~= 0 and user_has_input)) and GUI.colors.warning or 
                                  plusMode and GUI.colors.highlight or 
                                  GUI.colors.success
            
            gfx.set(table.unpack(highlight_color))
            
            if user_modified_fields.h then
                gfx.x = start_x
                gfx.drawstr(preview:sub(1,2))
            end
            if user_modified_fields.m then
                gfx.x = start_x + field_positions[1].width + field_positions.colon1.width
                gfx.drawstr(preview:sub(4,5))
            end
            if user_modified_fields.s then
                gfx.x = start_x + field_positions[1].width + field_positions.colon1.width + 
                        field_positions[2].width + field_positions.colon2.width
                gfx.drawstr(preview:sub(7,8))
            end
        end
        
        drawSelectedFieldHighlight(start_x)
    end
end

function drawWindowBorder()
    gfx.set(0.3, 0.3, 0.35, 0.8)
    gfx.rect(0, 0, gfx.w, gfx.h, false)
    
    gfx.set(0, 0, 0, 0.2)
    gfx.line(1, gfx.h-1, gfx.w-1, gfx.h-1)
    gfx.line(gfx.w-1, 1, gfx.w-1, gfx.h-1)
end

function TextBox(char)
    if not textbox_t.text then 
        updateTimeFromCursor(true)
        original_time.h = current_time.h
        original_time.m = current_time.m
        original_time.s = current_time.s
        
        user_has_input = false
        user_modified_fields = {h=false, m=false, s=false}
        input_history = {}
    end

    local shiftHeld = gfx.mouse_cap & 8 == 8
    
    if char == asterisk then
        if selected_field then
            exitSelectionMode()
        elseif minusMode or plusMode then
            minusMode = false
            plusMode = false
            current_time.h = original_time.h
            current_time.m = original_time.m
            current_time.s = original_time.s
            textbox_t.text = formatTimeString(current_time.h, current_time.m, current_time.s)
            user_modified_fields = {h=false, m=false, s=false}
        end
        return
    elseif char == leftArrow then
        selectField(-1)
        return
    elseif char == rightArrow then
        selectField(1)
        return
    elseif char == upArrow then
        if selected_field then
            modifySelectedField(1, shiftHeld)
        else
            adjustTimeBySeconds(CONFIG.time_step)
        end
        return
    elseif char == downArrow then
        if selected_field then
            modifySelectedField(-1, shiftHeld)
        else
            adjustTimeBySeconds(-CONFIG.time_step)
        end
        return
    elseif char == spacebar then
        table.insert(input_history, {h=current_time.h, m=current_time.m, s=current_time.s})
        
        if selected_field then
            -- Обнуляем только выделенное поле
            if selected_field == 1 then
                current_time.h = 0
                user_modified_fields.h = true
            elseif selected_field == 2 then
                current_time.m = 0
                user_modified_fields.m = true
            elseif selected_field == 3 then
                current_time.s = 0
                user_modified_fields.s = true
            end
        else
            -- Обнуляем всё время
            current_time.h = 0
            current_time.m = 0
            current_time.s = 0
            user_modified_fields = {h=true, m=true, s=true}
        end
        
        textbox_t.text = formatTimeString(current_time.h, current_time.m, current_time.s)
        input_buffer = ""
        return
    elseif (char >= 48 and char <= 57) and selected_field then
        handleNumericInput(char)
        return
    elseif (char >= 48 and char <= 57) then
        handleUnselectedNumericInput(char)
        return
    elseif char == backspace or char == deleteKey then
        handleBackspace()
        return
    elseif char == minus then
        if selected_field then
            exitSelectionMode()
        end
        
        if not minusMode then
            if not plusMode then
                original_time.h = current_time.h
                original_time.m = current_time.m
                original_time.s = current_time.s
            end
            current_time.h = 0
            current_time.m = 0
            current_time.s = 0
            textbox_t.text = formatTimeString(0, 0, 0)
            user_modified_fields = {h=true, m=true, s=true}
            plusMode = false
        else
            current_time.h = original_time.h
            current_time.m = original_time.m
            current_time.s = original_time.s
            textbox_t.text = formatTimeString(current_time.h, current_time.m, current_time.s)
            user_modified_fields = {h=false, m=false, s=false}
        end
        minusMode = not minusMode
    elseif char == plus then
        if selected_field then
            exitSelectionMode()
        end
        
        if not plusMode then
            if not minusMode then
                original_time.h = current_time.h
                original_time.m = current_time.m
                original_time.s = current_time.s
            end
            current_time.h = 0
            current_time.m = 0
            current_time.s = 0
            textbox_t.text = formatTimeString(0, 0, 0)
            user_modified_fields = {h=true, m=true, s=true}
            minusMode = false
        else
            current_time.h = original_time.h
            current_time.m = original_time.m
            current_time.s = original_time.s
            textbox_t.text = formatTimeString(current_time.h, current_time.m, current_time.s)
            user_modified_fields = {h=false, m=false, s=false}
        end
        plusMode = not plusMode
    elseif char == time_mode then
        parse_mode = 5
        reaper.gmem_write(1, parse_mode)
        real_cur_shift = (offset == 1) and CONFIG.cur_shift or 0
    elseif char == beat_mode then
        parse_mode = 2
        reaper.gmem_write(1, parse_mode)
        real_cur_shift = 0
    elseif char == ruler_mode then
        parse_mode = -1
        reaper.gmem_write(1, parse_mode)
        real_cur_shift = 0
    elseif char == toggle_offset then
        if real_cur_shift == 0 then
            real_cur_shift = CONFIG.cur_shift
            offset = 1
        else
            real_cur_shift = 0
            offset = 0
        end
        reaper.SetExtState("GoToTimecode_AZ", "o", offset, false)
    end
end

function getInput()
    if textbox_t.text then
        local inputSeconds = current_time.h * 3600 + current_time.m * 60 + current_time.s
        local posInfo = getEditCurInfo(0)
        
        if minusMode then
            return posInfo.absPosition - inputSeconds - posInfo.projOffset
        elseif plusMode then
            return posInfo.absPosition + inputSeconds - posInfo.projOffset
        else
            return inputSeconds - posInfo.projOffset
        end
    end
    return reaper.GetCursorPositionEx(0)
end

function runTimecodeInputBox() 
    char = gfx.getchar()
    
    -- Проверяем курсор
    local current_cursor_pos = reaper.GetCursorPositionEx(0)
    if math.abs(current_cursor_pos - last_cursor_pos) > 0.0001 and not user_has_input then
        updateTimeFromCursor()
    end
    
    TextBox(char)
    inputInSeconds = getInput()
    
    gfx.set(table.unpack(GUI.colors.background))
    gfx.rect(0, 0, gfx.w, gfx.h, true)
    drawWindowBorder()
    
    if not textbox_t.text or textbox_t.text == "" then
        updateTimeFromCursor(true)
    end
    
    local timeStr = textbox_t.text or "00:00:00"
    calculateFieldPositions(timeStr)
    
    drawTimeInputPreview(textbox_t.text)
    drawParseMode(parse_mode)
    drawModeSymbol(minusMode, plusMode)
     
    gfx.update()
    
    -- === Клик мышкой (отлавливаем момент нажатия) ===
    local mouse_cap = gfx.mouse_cap
    if (mouse_cap & 1 == 1) and (last_mouse_cap & 1 == 0) then
        local mx, my = gfx.mouse_x, gfx.mouse_y
        local field_y = GUI.window.padding * 1.5
        local field_h = GUI.font.size
        
        for i = 1, 3 do
            local field = field_positions[i]
            if field then
                local field_x = field.x
                if mx >= field_x and mx <= field_x + field.width
                and my >= field_y and my <= field_y + field_h then
                    if selected_field == i then
                        selected_field = nil -- повторный клик снимает выделение
                    else
                        selected_field = i
                    end
                    input_buffer = ""
                    break
                end
            end
        end
    end
    last_mouse_cap = mouse_cap  -- запоминаем состояние
    
    -- === Закрытие окна ===
    if char == -1 or char == 27 or char == 13 then
        saveWindowPosition()
        gfx.quit()
        if char == 13 then
            reaper.atexit(function() onSuccessfulInput(inputInSeconds) end)
        end
        return
    end
    
    reaper.defer(runTimecodeInputBox)
end

-- Инициализация и запуск
offset = tonumber(reaper.GetExtState("GoToTimecode_AZ", "o")) or 0
real_cur_shift = offset == 1 and CONFIG.cur_shift or 0
reaper.gmem_attach('GoToTimecode_AZ')
reaper.gmem_write(1, CONFIG.init_format)

initWindow()
runTimecodeInputBox()