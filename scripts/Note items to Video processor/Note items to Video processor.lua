for key in pairs(reaper) do _G[key] = reaper[key] end

local REMOVE_SQUARE_BRACKETS = true
local uniqueGroupCounter = 0
local currentYOffset = 1
local yOffsetStep = 0.11

function isOverlapping(pos1, len1, pos2, len2)
    return pos1 < pos2 + len2 and pos2 < pos1 + len1
end

function removeSquareBrackets(text)
    return text:gsub("%b[]", ""):gsub("^%s+", ""):gsub("%s+$", "")
end

function wrapText(text, maxWidth)
    local lines = {}
    local line = ""
    for word in text:gmatch("%S+") do
        if #line + #word + 1 > maxWidth then
            table.insert(lines, line)
            line = word
        else
            if #line > 0 then
                line = line .. " " .. word
            else
                line = word
            end
        end
    end
    if #line > 0 then table.insert(lines, line) end
    return table.concat(lines, "\n"), #lines
end

function addChildTrack(parentTrack)
    local parentTrackIdx = reaper.GetMediaTrackInfo_Value(parentTrack, "IP_TRACKNUMBER") - 1
    local depth = reaper.GetMediaTrackInfo_Value(parentTrack, "I_FOLDERDEPTH")
    local lastChildIdx = parentTrackIdx

    for i = parentTrackIdx + 1, reaper.CountTracks(0) - 1 do
        local track = reaper.GetTrack(0, i)
        local trackDepth = reaper.GetMediaTrackInfo_Value(track, "I_FOLDERDEPTH")
        if trackDepth > 0 then
            break
        elseif trackDepth < 0 then
            lastChildIdx = i
        end
    end

    reaper.InsertTrackAtIndex(lastChildIdx + 1, true)
    local newTrack = reaper.GetTrack(0, lastChildIdx + 1)
    reaper.GetSetMediaTrackInfo_String(newTrack, 'P_NAME', 'Subtitles Track', true)
    reaper.SetMediaTrackInfo_Value(newTrack, "B_SHOWINMIX", 0)
    local parentFolderDepth = reaper.GetMediaTrackInfo_Value(parentTrack, "I_FOLDERDEPTH")
    if parentFolderDepth < 1 then
        reaper.SetMediaTrackInfo_Value(parentTrack, "I_FOLDERDEPTH", 1)
    end
    reaper.SetMediaTrackInfo_Value(newTrack, "I_FOLDERDEPTH", -1)

    return newTrack
end

function generateUniqueGroupID()
    uniqueGroupCounter = uniqueGroupCounter + 1
    return os.time() + uniqueGroupCounter
end

