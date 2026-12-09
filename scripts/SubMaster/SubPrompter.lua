--[[
    Subtitle Prompter
]]

if not reaper.ImGui_CreateContext then
    reaper.ShowMessageBox("ReaImGui was not found. Please install it via ReaPack.", "Error", 0)
    return
end

local debug_mode = false
local TITLE     = "Subtitle Prompter"
local SETTINGS  = "SubtitlePrompter"
local ctx       = reaper.ImGui_CreateContext(TITLE)
local proj_name = reaper.GetProjectName(0)
local proj_id   = reaper.EnumProjects(-1)
local proj_guid = tostring(proj_name .. tostring(proj_id):sub(-6))
local lang = "EN"

local script_dir = ""
local ac = {reaper.get_action_context()}
local fname = ac[2]
if fname and fname ~= '' then
    script_dir = fname:match('^(.*[/\\])') or ''
end

-- Table for current language strings
local str = {}

local i18n = {
    EN = {
        i_import    = "Import",
        i_overlay   = "Overlay",
        i_sources   = "No sources",
        i_empty     = "Load regions or text items",
        i_regions   = "regions",
        i_markers   = "markers",
        i_all_items = "all items",
        i_track_prefix = "Track ",
        i_filter    = "Filter",
        i_roles     = "Roles",
        i_colors    = "Colors",
        i_no_role   = "[No Role]",
        i_default_color = "[Default/None]",
        i_clear_filters = "Clear Filters",
        i_track_prefix = "Track ",
        t_region_font = "Font for displaying region lines",
        t_region_scale = "Region font size",
        t_item_font = "Font for displaying item lines",
        t_item_scale = "Item font size",
        t_role_font = "Font for displaying speaker roles",
        t_role_scale = "Role font size",
        t_central_scale_title = "Enable current line magnification\nRecommended to use with smooth scrolling",
        t_central_scale = "Magnification factor for the current highlighted line",
        t_smooth_scroll = "Enable smooth scrolling when jumping to the current line",
        t_auto_wrap = "Automatic word wrapping for long lines",
        t_ignore_newlines = "Ignore line break characters \\n",
        t_auto_update = "Automatically update lists when project changes",
        t_show_tooltips = "Show tooltips on hover",
        t_show_roles = "Show or hide the role/actor column",
        c_regions = "Regions:",
        c_items = "Items:",
        c_roles = "Roles:",
        c_central_scale = "Current line scaling",
        c_smooth_scroll = "Smooth scrolling",
        c_auto_wrap = "Word wrapping",
        c_ignore_newlines = "Ignore line breaks",
        c_auto_update = "Auto-update",
        c_force_update = "Force Refresh Data",
        c_show_tooltips = "Tooltips",
        c_show_roles = "Show Roles",
        c_region_color = "Regions",
        c_region_highlight = "Current region",
        c_item_color = "Items",
        c_item_highlight = "Current item",
        c_role_color = "Roles",
        c_role_highlight = "Current role",
        c_search_highlight = "Search highlight",
        c_progress_bar = "Active line progress",
        t_progress_bar = "Show progress bar under active subtitle's time",
        c_countdown_bar = "Countdown progress",
        t_countdown_bar = "Show countdown bar until next subtitle starts",
        c_countdown_highlight_time = "Countdown highlight time",
        t_countdown_highlight_time = "Time in seconds before subtitle starts to highlight its timecode with countdown color",
        c_show_grid = "Show Grid",
        t_show_grid = "Show column and row grid lines",
        c_role_max_width = "Max role width",
        t_role_max_width = "Maximum width of the speaker role column",
        c_grid_color = "Grid color",
        c_autoscroll_focus = "Autoscroll focus",
        t_autoscroll_focus = "Position of the active line from top of the window",
        c_autoscroll_lookahead = "Pre-scroll lookahead",
        t_autoscroll_lookahead = "Time in seconds before the next subtitle starts to begin scrolling to it",
        c_autoscroll_rest_pause = "Rest pause before replica",
        t_autoscroll_rest_pause = "Time in seconds to wait at the target position before the replica begins",
        c_speech_scroll_range = "Speech scroll range",
        t_speech_scroll_range = "How much the subtitle scrolls while playing. Lower values increase pre-scrolling during pauses and keep text more static during reading",
        c_focus_top = "Top",
        c_focus_sm = "Subtitle Manager style",
        c_focus_third = "Upper Third",
        c_focus_onethird = "One Third",
        c_focus_center = "Center",
        c_color_group = "Colors:",
        c_group_regions = "Regions",
        c_group_items = "Items",
        c_group_regions_items = "Regions & Items",
        c_reset_colors = "Reset Colors to Default",
        c_group_roles = "Roles",
        c_group_other = "Other",
        c_copy_text = "Copy line text to clipboard",
        c_menu_fonts = "Fonts Settings",
        c_menu_view = "View Settings",
        c_menu_colors = "Colors Settings",
        c_menu_paddings = "Padding Settings",
        c_padding_left = "Left padding",
        t_padding_left = "Visually shift all text lines from the left edge of the window",
        c_padding_right = "Right padding",
        t_padding_right = "Visually shift the text wrapping boundary from the right edge of the window",
        c_merge_actor_lines = "Merge actor lines",
        t_merge_actor_lines = "Merge consecutive subtitles of the same speaker if the gap is small",
        c_break_on_gap = "Break on gap",
        t_break_on_gap = "Stop merging if the gap is longer than the threshold",
        c_gap_break_threshold = "Gap threshold",
        t_gap_break_threshold = "Threshold in seconds for breaking the merge",
        c_future_opacity = "Future text opacity",
        t_future_opacity = "Opacity for the text that has not been played yet",
        c_alternate_alignment = "Alternate role alignment",
        t_alternate_alignment = "Alternate text alignment for adjacent roles",
        c_darken_colors = "Darken actor colors",
        t_darken_colors = "Make role background colors darker",
        c_darken_percent = "Darken amount (%)",
        t_darken_percent = "Percentage to darken the role background colors",
        c_sticky_timecode = "Sticky timecode",
        t_sticky_timecode = "Keep the timecode of the active subtitle pinned at the top when scrolling",
        c_auto_accent = "Auto-accent (stress)",
        t_auto_accent = "Automatically put stress accent marks on capitalized vowels inside words (e.g. RimUru -> Риму́ру)"
    },
}

-- Timing states
local scroll_delay = 1.5
local last_manual_scroll_time = 0
local target_scroll_y = nil
local last_highlighted_idx = nil
local last_scroll_source = nil
local central_y = nil
local snap_freeze_until = 0  -- time until which post-snap smooth scroll is suppressed

local row_positions_cache = {}
local last_drawn_win_w = nil
local last_drawn_search = nil
local last_drawn_guid = nil
local last_drawn_filters = nil

-- Filter states
local filter_roles = {}
local filter_roles_active = false
local filter_role_search = ""

-- Caching states
local _, last_CountMarkers, last_CountRegions = reaper.CountProjectMarkers(0)
local cached_pos, cached_source_guid, cached_is_playing, cached_line_idx, cached_scroll_idx = nil, nil, nil, nil, nil
local last_text_items_count = 0
local last_proj_guid = proj_guid
local last_ProjectStateChangeCount = 0
local last_CountTracks = 0
local last_BPM = reaper.Master_GetTempo()

-- UI State
local want_context_menu = false
local window_hovered = false
local selected_row_for_menu = nil
local row_clicked_right = false

-- UI Dimensions
local ui_dimensions = {
    time_width = 0,
    space_width = 0,
    role_width = 0,
    win_width = 0,
    win_height = 0
}

-- Project data collections
local cur_regions = {}
local cur_markers = {}
local cur_items_by_track = {}
local combo_sources = {}
local display_data = {}

-- Selected source indices
local source_idx = 1
local source_guid = nil

-- Combined view cache
local combined_items_cache = nil
local combined_cache_valid = false

-- ========= Fonts =========
local font_names = {
    "Arial","Calibri","Roboto","Segoe UI","Tahoma","Verdana",
    "Cambria","Georgia","Times New Roman","Consolas","Courier New"
}

-- ========= Font Cache & Setup =========
local font_cache = {}
local italic_flag = reaper.ImGui_FontFlags_Italic and reaper.ImGui_FontFlags_Italic() or 0
local is_version_10_or_newer = false
if reaper.ImGui_GetVersion then
    local _, _, reaimgui_ver = reaper.ImGui_GetVersion()
    if reaimgui_ver then
        local major, minor = reaimgui_ver:match("^(%d+)%.(%d+)")
        major = tonumber(major)
        minor = tonumber(minor)
        if major and (major > 0 or (major == 0 and minor >= 10)) then
            is_version_10_or_newer = true
        end
    end
end

local function get_font(font_idx, size, flags)
    flags = flags or 0
    local name = font_names[font_idx] or "Arial"
    local raw_size = tonumber(size) or 18
    local sz = math.max(10, math.min(100, math.floor(raw_size + 0.5)))
    local key = name .. "_" .. sz .. "_" .. flags
    if not font_cache[key] then
        local f
        if is_version_10_or_newer then
            -- On ReaImGui v0.10+, reaper.ImGui_CreateFont expects (family, flags)
            f = reaper.ImGui_CreateFont(name, flags)
        else
            -- On ReaImGui v0.9-, reaper.ImGui_CreateFont expects (family, size)
            if flags ~= 0 and flags == italic_flag then
                local ok, res = pcall(reaper.ImGui_CreateFont, name .. " Italic", sz)
                if ok then
                    f = res
                else
                    f = reaper.ImGui_CreateFont(name, sz)
                end
            else
                f = reaper.ImGui_CreateFont(name, sz)
            end
        end
        reaper.ImGui_Attach(ctx, f)
        font_cache[key] = f
    end
    return font_cache[key], sz
end

-- Font configuration maps
local font_settings = {
    region = {
        idx = 1,
        scale = 24
    },
    item = {
        idx = 1,
        scale = 24
    },
    role = {
        idx = 1,
        scale = 15
    }
}

local central_scale = 1.2
local central_scale_enabled = false
local auto_wrap_enabled = true
local ignore_newlines = true
local show_role_column = true
local progress_enabled = true
local countdown_enabled = true
local show_grid = true
local role_width_max = 120
local autoscroll_focus = 0.20
local padding_left = 120
local padding_right = 120
local merge_actor_lines = true
local break_on_gap = true
local gap_break_threshold = 1.0
local future_opacity = 0.70
local alternate_role_alignment = true
local darken_actor_colors = true
local darken_actor_percent = 45
local sr_sticky_timecode = true

-- Color settings (RGBA 32-bit packed integers)
local color_settings = {
    region = {
        normal = 0xD7D7D7FF,
        highlight = 0xD7CCB1FF
    },
    item = {
        normal = 0xD7D7D7FF,
        highlight = 0xD7CCB1FF
    },
    role = {
        normal = 0xFFD60AFF,
        highlight = 0xD7CCB1FF
    },
    grid = 0x44444455,
    search_highlight = 0x30D158FF
}
local search = ""

-- Feature switches
local smooth_scroll_enabled = true
local scroll_smooth = 6
local autoscroll_lookahead = 2.4
local autoscroll_rest_pause = 1.5
local speech_scroll_range = 40.0
local auto_update_enabled = false
local show_tooltips = true
local tooltip_delay = 0.5
local tooltip_state = {}
local auto_accent_enabled = true
local countdown_highlight_time = 1.0

-- 💾 Save / Load ExtState Settings
local function save_settings()
    for _, src_item in ipairs(combo_sources or {}) do
        src_item.cached_role_width = nil
    end
    reaper.SetExtState(SETTINGS, "region_font_idx", tostring(font_settings.region.idx), true)
    reaper.SetExtState(SETTINGS, "region_scale", tostring(font_settings.region.scale), true)
    reaper.SetExtState(SETTINGS, "item_font_idx", tostring(font_settings.region.idx), true)
    reaper.SetExtState(SETTINGS, "item_scale", tostring(font_settings.region.scale), true)
    reaper.SetExtState(SETTINGS, "role_font_idx", tostring(font_settings.role.idx), true)
    reaper.SetExtState(SETTINGS, "role_scale", tostring(font_settings.role.scale), true)
    reaper.SetExtState(SETTINGS, "central_scale", tostring(central_scale), true)
    reaper.SetExtState(SETTINGS, "central_scale_enabled", tostring(central_scale_enabled), true)
    reaper.SetExtState(SETTINGS, "region_color", string.format("%08X", color_settings.region.normal), true)
    reaper.SetExtState(SETTINGS, "region_highlight", string.format("%08X", color_settings.region.highlight), true)
    reaper.SetExtState(SETTINGS, "item_color", string.format("%08X", color_settings.region.normal), true)
    reaper.SetExtState(SETTINGS, "item_highlight", string.format("%08X", color_settings.region.highlight), true)
    reaper.SetExtState(SETTINGS, "role_color", string.format("%08X", color_settings.role.normal), true)
    reaper.SetExtState(SETTINGS, "role_highlight", string.format("%08X", color_settings.role.highlight), true)
    reaper.SetExtState(SETTINGS, "grid_color", string.format("%08X", color_settings.grid), true)
    reaper.SetExtState(SETTINGS, "search_highlight", string.format("%08X", color_settings.search_highlight), true)
    reaper.SetExtState(SETTINGS, "smooth_scroll_enabled", tostring(smooth_scroll_enabled), true)
    reaper.SetExtState(SETTINGS, "show_tooltips", tostring(show_tooltips), true)
    reaper.SetExtState(SETTINGS, "show_roles", tostring(show_role_column), true)
    reaper.SetExtState(SETTINGS, "role_width_max", tostring(role_width_max), true)
    reaper.SetExtState(SETTINGS, "show_grid", tostring(show_grid), true)
    reaper.SetExtState(SETTINGS, "autoscroll_focus", tostring(autoscroll_focus), true)
    reaper.SetExtState(SETTINGS, "autoscroll_lookahead", tostring(autoscroll_lookahead), true)
    reaper.SetExtState(SETTINGS, "autoscroll_rest_pause", tostring(autoscroll_rest_pause), true)
    reaper.SetExtState(SETTINGS, "speech_scroll_range", tostring(speech_scroll_range), true)
    reaper.SetExtState(SETTINGS, "auto_wrap_enabled", tostring(auto_wrap_enabled), true)
    reaper.SetExtState(SETTINGS, "ignore_newlines", tostring(ignore_newlines), true)
    reaper.SetExtState(SETTINGS, "auto_update_enabled", tostring(auto_update_enabled), true)
    reaper.SetExtState(SETTINGS, "progress_enabled", tostring(progress_enabled), true)
    reaper.SetExtState(SETTINGS, "countdown_enabled", tostring(countdown_enabled), true)
    reaper.SetExtState(SETTINGS, "padding_left", tostring(padding_left), true)
    reaper.SetExtState(SETTINGS, "padding_right", tostring(padding_right), true)
    reaper.SetExtState(SETTINGS, "merge_actor_lines", tostring(merge_actor_lines), true)
    reaper.SetExtState(SETTINGS, "break_on_gap", tostring(break_on_gap), true)
    reaper.SetExtState(SETTINGS, "gap_break_threshold", tostring(gap_break_threshold), true)
    reaper.SetExtState(SETTINGS, "future_opacity", tostring(future_opacity), true)
    reaper.SetExtState(SETTINGS, "alternate_role_alignment", tostring(alternate_role_alignment), true)
    reaper.SetExtState(SETTINGS, "darken_actor_colors", tostring(darken_actor_colors), true)
    reaper.SetExtState(SETTINGS, "darken_actor_percent", tostring(darken_actor_percent), true)
    reaper.SetExtState(SETTINGS, "sr_sticky_timecode", tostring(sr_sticky_timecode), true)
    reaper.SetExtState(SETTINGS, "auto_accent_enabled", tostring(auto_accent_enabled), true)
    reaper.SetExtState(SETTINGS, "countdown_highlight_time", tostring(countdown_highlight_time), true)

    -- Save chosen source guid specifically to the project
    if combo_sources[source_idx] then
        reaper.SetProjExtState(0, SETTINGS, "source_guid", combo_sources[source_idx].guid)
    end
end

