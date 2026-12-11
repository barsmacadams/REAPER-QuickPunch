-- Toggle Auto Strip Silence (for Options menu / Action List, persists across REAPER restarts)
local ext_section = "ChatGPT"
local ext_key = "StripSilence_Toggle"
local ext_action_key = "AutoStrip_ToggleAction"
local ext_hb = "AutoStrip_WatcherHeartbeat"
local _, script_path = reaper.get_action_context()
local script_dir = script_path and script_path:match("^(.*[/\\])") or (reaper.GetResourcePath() .. "/Scripts/ChatGPT/")
local watcher_script = script_dir .. "Auto Strip Silence Watcher.lua"

local is_on = reaper.GetExtState(ext_section, ext_key) == "1"
local new_val = is_on and "0" or "1"
reaper.SetExtState(ext_section, ext_key, new_val, true)

local _, _, section_id, cmd_id = reaper.get_action_context()
if section_id and cmd_id and cmd_id ~= 0 then
    reaper.SetExtState(ext_section, ext_action_key, tostring(section_id) .. "," .. tostring(cmd_id), true)
    reaper.SetToggleCommandState(section_id, cmd_id, new_val == "1" and 1 or 0)
    reaper.RefreshToolbar2(section_id, cmd_id)
end

if new_val == "1" then
    local hb = tonumber(reaper.GetExtState(ext_section, ext_hb)) or 0
    if (reaper.time_precise() - hb) >= 1.5 then
        local w_cmd = reaper.AddRemoveReaScript(true, 0, watcher_script, true)
        if w_cmd and w_cmd ~= 0 then
            reaper.Main_OnCommand(w_cmd, 0)
        end
    end
end

reaper.defer(function() end)