function main()
    if CountSelectedMediaItems(0) == 0 then
        reaper.ShowMessageBox("Нет выбранных айтемов.", "Ошибка", 0)
        return
    end

    reaper.Undo_BeginBlock()

    PreventUIRefresh(1)

    local firstItem = GetSelectedMediaItem(0, 0)
    local parentTrack = GetMediaItemTrack(firstItem)
    local parentTrackIdx = reaper.GetMediaTrackInfo_Value(parentTrack, "IP_TRACKNUMBER") - 1
    local subfolderTrack = nil

    for i = parentTrackIdx + 1, reaper.CountTracks(0) - 1 do
        local track = reaper.GetTrack(0, i)
        local trackDepth = reaper.GetMediaTrackInfo_Value(track, "I_FOLDERDEPTH")
        if trackDepth > 0 then
            break
        end
        local retval, trackName = reaper.GetSetMediaTrackInfo_String(track, 'P_NAME', '', false)
        if retval and trackName == 'Subtitles Track' then
            subfolderTrack = track
            break
        end
    end

    if not subfolderTrack then
        subfolderTrack = addChildTrack(parentTrack)
    end

    local existingItems = {}

    local maxYOffset = 1
    local minYOffset = 0

    for i = 1, CountSelectedMediaItems(0) do
        local item = GetSelectedMediaItem(0, i - 1)
        if not item then goto skip end

        local itpos = GetMediaItemInfo_Value(item, 'D_POSITION')
        local itlen = GetMediaItemInfo_Value(item, 'D_LENGTH')
        local retval, outstr = GetSetMediaItemInfo_String(item, 'P_NOTES', '', false)
        if retval == false or outstr == '' then goto skip end

        if REMOVE_SQUARE_BRACKETS then
            outstr = removeSquareBrackets(outstr)
        end

        local wrappedText, lineCount = wrapText(outstr, 80)

        currentYOffset = maxYOffset

        for _, existingItem in ipairs(existingItems) do
            local existingPos = existingItem.pos
            local existingLen = existingItem.len
            local existingYOffset = existingItem.yOffset
            local previousLineCount = existingItem.lineCount -- Строки предыдущего айтема

            local step = yOffsetStep * previousLineCount -- Шаг отступа зависит от строк предыдущего айтема

            if isOverlapping(itpos, itlen, existingPos, existingLen) then
                currentYOffset = existingYOffset - step

                if currentYOffset < minYOffset then
                    currentYOffset = maxYOffset
                    break
                end
            end
        end

        local itemCount = reaper.CountTrackMediaItems(subfolderTrack)
        for j = 0, itemCount - 1 do
            local existingItem = reaper.GetTrackMediaItem(subfolderTrack, j)
            local existingPos = GetMediaItemInfo_Value(existingItem, 'D_POSITION')
            local existingLen = GetMediaItemInfo_Value(existingItem, 'D_LENGTH')
            if math.abs(existingPos - itpos) < 0.001 and math.abs(existingLen - itlen) < 0.001 then
                reaper.DeleteTrackMediaItem(subfolderTrack, existingItem)
                break
            end
        end

        local VP_item = AddMediaItemToTrack(subfolderTrack)
        SetMediaItemInfo_Value(VP_item, 'D_POSITION', itpos)
        SetMediaItemInfo_Value(VP_item, 'D_LENGTH', itlen)
        local tk = AddTakeToMediaItem(VP_item)
        local fxid = TakeFX_AddByName(tk, 'Video processor', -1)
        reaper.TakeFX_Show(tk, fxid, 2)
        TakeFX_SetNamedConfigParm(tk, fxid, 'VIDEO_CODE',
[[
// Text overlay
#text="]]
 .. wrappedText .. [["; 
font="Arial";

//@param1:size 'text height' 0.05 0.01 0.2 0.1 0.001
//@param2:ypos 'y position' 1 0 1 0.5 0.01
//@param3:xpos 'x position' 0 0 1 0.5 0.01
//@param4:border 'border' 0 0 1 0.5 0.01
//@param5:fgc 'text bright' 1.0 0 1 0.5 0.01
//@param6:fga 'text alpha' 1.0 0 1 0.5 0.01
//@param7:bgc 'bg bright' 0 0 1 0.5 0.01
//@param8:bga 'bg alpha' 0.5 0 1 0.5 0.01
//@param10:ignoreinput 'ignore input' 0 0 1 0.5 1

input = ignoreinput ? -2:0;
project_wh_valid===0 ? input_info(input,project_w,project_h);
gfx_a2=0;
gfx_blit(input,1);
gfx_setfont(size*project_h,font);
strcmp(#text,"")==0 ? input_get_name(-1,#text);
gfx_str_measure(#text,txtw,txth);
yt = (project_h- txth*(1+border*2))*ypos;
gfx_set(bgc,bgc,bgc,bga);
gfx_fillrect(0, yt, project_w, txth*(1+border*2));
gfx_set(fgc,fgc,fgc,fga);
gfx_str_draw(#text,xpos * (project_w-txtw),yt+txth*border);
]])
        TakeFX_SetParam(tk, fxid, 0, 0.07)
        TakeFX_SetParam(tk, fxid, 1, currentYOffset)
        TakeFX_SetParam(tk, fxid, 2, 0.5)
        TakeFX_SetParam(tk, fxid, 3, 0.05)
        TakeFX_SetParam(tk, fxid, 4, 1)
        TakeFX_SetParam(tk, fxid, 5, 1)
        TakeFX_SetParam(tk, fxid, 6, 0)
        TakeFX_SetParam(tk, fxid, 7, 0.8)
        TakeFX_SetParam(tk, fxid, 8, 0)

        table.insert(existingItems, { pos = itpos, len = itlen, yOffset = currentYOffset, lineCount = lineCount })

        local groupID = generateUniqueGroupID()
        reaper.SetMediaItemInfo_Value(item, "I_GROUPID", groupID)
        reaper.SetMediaItemInfo_Value(VP_item, "I_GROUPID", groupID)

        ::skip::
    end

    PreventUIRefresh(-1)

    reaper.Undo_EndBlock("Add text overlay to items in subfolder track", -1)
end

main()