local function load_settings()
    local function read_bool(name, default_val)
        local v = reaper.GetExtState(SETTINGS, name)
        if v == "" then return default_val end
        return (v == "true")
    end

    local function read_num(name, fallback)
        local v = reaper.GetExtState(SETTINGS, name)
        if v == "" then return fallback end
        local n = tonumber(v)
        return n or fallback
    end

    local function read_color(name, fallback)
        local v = reaper.GetExtState(SETTINGS, name)
        if v == "" then return fallback end
        return tonumber(v, 16) or fallback
    end

    local saved_region_idx = reaper.GetExtState(SETTINGS, "region_font_idx")
    local saved_item_idx = reaper.GetExtState(SETTINGS, "item_font_idx")
    local saved_region_scale = reaper.GetExtState(SETTINGS, "region_scale")
    local saved_item_scale = reaper.GetExtState(SETTINGS, "item_scale")
    
    local sub_font_idx = 1
    if saved_region_idx ~= "" then
        sub_font_idx = tonumber(saved_region_idx) or 1
    elseif saved_item_idx ~= "" then
        sub_font_idx = tonumber(saved_item_idx) or 1
    end
    
    local sub_scale = 24
    if saved_region_scale ~= "" then
        sub_scale = tonumber(saved_region_scale) or 24
    elseif saved_item_scale ~= "" then
        sub_scale = tonumber(saved_item_scale) or 24
    end

    font_settings.region.idx   = math.max(1, math.min(#font_names, sub_font_idx))
    font_settings.item.idx     = font_settings.region.idx
    font_settings.region.scale = math.max(10, math.min(100, sub_scale))
    font_settings.item.scale   = font_settings.region.scale
    
    font_settings.role.idx     = math.max(1, math.min(#font_names, read_num("role_font_idx", font_settings.role.idx)))
    font_settings.role.scale   = math.max(10, math.min(100, read_num("role_scale", font_settings.role.scale)))

    central_scale = math.max(1.0, math.min(2.5, read_num("central_scale", central_scale)))
    central_scale_enabled = read_bool("central_scale_enabled", central_scale_enabled)
    
    color_settings.region.normal     = read_color("region_color",     color_settings.region.normal)
    color_settings.region.highlight = read_color("region_highlight", color_settings.region.highlight)
    color_settings.item.normal       = color_settings.region.normal
    color_settings.item.highlight   = color_settings.region.highlight
    color_settings.role.normal       = read_color("role_color",       color_settings.role.normal)
    color_settings.role.highlight   = read_color("role_highlight",   color_settings.role.highlight)
    color_settings.grid             = read_color("grid_color",       color_settings.grid)
    color_settings.search_highlight = read_color("search_highlight", color_settings.search_highlight)
    
    smooth_scroll_enabled = read_bool("smooth_scroll_enabled", true)
    show_tooltips    = read_bool("show_tooltips", true)
    show_role_column = read_bool("show_roles", true)
    role_width_max   = math.max(40, math.min(1000, read_num("role_width_max", 120)))
    show_grid        = read_bool("show_grid", true)
    autoscroll_focus = math.max(0.00, math.min(1.0, read_num("autoscroll_focus", 0.20)))
    autoscroll_lookahead = math.max(0.0, math.min(10.0, read_num("autoscroll_lookahead", 2.4)))
    autoscroll_rest_pause = math.max(0.0, math.min(10.0, read_num("autoscroll_rest_pause", 1.5)))
    speech_scroll_range = math.max(0.0, math.min(100.0, read_num("speech_scroll_range", 40.0)))
    auto_wrap_enabled = read_bool("auto_wrap_enabled", true)
    ignore_newlines = read_bool("ignore_newlines", true)
    auto_update_enabled = read_bool("auto_update_enabled", false)
    progress_enabled = read_bool("progress_enabled", true)
    countdown_enabled = read_bool("countdown_enabled", true)
    padding_left = math.max(0, math.min(500, read_num("padding_left", 120)))
    padding_right = math.max(0, math.min(500, read_num("padding_right", 120)))
    merge_actor_lines = read_bool("merge_actor_lines", true)
    break_on_gap = read_bool("break_on_gap", true)
    gap_break_threshold = math.max(0, read_num("gap_break_threshold", 1.0))
    future_opacity = math.max(0.0, math.min(1.0, read_num("future_opacity", 0.70)))
    alternate_role_alignment = read_bool("alternate_role_alignment", true)
    darken_actor_colors = read_bool("darken_actor_colors", true)
    darken_actor_percent = math.max(0, math.min(100, read_num("darken_actor_percent", 45)))
    sr_sticky_timecode = read_bool("sr_sticky_timecode", true)
    auto_accent_enabled = read_bool("auto_accent_enabled", true)
    countdown_highlight_time = math.max(0.0, math.min(10.0, read_num("countdown_highlight_time", 1.0)))
    
    local retval, local_source_guid = reaper.GetProjExtState(0, SETTINGS, "source_guid")
    if retval and local_source_guid ~= "" then
        source_guid = local_source_guid
    end
end


-- 🔧 Helper utilities
local function utf8lower(str)
    local map = {
        ["А"]="а",["Б"]="б",["В"]="в",["Г"]="г",["Д"]="д",["Е"]="е",["Ё"]="е",
        ["Ж"]="ж",["З"]="з",["И"]="и",["Й"]="й",["К"]="к",["Л"]="л",["М"]="м",
        ["Н"]="н",["О"]="о",["П"]="п",["Р"]="р",["С"]="с",["Т"]="т",["У"]="у",
        ["Ф"]="ф",["Х"]="х",["Ц"]="ц",["Ч"]="ч",["Ш"]="ш",["Щ"]="щ",["Ъ"]="ъ",
        ["Ы"]="ы",["Ь"]="ь",["Э"]="э",["Ю"]="ю",["Я"]="я",["ё"]="е",
        ["І"]="і",["I"]="і",["i"]="і",["Ї"]="ї",["Є"]="є",["Ґ"]="ґ",
    }
    return (tostring(str or ""):gsub("[%z\1-\127\194-\244][\128-\191]*", function(c)
        return map[c] or c:lower()
    end))
end

local function get_byte_mapping(line)
    local map = {}
    local orig_byte = 1
    local clean_byte = 1
    local len = #line
    while orig_byte <= len do
        local c = line:sub(orig_byte, orig_byte)
        local char_len = 1
        local b = c:byte()
        if b >= 192 and b <= 223 then
            char_len = 2
        elseif b >= 224 and b <= 239 then
            char_len = 3
        elseif b >= 240 and b <= 247 then
            char_len = 4
        end
        
        local full_char = line:sub(orig_byte, orig_byte + char_len - 1)
        if full_char == "\204\129" then
            orig_byte = orig_byte + char_len
        else
            for offset = 0, char_len - 1 do
                map[clean_byte + offset] = orig_byte + offset
            end
            clean_byte = clean_byte + char_len
            orig_byte = orig_byte + char_len
        end
    end
    map[clean_byte] = orig_byte
    return map
end

local function process_accents(text)
    if not auto_accent_enabled then return text end
    if not text or text == "" then return text end
    
    local letter_map = {
        ["А"]=true,["Б"]=true,["В"]=true,["Г"]=true,["Д"]=true,["Е"]=true,["Ё"]=true,
        ["Ж"]=true,["З"]=true,["И"]=true,["Й"]=true,["К"]=true,["Л"]=true,["М"]=true,
        ["Н"]=true,["О"]=true,["П"]=true,["Р"]=true,["С"]=true,["Т"]=true,["У"]=true,
        ["Ф"]=true,["Х"]=true,["Ц"]=true,["Ч"]=true,["Ш"]=true,["Щ"]=true,["Ъ"]=true,
        ["Ы"]=true,["Ь"]=true,["Э"]=true,["Ю"]=true,["Я"]=true,
        ["І"]=true,["Ї"]=true,["Є"]=true,["Ґ"]=true,
        ["а"]=true,["б"]=true,["в"]=true,["г"]=true,["д"]=true,["е"]=true,["ё"]=true,
        ["ж"]=true,["з"]=true,["и"]=true,["й"]=true,["к"]=true,["л"]=true,["м"]=true,
        ["н"]=true,["о"]=true,["п"]=true,["р"]=true,["с"]=true,["т"]=true,["у"]=true,
        ["ф"]=true,["х"]=true,["ц"]=true,["ч"]=true,["ш"]=true,["щ"]=true,["ъ"]=true,
        ["ы"]=true,["ь"]=true,["э"]=true,["ю"]=true,["я"]=true,
        ["і"]=true,["ї"]=true,["є"]=true,["ґ"]=true,
    }
    for i = 65, 90 do letter_map[string.char(i)] = true end
    for i = 97, 122 do letter_map[string.char(i)] = true end

    local lower_letter_map = {
        ["а"]=true,["б"]=true,["в"]=true,["г"]=true,["д"]=true,["е"]=true,["ё"]=true,
        ["ж"]=true,["з"]=true,["и"]=true,["й"]=true,["к"]=true,["л"]=true,["м"]=true,
        ["н"]=true,["о"]=true,["п"]=true,["р"]=true,["с"]=true,["т"]=true,["у"]=true,
        ["ф"]=true,["х"]=true,["ц"]=true,["ч"]=true,["ш"]=true,["щ"]=true,["ъ"]=true,
        ["ы"]=true,["ь"]=true,["э"]=true,["ю"]=true,["я"]=true,
        ["і"]=true,["ї"]=true,["є"]=true,["ґ"]=true,
    }
    for i = 97, 122 do lower_letter_map[string.char(i)] = true end

    local vowel_map = {
        ["А"] = "а\204\129",
        ["Е"] = "е\204\129",
        ["Ё"] = "ё\204\129",
        ["И"] = "и\204\129",
        ["О"] = "о\204\129",
        ["У"] = "у\204\129",
        ["Ы"] = "ы\204\129",
        ["Э"] = "э\204\129",
        ["Ю"] = "ю\204\129",
        ["Я"] = "я\204\129",
        ["І"] = "і\204\129",
        ["Ї"] = "ї\204\129",
        ["Є"] = "є\204\129",
        ["A"] = "a\204\129",
        ["E"] = "e\204\129",
        ["I"] = "i\204\129",
        ["O"] = "o\204\129",
        ["U"] = "u\204\129",
        ["Y"] = "y\204\129",
    }

    local lower_to_upper_vowel_accent = {
        ["а"] = "А\204\129",
        ["е"] = "Е\204\129",
        ["ё"] = "Ё\204\129",
        ["и"] = "И\204\129",
        ["о"] = "О\204\129",
        ["у"] = "У\204\129",
        ["ы"] = "Ы\204\129",
        ["э"] = "Э\204\129",
        ["ю"] = "Ю\204\129",
        ["я"] = "Я\204\129",
        ["і"] = "І\204\129",
        ["ї"] = "Ї\204\129",
        ["є"] = "Є\204\129",
        ["a"] = "A\204\129",
        ["e"] = "E\204\129",
        ["i"] = "I\204\129",
        ["o"] = "O\204\129",
        ["u"] = "U\204\129",
        ["y"] = "Y\204\129",
    }

    local lower_vowels = {
        ["а"]=true,["е"]=true,["ё"]=true,["и"]=true,["о"]=true,["у"]=true,["ы"]=true,
        ["э"]=true,["ю"]=true,["я"]=true,["і"]=true,["ї"]=true,["є"]=true,
        ["a"]=true,["e"]=true,["i"]=true,["o"]=true,["u"]=true,["y"]=true,
    }

    local all_vowels = {
        ["А"]=true,["Е"]=true,["Ё"]=true,["И"]=true,["О"]=true,["У"]=true,["Ы"]=true,["Э"]=true,["Ю"]=true,["Я"]=true,["І"]=true,["Ї"]=true,["Є"]=true,
        ["а"]=true,["е"]=true,["ё"]=true,["и"]=true,["о"]=true,["у"]=true,["ы"]=true,["э"]=true,["ю"]=true,["я"]=true,["і"]=true,["ї"]=true,["є"]=true,
        ["A"]=true,["E"]=true,["I"]=true,["O"]=true,["U"]=true,["Y"]=true,
        ["a"]=true,["e"]=true,["i"]=true,["o"]=true,["u"]=true,["y"]=true,
    }

    local function process_word(word_chars)
        if #word_chars <= 2 then
            return table.concat(word_chars)
        end

        local vowel_count = 0
        for _, char in ipairs(word_chars) do
            if all_vowels[char] then
                vowel_count = vowel_count + 1
            end
        end

        if vowel_count <= 1 then
            return table.concat(word_chars)
        end

        local lowercase_count = 0
        local lowercase_vowel_idx = nil
        for idx, char in ipairs(word_chars) do
            if lower_letter_map[char] then
                lowercase_count = lowercase_count + 1
                if lower_vowels[char] then
                    lowercase_vowel_idx = idx
                end
            end
        end

        if lowercase_count == 1 and lowercase_vowel_idx ~= nil then
            -- Mostly uppercase word with single lowercase vowel representing stress
            word_chars[lowercase_vowel_idx] = lower_to_upper_vowel_accent[word_chars[lowercase_vowel_idx]]
        elseif lowercase_count > 1 then
            -- Normal mixed case word, check for capitalized vowel stress indicator
            local prev_is_letter = false
            for idx, c in ipairs(word_chars) do
                if prev_is_letter and vowel_map[c] then
                    word_chars[idx] = vowel_map[c]
                    prev_is_letter = true
                else
                    prev_is_letter = not not letter_map[c]
                end
            end
        end

        return table.concat(word_chars)
    end

    local result = {}
    local current_word = {}
    local bracket_depth = 0

    local function flush_word()
        if #current_word > 0 then
            table.insert(result, process_word(current_word))
            current_word = {}
        end
    end

    for c in tostring(text):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if c == "[" then
            flush_word()
            bracket_depth = bracket_depth + 1
            table.insert(result, c)
        elseif c == "]" then
            flush_word()
            bracket_depth = math.max(0, bracket_depth - 1)
            table.insert(result, c)
        elseif bracket_depth > 0 then
            table.insert(result, c)
        elseif letter_map[c] then
            table.insert(current_word, c)
        else
            flush_word()
            table.insert(result, c)
        end
    end
    flush_word()

    return table.concat(result)
end

local function wrap_text_by_words_and_chars(ctx, text, max_width)
    local lines = {}
    local words = {}
    for word in tostring(text or ""):gmatch("%S+") do
        table.insert(words, word)
    end
    
    local current_line = ""
    for _, word in ipairs(words) do
        local word_w = reaper.ImGui_CalcTextSize(ctx, word)
        if word_w > max_width then
            if current_line ~= "" then
                table.insert(lines, current_line)
                current_line = ""
            end
            
            local chars = {}
            for c in word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
                table.insert(chars, c)
            end
            
            for _, char in ipairs(chars) do
                local test_line = current_line .. char
                local tw = reaper.ImGui_CalcTextSize(ctx, test_line)
                if tw > max_width then
                    if current_line ~= "" then
                        table.insert(lines, current_line)
                        current_line = char
                    else
                        table.insert(lines, char)
                        current_line = ""
                    end
                else
                    current_line = test_line
                end
            end
        else
            local test_line = current_line == "" and word or (current_line .. " " .. word)
            local tw = reaper.ImGui_CalcTextSize(ctx, test_line)
            if tw > max_width and current_line ~= "" then
                table.insert(lines, current_line)
                current_line = word
            else
                current_line = test_line
            end
        end
    end
    if current_line ~= "" then
        table.insert(lines, current_line)
    end
    return lines
end

local function format_time(sec)
    local s = math.max(0, tonumber(sec) or 0)
    local hh = math.floor(s / 3600)
    local mm = math.floor((s % 3600) / 60)
    local ss = math.floor(s % 60)
    return string.format("%02d:%02d:%02d", hh, mm, ss)
end

-- Subtitle Manager brackets role/actor parsing
local function parse_roles_and_text(text)
    text = text or ""
    if text == "" then
        return {{role = "", text = ""}}
    end

    local normalized = text:gsub("\r\n", "\n"):gsub("\r", "\n")
    normalized = normalized:gsub("^%s*|%s*", "")
    normalized = normalized:gsub("^%s+", "")

    local first_bracket_start = normalized:find("%b[]")
    if not first_bracket_start then
        return {{role = "", text = text}}
    end

    local prefix = normalized:sub(1, first_bracket_start - 1)
    if prefix:find("%S") then
        return {{role = "", text = text}}
    end

    local results = {}
    local search_pos = first_bracket_start

    while search_pos do
        local open_pos, close_pos = normalized:find("%b[]", search_pos)
        if not open_pos then
            break
        end

        local role = normalized:sub(open_pos + 1, close_pos - 1)
        role = role:gsub("^%s*(.-)%s*$", "%1")

        local body_start = close_pos + 1
        local next_open = normalized:find("%b[]", body_start)
        local body_segment
        if next_open then
            body_segment = normalized:sub(body_start, next_open - 1)
        else
            body_segment = normalized:sub(body_start)
        end

        body_segment = (body_segment or ""):gsub("^%s+", ""):gsub("%s+$", "")

        table.insert(results, {role = role, text = body_segment})

        if next_open then
            search_pos = next_open
        else
            break
        end
    end

    if #results == 0 then
        return {{role = "", text = text}}
    end

    return results
end

-- 📊 Sizing and column dimensions
local function calculate_dimensions()
    local sc = central_scale_enabled and central_scale or 1
    local src = combo_sources[source_idx]
    
    local calc_font_idx, calc_scale
    if src and (src.kind == "regions" or src.kind == "markers") then
        calc_font_idx, calc_scale = font_settings.region.idx, font_settings.region.scale * sc
    elseif src and src.kind == "combined" then
        local max_scale = math.max(font_settings.region.scale, font_settings.item.scale) * sc
        calc_font_idx, calc_scale = font_settings.region.idx, max_scale
    else
        calc_font_idx, calc_scale = font_settings.item.idx, font_settings.item.scale * sc
    end
    
    local calc_font, actual_scale = get_font(calc_font_idx, calc_scale)
    reaper.ImGui_PushFont(ctx, calc_font, actual_scale)
    ui_dimensions.time_width = reaper.ImGui_CalcTextSize(ctx, "00:00:00")
    ui_dimensions.space_width = reaper.ImGui_CalcTextSize(ctx, "  ")
    
    -- Dynamically calculate role column width (with caching to optimize CPU on weak computers)
    local max_role_w = 0
    if show_role_column and src and src.data then
        if src.cached_role_width then
            max_role_w = src.cached_role_width
        else
            local r_font, actual_r_size = get_font(font_settings.role.idx, font_settings.role.scale * sc)
            reaper.ImGui_PushFont(ctx, r_font, actual_r_size)
            for _, r in ipairs(src.data) do
                if r.role and r.role ~= "" then
                    local w = reaper.ImGui_CalcTextSize(ctx, "[" .. r.role .. "]")
                    if w > max_role_w then
                        max_role_w = w
                    end
                end
            end
            reaper.ImGui_PopFont(ctx)
            src.cached_role_width = max_role_w
        end
    end
    ui_dimensions.role_width = math.max(40, math.min(max_role_w, role_width_max or 120))
    reaper.ImGui_PopFont(ctx)
end

-- 🌐 Language loading helper
local function load_language_strings(lang_code)
    local trans = i18n[lang_code] or i18n["EN"]
    for k, v in pairs(trans) do
        str[k] = v
    end
end

-- 🔎 Filtering search queries
local function apply_filters(items, search_query)
    -- If no filters and no search query, return all items
    local has_search = (search_query and search_query ~= "")
    if not has_search and not filter_roles_active then
        return items
    end
    
    local filtered = {}
    local query_lower = has_search and utf8lower(search_query):gsub("\204\129", "") or nil
    
    for _, item in ipairs(items) do
        -- 1. Apply Role filter first
        local pass_filter = true
        if filter_roles_active then
            local role_key = (item.role and item.role ~= "") and item.role or str.i_no_role
            pass_filter = filter_roles[role_key] or false
        end
        
        -- 2. Apply text search if it passed the role filter
        if pass_filter and has_search then
            local found = false
            local item_text = item.name or ""
            local item_lower = utf8lower(item_text):gsub("\204\129", "")
            if string.find(item_lower, query_lower, 1, true) then
                found = true
            end
            
            if not found and item.role then
                local role_lower = utf8lower(item.role):gsub("\204\129", "")
                if string.find(role_lower, query_lower, 1, true) then
                    found = true
                end
            end

            if not found and item.track_name then
                local track_lower = utf8lower(item.track_name):gsub("\204\129", "")
                if string.find(track_lower, query_lower, 1, true) then
                    found = true
                end
            end
            
            pass_filter = found
        end
        
        if pass_filter then
            filtered[#filtered+1] = item
        end
    end
    
    return filtered
end

-- 🔗 Merging consecutive subtitles for the same actor/role
local function merge_consecutive_items(data)
    if not data or #data == 0 then return {} end

    local merged = {}
    local i = 1
    local total = #data
    local gap_threshold = 15.0  -- 15 seconds threshold

    while i <= total do
        local first = data[i]
        local group = { first }
        local j = i + 1
        
        local first_role = (first.role or ""):gsub("^%s*(.-)%s*$", "%1"):lower()
        
        if first_role ~= "" then
            while j <= total do
                local candidate = data[j]
                local cand_role = (candidate.role or ""):gsub("^%s*(.-)%s*$", "%1"):lower()
                
                if cand_role == first_role then
                    local gap = candidate.start_time - group[#group].end_time
                    if break_on_gap and gap >= gap_break_threshold then
                        break
                    elseif not break_on_gap and gap > 15.0 then
                        break
                    else
                        group[#group + 1] = candidate
                        j = j + 1
                    end
                else
                    break
                end
            end
        end
        
        if #group > 1 then
            local mi = {}
            for k, v in pairs(first) do
                mi[k] = v
            end
            
            -- Combine times
            mi.end_time = group[#group].end_time
            mi.end_str = group[#group].end_str
            
            -- Keep original components
            mi.segments = {}
            for idx, item in ipairs(group) do
                mi.segments[idx] = {
                    start_time = item.start_time,
                    end_time = item.end_time,
                    name = item.name,
                    role = item.role
                }
            end
            
            -- Combine names
            local text = first.name or ""
            for idx = 2, #group do
                local prev = group[idx - 1]
                local curr = group[idx]
                local gap = curr.start_time - prev.end_time
                local joiner = " "
                
                local prev_text = prev.name or ""
                local last_char = prev_text:sub(-1)
                
                if gap >= 10.0 then
                    local s = math.max(0, curr.start_time or 0)
                    local hh = math.floor(s/3600)
                    local mm = math.floor((s%3600)/60)
                    local ss = math.floor(s%60)
                    local tc = string.format('%02d:%02d:%02d', hh, mm, ss)
                    joiner = ' / ' .. tc .. ' / '
                elseif gap >= 1.0 then
                    joiner = ' / '
                else
                    if prev_text:sub(-3) == '...' then
                        joiner = ' '
                    elseif last_char:match('[%.%!%?]') then
                        joiner = ' / '
                    else
                        joiner = ' '
                    end
                end
                
                text = text .. joiner .. (curr.name or "")
            end
            mi.name = text
            merged[#merged + 1] = mi
        else
            merged[#merged + 1] = first
        end
        
        i = j
    end
    return merged
end

-- 📊 Loading database objects from Reaper
local function collect_regions()
    cur_regions = {}
    local _, num_markers, num_regions = reaper.CountProjectMarkers(0)
    local total = num_markers + num_regions

    for enum_i = 0, total - 1 do
        local retval, isrgn, pos, rgnend, name, markrgnindex, color =
            reaper.EnumProjectMarkers3(0, enum_i)
        if retval and retval > 0 and isrgn and pos then
            if ignore_newlines then name = string.gsub(name, "\n", " ") end
            local display_name = name or ("Region " .. tostring(markrgnindex))
            display_name = process_accents(display_name)
            cur_regions[#cur_regions+1] = {
                api_idx    = markrgnindex,
                start_time = pos,
                end_time   = rgnend,
                start_str  = format_time(pos),
                end_str    = format_time(rgnend),
                name       = display_name,
                role       = "",
                color      = color,
                type       = "region"
            }
        end
    end
end

local function collect_markers()
    cur_markers = {}
    local _, num_markers, num_regions = reaper.CountProjectMarkers(0)
    local total = num_markers + num_regions

    for enum_i = 0, total - 1 do
        local retval, isrgn, pos, rgnend, name, markrgnindex, color =
            reaper.EnumProjectMarkers3(0, enum_i)
        if retval and retval > 0 and not isrgn and pos then
            if ignore_newlines then name = string.gsub(name or "", "\n", " ") end
            local display_name = name or ("Marker " .. tostring(markrgnindex))
            display_name = process_accents(display_name)
            cur_markers[#cur_markers+1] = {
                api_idx    = markrgnindex,
                start_time = pos,
                end_time   = pos,
                start_str  = format_time(pos),
                end_str    = "",
                name       = display_name,
                role       = "",
                color      = color,
                type       = "marker"
            }
        end
    end

    table.sort(cur_markers, function(a, b) return a.start_time < b.start_time end)

    local all_starts = {}
    for _, r in ipairs(cur_regions or {}) do
        table.insert(all_starts, r.start_time)
    end
    for _, m in ipairs(cur_markers) do
        table.insert(all_starts, m.start_time)
    end
    table.sort(all_starts)

    for _, m in ipairs(cur_markers) do
        local next_t = nil
        for _, t in ipairs(all_starts) do
            if t > m.start_time then
                next_t = t
                break
            end
        end
        if next_t then
            m.end_time = math.min(m.start_time + 3.0, next_t)
        else
            m.end_time = m.start_time + 3.0
        end
        m.end_str = format_time(m.end_time)
    end
end

local function collect_text_items()
    cur_items_by_track = {}
    local num_tracks = reaper.CountTracks(0)
    for t = 0, num_tracks-1 do
        local track = reaper.GetTrack(0, t)
        if track and reaper.ValidatePtr(track, "MediaTrack*") then
            local _, track_name = reaper.GetTrackName(track)
            local track_guid = reaper.GetTrackGUID(track)
            local is_muted = reaper.GetMediaTrackInfo_Value(track, "B_MUTE") == 1

            local items = {}
            local num_items = reaper.CountTrackMediaItems(track)
            for i = 0, num_items-1 do
                local it = reaper.GetTrackMediaItem(track, i)
                if it and reaper.ValidatePtr(it, "MediaItem*") then
                    local pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
                    local len = reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
                    local _, notes = reaper.GetSetMediaItemInfo_String(it, "P_NOTES", "", false)
                    if notes ~= "" then
                        local replicas = parse_roles_and_text(notes)
                        -- Read item custom color once per MediaItem
                        local raw_color = reaper.GetMediaItemInfo_Value(it, "I_CUSTOMCOLOR") or 0
                        raw_color = math.floor(raw_color) & 0xFFFFFF
                        for _, rep in ipairs(replicas) do
                            local clean_text = rep.text
                            if ignore_newlines then clean_text = string.gsub(clean_text, "\n", " ") end
                            clean_text = process_accents(clean_text)
                            local clean_role = rep.role
                            items[#items+1] = {
                                start_time = pos,
                                end_time   = pos + len,
                                start_str  = format_time(pos),
                                end_str    = format_time(pos + len),
                                name       = clean_text,
                                role       = clean_role,
                                track_name = track_name,
                                type       = "text_item",
                                item_ref   = it,          -- MediaItem* pointer for live color reads
                                item_color = raw_color,   -- cached native RGB (0 = no custom color)
                            }
                        end
                    end
                end
            end

            if #items > 0 then
                table.sort(items, function(a,b) return a.start_time < b.start_time end)
                cur_items_by_track[#cur_items_by_track+1] = {
                    track_guid = track_guid,
                    track_id   = track,
                    track_name = track_name,
                    track_num  = t + 1,
                    items      = items,
                    is_muted   = is_muted
                }
            end
        end
    end
end

local function create_combined_list()
    if combined_cache_valid and combined_items_cache then
        return combined_items_cache
    end
    
    local combined = {}
    local source_order = {}
    local order = 1
    
    if #cur_regions > 0 then
        source_order["regions"] = order
        order = order + 1
    end
    
    if #cur_markers > 0 then
        source_order["markers"] = order
        order = order + 1
    end
    
    for _, track_data in ipairs(cur_items_by_track or {}) do
        if not track_data.is_muted then
            source_order["items_" .. tostring(track_data.track_guid)] = order
            order = order + 1
        end
    end
    
    for _, region in ipairs(cur_regions or {}) do
        combined[#combined+1] = {
            start_time = region.start_time,
            end_time = region.end_time,
            start_str = region.start_str,
            end_str = region.end_str,
            name = region.name,
            role = "",
            type = "region",
            source_type = "regions",
            source_order = source_order["regions"] or 999,
            color = region.color,
        }
    end
    
    for _, marker in ipairs(cur_markers or {}) do
        combined[#combined+1] = {
            start_time = marker.start_time,
            end_time = marker.end_time,
            start_str = marker.start_str,
            end_str = marker.end_str,
            name = marker.name,
            role = "",
            type = "marker",
            source_type = "markers",
            source_order = source_order["markers"] or 999,
            color = marker.color,
        }
    end
    
    for _, track_data in ipairs(cur_items_by_track or {}) do
        if not track_data.is_muted then
            local track_order = source_order["items_" .. tostring(track_data.track_guid)] or 999
            for _, item in ipairs(track_data.items or {}) do
                combined[#combined+1] = {
                    start_time = item.start_time,
                    end_time = item.end_time,
                    start_str = item.start_str,
                    end_str = item.end_str,
                    name = item.name,
                    role = item.role,
                    track_name = item.track_name,
                    type = "text_item",
                    source_type = "text_items",
                    source_order = track_order,
                    item_ref   = item.item_ref,
                    item_color = item.item_color,
                }
            end
        end
    end
    
    table.sort(combined, function(a, b) 
        if a.start_time == b.start_time then
            return a.source_order < b.source_order
        else
            return a.start_time < b.start_time
        end
    end)
    
    if merge_actor_lines then
        combined = merge_consecutive_items(combined)
    end
    
    combined_items_cache = combined
    combined_cache_valid = true
    return combined
end

local function invalidate_combined_cache()
    combined_cache_valid = false
    combined_items_cache = nil
end

local function get_combo_list()
    combo_sources = {}

    local r_data = cur_regions
    if merge_actor_lines then
        r_data = merge_consecutive_items(cur_regions)
    end
    combo_sources[#combo_sources+1] = {
        guid = "regions",
        name = str.i_regions or "Regions",
        kind = "regions",
        data = r_data
    }

    local m_data = cur_markers
    if merge_actor_lines then
        m_data = merge_consecutive_items(cur_markers)
    end
    combo_sources[#combo_sources+1] = {
        guid = "markers",
        name = str.i_markers or "Markers",
        kind = "markers",
        data = m_data
    }

    local mr_data = {}
    for _, m in ipairs(cur_markers) do mr_data[#mr_data+1] = m end
    for _, r in ipairs(cur_regions) do mr_data[#mr_data+1] = r end
    table.sort(mr_data, function(a, b) return a.start_time < b.start_time end)
    
    if merge_actor_lines then
        mr_data = merge_consecutive_items(mr_data)
    end
    combo_sources[#combo_sources+1] = {
        guid = "markers_and_regions",
        name = (str.i_markers or "Markers") .. "+" .. (str.i_regions or "Regions"),
        kind = "mixed",
        data = mr_data
    }

    for _, track_data in ipairs(cur_items_by_track) do
        if not track_data.is_muted then
            local track_name = track_data.track_name
            local track_num = track_data.track_num or "?"
            -- The user wants "Трек N: [Name]"
            local track_prefix = str.i_track_prefix or "Трек "
            local full_display_name = track_prefix .. track_num .. ": " .. track_name
            
            local t_data = track_data.items
            if merge_actor_lines then
                t_data = merge_consecutive_items(track_data.items)
            end
            combo_sources[#combo_sources+1] = {
                guid  = "items_" .. tostring(track_data.track_guid),
                name  = full_display_name,
                kind  = "text_items",
                track = track_name,
                data  = t_data
            }
        end
    end

    if #combo_sources > 1 then
        local combined_data = create_combined_list()
        if #combined_data > 0 then
            combo_sources[#combo_sources+1] = {
                guid = "combined",
                name = str.i_all_items,
                kind = "combined",
                data = combined_data
            }
        end
    end

    if source_guid then
        local found = false
        for i, src in ipairs(combo_sources) do
            if src.guid == source_guid then 
                source_idx = i
                found = true
                break
            end
        end
        if not found then source_idx = 1 end
    else
        -- On first launch: prefer the first text-item track that has Cyrillic in its notes
        local function has_cyrillic(text)
            if not text then return false end
            for i = 1, #text do
                local b = string.byte(text, i)
                -- UTF-8 Cyrillic U+0400–U+04FF: leading bytes 0xD0 (208) and 0xD1 (209)
                -- Extended Cyrillic up to U+052F uses 0xD2 (210) – 0xD4 (212) as well
                if b >= 208 and b <= 212 then return true end
            end
            return false
        end

        local cyrillic_idx = nil
        for i, src in ipairs(combo_sources) do
            if src.kind == "text_items" and src.data then
                for _, item in ipairs(src.data) do
                    if has_cyrillic(item.name) then
                        cyrillic_idx = i
                        break
                    end
                end
                if cyrillic_idx then break end
            end
        end
        source_idx = cyrillic_idx or 1
    end
end

local function update(markers_changed, items_changed)
    if markers_changed == nil and items_changed == nil then
        markers_changed = true
        items_changed = true
    end
    if markers_changed then
        collect_regions()
        collect_markers()
    end
    if items_changed then
        collect_text_items()
    end
    get_combo_list()
    calculate_dimensions()
end

local function get_current_indices(pos, source, is_playing)
    if not source or not source.data or #source.data == 0 then return {}, {} end

    if cached_pos and cached_source_guid == source.guid and cached_is_playing == is_playing and math.abs(pos - cached_pos) < 1e-9 then
        return cached_line_idx, cached_scroll_idx
    end

    local data = source.data
    local idx_list = {}
    local scroll_idx_list = {}

    -- 1. Find all active items currently playing
    local active_idxs = {}
    for i = 1, #data do
        local r = data[i]
        if pos >= r.start_time and pos <= r.end_time then
            active_idxs[#active_idxs + 1] = i
        end
    end

    if is_playing then
        -- Highlights strictly match active items (so it clears during gaps)
        idx_list = active_idxs
        
        if #active_idxs > 0 then
            scroll_idx_list = active_idxs
        else
            -- Find next item
            local next_idx = nil
            for i = 1, #data do
                if data[i].start_time >= pos then
                    next_idx = i
                    break
                end
            end
            
            -- Find previous item
            local prev_idx = nil
            for i = #data, 1, -1 do
                if data[i].end_time <= pos then
                    prev_idx = i
                    break
                end
            end
            
            local look = autoscroll_lookahead or 2.4
            local rest = autoscroll_rest_pause or 1.5
            if next_idx then
                local dt = data[next_idx].start_time - pos
                if dt >= 0 and dt <= (look + rest) then
                    scroll_idx_list = {next_idx}
                else
                    if prev_idx then
                        scroll_idx_list = {prev_idx}
                    else
                        scroll_idx_list = {1}
                    end
                end
            else
                if prev_idx then
                    scroll_idx_list = {prev_idx}
                end
            end
        end
    else
        -- Stopped mode: fallback to closest item to cursor
        if #active_idxs > 0 then
            idx_list = active_idxs
            scroll_idx_list = active_idxs
        else
            local idx
            for i = 1, #data do
                if pos < data[i].start_time then
                    idx = (i > 1) and (i-1) or 1
                    break
                end
            end
            if not idx then idx = #data end
            idx_list = {idx}
            scroll_idx_list = {idx}
        end
    end

    cached_pos, cached_source_guid, cached_is_playing, cached_line_idx, cached_scroll_idx = pos, source.guid, is_playing, idx_list, scroll_idx_list
    return idx_list, scroll_idx_list
end

local function sync_item_properties()
    if not cur_items_by_track then return end
    local any_changed = false
    for _, track_data in ipairs(cur_items_by_track) do
        local track_id = track_data.track_id
        if reaper.ValidatePtr(track_id, "MediaTrack*") then
            for _, r in ipairs(track_data.items) do
                local it = r.item_ref
                if it and reaper.ValidatePtr(it, "MediaItem*") then
                    local pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
                    local len = reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
                    local raw_color = reaper.GetMediaItemInfo_Value(it, "I_CUSTOMCOLOR") or 0
                    local new_color = math.floor(raw_color) & 0xFFFFFF
                    if math.abs(r.start_time - pos) > 1e-6 or math.abs(r.end_time - (pos + len)) > 1e-6 or r.item_color ~= new_color then
                        r.start_time = pos
                        r.end_time = pos + len
                        r.start_str = format_time(pos)
                        r.end_str = format_time(pos + len)
                        r.item_color = new_color
                        any_changed = true
                    end
                end
            end
            if any_changed then
                table.sort(track_data.items, function(a,b) return a.start_time < b.start_time end)
            end
        end
    end
    if any_changed then
        invalidate_combined_cache()
        get_combo_list()
        calculate_dimensions()
    end
end

local function project_changed()
    proj_name = reaper.GetProjectName(0)
    proj_id   = reaper.EnumProjects(-1)
    proj_guid = tostring(proj_name .. tostring(proj_id):sub(-6))
    local ProjectStateChangeCount = reaper.GetProjectStateChangeCount(0)
    local CountTracks = reaper.CountTracks(0)
    local _, CountMarkers, CountRegions = reaper.CountProjectMarkers(0)
    local text_items_count = 0

    local m_changed = false
    local i_changed = false

    if proj_guid ~= last_proj_guid then
        last_proj_guid = proj_guid
        source_guid = nil  -- reset so auto-select (cyrillic track) runs for the new project
        load_settings()
        return true, true
    elseif ProjectStateChangeCount == last_ProjectStateChangeCount then
        return false, false
    end

    last_ProjectStateChangeCount = ProjectStateChangeCount
    if CountRegions ~= last_CountRegions or CountMarkers ~= last_CountMarkers then
        last_CountRegions = CountRegions
        last_CountMarkers = CountMarkers
        m_changed = true
    end

    for _, track_data in ipairs(cur_items_by_track or {}) do
        local track_id = track_data.track_id
        if track_id and reaper.ValidatePtr(track_id, "MediaTrack*") then
            local current_mute_status = reaper.GetMediaTrackInfo_Value(track_id, "B_MUTE") == 1
            local stored_mute_status = track_data.is_muted
            
            if current_mute_status ~= stored_mute_status then
                i_changed = true
            end
            
            if not current_mute_status then
                text_items_count = text_items_count + reaper.CountTrackMediaItems(track_id)
            end
        end
    end
    
    if CountTracks ~= last_CountTracks then
        last_CountTracks = CountTracks
        i_changed = true
    elseif text_items_count ~= last_text_items_count then
        last_text_items_count = text_items_count
        i_changed = true
    end
    
    local current_BPM = reaper.Master_GetTempo()
    if current_BPM ~= last_BPM then
        last_BPM = current_BPM
        m_changed = true
        i_changed = true
    end
    
    -- Sync item positions and colors (fast path without full re-parse)
    if not i_changed then
        sync_item_properties()
    end
    
    return m_changed, i_changed
end

-- 🪟 Tooltips & Smooth Scrolling
local function tooltip(text)
    if not show_tooltips then return end
    if reaper.ImGui_IsItemHovered(ctx) then
        local now = reaper.time_precise()
        local st = tooltip_state[text]
        if not st then
            tooltip_state[text] = { start = now }
        else
            if now - st.start >= tooltip_delay then
                reaper.ImGui_SetTooltip(ctx, text)
            end
        end
    else
        tooltip_state[text] = nil
    end
end

local function smooth_scroll(target_scroll, divisor)
    local scroll_y = reaper.ImGui_GetScrollY(ctx)
    local scroll_max = reaper.ImGui_GetScrollMaxY(ctx)
    target_scroll = math.max(0, math.min(target_scroll, scroll_max))

    local smooth = divisor or scroll_smooth or 6
    if math.abs(scroll_y - target_scroll) > 0.5 then
        local new_scroll = scroll_y + (target_scroll - scroll_y) / math.max(1, smooth)
        reaper.ImGui_SetScrollY(ctx, new_scroll)
        return true
    else
        reaper.ImGui_SetScrollY(ctx, target_scroll)
        return false
    end
end

local function scroll_to_center(cursor_moved)
    if central_y and ui_dimensions.win_height > 0 then
        local target_scroll = central_y - (ui_dimensions.win_height * (autoscroll_focus or 0.20))
        local scroll_max = reaper.ImGui_GetScrollMaxY(ctx)
        target_scroll = math.max(0, math.min(target_scroll, scroll_max))
        
        local wheel_delta = window_hovered and reaper.ImGui_GetMouseWheel and reaper.ImGui_GetMouseWheel(ctx) or 0
        local mouse_drag = window_hovered and (reaper.ImGui_IsMouseDragging(ctx, 0) or reaper.ImGui_IsMouseDragging(ctx, 1))
        local manual_scroll = (wheel_delta ~= 0) or mouse_drag
        
        if manual_scroll then
            last_manual_scroll_time = cur_time
            target_scroll_y = nil
            snap_freeze_until = 0
        end

        local allow_auto_scroll = (cur_time - last_manual_scroll_time > scroll_delay)

        -- If we are in the post-snap freeze window: keep the position locked, no smooth scroll
        if cur_time < snap_freeze_until then
            reaper.ImGui_SetScrollY(ctx, target_scroll)
            return
        end

        -- Check whether the active line is currently visible in the viewport
        local scroll_y_now = reaper.ImGui_GetScrollY(ctx)
        local view_top    = scroll_y_now
        local view_bottom = scroll_y_now + ui_dimensions.win_height
        local line_visible = (central_y >= view_top) and (central_y <= view_bottom)

        local function do_snap()
            reaper.ImGui_SetScrollY(ctx, target_scroll)
            target_scroll_y = nil
            snap_freeze_until = cur_time + 0.20  -- freeze smooth scroll for 200 ms
        end

        local current_ps = reaper.GetPlayState()
        local is_playing_state = ((current_ps & 1) == 1)
        local smooth_div = is_playing_state and 15.0 or (scroll_smooth or 6)

        if smooth_scroll_enabled and is_playing_state then
            if target_scroll_y then
                if manual_scroll then
                    target_scroll_y = nil
                elseif allow_auto_scroll then
                    if line_visible then
                        -- Line is on screen: smooth-scroll toward the new target
                        target_scroll_y = target_scroll
                        smooth_scroll(target_scroll_y, smooth_div)
                    else
                        -- Line jumped off-screen (e.g. timecode seek): snap instantly
                        do_snap()
                    end
                else
                    if not smooth_scroll(target_scroll_y, smooth_div) then
                        target_scroll_y = nil
                    end
                end
            else
                if allow_auto_scroll then
                    if line_visible then
                        target_scroll_y = target_scroll
                    else
                        -- First activation and line is off-screen: snap immediately
                        do_snap()
                    end
                end
            end
        else
            -- Snap instantly without smooth scroll animation (for stop or if smooth scroll is disabled)
            if cursor_moved or allow_auto_scroll then
                reaper.ImGui_SetScrollY(ctx, target_scroll)
                target_scroll_y = nil
            end
        end
        
    end
end

local function draw_search_highlight(text, search_query, text_col_w)
    local query_lower = utf8lower(search_query or ""):gsub("\204\129", "")
    local norm = tostring(text or ""):gsub("\r\n","\n"):gsub("\r","\n")
    local vlines = {}
    
    if auto_wrap_enabled and (text_col_w or 0) > 0 then
        local function wrap_paragraph(paragraph)
            local lines = {}
            local cur = ""
            local cur_w = 0
            
            for word, space in paragraph:gmatch("(%S+)(%s*)") do
                local segment = word .. space
                local seg_w = reaper.ImGui_CalcTextSize(ctx, segment)
                
                if seg_w > text_col_w and cur == "" then
                    for uchar in segment:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
                        local ww = reaper.ImGui_CalcTextSize(ctx, uchar)
                        if cur_w + ww > text_col_w and cur ~= "" then
                            lines[#lines+1] = cur
                            cur, cur_w = "", 0
                        end
                        cur = cur .. uchar
                        cur_w = cur_w + ww
                    end
                elseif cur_w + seg_w > text_col_w and cur ~= "" then
                    lines[#lines+1] = cur
                    cur, cur_w = segment, seg_w
                else
                    cur = cur .. segment
                    cur_w = cur_w + seg_w
                end
            end
            lines[#lines+1] = cur
            return lines
        end
        
        if ignore_newlines then
            local chunk = norm:gsub("\n", " ")
            local wrapped = wrap_paragraph(chunk)
            for _, ln in ipairs(wrapped) do vlines[#vlines+1] = ln end
        else
            for para in (norm .. "\n"):gmatch("([^\n]*)\n") do
                local wrapped = wrap_paragraph(para)
                for _, ln in ipairs(wrapped) do vlines[#vlines+1] = ln end
            end
            if #vlines == 0 then vlines[1] = "" end
        end
    else
        if ignore_newlines then
            vlines[1] = norm:gsub("\n"," ")
        else
            for ln in (norm .. "\n"):gmatch("([^\n]*)\n") do
                vlines[#vlines+1] = ln
            end
            if #vlines == 0 then vlines[1] = "" end
        end
    end
    
    local start_x, start_y = reaper.ImGui_GetCursorPos(ctx)
    local line_h = reaper.ImGui_GetTextLineHeight(ctx)
    
    for li, line in ipairs(vlines) do
        local y_pos = start_y + (li - 1) * line_h
        reaper.ImGui_SetCursorPos(ctx, start_x, y_pos)
        
        local name_lower = utf8lower(line)
        local clean_name_lower = name_lower:gsub("\204\129", "")
        local s_pos, e_pos = nil, nil
        if query_lower ~= "" then
            s_pos, e_pos = clean_name_lower:find(query_lower, 1, true)
        end
        
        if s_pos then
            local map = get_byte_mapping(line)
            local real_s = map[s_pos]
            local real_e = map[e_pos + 1] - 1
            
            local before = line:sub(1, real_s - 1)
            local match = line:sub(real_s, real_e)
            local after = line:sub(real_e + 1)
            
            reaper.ImGui_Text(ctx, before)
            reaper.ImGui_SameLine(ctx, 0, 0)
            reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Text(), color_settings.search_highlight)
            reaper.ImGui_Text(ctx, match)
            reaper.ImGui_PopStyleColor(ctx)
            reaper.ImGui_SameLine(ctx, 0, 0)
            reaper.ImGui_Text(ctx, after)
        else
            reaper.ImGui_Text(ctx, line)
        end
    end
    
    reaper.ImGui_SetCursorPos(ctx, start_x, start_y + #vlines * line_h)
end

local function draw_segmented_text(ctx, r, active_seg_idx, element_highlight, element_color, text_col_w, element_font_idx, actual_size, pos, future_opacity)
    if not r.segments or #r.segments == 0 then
        reaper.ImGui_Text(ctx, r.name or "")
        return
    end

    -- Split text into runs (words) with segment indices
    local runs = {}
    for si, seg in ipairs(r.segments) do
        local text = seg.name or ""
        -- If it's not the first segment, prepend the joiner
        if si > 1 then
            local prev_seg = r.segments[si - 1]
            local gap = seg.start_time - prev_seg.end_time
            local prev_text = prev_seg.name or ""
            local last_char = prev_text:sub(-1)
            
            local joiner = " "
            if gap >= 10.0 then
                local s = math.max(0, seg.start_time or 0)
                local hh = math.floor(s/3600)
                local mm = math.floor((s%3600)/60)
                local ss = math.floor(s%60)
                local tc = string.format('%02d:%02d:%02d', hh, mm, ss)
                runs[#runs + 1] = { text = " / ", is_divider = true }
                runs[#runs + 1] = { text = tc, is_timecode = true }
                runs[#runs + 1] = { text = " / ", is_divider = true }
            else
                if gap >= 1.0 then
                    joiner = " / "
                else
                    if prev_text:sub(-3) == "..." then
                        joiner = " "
                    elseif last_char:match("[%.%!%?]") then
                        joiner = " / "
                    else
                        joiner = " "
                    end
                end
                
                if joiner == " / " then
                    runs[#runs + 1] = { text = " / ", is_divider = true }
                end
            end
        end
        
        -- Split segment name into words
        for word in text:gmatch("%S+") do
            runs[#runs + 1] = { text = word, seg_idx = si }
        end
    end

    -- Perform wrapping
    local lines = {}
    local current_line = {}
    local current_w = 0
    local space_w = reaper.ImGui_CalcTextSize(ctx, " ")

    for _, run in ipairs(runs) do
        local run_w = reaper.ImGui_CalcTextSize(ctx, run.text)
        
        -- Calculate how much width this run would add to the current line
        local added_w = run_w
        if #current_line > 0 and not run.is_divider and not run.is_timecode and not current_line[#current_line].is_divider and not current_line[#current_line].is_timecode then
            added_w = added_w + space_w
        end
        
        if auto_wrap_enabled and text_col_w > 0 and current_w + added_w > text_col_w and #current_line > 0 then
            -- Wrap line
            lines[#lines + 1] = current_line
            current_line = { run }
            current_w = run_w
        else
            current_line[#current_line + 1] = run
            current_w = current_w + added_w
        end
    end
    if #current_line > 0 then
        lines[#lines + 1] = current_line
    end

    if #lines == 0 then
        reaper.ImGui_Text(ctx, "")
        return
    end

    -- Draw lines using natural Y cursor flow
    local start_x = reaper.ImGui_GetCursorPosX(ctx)

    for li, line_runs in ipairs(lines) do
        if li > 1 then
            reaper.ImGui_SetCursorPosX(ctx, start_x)
        end
        
        for ri, run in ipairs(line_runs) do
            if ri > 1 then
                local prev_run = line_runs[ri - 1]
                local gap = (run.is_divider or run.is_timecode or prev_run.is_divider or prev_run.is_timecode) and 0 or space_w
                reaper.ImGui_SameLine(ctx, 0, gap)
            end
            
            if run.is_divider then
                reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Text(), color_settings.grid or 0x44444488)
                reaper.ImGui_Text(ctx, run.text)
                reaper.ImGui_PopStyleColor(ctx)
            elseif run.is_timecode then
                reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Text(), color_settings.grid or 0x44444488)
                local italic_font, italic_size = get_font(element_font_idx, actual_size, italic_flag)
                reaper.ImGui_PushFont(ctx, italic_font, italic_size)
                reaper.ImGui_Text(ctx, run.text)
                reaper.ImGui_PopFont(ctx)
                reaper.ImGui_PopStyleColor(ctx)
            else
                local col = element_color
                if active_seg_idx and run.seg_idx == active_seg_idx then
                    col = 0xB5D78BFF
                else
                    local seg = r.segments[run.seg_idx]
                    if seg and seg.start_time and pos < seg.start_time then
                        local is_countdown_seg = (seg.start_time - pos <= countdown_highlight_time)
                        if is_countdown_seg then
                            col = 0xD7BF8BFF
                        elseif future_opacity < 1.0 then
                            local rr = (col >> 24) & 0xFF
                            local gg = (col >> 16) & 0xFF
                            local bb = (col >> 8) & 0xFF
                            local aa = col & 0xFF
                            aa = math.floor(aa * future_opacity)
                            col = (rr << 24) | (gg << 16) | (bb << 8) | aa
                        end
                    end
                end
                reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Text(), col)
                reaper.ImGui_Text(ctx, run.text)
                reaper.ImGui_PopStyleColor(ctx)
            end
        end
    end
end

-- 🎨 UI Render parts
local function bottommenu()
    if reaper.ImGui_Button(ctx, str.i_import) then
        local info = debug.getinfo(1, "S")
        local base = (info.source:match("@?(.*[\\/])") or "")
        local p1 = base .. "import_text_items_from_sub.lua"
        local p2 = base .. "create_regions_from_text_items.lua"
        local sub_dir = reaper.GetResourcePath() .. "/Scripts/SubMaster/"
        local alt_p1 = sub_dir .. "import_text_items_from_sub.lua"
        local alt_p2 = sub_dir .. "create_regions_from_text_items.lua"
        
        if reaper.file_exists(p1) then dofile(p1)
        elseif reaper.file_exists(alt_p1) then dofile(alt_p1) end
        if reaper.file_exists(p2) then dofile(p2)
        elseif reaper.file_exists(alt_p2) then dofile(alt_p2) end
    end

    reaper.ImGui_SameLine(ctx, 0, 10)
    if combo_sources[source_idx] then
        _G.SubtitlePrompter_ActiveSourceGuid = combo_sources[source_idx].guid
    else
        _G.SubtitlePrompter_ActiveSourceGuid = nil
    end
    local is_overlay_active = (_G.SubOverlay_Running == true)
    local overlay_button_text = is_overlay_active and str.i_overlay .. " ●" or str.i_overlay
    if reaper.ImGui_Button(ctx, overlay_button_text) then
        if is_overlay_active then
            _G.SubOverlay_CloseRequested = true
        else
            _G.SubOverlay_CloseRequested = nil
            local info = debug.getinfo(1, "S")
            local base = (info.source:match("@?(.*[\\/])") or "")
            local p = base .. "SubOverlay.lua"
            if reaper.file_exists(p) then
                dofile(p)
            end
        end
    end

    reaper.ImGui_SameLine(ctx, 0, 10)
    if reaper.ImGui_Button(ctx, "⟳") then
        invalidate_combined_cache()
        update(true, true)
    end
    
    reaper.ImGui_SameLine(ctx, 0, 10)
    reaper.ImGui_PushItemWidth(ctx, 100)
    local preview = (combo_sources[source_idx] and combo_sources[source_idx].name) or str.i_sources
    if reaper.ImGui_BeginCombo(ctx, "##source_combo", preview) then
        for i, src in ipairs(combo_sources) do
            local selected = (i == source_idx)
            local label = (src.name or ("Source " .. i)) .. "##" .. tostring(src.track_guid or i)
            if reaper.ImGui_Selectable(ctx, label, selected) then
                source_idx = i
                source_guid = src.guid
                calculate_dimensions()
                save_settings()
            end
        end
        reaper.ImGui_EndCombo(ctx)
    end
    reaper.ImGui_PopItemWidth(ctx)

    reaper.ImGui_SameLine(ctx, 0, 10)
    reaper.ImGui_PushItemWidth(ctx, 160)
    local changed, new_search = reaper.ImGui_InputText(ctx, "##search", search, 0)
    if changed then
        search = new_search
    end
    reaper.ImGui_PopItemWidth(ctx)

    reaper.ImGui_SameLine(ctx, 0, 0)
    if reaper.ImGui_Button(ctx, "⌫") then
        search = ""
    end

    -- ⚙ Filter Button
    reaper.ImGui_SameLine(ctx, 0, 0)
    local is_filter_on = filter_roles_active
    if is_filter_on then
        reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), 0x0A84FFFF)
    end
    -- Try to represent the 3-line inverted pyramid filter icon
    if reaper.ImGui_Button(ctx, "▼##filter") then
        reaper.ImGui_OpenPopup(ctx, "filter_popup")
    end
    if is_filter_on then
        reaper.ImGui_PopStyleColor(ctx)
    end
    if reaper.ImGui_IsItemHovered(ctx) then
        reaper.ImGui_SetTooltip(ctx, str.i_filter)
    end

    -- ⚙ Filter Popup
    if reaper.ImGui_BeginPopup(ctx, "filter_popup") then
        -- Gather available roles and map colors to roles
        local avail_roles = {}
        local color_to_roles = {}
        if combo_sources[source_idx] and combo_sources[source_idx].data then
            for _, item in ipairs(combo_sources[source_idx].data) do
                local r = (item.role and item.role ~= "") and item.role or str.i_no_role
                avail_roles[r] = true
                
                local cv = 0
                if item.type == "text_item" then cv = item.item_color or 0
                elseif item.type == "region" or item.type == "marker" then cv = (item.color or 0) & 0xFFFFFF end
                local c = (cv and cv ~= 0) and cv or str.i_default_color
                
                if not color_to_roles[c] then color_to_roles[c] = {} end
                color_to_roles[c][r] = true
            end
        end

        -- Colors Section (Quick Select)
        reaper.ImGui_Text(ctx, str.i_colors)
        reaper.ImGui_Separator(ctx)
        for c, roles_set in pairs(color_to_roles) do
            local label = (c == str.i_default_color) and str.i_default_color or string.format("#%06X", c)
            
            -- Display as a button to toggle roles for this color
            if type(c) == "number" then
                local col_rgba = (c << 8) | 0xFF
                if reaper.ImGui_ColorButton(ctx, "##colorbtn_"..c, col_rgba, reaper.ImGui_ColorEditFlags_NoTooltip(), 18, 18) then
                    -- Select all associated roles
                    for r, _ in pairs(roles_set) do filter_roles[r] = true end
                    row_positions_cache = {}
                    filter_roles_active = true
                end
                reaper.ImGui_SameLine(ctx)
            else
                if reaper.ImGui_Button(ctx, "[+]##colorbtn_none") then
                    for r, _ in pairs(roles_set) do filter_roles[r] = true end
                    row_positions_cache = {}
                    filter_roles_active = true
                end
                reaper.ImGui_SameLine(ctx)
            end
            reaper.ImGui_Text(ctx, label)
        end
        reaper.ImGui_Dummy(ctx, 0, 5)

        -- Roles Section
        reaper.ImGui_Text(ctx, str.i_roles)
        reaper.ImGui_Separator(ctx)
        
        -- Role Search
        reaper.ImGui_PushItemWidth(ctx, 200)
        local changed_rs, new_rs = reaper.ImGui_InputText(ctx, "##role_search", filter_role_search, 0)
        if changed_rs then filter_role_search = new_rs end
        reaper.ImGui_PopItemWidth(ctx)
        
        local rs_lower = utf8lower(filter_role_search or ""):gsub("\204\129", "")
        
        local sorted_roles = {}
        for r, _ in pairs(avail_roles) do
            sorted_roles[#sorted_roles+1] = r
        end
        table.sort(sorted_roles, function(a, b)
            local a_chk = filter_roles[a] or false
            local b_chk = filter_roles[b] or false
            if a_chk ~= b_chk then
                return a_chk -- true comes before false
            end
            local a_l = utf8lower(a):gsub("\204\129", "")
            local b_l = utf8lower(b):gsub("\204\129", "")
            return a_l < b_l
        end)
        
        if reaper.ImGui_BeginChild(ctx, "roles_list", 0, 200, reaper.ImGui_WindowFlags_None()) then
            for _, r in ipairs(sorted_roles) do
                local r_lower = utf8lower(r):gsub("\204\129", "")
                if rs_lower == "" or string.find(r_lower, rs_lower, 1, true) then
                    local checked = filter_roles[r] or false
                    local toggled, new_val = reaper.ImGui_Checkbox(ctx, r .. "##role", checked)
                    if toggled then
                        filter_roles[r] = new_val
                        row_positions_cache = {}
                        -- Recalculate if any role is active
                        filter_roles_active = false
                        for _, v in pairs(filter_roles) do
                            if v then filter_roles_active = true; break end
                        end
                    end
                end
            end
            reaper.ImGui_EndChild(ctx)
        end
        
        reaper.ImGui_Dummy(ctx, 0, 5)
        reaper.ImGui_Separator(ctx)
        if reaper.ImGui_Button(ctx, str.i_clear_filters .. "##clear", -1) then
            filter_roles = {}
            filter_roles_active = false
            filter_role_search = ""
            row_positions_cache = {}
        end

        reaper.ImGui_EndPopup(ctx)
    end

    reaper.ImGui_Dummy(ctx, 0, 2)
end

local function reset_to_defaults()
    font_settings.region.idx = 1
    font_settings.region.scale = 24
    font_settings.item.idx = 1
    font_settings.item.scale = 24
    font_settings.role.idx = 1
    font_settings.role.scale = 15
    
    central_scale = 1.2
    central_scale_enabled = false
    
    color_settings.region.normal = 0xD7D7D7FF
    color_settings.region.highlight = 0xD7CCB1FF
    color_settings.item.normal = 0xD7D7D7FF
    color_settings.item.highlight = 0xD7CCB1FF
    color_settings.role.normal = 0xFFD60AFF
    color_settings.role.highlight = 0xD7CCB1FF
    color_settings.grid = 0x44444455
    color_settings.search_highlight = 0x30D158FF
    
    smooth_scroll_enabled = true
    show_tooltips = true
    show_role_column = true
    role_width_max = 120
    show_grid = true
    autoscroll_focus = 0.20
    autoscroll_lookahead = 2.4
    autoscroll_rest_pause = 1.5
    speech_scroll_range = 40.0
    auto_wrap_enabled = true
    ignore_newlines = true
    auto_update_enabled = true
    progress_enabled = true
    countdown_enabled = true
    padding_left = 120
    padding_right = 120
    merge_actor_lines = true
    break_on_gap = true
    gap_break_threshold = 1.0
    future_opacity = 0.70
    alternate_role_alignment = true
    darken_actor_colors = true
    darken_actor_percent = 45
    sr_sticky_timecode = true
    auto_accent_enabled = true
    countdown_highlight_time = 1.0
    
    calculate_dimensions()
    save_settings()
    invalidate_combined_cache()
    update()
end

local function save_preset_to_file(path)
    local fh = io.open(path, "w")
    if not fh then return false end
    
    fh:write("region_font_idx=" .. tostring(font_settings.region.idx) .. "\n")
    fh:write("region_scale=" .. tostring(font_settings.region.scale) .. "\n")
    fh:write("item_font_idx=" .. tostring(font_settings.item.idx) .. "\n")
    fh:write("item_scale=" .. tostring(font_settings.item.scale) .. "\n")
    fh:write("role_font_idx=" .. tostring(font_settings.role.idx) .. "\n")
    fh:write("role_scale=" .. tostring(font_settings.role.scale) .. "\n")
    fh:write("central_scale=" .. tostring(central_scale) .. "\n")
    fh:write("central_scale_enabled=" .. tostring(central_scale_enabled) .. "\n")
    fh:write("region_color=" .. string.format("%08X", color_settings.region.normal) .. "\n")
    fh:write("region_highlight=" .. string.format("%08X", color_settings.region.highlight) .. "\n")
    fh:write("item_color=" .. string.format("%08X", color_settings.item.normal) .. "\n")
    fh:write("item_highlight=" .. string.format("%08X", color_settings.item.highlight) .. "\n")
    fh:write("role_color=" .. string.format("%08X", color_settings.role.normal) .. "\n")
    fh:write("role_highlight=" .. string.format("%08X", color_settings.role.highlight) .. "\n")
    fh:write("grid_color=" .. string.format("%08X", color_settings.grid) .. "\n")
    fh:write("search_highlight=" .. string.format("%08X", color_settings.search_highlight) .. "\n")
    fh:write("smooth_scroll_enabled=" .. tostring(smooth_scroll_enabled) .. "\n")
    fh:write("show_tooltips=" .. tostring(show_tooltips) .. "\n")
    fh:write("show_roles=" .. tostring(show_role_column) .. "\n")
    fh:write("role_width_max=" .. tostring(role_width_max) .. "\n")
    fh:write("show_grid=" .. tostring(show_grid) .. "\n")
    fh:write("autoscroll_focus=" .. tostring(autoscroll_focus) .. "\n")
    fh:write("autoscroll_lookahead=" .. tostring(autoscroll_lookahead) .. "\n")
    fh:write("autoscroll_rest_pause=" .. tostring(autoscroll_rest_pause) .. "\n")
    fh:write("speech_scroll_range=" .. tostring(speech_scroll_range) .. "\n")
    fh:write("auto_wrap_enabled=" .. tostring(auto_wrap_enabled) .. "\n")
    fh:write("ignore_newlines=" .. tostring(ignore_newlines) .. "\n")
    fh:write("auto_update_enabled=" .. tostring(auto_update_enabled) .. "\n")
    fh:write("progress_enabled=" .. tostring(progress_enabled) .. "\n")
    fh:write("countdown_enabled=" .. tostring(countdown_enabled) .. "\n")
    fh:write("padding_left=" .. tostring(padding_left) .. "\n")
    fh:write("padding_right=" .. tostring(padding_right) .. "\n")
    fh:write("merge_actor_lines=" .. tostring(merge_actor_lines) .. "\n")
    fh:write("break_on_gap=" .. tostring(break_on_gap) .. "\n")
    fh:write("gap_break_threshold=" .. tostring(gap_break_threshold) .. "\n")
    fh:write("future_opacity=" .. tostring(future_opacity) .. "\n")
    fh:write("alternate_role_alignment=" .. tostring(alternate_role_alignment) .. "\n")
    fh:write("darken_colors=" .. tostring(darken_actor_colors) .. "\n")
    fh:write("darken_actor_percent=" .. tostring(darken_actor_percent) .. "\n")
    fh:write("sr_sticky_timecode=" .. tostring(sr_sticky_timecode) .. "\n")
    fh:write("auto_accent_enabled=" .. tostring(auto_accent_enabled) .. "\n")
    fh:write("countdown_highlight_time=" .. tostring(countdown_highlight_time) .. "\n")
    
    fh:close()
    return true
end

local function load_preset_from_file(path)
    local fh = io.open(path, "r")
    if not fh then return false end
    
    local preset_data = {}
    for line in fh:lines() do
        if not line:match("^%s*#") and line:match("=") then
            local k, v = line:match("^%s*([^=]+)=(.+)$")
            if k and v then
                preset_data[k:gsub("^%s*(.-)%s*$", "%1")] = v:gsub("^%s*(.-)%s*$", "%1")
            end
        end
    end
    fh:close()
    
    local function parse_bool(val, default_val)
        if val == nil or val == "" then return default_val end
        return (val == "true")
    end
    
    local function parse_num(val, fallback)
        if val == nil or val == "" then return fallback end
        return tonumber(val) or fallback
    end
    
    local function parse_color(val, fallback)
        if val == nil or val == "" then return fallback end
        return tonumber(val, 16) or fallback
    end

    if preset_data.region_font_idx then font_settings.region.idx = parse_num(preset_data.region_font_idx, font_settings.region.idx) end
    if preset_data.region_scale then font_settings.region.scale = parse_num(preset_data.region_scale, font_settings.region.scale) end
    if preset_data.item_font_idx then font_settings.item.idx = parse_num(preset_data.item_font_idx, font_settings.item.idx) end
    if preset_data.item_scale then font_settings.item.scale = parse_num(preset_data.item_scale, font_settings.item.scale) end
    if preset_data.role_font_idx then font_settings.role.idx = parse_num(preset_data.role_font_idx, font_settings.role.idx) end
    if preset_data.role_scale then font_settings.role.scale = parse_num(preset_data.role_scale, font_settings.role.scale) end
    
    if preset_data.central_scale then central_scale = parse_num(preset_data.central_scale, central_scale) end
    if preset_data.central_scale_enabled then central_scale_enabled = parse_bool(preset_data.central_scale_enabled, central_scale_enabled) end
    
    if preset_data.region_color then color_settings.region.normal = parse_color(preset_data.region_color, color_settings.region.normal) end
    if preset_data.region_highlight then color_settings.region.highlight = parse_color(preset_data.region_highlight, color_settings.region.highlight) end
    color_settings.item.normal = color_settings.region.normal
    color_settings.item.highlight = color_settings.region.highlight
    if preset_data.role_color then color_settings.role.normal = parse_color(preset_data.role_color, color_settings.role.normal) end
    if preset_data.role_highlight then color_settings.role.highlight = parse_color(preset_data.role_highlight, color_settings.role.highlight) end
    if preset_data.grid_color then color_settings.grid = parse_color(preset_data.grid_color, color_settings.grid) end
    if preset_data.search_highlight then color_settings.search_highlight = parse_color(preset_data.search_highlight, color_settings.search_highlight) end
    
    if preset_data.smooth_scroll_enabled then smooth_scroll_enabled = parse_bool(preset_data.smooth_scroll_enabled, smooth_scroll_enabled) end
    if preset_data.show_tooltips then show_tooltips = parse_bool(preset_data.show_tooltips, show_tooltips) end
    if preset_data.show_roles then show_role_column = parse_bool(preset_data.show_roles, show_role_column) end
    if preset_data.role_width_max then role_width_max = parse_num(preset_data.role_width_max, role_width_max) end
    if preset_data.show_grid then show_grid = parse_bool(preset_data.show_grid, show_grid) end
    
    if preset_data.autoscroll_focus then autoscroll_focus = parse_num(preset_data.autoscroll_focus, autoscroll_focus) end
    if preset_data.autoscroll_lookahead then autoscroll_lookahead = parse_num(preset_data.autoscroll_lookahead, autoscroll_lookahead) end
    if preset_data.autoscroll_rest_pause then autoscroll_rest_pause = parse_num(preset_data.autoscroll_rest_pause, autoscroll_rest_pause) end
    if preset_data.speech_scroll_range then speech_scroll_range = parse_num(preset_data.speech_scroll_range, speech_scroll_range) end
    
    if preset_data.auto_wrap_enabled then auto_wrap_enabled = parse_bool(preset_data.auto_wrap_enabled, auto_wrap_enabled) end
    if preset_data.ignore_newlines then ignore_newlines = parse_bool(preset_data.ignore_newlines, ignore_newlines) end
    if preset_data.auto_update_enabled then auto_update_enabled = parse_bool(preset_data.auto_update_enabled, auto_update_enabled) end
    if preset_data.progress_enabled then progress_enabled = parse_bool(preset_data.progress_enabled, progress_enabled) end
    if preset_data.countdown_enabled then countdown_enabled = parse_bool(preset_data.countdown_enabled, countdown_enabled) end
    
    if preset_data.padding_left then padding_left = parse_num(preset_data.padding_left, padding_left) end
    if preset_data.padding_right then padding_right = parse_num(preset_data.padding_right, padding_right) end
    
    if preset_data.merge_actor_lines then merge_actor_lines = parse_bool(preset_data.merge_actor_lines, merge_actor_lines) end
    if preset_data.break_on_gap then break_on_gap = parse_bool(preset_data.break_on_gap, break_on_gap) end
    if preset_data.gap_break_threshold then gap_break_threshold = parse_num(preset_data.gap_break_threshold, gap_break_threshold) end
    if preset_data.future_opacity then future_opacity = parse_num(preset_data.future_opacity, future_opacity) end
    if preset_data.alternate_role_alignment then alternate_role_alignment = parse_bool(preset_data.alternate_role_alignment, alternate_role_alignment) end
    if preset_data.darken_colors then darken_actor_colors = parse_bool(preset_data.darken_colors, darken_actor_colors) end
    if preset_data.darken_actor_percent then darken_actor_percent = parse_num(preset_data.darken_actor_percent, darken_actor_percent) end
    if preset_data.sr_sticky_timecode then sr_sticky_timecode = parse_bool(preset_data.sr_sticky_timecode, sr_sticky_timecode) end
    if preset_data.auto_accent_enabled then auto_accent_enabled = parse_bool(preset_data.auto_accent_enabled, auto_accent_enabled) end
    if preset_data.countdown_highlight_time then countdown_highlight_time = parse_num(preset_data.countdown_highlight_time, countdown_highlight_time) end
    
    font_settings.item.idx = font_settings.region.idx
    font_settings.item.scale = font_settings.region.scale
    
    calculate_dimensions()
    save_settings()
    invalidate_combined_cache()
    update()
    return true
end

local function context_menu()
    if reaper.ImGui_BeginPopup(ctx, "ctx_menu") then
        local ch = 0
        local function add_change(changed, new_value)
            if changed then ch = ch + 1 end
            return new_value
        end

        -- 1. Copy row text to clipboard
        if selected_row_for_menu then
            if reaper.ImGui_MenuItem(ctx, str.c_copy_text or "Copy line text to clipboard") then
                local r = selected_row_for_menu
                local clip_txt = (r.role and r.role ~= "") and string.format("[%s] %s", r.role, r.name) or r.name
                reaper.ImGui_SetClipboardText(ctx, clip_txt)
                selected_row_for_menu = nil
            end
            reaper.ImGui_Separator(ctx)
        end

        -- 2. Fonts Submenu
        if reaper.ImGui_BeginMenu(ctx, str.c_menu_fonts or "Fonts Settings") then
            reaper.ImGui_PushItemWidth(ctx, 140)
            
            -- Text Setup
            reaper.ImGui_Text(ctx, "Text:")
            if reaper.ImGui_BeginCombo(ctx, "##region_font", font_names[font_settings.region.idx]) then
                for i, name in ipairs(font_names) do
                    if reaper.ImGui_Selectable(ctx, name, i == font_settings.region.idx) then
                        local new_idx = add_change(i, i)
                        font_settings.region.idx = new_idx
                        font_settings.item.idx = new_idx
                    end
                end
                reaper.ImGui_EndCombo(ctx)
            end
            tooltip("Font for displaying region and item text lines")
            local changed, new_scale = reaper.ImGui_InputInt(ctx, "##region_scale", font_settings.region.scale, 1, 5)
            if changed then
                new_scale = math.max(10, math.min(100, new_scale))
                font_settings.region.scale = add_change(true, new_scale)
                font_settings.item.scale = new_scale
            end
            reaper.ImGui_SameLine(ctx)
            if reaper.ImGui_Button(ctx, "R##region_scale") then
                local res = add_change(true, 24)
                font_settings.region.scale = res
                font_settings.item.scale = res
            end
            tooltip("Font size for regions and items")

            -- Roles Setup
            if show_role_column then
                reaper.ImGui_Separator(ctx)
                reaper.ImGui_Text(ctx, str.c_roles)
                if reaper.ImGui_BeginCombo(ctx, "##role_font", font_names[font_settings.role.idx]) then
                    for i, name in ipairs(font_names) do
                        if reaper.ImGui_Selectable(ctx, name, i == font_settings.role.idx) then
                            font_settings.role.idx = add_change(i, i)
                        end
                    end
                    reaper.ImGui_EndCombo(ctx)
                end
                tooltip(str.t_role_font)
                local changed_role, new_role_scale = reaper.ImGui_InputInt(ctx, "##role_scale", font_settings.role.scale, 1, 5)
                if changed_role then
                    font_settings.role.scale = add_change(true, math.max(10, math.min(100, new_role_scale)))
                end
                reaper.ImGui_SameLine(ctx)
                if reaper.ImGui_Button(ctx, "R##role_scale") then
                    font_settings.role.scale = add_change(true, 15)
                end
                tooltip(str.t_role_scale)
            end

            -- Magnifying options
            reaper.ImGui_Separator(ctx)
            central_scale_enabled = add_change(reaper.ImGui_Checkbox(ctx, str.c_central_scale, central_scale_enabled or false))
            tooltip(str.t_central_scale_title)
            if central_scale_enabled then
                local changed_central, new_central = reaper.ImGui_InputDouble(ctx, "##central_scale", central_scale, 0.05, 0.1, "%.2f")
                if changed_central then
                    central_scale = add_change(true, math.max(1.0, math.min(2.5, new_central)))
                end
                tooltip(str.t_central_scale)
            end

            reaper.ImGui_PopItemWidth(ctx)
            reaper.ImGui_EndMenu(ctx)
        end

        -- 3. View Settings Submenu
        if reaper.ImGui_BeginMenu(ctx, str.c_menu_view or "View Settings") then
            reaper.ImGui_PushItemWidth(ctx, 140)

            show_role_column = add_change(reaper.ImGui_Checkbox(ctx, str.c_show_roles, show_role_column))
            tooltip(str.t_show_roles)
            if show_role_column then
                alternate_role_alignment = add_change(reaper.ImGui_Checkbox(ctx, str.c_alternate_alignment or "Alternate role alignment", alternate_role_alignment))
                tooltip(str.t_alternate_alignment)
                
                reaper.ImGui_Text(ctx, str.c_role_max_width or "Max role width")
                reaper.ImGui_PushItemWidth(ctx, 100)
                local changed_rw, val_rw = reaper.ImGui_InputInt(ctx, "##role_max_width_input", role_width_max, 0, 0)
                reaper.ImGui_PopItemWidth(ctx)
                role_width_max = add_change(changed_rw, math.max(40, math.min(1000, val_rw)))
                tooltip(str.t_role_max_width)
            end

            reaper.ImGui_Separator(ctx)
            smooth_scroll_enabled = add_change(reaper.ImGui_Checkbox(ctx, str.c_smooth_scroll, smooth_scroll_enabled))
            tooltip(str.t_smooth_scroll)
            if smooth_scroll_enabled then
                reaper.ImGui_Text(ctx, str.c_autoscroll_focus or "Autoscroll focus:")
                local current_focus_label = string.format("%d%%", math.floor(autoscroll_focus * 100 + 0.5))
                local predefined_labels = {
                    { val = 0.00, label = "Absolute Top" },
                    { val = 0.10, label = str.c_focus_top or "Top" },
                    { val = 0.15, label = str.c_focus_sm or "SubtMgr" },
                    { val = 0.25, label = str.c_focus_third or "Upper Third" },
                    { val = 0.33, label = str.c_focus_onethird or "One Third" },
                    { val = 0.50, label = str.c_focus_center or "Center" },
                    { val = 0.66, label = "Two Thirds" },
                    { val = 0.75, label = "Lower Third" },
                    { val = 1.00, label = "Bottom" }
                }
                for _, p in ipairs(predefined_labels) do
                    if math.abs(autoscroll_focus - p.val) < 0.01 then
                        current_focus_label = current_focus_label .. " (" .. p.label .. ")"
                        break
                    end
                end
                
                if reaper.ImGui_BeginCombo(ctx, "##focus_combo", current_focus_label) then
                    local options = {0.00, 0.10, 0.15, 0.20, 0.25, 0.33, 0.40, 0.50, 0.60, 0.66, 0.75, 0.80, 0.90, 1.00}
                    for _, val in ipairs(options) do
                        local lbl = string.format("%d%%", math.floor(val * 100 + 0.5))
                        for _, p in ipairs(predefined_labels) do
                            if math.abs(val - p.val) < 0.01 then
                                lbl = lbl .. " (" .. p.label .. ")"
                                break
                            end
                        end
                        if reaper.ImGui_Selectable(ctx, lbl, math.abs(autoscroll_focus - val) < 0.01) then
                            autoscroll_focus = add_change(val, val)
                        end
                    end
                    reaper.ImGui_EndCombo(ctx)
                end
                tooltip(str.t_autoscroll_focus)
                
                reaper.ImGui_Text(ctx, str.c_autoscroll_lookahead or "Pre-scroll lookahead:")
                local changed_la, new_la = reaper.ImGui_InputDouble(ctx, "##autoscroll_lookahead", autoscroll_lookahead, 0.1, 0.5, "%.1fs")
                if changed_la then
                    autoscroll_lookahead = add_change(true, math.max(0.0, math.min(10.0, new_la)))
                end
                tooltip(str.t_autoscroll_lookahead)

                reaper.ImGui_Text(ctx, str.c_autoscroll_rest_pause or "Rest pause before replica:")
                local changed_rp, new_rp = reaper.ImGui_InputDouble(ctx, "##autoscroll_rest_pause", autoscroll_rest_pause, 0.1, 0.5, "%.1fs")
                if changed_rp then
                    autoscroll_rest_pause = add_change(true, math.max(0.0, math.min(10.0, new_rp)))
                end
                tooltip(str.t_autoscroll_rest_pause)

                reaper.ImGui_Text(ctx, str.c_speech_scroll_range or "Speech scroll range:")
                local changed_sr, new_sr = reaper.ImGui_InputDouble(ctx, "##speech_scroll_range", speech_scroll_range, 1.0, 5.0, "%.0f%%")
                if changed_sr then
                    speech_scroll_range = add_change(true, math.max(0.0, math.min(100.0, new_sr)))
                end
                tooltip(str.t_speech_scroll_range)
            end
            show_grid = add_change(reaper.ImGui_Checkbox(ctx, str.c_show_grid or "Show Grid", show_grid))
            tooltip(str.t_show_grid)
            auto_wrap_enabled = add_change(reaper.ImGui_Checkbox(ctx, str.c_auto_wrap, auto_wrap_enabled))
            tooltip(str.t_auto_wrap)
            
            local old_ignore_newlines = ignore_newlines
            ignore_newlines = add_change(reaper.ImGui_Checkbox(ctx, str.c_ignore_newlines, ignore_newlines))
            tooltip(str.t_ignore_newlines)
            if old_ignore_newlines ~= ignore_newlines then
                invalidate_combined_cache()
                update()
            end

            local old_merge_actor_lines = merge_actor_lines
            local old_break_on_gap = break_on_gap
            merge_actor_lines = add_change(reaper.ImGui_Checkbox(ctx, str.c_merge_actor_lines or "Merge actor lines", merge_actor_lines))
            tooltip(str.t_merge_actor_lines)
            
            if merge_actor_lines then
                break_on_gap = add_change(reaper.ImGui_Checkbox(ctx, str.c_break_on_gap or "Break on gap", break_on_gap))
                tooltip(str.t_break_on_gap)
            end
            
            if old_merge_actor_lines ~= merge_actor_lines or old_break_on_gap ~= break_on_gap then
                invalidate_combined_cache()
                update()
            end

            auto_update_enabled = add_change(reaper.ImGui_Checkbox(ctx, str.c_auto_update, auto_update_enabled))
            tooltip(str.t_auto_update)

            if not auto_update_enabled then
                if reaper.ImGui_Button(ctx, str.c_force_update) then
                    invalidate_combined_cache()
                    update(true, true)
                end
            end

            reaper.ImGui_Separator(ctx)
            show_tooltips = add_change(reaper.ImGui_Checkbox(ctx, str.c_show_tooltips, show_tooltips))
            tooltip(str.t_show_tooltips)

            reaper.ImGui_Separator(ctx)
            progress_enabled = add_change(reaper.ImGui_Checkbox(ctx, str.c_progress_bar or "Active line progress", progress_enabled))
            tooltip(str.t_progress_bar or "Show progress bar under active subtitle's time")
            countdown_enabled = add_change(reaper.ImGui_Checkbox(ctx, str.c_countdown_bar or "Countdown progress", countdown_enabled))
            tooltip(str.t_countdown_bar or "Show countdown bar until next subtitle starts")
            if countdown_enabled then
                reaper.ImGui_PushItemWidth(ctx, 140)
                local changed_cht, new_cht = reaper.ImGui_InputDouble(ctx, "##countdown_highlight_time", countdown_highlight_time, 0.1, 0.5, "%.1fs")
                if changed_cht then
                    countdown_highlight_time = add_change(true, math.max(0.0, math.min(10.0, new_cht)))
                end
                reaper.ImGui_PopItemWidth(ctx)
                reaper.ImGui_SameLine(ctx)
                if reaper.ImGui_Button(ctx, "R##countdown_highlight_time") then
                    countdown_highlight_time = add_change(true, 1.0)
                end
                tooltip(str.t_countdown_highlight_time or "Time in seconds before subtitle starts to highlight its timecode with countdown color")
            end
            sr_sticky_timecode = add_change(reaper.ImGui_Checkbox(ctx, str.c_sticky_timecode or "Sticky timecode", sr_sticky_timecode))
            tooltip(str.t_sticky_timecode or "Keep the timecode of the active subtitle pinned at the top when scrolling")
            
            local old_auto_accent = auto_accent_enabled
            auto_accent_enabled = add_change(reaper.ImGui_Checkbox(ctx, str.c_auto_accent or "Auto-accent (stress)", auto_accent_enabled))
            tooltip(str.t_auto_accent or "Automatically put stress accent marks on capitalized vowels inside words (e.g. RimUru -> Риму́ру)")
            if old_auto_accent ~= auto_accent_enabled then
                invalidate_combined_cache()
                update()
            end

            reaper.ImGui_PopItemWidth(ctx)
            reaper.ImGui_EndMenu(ctx)
        end

        -- 4. Colors Submenu
        if reaper.ImGui_BeginMenu(ctx, str.c_menu_colors or "Colors Settings") then
            reaper.ImGui_PushItemWidth(ctx, 140)
            
            local function color_edit(label, val)
                local changed
                changed, val = reaper.ImGui_ColorEdit4(
                    ctx, label, val,
                    reaper.ImGui_ColorEditFlags_NoInputs() | reaper.ImGui_ColorEditFlags_AlphaBar()
                )
                return add_change(changed, val)
            end
            
            if reaper.ImGui_TreeNode(ctx, (str.c_group_regions_items or "Regions & Items") .. "##color_regions_items") then
                local col_changed = false
                local new_normal = color_edit(str.c_region_color or "Normal color", color_settings.region.normal)
                local new_highlight = color_edit(str.c_region_highlight or "Highlight color", color_settings.region.highlight)
                if new_normal ~= color_settings.region.normal or new_highlight ~= color_settings.region.highlight then
                    color_settings.region.normal     = new_normal
                    color_settings.region.highlight = new_highlight
                    color_settings.item.normal       = new_normal
                    color_settings.item.highlight   = new_highlight
                end
                reaper.ImGui_TreePop(ctx)
            end

            if reaper.ImGui_TreeNode(ctx, (str.c_group_other or "Other") .. "##color_other") then
                if show_grid then
                    color_settings.grid          = color_edit(str.c_grid_color or "Grid color", color_settings.grid)
                end
                color_settings.search_highlight = color_edit(str.c_search_highlight, color_settings.search_highlight)
                reaper.ImGui_Separator(ctx)
                darken_actor_colors = add_change(reaper.ImGui_Checkbox(ctx, str.c_darken_colors or "Darken actor colors", darken_actor_colors))
                tooltip(str.t_darken_colors)
                if darken_actor_colors then
                    reaper.ImGui_PushItemWidth(ctx, 140)
                    local changed, new_pct = reaper.ImGui_InputInt(ctx, str.c_darken_percent or "Darken amount (%)", darken_actor_percent, 1, 5)
                    if changed then
                        darken_actor_percent = add_change(changed, math.max(0, math.min(100, new_pct)))
                    end
                    reaper.ImGui_PopItemWidth(ctx)
                    reaper.ImGui_SameLine(ctx)
                    if reaper.ImGui_Button(ctx, "R##darken_percent") then
                        darken_actor_percent = add_change(true, 45)
                    end
                    tooltip(str.t_darken_percent)
                end
                reaper.ImGui_Separator(ctx)
                reaper.ImGui_Text(ctx, str.c_future_opacity or "Future text opacity")
                reaper.ImGui_PushItemWidth(ctx, 140)
                local changed, new_op = reaper.ImGui_InputDouble(ctx, "##future_opacity", future_opacity, 0.05, 0.1, "%.2f")
                if changed then
                    future_opacity = add_change(changed, math.max(0.0, math.min(1.0, new_op)))
                end
                reaper.ImGui_PopItemWidth(ctx)
                reaper.ImGui_SameLine(ctx)
                if reaper.ImGui_Button(ctx, "R##future_opacity") then
                    future_opacity = add_change(true, 0.70)
                end
                tooltip(str.t_future_opacity)
                reaper.ImGui_TreePop(ctx)
            end
            
            reaper.ImGui_Separator(ctx)
            if reaper.ImGui_Button(ctx, str.c_reset_colors or "Reset Colors to Default") then
                color_settings.region.normal     = 0xD7D7D7FF
                color_settings.region.highlight = 0xD7CCB1FF
                color_settings.item.normal       = 0xD7D7D7FF
                color_settings.item.highlight   = 0xD7CCB1FF
                color_settings.role.normal       = 0xFFD60AFF
                color_settings.role.highlight   = 0xD7CCB1FF
                color_settings.grid             = 0x44444455
                color_settings.search_highlight = 0x30D158FF
                save_settings()
                calculate_dimensions()
                ch = ch + 1
            end

            reaper.ImGui_PopItemWidth(ctx)
            reaper.ImGui_EndMenu(ctx)
        end

        -- 5. Paddings Submenu
        if reaper.ImGui_BeginMenu(ctx, str.c_menu_paddings or "Padding Settings") then
            local max_padding = math.floor(ui_dimensions.win_width / 2) - 20
            if max_padding < 0 then max_padding = 0 end
            
            -- Left Padding
            reaper.ImGui_Text(ctx, str.c_padding_left or "Left padding")
            reaper.ImGui_PushItemWidth(ctx, 100)
            local changed_il, val_il = reaper.ImGui_InputInt(ctx, "##pad_l_input", padding_left, 0, 0)
            if changed_il then
                padding_left = add_change(changed_il, math.max(0, math.min(max_padding, val_il)))
            end
            reaper.ImGui_PopItemWidth(ctx)
            tooltip(str.t_padding_left)
            
            -- Right Padding
            reaper.ImGui_Text(ctx, str.c_padding_right or "Right padding")
            reaper.ImGui_PushItemWidth(ctx, 100)
            local changed_ir, val_ir = reaper.ImGui_InputInt(ctx, "##pad_r_input", padding_right, 0, 0)
            if changed_ir then
                padding_right = add_change(changed_ir, math.max(0, math.min(max_padding, val_ir)))
            end
            reaper.ImGui_PopItemWidth(ctx)
            tooltip(str.t_padding_right)
            
            reaper.ImGui_EndMenu(ctx)
        end

        -- 6. Presets and Reset Submenu
        if reaper.ImGui_BeginMenu(ctx, "Presets & Defaults") then
            -- Reset button
            if reaper.ImGui_MenuItem(ctx, "Reset to Default") then
                reset_to_defaults()
            end
            reaper.ImGui_Separator(ctx)
            
            -- Save Preset button
            if reaper.ImGui_MenuItem(ctx, "Save Preset...") then
                local retval, preset_name = reaper.GetUserInputs("Save Preset", 1, "Preset Name:", "")
                if retval and preset_name ~= "" then
                    preset_name = preset_name:gsub("[^%w%s%-_]", "")
                    if preset_name ~= "" then
                        local filename = "SubPrompter_preset_" .. preset_name .. ".cfg"
                        local preset_path = script_dir .. filename
                        save_preset_to_file(preset_path)
                    end
                end
            end
            
            -- Load Preset submenu
            if reaper.ImGui_BeginMenu(ctx, "Load Preset") then
                local found_any = false
                local idx_enum = 0
                while true do
                    local file = reaper.EnumerateFiles(script_dir, idx_enum)
                    if not file then break end
                    local p_name = file:match("^SubPrompter_preset_(.+)%.cfg$")
                    if p_name then
                        found_any = true
                        if reaper.ImGui_MenuItem(ctx, p_name) then
                            load_preset_from_file(script_dir .. file)
                        end
                    end
                    idx_enum = idx_enum + 1
                end
                if not found_any then
                    reaper.ImGui_MenuItem(ctx, "(No presets found)", nil, false, false)
                end
                reaper.ImGui_EndMenu(ctx)
            end
            
            -- Delete Preset submenu
            if reaper.ImGui_BeginMenu(ctx, "Delete Preset") then
                local found_any = false
                local idx_enum = 0
                while true do
                    local file = reaper.EnumerateFiles(script_dir, idx_enum)
                    if not file then break end
                    local p_name = file:match("^SubPrompter_preset_(.+)%.cfg$")
                    if p_name then
                        found_any = true
                        if reaper.ImGui_MenuItem(ctx, p_name) then
                            local preset_path = script_dir .. file
                            os.remove(preset_path)
                        end
                    end
                    idx_enum = idx_enum + 1
                end
                if not found_any then
                    reaper.ImGui_MenuItem(ctx, "(No presets found)", nil, false, false)
                end
                reaper.ImGui_EndMenu(ctx)
            end
            
            reaper.ImGui_EndMenu(ctx)
        end

        if ch > 0 then
            calculate_dimensions()
            save_settings()
        end

        reaper.ImGui_EndPopup(ctx)
    else
        want_context_menu = false
    end
end

local function draw_list()
    local central_count = 0
    central_y = nil

    local current_win_w = ui_dimensions.win_width
    local current_guid = src and src.guid or "none"
    if last_drawn_win_w ~= current_win_w or last_drawn_search ~= search or last_drawn_guid ~= current_guid then
        row_positions_cache = {}
        last_drawn_win_w = current_win_w
        last_drawn_search = search
        last_drawn_guid = current_guid
    end

    display_data = apply_filters(src.data, search)
    local pos = ((ps & 1) == 1) and playhead or cursor
    local is_playing = ((ps & 1) == 1)
    local idx_list, scroll_idx_list = get_current_indices(pos, {data = display_data, kind = src.kind, guid = src.guid}, is_playing)
    
    local idx_set = {}
    if idx_list then
        for _, idx in ipairs(idx_list) do
            idx_set[idx] = true
        end
    end

    local scroll_set = {}
    if scroll_idx_list then
        for _, idx in ipairs(scroll_idx_list) do
            scroll_set[idx] = true
        end
    end
    
    -- Smooth lookahead interpolation during gaps
    if is_playing and (#idx_list == 0) and scroll_idx_list and #scroll_idx_list == 1 then
        local next_idx = scroll_idx_list[1]
        local next_item = display_data[next_idx]
        local look = autoscroll_lookahead or 2.4
        local rest = autoscroll_rest_pause or 1.5
        local total_look = look + rest
        
        if next_item and next_item.start_time and pos >= (next_item.start_time - total_look) and pos < next_item.start_time then
            local prev_idx = nil
            for i = next_idx - 1, 1, -1 do
                if display_data[i] then
                    prev_idx = i
                    break
                end
            end
            
            if prev_idx and row_positions_cache[prev_idx] and row_positions_cache[next_idx] then
                local pos_prev = row_positions_cache[prev_idx]
                local pos_next = row_positions_cache[next_idx]
                local range = (speech_scroll_range or 40.0) / 100.0
                
                local p_prev_max = 0.5 + range / 2
                local prev_target_center = pos_prev.y + pos_prev.h * p_prev_max
                
                local p_next_min = 0.5 - range / 2
                local next_target_center = pos_next.y + pos_next.h * p_next_min
                
                local gap = total_look
                local prev_item = display_data[prev_idx]
                if prev_item and prev_item.end_time and next_item.start_time then
                    gap = next_item.start_time - prev_item.end_time
                end
                
                local look_start = next_item.start_time - total_look
                local look_active = look
                
                if gap < total_look and prev_item and prev_item.end_time then
                    look_start = prev_item.end_time
                    look_active = look * (gap / total_look)
                end
                
                local progress = 1.0
                if look_active > 0 then
                    progress = (pos - look_start) / look_active
                end
                progress = math.max(0, math.min(1, progress))
                
                -- Smooth easing function (easeInOutCubic) to make the prescroll much less sharp
                local eased_progress = progress < 0.5 
                    and 4 * progress * progress * progress 
                    or 1 - ((-2 * progress + 2) ^ 3) / 2
                    
                central_y = prev_target_center + (next_target_center - prev_target_center) * eased_progress
            end
        end
    end

    if #display_data == 0 then
        return
    end

    -- Determine base styles
    local base_font_idx, base_scale, base_color, base_highlight
    if src.kind == "regions" or src.kind == "markers" then
        base_font_idx, base_scale, base_color, base_highlight = font_settings.region.idx, font_settings.region.scale, color_settings.region.normal, color_settings.region.highlight
    else
        base_font_idx, base_scale, base_color, base_highlight = font_settings.item.idx, font_settings.item.scale, color_settings.item.normal, color_settings.item.highlight
    end
    
    -- Calculate effective paddings dynamically shrinking to preserve content width
    local pad_l = padding_left or 10
    local pad_r = padding_right or 10
    local min_text_width = 500
    local min_content_width = ui_dimensions.time_width + (show_role_column and (ui_dimensions.role_width + ui_dimensions.space_width) or 0) + ui_dimensions.space_width + min_text_width
    
    local total_pad = pad_l + pad_r
    if ui_dimensions.win_width < min_content_width + total_pad then
        local deficit = (min_content_width + total_pad) - ui_dimensions.win_width
        if total_pad > 0 then
            local shrink_l = deficit * (pad_l / total_pad)
            local shrink_r = deficit * (pad_r / total_pad)
            pad_l = math.max(0, pad_l - shrink_l)
            pad_r = math.max(0, pad_r - shrink_r)
        end
    end

    local max_padding = math.floor(ui_dimensions.win_width / 2) - 20
    if max_padding < 0 then max_padding = 0 end
    pad_l = math.min(pad_l, max_padding)
    pad_r = math.min(pad_r, max_padding)

    -- Grouping state for role cells
    local group_start_y = 0
    local group_role_str = ""
    local group_is_current = false
    local group_bg_col = nil
    local group_zebra_state = false
    
    local current_zebra_state = false
    local last_shading_key = nil
    
    local current_alignment = "left"
    local prev_align_role = nil

    for i, r in ipairs(display_data) do
        local time, line = r.start_str, (r.name or "")
        local is_current = idx_set[i]
        
        local prev_r = (i > 1) and display_data[i-1] or nil
        local next_r = (i < #display_data) and display_data[i+1] or nil
        
        -- Merge based purely on role text
        local is_same_role_as_prev = prev_r and prev_r.type == "text_item" and r.type == "text_item" and r.role and r.role ~= "" and prev_r.role and prev_r.role ~= "" and r.role == prev_r.role
        local is_same_role_as_next = next_r and next_r.type == "text_item" and r.type == "text_item" and r.role and r.role ~= "" and next_r.role and next_r.role ~= "" and r.role == next_r.role
        
        local is_first_in_group = not is_same_role_as_prev
        local is_last_in_group = not is_same_role_as_next
        
        local element_font_idx, element_scale, element_color, element_highlight = base_font_idx, base_scale, base_color, base_highlight
        if src.kind == "combined" then
            if r.type == "region" or r.type == "marker" then
                element_font_idx = font_settings.region.idx
                element_scale = font_settings.region.scale
                element_color = color_settings.region.normal
                element_highlight = color_settings.region.highlight
            elseif r.type == "text_item" then
                element_font_idx = font_settings.item.idx
                element_scale = font_settings.item.scale
                element_color = color_settings.item.normal
                element_highlight = color_settings.item.highlight
            end
        end
        
        local element_central_scale = central_scale_enabled and (element_scale * central_scale) or element_scale
        local role_scale_fact = central_scale_enabled and (font_settings.role.scale * central_scale) or font_settings.role.scale
        
        local x1, y1 = reaper.ImGui_GetCursorPos(ctx)
        local screen_x, screen_y = reaper.ImGui_GetCursorScreenPos(ctx)
        
        local current_x = x1 + pad_l
        local content_screen_x = screen_x + pad_l

        -- ── Item/Region color: collect native color for role cell background ──
        local row_bg_col = nil  -- packed ImGui RGBA32, or nil if no custom color
        do
            local native = 0
            if r.type == "text_item" then
                native = r.item_color or 0
            elseif r.type == "region" or r.type == "marker" then
                native = (r.color or 0) & 0xFFFFFF
            end
            
            local shading_key = (r.role and r.role ~= "") and ("role_" .. r.role) or ("color_" .. tostring(native))
            if shading_key ~= last_shading_key then
                current_zebra_state = not current_zebra_state
                last_shading_key = shading_key
            end
            
            if native ~= 0 then
                local rr, gg, bb = reaper.ColorFromNative(native)
                if darken_actor_colors then
                    local factor = 1.0 - (darken_actor_percent / 100.0)
                    rr = math.floor(rr * factor)
                    gg = math.floor(gg * factor)
                    bb = math.floor(bb * factor)
                end
                -- Opaque/near-opaque so the role cell is clearly colored
                local alpha = is_current and 1.0 or 0.85
                -- ReaImGui uses RRGGBBAA packing (same as all color_settings in this script)
                row_bg_col = ((rr & 0xFF) << 24) |
                             ((gg & 0xFF) << 16) |
                             ((bb & 0xFF) << 8)  |
                             math.floor(alpha * 255 + 0.5)
            end
        end
        -- ─────────────────────────────────────────────────────────────────────

        local estimated_h = element_scale * 1.5 + 8
        local row_h = row_positions_cache[i] and row_positions_cache[i].h or estimated_h
        local is_visible = true
        local scroll_y = reaper.ImGui_GetScrollY(ctx)
        local win_h = ui_dimensions.win_height
        if win_h > 0 then
            if y1 + row_h < scroll_y - 400 or y1 > scroll_y + win_h + 400 then
                is_visible = false
            end
        end

        repeat
            if not is_visible then
                if show_role_column then
                    if is_first_in_group then
                        group_start_y = screen_y
                        group_role_str = (r.role or "")
                        group_is_current = is_current
                        group_bg_col = row_bg_col
                        group_zebra_state = current_zebra_state
                        
                        if alternate_role_alignment and (r.role or "") ~= "" then
                            if prev_align_role and (r.role or "") ~= prev_align_role then
                                current_alignment = (current_alignment == "left") and "right" or "left"
                            end
                        else
                            current_alignment = "left"
                        end
                        if (r.role or "") ~= "" then
                            prev_align_role = r.role
                        end
                    else
                        if is_current then
                            group_is_current = true
                            if row_bg_col then group_bg_col = row_bg_col end
                        end
                    end
                end
                reaper.ImGui_SetCursorPos(ctx, x1, y1)
                reaper.ImGui_Dummy(ctx, 1, row_h)
                
                if scroll_set[i] and not central_y then
                    local p = 0.5
                    if r.start_time and r.end_time then
                        local duration = r.end_time - r.start_time
                        if duration > 0 then p = (pos - r.start_time) / duration end
                    end
                    p = math.max(0, math.min(1, p))
                    local range = (speech_scroll_range or 40.0) / 100.0
                    local p_min = 0.5 - range / 2
                    local p_max = 0.5 + range / 2
                    p = p_min + p * (p_max - p_min)
                    central_y = y1 + row_h * p
                end
                break
            end

        -- Apply primary styling
        local current_size = is_current and element_central_scale or element_scale
        local element_font, actual_size = get_font(element_font_idx, current_size)
        reaper.ImGui_PushFont(ctx, element_font, actual_size)
        
        if is_current then
            central_count = central_count + 1
            reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Text(), element_highlight)
        else
            reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Text(), element_color)
        end

        -- Determine text column starting position
        local text_x = current_x + ui_dimensions.time_width + ui_dimensions.space_width
        if show_role_column then
            local role_str = (r.role and r.role ~= "") and r.role or ""
            
            if is_first_in_group then
                group_start_y = screen_y
                group_role_str = role_str
                group_is_current = is_current
                group_bg_col = row_bg_col
                group_zebra_state = current_zebra_state
                
                if alternate_role_alignment and (r.role or "") ~= "" then
                    if prev_align_role and (r.role or "") ~= prev_align_role then
                        current_alignment = (current_alignment == "left") and "right" or "left"
                    end
                else
                    current_alignment = "left"
                end
                if (r.role or "") ~= "" then
                    prev_align_role = r.role
                end
            else
                if is_current then
                    group_is_current = true
                    if row_bg_col then group_bg_col = row_bg_col end
                end
            end
            
            -- We advance text_x, but we defer drawing the background and text
            -- until after the row height is known.
            text_x = text_x + ui_dimensions.role_width + ui_dimensions.space_width
        end

        local wrap_pos_x = ui_dimensions.win_width - pad_r
        wrap_pos_x = wrap_pos_x - 15 -- Safe margin for vertical scrollbar
        if wrap_pos_x < text_x + 50 then
            wrap_pos_x = text_x + 50
        end

        if auto_wrap_enabled then
            reaper.ImGui_PushTextWrapPos(ctx, wrap_pos_x)
        end
    
        -- 1. Draw Main Subtitle Text first
        reaper.ImGui_SetCursorPos(ctx, text_x, y1)
        local text_col_w = wrap_pos_x - text_x
        if search and search ~= "" then
            draw_search_highlight(line, search, text_col_w)
        else
            if merge_actor_lines and r.segments and #r.segments > 0 then
                -- Determine active segment index for highlighting (if any)
                local active_seg_idx = nil
                if is_current then
                    for si, seg in ipairs(r.segments) do
                        if pos >= seg.start_time and pos <= seg.end_time then
                            active_seg_idx = si
                            break
                        end
                    end
                end
                draw_segmented_text(ctx, r, active_seg_idx, element_highlight, element_color, text_col_w, element_font_idx, actual_size, pos, future_opacity)
            else
                local is_future = r.start_time and (pos < r.start_time)
                local is_countdown = is_future and (r.start_time - pos <= countdown_highlight_time)
                local col = element_color
                
                if is_current then
                    col = 0xB5D78BFF
                elseif is_countdown then
                    col = 0xD7BF8BFF
                elseif is_future and future_opacity < 1.0 then
                    local rr = (col >> 24) & 0xFF
                    local gg = (col >> 16) & 0xFF
                    local bb = (col >> 8) & 0xFF
                    local aa = col & 0xFF
                    aa = math.floor(aa * future_opacity)
                    col = (rr << 24) | (gg << 16) | (bb << 8) | aa
                end
                reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Text(), col)
                reaper.ImGui_Text(ctx, line)
                reaper.ImGui_PopStyleColor(ctx)
            end
        end

        reaper.ImGui_PopStyleColor(ctx)
        reaper.ImGui_PopFont(ctx)
        
        if auto_wrap_enabled then
            reaper.ImGui_PopTextWrapPos(ctx)
        end

        local x2, y2 = reaper.ImGui_GetCursorPos(ctx)
        row_h = y2 - y1

        -- 2. Draw Time (Timecode) at computed/sticky position
        reaper.ImGui_PushFont(ctx, element_font, actual_size)
        local is_future = r.start_time and (pos < r.start_time)
        local is_countdown = is_future and (r.start_time - pos <= countdown_highlight_time)
        
        local timecode_col = element_color
        if is_current then
            timecode_col = 0xB5D78BFF
        elseif is_countdown then
            timecode_col = 0xD7BF8BFF
        end

        if is_future and not is_countdown and future_opacity < 1.0 and not is_current then
            local rr = (timecode_col >> 24) & 0xFF
            local gg = (timecode_col >> 16) & 0xFF
            local bb = (timecode_col >> 8) & 0xFF
            local aa = timecode_col & 0xFF
            aa = math.floor(aa * future_opacity)
            timecode_col = (rr << 24) | (gg << 16) | (bb << 8) | aa
        end
        reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Text(), timecode_col)

        local time_w, time_h = reaper.ImGui_CalcTextSize(ctx, time)
        local time_cell_h = time_h + 8

        if row_h < time_cell_h then
            row_h = time_cell_h
            y2 = y1 + row_h
        end

        local time_y = y1
        if sr_sticky_timecode and is_current then
            local scroll_y = reaper.ImGui_GetScrollY(ctx)
            time_y = math.max(y1, math.min(y2 - time_cell_h, scroll_y))
        end

        reaper.ImGui_SetCursorPos(ctx, current_x, time_y)
        reaper.ImGui_Text(ctx, time)
        
        -- Draw Progress Bars
        if (progress_enabled or countdown_enabled) then
            local min_x, min_y = reaper.ImGui_GetItemRectMin(ctx)
            local max_x, max_y = reaper.ImGui_GetItemRectMax(ctx)
            local tc_w = max_x - min_x
            local bar_h = 4
            local bar_y = max_y + 2
            local draw_list = reaper.ImGui_GetWindowDrawList(ctx)
            
            -- Playback progress bar for active item
            if progress_enabled and pos >= r.start_time and pos < r.end_time then
                local duration = r.end_time - r.start_time
                if duration > 0 then
                    local progress = (pos - r.start_time) / duration
                    progress = math.max(0.0, math.min(1.0, progress))
                    reaper.ImGui_DrawList_AddRectFilled(draw_list, min_x, bar_y, min_x + tc_w * progress, bar_y + bar_h, 0xB5D78BFF)
                end
            -- Countdown bar for upcoming item
            elseif countdown_enabled and pos < r.start_time then
                local prev_end = (i > 1) and display_data[i-1].end_time or nil
                if prev_end and pos >= prev_end then
                    local gap = r.start_time - prev_end
                    if gap >= 1.0 then
                        local remaining = r.start_time - pos
                        local ratio = remaining / gap
                        local fill_ratio = 1.0 - ratio
                        if fill_ratio > 0 and fill_ratio <= 1.0 then
                            local is_countdown = (r.start_time - pos <= countdown_highlight_time)
                            local bar_color = 0xD7BF8BFF
                            if not is_countdown then
                                local rr = (element_color >> 24) & 0xFF
                                local gg = (element_color >> 16) & 0xFF
                                local bb = (element_color >> 8) & 0xFF
                                local aa = element_color & 0xFF
                                if future_opacity < 1.0 then
                                    aa = math.floor(aa * future_opacity)
                                end
                                bar_color = (rr << 24) | (gg << 16) | (bb << 8) | aa
                            end
                            reaper.ImGui_DrawList_AddRectFilled(draw_list, max_x - tc_w * fill_ratio, bar_y, max_x, bar_y + bar_h, bar_color)
                        end
                    end
                end
            end
        end

        reaper.ImGui_PopStyleColor(ctx)
        reaper.ImGui_PopFont(ctx)

        -- Restore cursor position to x1, y2
        reaper.ImGui_SetCursorPos(ctx, x1, y2)

        -- Draw alternating row background (Zebra striping) over the text column
        if current_zebra_state then
            local zebra_dl = reaper.ImGui_GetWindowDrawList(ctx)
            local zebra_color = 0x80808012 -- Very faint grey tint
            
            if show_role_column then
                local v_line1_x = content_screen_x + ui_dimensions.time_width + (ui_dimensions.space_width / 2)
                local v_line2_x = content_screen_x + ui_dimensions.time_width + ui_dimensions.space_width + ui_dimensions.role_width + (ui_dimensions.space_width / 2)
                
                -- Draw zebra for Time column
                reaper.ImGui_DrawList_AddRectFilled(
                    zebra_dl,
                    content_screen_x, screen_y,
                    v_line1_x, screen_y + row_h,
                    zebra_color
                )
                
                -- Draw zebra for Text column
                reaper.ImGui_DrawList_AddRectFilled(
                    zebra_dl,
                    v_line2_x, screen_y,
                    screen_x + ui_dimensions.win_width - pad_r, screen_y + row_h,
                    zebra_color
                )
            else
                reaper.ImGui_DrawList_AddRectFilled(
                    zebra_dl,
                    content_screen_x, screen_y,
                    screen_x + ui_dimensions.win_width - pad_r, screen_y + row_h,
                    zebra_color
                )
            end
        end

        if show_role_column then
            -- Draw the role background and text if this is the last row in the group
            if is_last_in_group then
                local role_cell_x = content_screen_x + ui_dimensions.time_width + ui_dimensions.space_width / 2
                local role_cell_w = ui_dimensions.role_width + ui_dimensions.space_width
                local role_bg_dl = reaper.ImGui_GetWindowDrawList(ctx)
                
                local group_end_y = screen_y + row_h
                
                -- Draw Zebra striping for the entire group block first to ensure light background when no color is set
                if group_zebra_state then
                    local zebra_color = 0x80808012 -- Very faint grey tint
                    reaper.ImGui_DrawList_AddRectFilled(
                        role_bg_dl,
                        role_cell_x,               group_start_y,
                        role_cell_x + role_cell_w, group_end_y,
                        zebra_color
                    )
                end
                
                -- Draw ONE single rectangle for the entire group block to avoid alpha overlap seams
                if group_bg_col then
                    reaper.ImGui_DrawList_AddRectFilled(
                        role_bg_dl,
                        role_cell_x,               group_start_y,
                        role_cell_x + role_cell_w, group_end_y,
                        group_bg_col
                    )
                end
                
                local role_text_x = content_screen_x + ui_dimensions.time_width + ui_dimensions.space_width
                
                local role_color_val = element_color
                
                local role_wrap_w = ui_dimensions.role_width
                local max_size = group_is_current and role_scale_fact or font_settings.role.scale
                local used_size = max_size
                local lines = {}
                local line_h = 0
                
                local fits_single_line = false
                for s = max_size, math.max(6, max_size - 2), -1 do
                    local f, actual_s = get_font(font_settings.role.idx, s)
                    reaper.ImGui_PushFont(ctx, f, actual_s)
                    local tw = reaper.ImGui_CalcTextSize(ctx, group_role_str)
                    if tw <= role_wrap_w then
                        used_size = s
                        lines = { group_role_str }
                        line_h = reaper.ImGui_GetTextLineHeight(ctx)
                        reaper.ImGui_PopFont(ctx)
                        fits_single_line = true
                        break
                    end
                    reaper.ImGui_PopFont(ctx)
                end
                
                if not fits_single_line then
                    for s = max_size, math.max(6, max_size - 2), -1 do
                        local f, actual_s = get_font(font_settings.role.idx, s)
                        reaper.ImGui_PushFont(ctx, f, actual_s)
                        line_h = reaper.ImGui_GetTextLineHeight(ctx)
                        
                        lines = wrap_text_by_words_and_chars(ctx, group_role_str, role_wrap_w)
                        
                        reaper.ImGui_PopFont(ctx)
                        
                        local total_h = #lines * line_h
                        if total_h <= (group_end_y - group_start_y) or s == math.max(6, max_size - 2) then
                            used_size = s
                            break
                        end
                    end
                end
                
                local r_font, actual_r_size = get_font(font_settings.role.idx, used_size)
                reaper.ImGui_PushFont(ctx, r_font, actual_r_size)
                local total_h = #lines * line_h
                local start_y = group_start_y + (group_end_y - group_start_y) / 2 - total_h / 2
                
                for li, line_str in ipairs(lines) do
                    local tw = reaper.ImGui_CalcTextSize(ctx, line_str)
                    local draw_x = role_text_x
                    if current_alignment == "right" then
                        draw_x = role_text_x + role_wrap_w - tw
                    end
                    reaper.ImGui_DrawList_AddText(role_bg_dl, draw_x, start_y + (li-1)*line_h, role_color_val, line_str)
                end
                
                reaper.ImGui_PopFont(ctx)
            end
        end

        if scroll_set[i] and not central_y then
            local p = 0.5
            if r.start_time and r.end_time then
                local duration = r.end_time - r.start_time
                if duration > 0 then
                    p = (pos - r.start_time) / duration
                end
            end
            p = math.max(0, math.min(1, p))
            
            -- Apply speech scroll range compression
            local range = (speech_scroll_range or 40.0) / 100.0
            local p_min = 0.5 - range / 2
            local p_max = 0.5 + range / 2
            p = p_min + p * (p_max - p_min)
            
            central_y = y1 + row_h * p
        end
        
        if show_grid then
            local draw_list = reaper.ImGui_GetWindowDrawList(ctx)
            local grid_color = color_settings.grid or 0x44444455
            
            -- Horizontal line at the bottom of the row
            if show_role_column and not is_last_in_group then
                local v_line1_x = content_screen_x + ui_dimensions.time_width + (ui_dimensions.space_width / 2)
                local v_line2_x = content_screen_x + ui_dimensions.time_width + ui_dimensions.space_width + ui_dimensions.role_width + (ui_dimensions.space_width / 2)
                
                -- Time column
                reaper.ImGui_DrawList_AddLine(draw_list, content_screen_x, screen_y + row_h, v_line1_x, screen_y + row_h, grid_color)
                -- Text column
                reaper.ImGui_DrawList_AddLine(draw_list, v_line2_x, screen_y + row_h, screen_x + ui_dimensions.win_width - pad_r, screen_y + row_h, grid_color)
            else
                reaper.ImGui_DrawList_AddLine(draw_list, content_screen_x, screen_y + row_h, screen_x + ui_dimensions.win_width - pad_r, screen_y + row_h, grid_color)
            end
            
            -- Left vertical border
            reaper.ImGui_DrawList_AddLine(draw_list, content_screen_x, screen_y, content_screen_x, screen_y + row_h, grid_color)
            
            -- Right vertical border
            reaper.ImGui_DrawList_AddLine(draw_list, screen_x + ui_dimensions.win_width - pad_r, screen_y, screen_x + ui_dimensions.win_width - pad_r, screen_y + row_h, grid_color)
            
            -- Vertical line separating Timecode and Role (or Text if Role column is hidden)
            local v_line1_x = content_screen_x + ui_dimensions.time_width + (ui_dimensions.space_width / 2)
            reaper.ImGui_DrawList_AddLine(draw_list, v_line1_x, screen_y, v_line1_x, screen_y + row_h, grid_color)
            
            if show_role_column then
                -- Vertical line separating Role and Text
                local v_line2_x = content_screen_x + ui_dimensions.time_width + ui_dimensions.space_width + ui_dimensions.role_width + (ui_dimensions.space_width / 2)
                reaper.ImGui_DrawList_AddLine(draw_list, v_line2_x, screen_y, v_line2_x, screen_y + row_h, grid_color)
            end
            
            -- Top horizontal border for the first item
            if i == 1 then
                reaper.ImGui_DrawList_AddLine(draw_list, content_screen_x, screen_y, screen_x + ui_dimensions.win_width - pad_r, screen_y, grid_color)
            end
        end
        
        -- Row trigger overlay
        reaper.ImGui_SetCursorPos(ctx, x1, y1)
        if reaper.ImGui_InvisibleButton(ctx, "##row_"..i, -1, row_h) then
            local seek_time = r.start_time or 0
            if merge_actor_lines and r.segments and #r.segments > 1 then
                -- Determine which segment was clicked based on mouse X position
                local mouse_x = reaper.ImGui_GetMousePos(ctx)
                local screen_text_x = screen_x + text_x
                local relative_click_x = mouse_x - screen_text_x
                
                local total_w = 0
                local clicked_seg_idx = 1
                for si, seg in ipairs(r.segments) do
                    local seg_w = reaper.ImGui_CalcTextSize(ctx, seg.name or "")
                    if si > 1 then
                        seg_w = seg_w + reaper.ImGui_CalcTextSize(ctx, " / ")
                    end
                    total_w = total_w + seg_w
                    if relative_click_x <= total_w then
                        clicked_seg_idx = si
                        break
                    end
                end
                seek_time = r.segments[clicked_seg_idx].start_time
            end
            reaper.SetEditCurPos(seek_time, true, true)
        end
        if reaper.ImGui_IsItemClicked(ctx, 1) then
            selected_row_for_menu = r
            row_clicked_right = true
            reaper.ImGui_OpenPopup(ctx, "ctx_menu")
            want_context_menu = true
        end
        
        until true

        -- Cache row position and height for smooth lookahead interpolation
        row_positions_cache[i] = { y = y1, h = row_h }
    end
end

-- ================= KEY PASSTHROUGH =================
local keymap_file_path = script_dir .. 'SubtitleManagerKeys.cfg'
local key_token_actions = { SPACE = 40044 }

local possible_tokens = {"SPACE", "TAB", "BACKSPACE", "NUMENTER", "NUMMULT", "NUMPLUS", "NUMMINUS", "SLASH", "EQUAL", "COMMA", "PERIOD", "SEMICOLON", "LBRACKET", "RBRACKET", "APOSTROPHE", "BACKTICK"}
for i=0, 25 do table.insert(possible_tokens, string.char(65+i)) end
for i=0, 9 do table.insert(possible_tokens, "NUM"..tostring(i)) end

local function token_to_imgui_key(token)
    local keys = {
        SPACE = reaper.ImGui_Key_Space(),
        TAB = reaper.ImGui_Key_Tab(),
        BACKSPACE = reaper.ImGui_Key_Backspace(),
        NUMENTER = reaper.ImGui_Key_KeypadEnter(),
        NUMMULT = reaper.ImGui_Key_KeypadMultiply(),
        NUMPLUS = reaper.ImGui_Key_KeypadAdd(),
        NUMMINUS = reaper.ImGui_Key_KeypadSubtract(),
        SLASH = reaper.ImGui_Key_Slash(),
        EQUAL = reaper.ImGui_Key_Equal(),
        COMMA = reaper.ImGui_Key_Comma(),
        PERIOD = reaper.ImGui_Key_Period(),
        SEMICOLON = reaper.ImGui_Key_Semicolon(),
        LBRACKET = reaper.ImGui_Key_LeftBracket(),
        RBRACKET = reaper.ImGui_Key_RightBracket(),
        APOSTROPHE = reaper.ImGui_Key_Apostrophe(),
        BACKTICK = reaper.ImGui_Key_GraveAccent(),
    }
    if #token == 1 and token >= 'A' and token <= 'Z' then
        return reaper.ImGui_Key_A() + (token:byte() - 65)
    end
    if token:match("^NUM(%d)$") then
        local digit = tonumber(token:match("^NUM(%d)$"))
        return reaper.ImGui_Key_Keypad0() + digit
    end
    return keys[token]
end

local function trim(s) return (s:gsub('^%s+',''):gsub('%s+$','')) end

local function parse_value(raw)
    if not raw or raw == '' then return nil end
    if raw:find('|',1,true) then
        local t = {}
        for part in raw:gmatch('[^|]+') do
            part = trim(part)
            local n = tonumber(part)
            table.insert(t, n or part)
        end
        return t
    end
    local n = tonumber(raw)
    return n or raw
end

local function load_keymap_file()
    if keymap_file_path == "" then return end
    local fh = io.open(keymap_file_path, 'r')
    if not fh then return end
    for line in fh:lines() do
        if not line:match('^%s*#') and line:match('=') then
            local k,v = line:match('^%s*([^=]+)=(.+)$')
            if k and v then
                k = trim(k); v = trim(v)
                local parsed = parse_value(v)
                if parsed ~= nil then
                    key_token_actions[k] = parsed
                end
            end
        end
    end
    fh:close()
end

local function save_keymap_file()
    if keymap_file_path == "" then return end
    local fh = io.open(keymap_file_path, 'w')
    if not fh then return end
    fh:write('# Subtitle Manager key mappings\n')
    fh:write('# Format: TOKEN=CommandID|_NamedCommand|... (multiple separated by |)\n')
    fh:write('# SPACE and ESC can be omitted. ESC is not mapped.\n')
    fh:write('# Arrows ← → are reserved for subtitle navigation\n')
    fh:write('#\n')
    local keys = {}
    for k,_ in pairs(key_token_actions) do table.insert(keys,k) end
    table.sort(keys)
    for _,k in ipairs(keys) do
        if k ~= 'ESC' then
            local v = key_token_actions[k]
            if v ~= nil then
                local function serialize_value(val)
                    local t = type(val)
                    if t == 'number' then return tostring(val) end
                    if t == 'string' then return val end
                    if t == 'table' then
                        local parts = {}
                        for _,sub in ipairs(val) do table.insert(parts, tostring(sub)) end
                        return table.concat(parts, '|')
                    end
                    return ''
                end
                fh:write(k .. '=' .. serialize_value(v) .. '\n\n')
            end
        end
    end
    fh:close()
end

local function exec_action_value(v)
    if not v then return end
    local t = type(v)
    if t == 'number' then
        if v > 0 then reaper.Main_OnCommand(v,0) end
    elseif t == 'string' then
        local cid = reaper.NamedCommandLookup(v)
        if cid and cid > 0 then reaper.Main_OnCommand(cid,0) end
    elseif t == 'table' then
        for _,sub in ipairs(v) do exec_action_value(sub) end
    end
end

load_keymap_file()

local function PlaybackPrev()
    local pos = reaper.GetPlayPosition()
    if (reaper.GetPlayState() & 1) == 0 then pos = reaper.GetCursorPosition() end
    for i = #display_data, 1, -1 do
        local r = display_data[i]
        if r.start_time and r.start_time < pos - 0.1 then
            reaper.SetEditCurPos(r.start_time, true, true)
            return
        end
    end
end

local function PlaybackNext()
    local pos = reaper.GetPlayPosition()
    if (reaper.GetPlayState() & 1) == 0 then pos = reaper.GetCursorPosition() end
    for i, r in ipairs(display_data) do
        if r.start_time and r.start_time > pos + 0.1 then
            reaper.SetEditCurPos(r.start_time, true, true)
            return
        end
    end
end

local function handle_keyboard_events()
    if not reaper.ImGui_IsWindowFocused(ctx, reaper.ImGui_FocusedFlags_RootAndChildWindows()) then return end
    if reaper.ImGui_IsAnyItemActive(ctx) then return end
    
    if reaper.ImGui_IsKeyPressed(ctx, reaper.ImGui_Key_LeftArrow(), true) then
        PlaybackPrev()
    elseif reaper.ImGui_IsKeyPressed(ctx, reaper.ImGui_Key_RightArrow(), true) then
        PlaybackNext()
    end
    
    for _, token in ipairs(possible_tokens) do
        local key = token_to_imgui_key(token)
        if key and reaper.ImGui_IsKeyPressed(ctx, key, false) then
            local act = key_token_actions[token]
            if act then
                exec_action_value(act)
            elseif token ~= 'SPACE' and token ~= 'ESC' then
                local prompt_title = 'Bind key'
                local ok, ret = reaper.GetUserInputs(prompt_title, 1, 'Command ID or _NamedCommand for '..token..':', '')
                if ok and ret and ret ~= '' then
                    local maybe_num = tonumber(ret)
                    key_token_actions[token] = maybe_num or ret
                    save_keymap_file()
                    exec_action_value(key_token_actions[token])
                end
            end
        end
    end
end
-- =======================================================

local function debug_window()
    reaper.ImGui_SetNextWindowSize(ctx, 300, 200, reaper.ImGui_Cond_Always())
    local visible, open = reaper.ImGui_Begin(ctx, "Debug Info", true)
    if visible then
        reaper.ImGui_Text(ctx, "Project: " .. tostring(proj_name) .. " [" .. tostring(proj_guid) .. "]")
        reaper.ImGui_Text(ctx, "Tracks: " .. tostring(reaper.CountTracks(0)) .. ", Regions: " .. tostring(reaper.CountProjectMarkers(0)))
        reaper.ImGui_Text(ctx, "Source: " .. tostring((combo_sources[source_idx] and combo_sources[source_idx].name) or "nil"))
        reaper.ImGui_Text(ctx, "Cursor: " .. string.format("%.3f", cursor) .. ", Playhead: " .. string.format("%.3f", playhead) .. ", State: " .. tostring(ps))
        reaper.ImGui_Text(ctx, "Items by track: " .. tostring(#cur_items_by_track) .. ", Regions: " .. tostring(#cur_regions))
        reaper.ImGui_Text(ctx, "Combined cache valid: " .. tostring(combined_cache_valid))
    end
    reaper.ImGui_End(ctx)
end

local last_frame_time = 0
local last_settings_sync_time = 0
local last_project_check_time = 0
local last_cursor_pos = 0
local last_cursor_move_time = 0

local safe_loop

-- 🚦 Main Application Loop
local function loop()
    if not reaper.ImGui_ValidatePtr(ctx, 'ImGui_Context*') then return end
    row_clicked_right = false
    cursor = reaper.GetCursorPosition()
    playhead = reaper.GetPlayPosition()
    ps = reaper.GetPlayState()
    cur_time = reaper.time_precise()
    
    local cursor_moved = (cursor ~= last_cursor_pos)
    if cursor_moved then
        last_cursor_pos = cursor
        last_cursor_move_time = cur_time
    end
    
    local is_playing = ((ps & 1) == 1)
    last_frame_time = cur_time
    
    -- Check shared settings from overlay periodically
    if cur_time - last_settings_sync_time > 1.0 then
        last_settings_sync_time = cur_time
        local changed = false
        
        -- Bidirectional source sync
        local ov_guid = _G.SubtitleOverlay_ActiveSourceGuid
        if ov_guid and combo_sources[source_idx] and ov_guid ~= combo_sources[source_idx].guid then
            for i, src in ipairs(combo_sources) do
                if src.guid == ov_guid then
                    source_idx = i
                    source_guid = ov_guid
                    changed = true
                    break
                end
            end
        end
        
        local over_accent = reaper.GetExtState("SubOverlay", "auto_accent_enabled")
        if over_accent ~= "" then
            local new_val = (over_accent == "true")
            if new_val ~= auto_accent_enabled then
                auto_accent_enabled = new_val
                changed = true
            end
        end
        
        local over_ignore_nl = reaper.GetExtState("SubOverlay", "ignore_newlines")
        if over_ignore_nl ~= "" then
            local new_val = (over_ignore_nl == "true")
            if new_val ~= ignore_newlines then
                ignore_newlines = new_val
                changed = true
            end
        end
        
        local over_font_idx = reaper.GetExtState("SubOverlay", "current_font_index")
        if over_font_idx ~= "" then
            local new_idx = tonumber(over_font_idx) or 1
            if new_idx ~= font_settings.region.idx then
                font_settings.region.idx = new_idx
                font_settings.item.idx = new_idx
                changed = true
            end
        end
        
        local over_font_scale = reaper.GetExtState("SubOverlay", "font_scale")
        if over_font_scale ~= "" then
            local new_scale = tonumber(over_font_scale) or 24
            if new_scale ~= font_settings.region.scale then
                font_settings.region.scale = new_scale
                font_settings.item.scale = new_scale
                changed = true
            end
        end
        
        if changed then
            calculate_dimensions()
            invalidate_combined_cache()
            update()
        end
    end
    
    -- Project change tracking throttling (every 200ms instead of every frame)
    if auto_update_enabled and cur_time - last_project_check_time >= 0.2 then
        last_project_check_time = cur_time
        local m_changed, i_changed = project_changed()
        if m_changed or i_changed then
            invalidate_combined_cache()
            update(m_changed, i_changed)
        end
    end

    local ui_font, ui_sz = get_font(1, 14)
    reaper.ImGui_PushFont(ctx, ui_font, ui_sz)
    
    -- Style colors for matching dark theme and removing bright system buttons
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(),        0x2C2C2EFF)
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonHovered(), 0x3A3A3CFF)
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonActive(),  0x0A84FFFF)
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_FrameBg(),       0x2A2A2CFF)
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_FrameBgHovered(),0x353538FF)
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_FrameBgActive(), 0x404043FF)
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Header(),        0x2C2C2EFF)
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_HeaderHovered(), 0x0A84FFFF)
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_HeaderActive(),  0x0A84FF80)
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_PopupBg(),       0x1C1C1EFF)
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Border(),        0x3A3A3CFF)

    reaper.ImGui_SetNextWindowSize(ctx, 700, 450, reaper.ImGui_Cond_FirstUseEver())
    reaper.ImGui_SetNextWindowPos(ctx, 300, 200, reaper.ImGui_Cond_FirstUseEver())
    local window_flags = reaper.ImGui_WindowFlags_NoScrollbar() | reaper.ImGui_WindowFlags_NoScrollWithMouse()
    local visible, open = reaper.ImGui_Begin(ctx, TITLE, true, window_flags)
    if visible then
        -- Calculate bottom menu height to reserve space
        local bottom_h = reaper.ImGui_GetFrameHeightWithSpacing(ctx) + 4

        if reaper.ImGui_BeginChild(ctx, "child", 0, -bottom_h, 0) then
            ui_dimensions.win_width, ui_dimensions.win_height = reaper.ImGui_GetWindowSize(ctx)
            window_hovered = reaper.ImGui_IsWindowHovered(ctx)
            
            src = combo_sources[source_idx]
            if src then
                draw_list()
            else
                reaper.ImGui_TextWrapped(ctx, str.i_empty)
            end

            scroll_to_center(cursor_moved)

            if window_hovered and reaper.ImGui_IsMouseClicked(ctx, 1) then
                if not row_clicked_right then
                    selected_row_for_menu = nil
                end
                reaper.ImGui_OpenPopup(ctx, "ctx_menu")
                want_context_menu = true
            end
            if want_context_menu then context_menu() end

            reaper.ImGui_EndChild(ctx)
        end

        bottommenu()
        
        handle_keyboard_events()
        
        if debug_mode then
            debug_window()
        end
    end
    reaper.ImGui_End(ctx)
    
    reaper.ImGui_PopStyleColor(ctx, 11)
    reaper.ImGui_PopFont(ctx)
    if open then reaper.defer(safe_loop) end
end

function safe_loop()
    local ok, err = xpcall(loop, debug.traceback)
    if not ok then
        reaper.ShowMessageBox(tostring(err), "SubPrompter Error", 0)
        local f = io.open(reaper.GetResourcePath() .. "/Scripts/SubMaster/subprompter_crash.txt", "w")
        if f then
            f:write(tostring(err))
            f:close()
        end
    end
end

load_settings()
load_language_strings(lang)
update()
reaper.defer(safe_loop)
