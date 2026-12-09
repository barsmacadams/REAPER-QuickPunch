-- @description SubActors Manager
-- @version 1.0
-- @author Antigravity
-- @about Standalone script to map Roles to Actors, Tracks, and Colors using Drag and Drop.

if not reaper.ImGui_GetVersion then
    reaper.ShowMessageBox("Please install ReaImGui extension from ReaPack", "Error", 0)
    return
end

local ctx = reaper.ImGui_CreateContext('SubActors Manager')
local font = reaper.ImGui_CreateFont('sans-serif', 15)
reaper.ImGui_Attach(ctx, font)

-- ====================
-- State Data
-- ====================
local mapping = {} -- [RoleName] = "ActorID"
local actors = {}  -- [ActorID] = { name = "Actor 1", color = 0xRRGGBB, track_guid = "" }
local unique_roles_in_project = {} -- Set of all roles found in text items
local next_actor_id = 1

-- UI State
local need_rescan = true
local new_actor_name = ""

-- ====================
-- Utility
-- ====================
local function GetProjectTracks()
    local tracks = {}
    local num_tracks = reaper.CountTracks(0)
    for i = 0, num_tracks - 1 do
        local tr = reaper.GetTrack(0, i)
        local _, name = reaper.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
        local guid = reaper.GetTrackGUID(tr)
        table.insert(tracks, { name = name, guid = guid, track = tr })
    end
    return tracks
end

local function AutoMatchTrackAndColor(actor)
    if actor.track_guid ~= "" and actor.color ~= 0xFFFFFFFF then return end
    
    local tracks = GetProjectTracks()
    local actor_name_lower = actor.name:lower()
    
    for _, t in ipairs(tracks) do
        if t.name:lower() == actor_name_lower then
            if actor.track_guid == "" then
                actor.track_guid = t.guid
            end
            
            if actor.color == 0xFFFFFFFF then
                local tr_color = reaper.GetTrackColor(t.track)
                if tr_color and tr_color ~= 0 then
                    local r, g, b = reaper.ColorFromNative(tr_color)
                    actor.color = reaper.ImGui_ColorConvertDouble4ToU32(r/255, g/255, b/255, 1.0)
                end
            end
            break
        end
    end
end

-- ====================
-- State Management (actors.txt & ExtState)
-- ====================
local function GetProjectActorsFile()
    local _, projectFilePath = reaper.EnumProjects(-1, "")
    if not projectFilePath or projectFilePath == "" then return nil end
    local dir = projectFilePath:match("(.*)[/\\]")
    if dir then return dir .. "/actors.txt" end
    return nil
end

local function SaveState()
    -- 1. Save mapping to actors.txt
    local file_path = GetProjectActorsFile()
    if file_path then
        local file = io.open(file_path, "w")
        if file then
            local sorted_actors = {}
            for id, actor in pairs(actors) do
                table.insert(sorted_actors, {name = actor.name, id = id, order = actor.order or 9999})
            end
            table.sort(sorted_actors, function(a, b) return a.order < b.order end)
            
            local reverse_mapping = {}
            for role, a_id in pairs(mapping) do
                reverse_mapping[a_id] = reverse_mapping[a_id] or {}
                table.insert(reverse_mapping[a_id], role)
            end
            
            for _, act in ipairs(sorted_actors) do
                local roles = reverse_mapping[act.id] or {}
                table.sort(roles)
                if #roles > 0 then
                    file:write(act.name .. ": " .. table.concat(roles, ", ") .. "\n")
                end
            end
            file:close()
        end
    end

    -- 2. Save settings (colors/tracks) to ExtState
    local settings = {
        actors = actors,
        next_actor_id = next_actor_id
    }
    
    local function serialize(t)
        local str = "{"
        for k, v in pairs(t) do
            local key = type(k) == "string" and string.format("%q", k) or k
            local val = type(v) == "table" and serialize(v) or (type(v) == "string" and string.format("%q", v) or tostring(v))
            str = str .. "[" .. key .. "]=" .. val .. ","
        end
        return str .. "}"
    end
    
    reaper.SetProjExtState(0, "SubMaster", "ActorSettings", serialize(settings))
