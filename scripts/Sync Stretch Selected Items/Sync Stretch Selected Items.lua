sel_items = reaper.CountSelectedMediaItems(0)
if sel_items > 0 then 
    reaper.Undo_BeginBlock()

    -- Сохраняем ID всех выделенных айтемов
    item_id = {}
    for i = 1, sel_items do 
        item_id[i] = reaper.GetSelectedMediaItem(0, i-1) 
    end   

    -- Находим начальную и конечную позиции всех выделенных айтемов
    s_start = math.huge
    s_end = -math.huge

    for i = 1, sel_items do
        local item = item_id[i]
        local pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
        local len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
        s_start = math.min(s_start, pos)
        s_end = math.max(s_end, pos + len)
    end

    -- Получаем позицию курсора мыши
    mouse = reaper.BR_PositionAtMouseCursor(false)

    if mouse ~= -1 and mouse ~= s_start then 
        if mouse > s_start then 
            -- Растяжение вправо (фиксируем левую границу)
            K = (s_end - s_start) / (mouse - s_start)
            for i = sel_items, 1, -1 do 
                local item = item_id[i]
                local take = reaper.GetActiveTake(item)
                local pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION") - s_start
                local len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
                
                reaper.SetMediaItemInfo_Value(item, "D_POSITION", s_start + pos / K)
                reaper.SetMediaItemInfo_Value(item, "D_LENGTH", len / K)
                
                if take then
                    local playrate = reaper.GetMediaItemTakeInfo_Value(take, "D_PLAYRATE")
                    reaper.SetMediaItemTakeInfo_Value(take, "D_PLAYRATE", playrate * K)
                end
            end

        elseif mouse < s_start then
            -- Растяжение влево (фиксируем правую границу)
            local total_original_length = s_end - s_start
            local total_new_length = s_end - mouse
            local K = total_original_length / total_new_length

            for i = 1, sel_items do
                local item = item_id[i]
                local take = reaper.GetActiveTake(item)

                local pos = reaper.GetMediaItemInfo_Value(item, "D_POSITION")
                local len = reaper.GetMediaItemInfo_Value(item, "D_LENGTH")
                local item_end = pos + len

                -- Смещение относительно общей правой границы
                local rel_offset = s_end - item_end
                local new_len = len / K
                local new_pos = s_end - (rel_offset / K) - new_len

                reaper.SetMediaItemInfo_Value(item, "D_POSITION", new_pos)
                reaper.SetMediaItemInfo_Value(item, "D_LENGTH", new_len)

                if take then
                    local playrate = reaper.GetMediaItemTakeInfo_Value(take, "D_PLAYRATE")
                    reaper.SetMediaItemTakeInfo_Value(take, "D_PLAYRATE", playrate * K)
                end
            end
        end
    end

    reaper.Undo_EndBlock("Stretch selected items from mouse cursor (bidirectional full logic)", 2)
end
