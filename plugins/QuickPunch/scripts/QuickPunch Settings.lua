-- QuickPunch settings companion (ReaImGui)
-- The C++ plugin reads these ExtState values before recording/finalizing.

local SECTION = "QuickPunch"
local unlimited = reaper.GetExtState(SECTION, "unlimited_from_play") ~= "0"
local seconds = tonumber(reaper.GetExtState(SECTION, "seconds")) or 10.0
local keep_original = reaper.GetExtState(SECTION, "keep_original") ~= "0"

if not reaper.ImGui_CreateContext then
  reaper.MB("ReaImGui is required for QuickPunch Settings.", "QuickPunch", 0)
  return
end

local ctx = reaper.ImGui_CreateContext("QuickPunch Settings")
local should_close = false

local function save_settings()
  seconds = tonumber(seconds) or 10.0
  if seconds ~= seconds then seconds = 10.0 end -- NaN guard
  seconds = math.max(0.1, math.min(300.0, seconds))
  reaper.SetExtState(SECTION, "seconds", string.format("%.2f", seconds), true)
  reaper.SetExtState(SECTION, "unlimited_from_play", unlimited and "1" or "0", true)
  reaper.SetExtState(SECTION, "keep_original", keep_original and "1" or "0", true)
end

local function loop()
  if should_close then return end

  reaper.ImGui_SetNextWindowSize(ctx, 480, 350, reaper.ImGui_Cond_FirstUseEver())
  local flags = reaper.ImGui_WindowFlags_NoCollapse()
  local visible, window_open = reaper.ImGui_Begin(ctx, "QuickPunch Settings", true, flags)

  if visible then
    reaper.ImGui_Text(ctx, "Pre-record")
    if reaper.ImGui_RadioButton(ctx, "Unlimited from Play start", unlimited) then
      unlimited = true
    end
    if reaper.ImGui_RadioButton(ctx, "Maximum length", not unlimited) then
      unlimited = false
    end
    reaper.ImGui_SameLine(ctx)
    local changed, value = reaper.ImGui_InputDouble(ctx, "##seconds", seconds, 0.5, 5.0, "%.1f s")
    if changed then
      seconds = tonumber(value) or seconds
      unlimited = false
    end

    reaper.ImGui_Separator(ctx)
    reaper.ImGui_Text(ctx, "Storage")
    if reaper.ImGui_RadioButton(ctx, "Full Undo (default)", keep_original) then
      keep_original = true
    end
    reaper.ImGui_Text(ctx, "Keep original + QuickPunch file. All undo steps work.")

    reaper.ImGui_Spacing(ctx)
    if reaper.ImGui_RadioButton(ctx, "Save disk space", not keep_original) then
      keep_original = false
    end
    reaper.ImGui_Text(ctx, "Keep only the QuickPunch -pre file.")
    if not keep_original then
      reaper.ImGui_Text(ctx, "Warning: returning to 'Recorded media' will be impossible.")
    end

    reaper.ImGui_Separator(ctx)
    if reaper.ImGui_Button(ctx, "Save", 90, 0) then
      save_settings()
      should_close = true
    end
    reaper.ImGui_SameLine(ctx)
    if reaper.ImGui_Button(ctx, "Cancel", 90, 0) then
      should_close = true
    end

    reaper.ImGui_End(ctx)
  end

  if not window_open then should_close = true end
  if not should_close then reaper.defer(loop) end
end

loop()