end

local function sanitize_actor_role_token(role)
    if not role then return "" end
    return role:match("^%s*(.-)%s*$")
end

local function LoadState()
    actors = {}
    mapping = {}
    next_actor_id = 1
    
    -- 1. Load settings from ExtState
    local ok, str = reaper.GetProjExtState(0, "SubMaster", "ActorSettings")
    if ok == 1 and str and str ~= "" then
        local func = load("return " .. str)
        if func then
            local state = func()
            if type(state) == "table" then
                actors = state.actors or {}
                next_actor_id = state.next_actor_id or 1
            end
        end
    end
    
    -- 2. Load mapping from actors.txt
    local file_path = GetProjectActorsFile()
    if file_path then
        local file = io.open(file_path, "r")
        if file then
            local file_order = 1
            for line in file:lines() do
                if line:match("%S") then
                    local actor_name, roles_str = line:match("^(.-):%s*(.+)$")
                    if actor_name and roles_str then
                        -- Find or create actor ID by name
                        local a_id = nil
                        for id, a in pairs(actors) do
                            if a.name == actor_name then a_id = id; break end
                        end
                        if not a_id then
                            a_id = "actor_" .. next_actor_id
                            next_actor_id = next_actor_id + 1
                            actors[a_id] = { name = actor_name, color = 0xFFFFFFFF, track_guid = "" }
                        end
                        
                        actors[a_id].order = file_order
                        file_order = file_order + 1
                        
                        for role in roles_str:gmatch("[^,]+") do
                            role = sanitize_actor_role_token(role)
                            if role ~= "" then
                                mapping[role] = a_id
                                unique_roles_in_project[role] = true
                            end
                        end
                    end
                end
            end
            file:close()
            
            for id, a in pairs(actors) do
                if not a.order then
                    a.order = file_order
                    file_order = file_order + 1
                end
            end
        end
    end
    
    for _, a in pairs(actors) do
        -- Convert old format (or nil) to new ImU32 color format
        if a.color and a.color <= 0xFFFFFF then
            local r = (a.color >> 16) & 0xFF
            local g = (a.color >> 8) & 0xFF
            local b = a.color & 0xFF
            a.color = reaper.ImGui_ColorConvertDouble4ToU32(r/255, g/255, b/255, 1.0)
        elseif not a.color then
            a.color = 0xFFFFFFFF
        end

        if a.track_guid ~= "" then
            local tr = reaper.GetTrackByGUID(0, a.track_guid)
            if tr then
                local tr_color = reaper.GetTrackColor(tr)
                if tr_color and tr_color ~= 0 then
                    local r, g, b = reaper.ColorFromNative(tr_color)
                    a.color = reaper.ImGui_ColorConvertDouble4ToU32(r/255, g/255, b/255, 1.0)
                end
            end
        end
        AutoMatchTrackAndColor(a)
    end
end

local ui_scan_mode = 0 -- 0 = Items, 1 = Regions

-- ====================
-- Parsing Project
-- ====================
local function parse_all_roles_from_text(text)
    text = text or ""
    if text == "" then return {} end

    local normalized = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    normalized = normalized:gsub("^%s+", "")

    local first_bracket_start, first_bracket_end = normalized:find("%b[]")
    if not first_bracket_start then return {} end

    local prefix = normalized:sub(1, first_bracket_start - 1)
    if prefix:find("%S") then return {} end

    local results = {}
    local search_pos = first_bracket_start

    while search_pos do
        local open_pos, close_pos = normalized:find("%b[]", search_pos)
        if not open_pos then break end

        local role = normalized:sub(open_pos + 1, close_pos - 1)
        role = role:gsub("^%s*(.-)%s*$", "%1")

        if role ~= "" then
            -- Handle Combined Roles like [Actor1;Actor2]
            if role:find("[;/%+&\\]") then
                for single_role in role:gmatch("[^;/%+&\\]+") do
                    single_role = single_role:gsub("^%s*(.-)%s*$", "%1")
                    if single_role ~= "" then table.insert(results, single_role) end
                end
            else
                table.insert(results, role)
            end
        end
        
        local body_start = close_pos + 1
        local next_open = normalized:find("%b[]", body_start)
        if next_open then
            search_pos = next_open
        else
            break
        end
    end
    return results
end

local function ScanRoles()
    unique_roles_in_project = {}
    
    if ui_scan_mode == 0 then
        -- Selected Items
        local cnt = reaper.CountSelectedMediaItems(0)
        for i = 0, cnt - 1 do
            local item = reaper.GetSelectedMediaItem(0, i)
            if item and reaper.ValidatePtr(item, "MediaItem*") then
                local _, note = reaper.GetSetMediaItemInfo_String(item, "P_NOTES", "", false)
                local roles = parse_all_roles_from_text(note or "")
                for _, r in ipairs(roles) do unique_roles_in_project[r] = true end
            end
        end
    else
        -- Regions
        local _, num_markers, num_regions = reaper.CountProjectMarkers(0)
        for i = 0, num_markers + num_regions - 1 do
            local retval, isrgn, pos, rgnend, name, markrgnindexnumber = reaper.EnumProjectMarkers(i)
            if isrgn and name and name ~= "" then
                local roles = parse_all_roles_from_text(name)
                for _, r in ipairs(roles) do unique_roles_in_project[r] = true end
            end
        end
    end
end

local function GetProjectTracks()
    local t = {}
    local cnt = reaper.CountTracks(0)
    for i = 0, cnt-1 do
        local track = reaper.GetTrack(0, i)
        local ok, name = reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "", false)
        local guid = reaper.GetTrackGUID(track)
        t[#t+1] = { name = name, guid = guid, track = track }
    end
    return t
end

-- ====================
-- Apply To Project
-- ====================
local function ApplyToProject()
    reaper.Undo_BeginBlock()
    local tracks = GetProjectTracks()
    local track_by_guid = {}
    for _, t in ipairs(tracks) do track_by_guid[t.guid] = t.track end
    
    local num_items = reaper.CountMediaItems(0)
    -- Iterate backwards since we might move items to different tracks
    for i = num_items - 1, 0, -1 do
        local item = reaper.GetMediaItem(0, i)
        local take = reaper.GetActiveTake(item)
        if take then
            local text = ""
            local ok, notes = reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", "", false)
            if ok and notes and notes ~= "" then text = notes end
            if text == "" then
                local ok2, item_notes = reaper.GetSetMediaItemInfo_String(item, "P_NOTES", "", false)
                if ok2 and item_notes and item_notes ~= "" then text = item_notes end
            end
            
            if text ~= "" then
                local role_match = string.match(text, "^%s*%[([^%]]+)%]")
                if role_match then
                    local matched_actor = nil
                    for r in string.gmatch(role_match, "([^,]+)") do
                        r = r:match("^%s*(.-)%s*$")
                        if mapping[r] then
                            matched_actor = actors[mapping[r]]
                            break
                        end
                    end
                    
                    if matched_actor then
                        -- Change Color
                        local r_f, g_f, b_f, a_f = reaper.ImGui_ColorConvertU32ToDouble4(matched_actor.color)
                        local r = math.floor(r_f * 255 + 0.5)
                        local g = math.floor(g_f * 255 + 0.5)
                        local b = math.floor(b_f * 255 + 0.5)
                        local color_native = reaper.ColorToNative(r, g, b) | 0x1000000
                        reaper.SetMediaItemInfo_Value(item, "I_CUSTOMCOLOR", color_native)
                        
                        -- Move to track if set
                        if matched_actor.track_guid and matched_actor.track_guid ~= "" then
                            local target_track = track_by_guid[matched_actor.track_guid]
                            if target_track then
                                reaper.MoveMediaItemToTrack(item, target_track)
                            end
                        end
                    end
                end
            end
        end
    end
    reaper.Undo_EndBlock("SubActors Apply Mapping", -1)
    reaper.UpdateArrange()
end

-- ====================
-- Flow Layout Helper
-- ====================
local function DrawRoleFlowList(ctx, id_prefix, roles_list, is_unassigned)
    local avail_w = reaper.ImGui_GetContentRegionAvail(ctx)
    local current_x = 0
    local spacing_x = 8
    
    -- Style for Role Blocks
    reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_FrameRounding(), 4)
    if is_unassigned then
        reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), 0x444444FF)
        reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonHovered(), 0x555555FF)
        reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonActive(), 0x666666FF)
    else
        reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), 0x2A6B3DFF)
        reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonHovered(), 0x36854CFF)
        reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonActive(), 0x44A360FF)
    end

    for i, r in ipairs(roles_list) do
        local text_w, text_h = reaper.ImGui_CalcTextSize(ctx, r)
        local btn_w = text_w + 16 -- button padding

        if current_x + btn_w > avail_w and current_x > 0 then
            current_x = 0
            -- ImGui handles the wrap if we DON'T call SameLine
        else
            if i > 1 then
                reaper.ImGui_SameLine(ctx, 0, spacing_x)
            end
        end
        
        reaper.ImGui_Button(ctx, r .. "##" .. id_prefix .. "_" .. i)
        
        -- Drag and Drop Source
        if reaper.ImGui_BeginDragDropSource(ctx) then
            reaper.ImGui_SetDragDropPayload(ctx, "ROLE_PAYLOAD", r)
            reaper.ImGui_Text(ctx, "Moving: " .. r)
            reaper.ImGui_EndDragDropSource(ctx)
        end
        
        current_x = current_x + btn_w + spacing_x
    end
    
    reaper.ImGui_PopStyleColor(ctx, 3)
    reaper.ImGui_PopStyleVar(ctx, 1)
end

-- ====================
-- Main Loop
-- ====================
local function loop()
    reaper.ImGui_PushFont(ctx, font, 15)
    
    local window_flags = reaper.ImGui_WindowFlags_None()
    local visible, open = reaper.ImGui_Begin(ctx, 'SubActors Manager', true, window_flags)
    
    if visible then
        -- Header UI: Scan Controls
        if reaper.ImGui_Button(ctx, "СКАНИРОВАТЬ", 150) then
            ScanRoles()
        end
        reaper.ImGui_SameLine(ctx)
        
        local changed_items
        changed_items, ui_scan_mode = reaper.ImGui_RadioButtonEx(ctx, "По выделенным айтемам", ui_scan_mode, 0)
        reaper.ImGui_SameLine(ctx)
        local changed_regions
        changed_regions, ui_scan_mode = reaper.ImGui_RadioButtonEx(ctx, "По регионам", ui_scan_mode, 1)
        
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Dummy(ctx, 0, 5)

        local avail_w, avail_h = reaper.ImGui_GetContentRegionAvail(ctx)
        
        -- Two column layout
        if reaper.ImGui_BeginTable(ctx, "layout_table", 2, reaper.ImGui_TableFlags_BordersInnerV() | reaper.ImGui_TableFlags_Resizable()) then
            reaper.ImGui_TableSetupColumn(ctx, "Unassigned Roles", reaper.ImGui_TableColumnFlags_WidthStretch(), 0.4)
            reaper.ImGui_TableSetupColumn(ctx, "Actors", reaper.ImGui_TableColumnFlags_WidthStretch(), 0.6)
            reaper.ImGui_TableHeadersRow(ctx)
            
            reaper.ImGui_TableNextRow(ctx)
            
            -- ====================
            -- Left Column: Roles
            -- ====================
            reaper.ImGui_TableNextColumn(ctx)
            if reaper.ImGui_BeginChild(ctx, "RolesPanel", 0, 0, reaper.ImGui_WindowFlags_None()) then
                -- Drop target for unassigning
                if reaper.ImGui_BeginDragDropTarget(ctx) then
                    local rv, payload = reaper.ImGui_AcceptDragDropPayload(ctx, "ROLE_PAYLOAD")
                    if rv then
                        mapping[payload] = nil
                        SaveState()
                    end
                    reaper.ImGui_EndDragDropTarget(ctx)
                end
                
                local unassigned = {}
                for r, _ in pairs(unique_roles_in_project) do
                    if not mapping[r] then unassigned[#unassigned+1] = r end
                end
                table.sort(unassigned)
                
                DrawRoleFlowList(ctx, "unassigned", unassigned, true)
                reaper.ImGui_EndChild(ctx)
            end
            
            -- ====================
            -- Right Column: Actors
            -- ====================
            reaper.ImGui_TableNextColumn(ctx)
            if reaper.ImGui_BeginChild(ctx, "ActorsPanel", 0, -40, reaper.ImGui_WindowFlags_None()) then
                -- Add Actor UI
                reaper.ImGui_PushItemWidth(ctx, -60)
                local changed, new_val = reaper.ImGui_InputText(ctx, "##new_actor", new_actor_name)
                if changed then new_actor_name = new_val end
                reaper.ImGui_PopItemWidth(ctx)
                   if reaper.ImGui_Button(ctx, "Add") and new_actor_name ~= "" then
                    local id = "actor_" .. next_actor_id
                    next_actor_id = next_actor_id + 1
                    local max_order = 0
                    for _, a in pairs(actors) do if (a.order or 0) > max_order then max_order = a.order end end
                    actors[id] = { name = new_actor_name, color = 0xFFFFFFFF, track_guid = "", order = max_order + 1 }
                    AutoMatchTrackAndColor(actors[id])
                    new_actor_name = ""
                    SaveState()
                end
                reaper.ImGui_Separator(ctx)
                
                -- List Actors
                local to_delete = nil
                local sorted_actor_ids = {}
                for id, actor in pairs(actors) do table.insert(sorted_actor_ids, {id=id, order=actor.order or 9999}) end
                table.sort(sorted_actor_ids, function(a, b) return a.order < b.order end)
                
                if reaper.ImGui_BeginTable(ctx, "ActorsTable", 2, reaper.ImGui_TableFlags_Resizable() | reaper.ImGui_TableFlags_BordersInnerH() | reaper.ImGui_TableFlags_SizingStretchProp()) then
                    reaper.ImGui_TableSetupColumn(ctx, "ActorInfo", reaper.ImGui_TableColumnFlags_WidthFixed(), 160)
                    reaper.ImGui_TableSetupColumn(ctx, "RolesList", reaper.ImGui_TableColumnFlags_WidthStretch())
                    
                    for _, sorted_act in ipairs(sorted_actor_ids) do
                        local id = sorted_act.id
                        local actor = actors[id]
                        reaper.ImGui_PushID(ctx, id)
                        reaper.ImGui_TableNextRow(ctx)
                        
                        -- Column 1: Actor Info
                        reaper.ImGui_TableNextColumn(ctx)
                        reaper.ImGui_AlignTextToFramePadding(ctx)
                        reaper.ImGui_Text(ctx, actor.name)
                        
                        -- Track Selector
                        local tracks = GetProjectTracks()
                        local current_track_name = "[No Track]"
                        for _, t in ipairs(tracks) do
                            if t.guid == actor.track_guid then current_track_name = t.name; break end
                        end
                        reaper.ImGui_PushItemWidth(ctx, -1)
                        if reaper.ImGui_BeginCombo(ctx, "##track_"..id, current_track_name) then
                            if reaper.ImGui_Selectable(ctx, "[No Track]", actor.track_guid == "") then
                                actor.track_guid = ""
                                SaveState()
                            end
                            for _, t in ipairs(tracks) do
                                if reaper.ImGui_Selectable(ctx, t.name, actor.track_guid == t.guid) then
                                    actor.track_guid = t.guid
                                    SaveState()
                                end
                            end
                            reaper.ImGui_EndCombo(ctx)
                        end
                        reaper.ImGui_PopItemWidth(ctx)
                        
                        -- Color Picker and Sync Button
                        local color_rgba = actor.color
                        local color_changed, new_color_rgba = reaper.ImGui_ColorEdit4(ctx, "##color_"..id, color_rgba, reaper.ImGui_ColorEditFlags_NoInputs() | reaper.ImGui_ColorEditFlags_NoAlpha() | reaper.ImGui_ColorEditFlags_NoLabel())
                        if color_changed then
                            actor.color = new_color_rgba
                            SaveState()
                        end
                        reaper.ImGui_SameLine(ctx)
                        if reaper.ImGui_Button(ctx, "↺##sync_"..id) then
                            if actor.track_guid ~= "" then
                                local tr = reaper.GetTrackByGUID(0, actor.track_guid)
                                if tr then
                                    local tr_color = reaper.GetTrackColor(tr)
                                    if tr_color and tr_color ~= 0 then
                                        local r, g, b = reaper.ColorFromNative(tr_color)
                                        actor.color = reaper.ImGui_ColorConvertDouble4ToU32(r/255, g/255, b/255, 1.0)
                                        SaveState()
                                    end
                                end
                            end
                        end
                        reaper.ImGui_SameLine(ctx)
                        if reaper.ImGui_Button(ctx, "X##del_"..id, 30) then
                            to_delete = id
                        end
                        reaper.ImGui_Dummy(ctx, 0, 5) -- padding at bottom of cell
                        
                        -- Column 2: Roles Bucket
                        reaper.ImGui_TableNextColumn(ctx)
                        local assigned = {}
                        for r, a_id in pairs(mapping) do
                            if a_id == id then assigned[#assigned+1] = r end
                        end
                        table.sort(assigned)
                        
                        reaper.ImGui_BeginGroup(ctx)
                        if #assigned == 0 then
                            local avail_w = reaper.ImGui_GetContentRegionAvail(ctx)
                            reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), 0x33333322)
                            reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonHovered(), 0x33333322)
                            reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonActive(), 0x33333322)
                            reaper.ImGui_Button(ctx, "Drop roles here##empty_"..id, avail_w, 24)
                            reaper.ImGui_PopStyleColor(ctx, 3)
                        else
                            DrawRoleFlowList(ctx, "actor_"..id, assigned, false)
                        end
                        reaper.ImGui_EndGroup(ctx)
                        
                        -- Accept Drop
                        if reaper.ImGui_BeginDragDropTarget(ctx) then
                            local rv, payload = reaper.ImGui_AcceptDragDropPayload(ctx, "ROLE_PAYLOAD")
                            if rv then
                                mapping[payload] = id
                                SaveState()
                            end
                            reaper.ImGui_EndDragDropTarget(ctx)
                        end
                        
                        reaper.ImGui_PopID(ctx)
                    end
                    reaper.ImGui_EndTable(ctx)
                end
                
                if to_delete then
                    actors[to_delete] = nil
                    for r, a_id in pairs(mapping) do
                        if a_id == to_delete then mapping[r] = nil end
                    end
                    SaveState()
                end
                
                reaper.ImGui_EndChild(ctx)
                
                -- Apply Button
                if reaper.ImGui_Button(ctx, "Apply to Project", -1) then
                    ApplyToProject()
                end
            end
            
            reaper.ImGui_EndTable(ctx)
        end
        
        reaper.ImGui_End(ctx)
    end
    
    reaper.ImGui_PopFont(ctx)
    
    if open then
        reaper.defer(loop)
    else
        SaveState()
    end
end

LoadState()
reaper.defer(loop)
