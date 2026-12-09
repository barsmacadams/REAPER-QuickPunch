--[[
    Sub Overlay
]]

if not reaper.ImGui_CreateContext then
    reaper.ShowMessageBox("ReaImGui not found. Install ReaImGui.", "Error", 0)
    return
end

local ctx = reaper.ImGui_CreateContext("SubOverlay")
local win_X, win_Y, win_w, win_h = 500, 500, 500, 300
local win_open = true
local close_requested = false

local script_dir = ""
local ac = {reaper.get_action_context()}
local fname = ac[2]
if fname and fname ~= '' then
    script_dir = fname:match('^(.*[/\\])') or ''
end

-- Простой кэш для оптимизации
local last_pos = nil
local cached_current, cached_next, cached_start, cached_stop = nil, nil, nil, nil

-- Кэш координат видеоокна
local video_cache_valid = false
local cached_video_x1, cached_video_y1, cached_video_x2, cached_video_y2 = nil, nil, nil, nil
local cached_attach_x, cached_attach_y, cached_attach_w = nil, nil, nil
local is_user_resizing = false  -- флаг для отслеживания ресайза пользователем
local show_wrap_guides = false  -- флаг для отображения направляющих отступа переноса


-- Настройки шрифта и масштаба
local BASE_FONT_SIZE = 14 -- базовый размер шрифта для создания объектов
local available_fonts = {
    "Arial","Calibri","Roboto","Segoe UI","Tahoma","Verdana",
    "Cambria","CooperMediumC BT","Georgia","Times New Roman",
    "Consolas","Courier New"
}
local font_objects = {}
for i, name in ipairs(available_fonts) do
    local f = reaper.ImGui_CreateFont(name, BASE_FONT_SIZE)
    font_objects[i] = f
    reaper.ImGui_Attach(ctx, f)
end

local ui_font = font_objects[1]         -- первый шрифт всегда для UI
local UI_FONT_SCALE = 14                -- фиксированный масштаб для интерфейса
local CONTEXT_MENU_MIN_WIDTH = 200      -- минимальная ширина контекстного меню
local next_region_offset = 20           -- отступ между текущим и следующим регионом
local show_progress = true              -- показывать прогрессбар
local progress_width = 400              -- ширина по умолчанию
local progress_height = 4               -- высота по умолчанию
local progress_offset = 20              -- отступ от первой строки
local padding_x = 6                     -- отступы для фона под текстом
local padding_y = 3                     -- отступы для фона под текстом
local current_font_index = 1            -- номер шрифта
local font_scale = 24                   -- размер шрифта
local text_color   = 0xFFBB00FF         -- цвет текста
local shadow_color = 0x000000FF         -- цвет тени
local second_font_index = 1             -- номер шрифта для второй строки
local second_font_scale = 24            -- размер второй строки
local second_text_color = 0x99BB22FF    -- цвет второй строки
local second_shadow_color = 0x000000FF  -- цвет тени второй строки
local source_mode = nil                 -- 0 = регионы, >0 = номер трека с итемами
local window_bg_color = 0x00000088      -- чёрный с прозрачностью
local border = false                    -- рисовать фон под текстом
local enable_wrap = true                -- переносить текст по словам
local wrap_margin = 0                   -- отступ от края окна для автопереноса (пиксели)
local enable_second_line = true         -- показывать вторую строку
local align_center = true               -- выравнивание по центру (горизонтально, по умолчанию вкл.)
local align_vertical = false            -- выравнивание по вертикали (центрирование контента в окне)
local fill_gaps = false                 -- показывать ближайший регион/итем между объектами
local subtitle_advance = 0.35            -- опережение показа субтитров (в секундах)
local show_tooltips = true              -- показывать подсказки
local tooltip_delay = 0.5
local tooltip_state = {}
local attach_to_video = false           -- привязывать к видеоокну
local attach_bottom = false             -- режим привязки: "bottom"
local attach_offset = 0                 -- отступ в процентах (0-100)
local ignore_newlines = true            -- игнорировать символы переноса строки при чтении
local auto_accent_enabled = true



local flags = {
    NoTitle = false,
    NoResize = false,
    AlwaysAutoResize = false,
    NoDocking = true,
    HideBackground = false,
    NoMove = false
}

-- ==========================
-- СИСТЕМА ПЕРЕВОДОВ (i18n)
-- ==========================
local languages = {"EN", "DE", "FR", "RU", "UK"}
local lang = "EN"
local str = {}

local i18n = {
    EN = {
        -- Errors
        err_reaimgui = "ReaImGui not found. Install ReaImGui.",
        -- Mode selection
        m_mode = "Mode",
        m_regions = "0: Regions",
        m_markers = "-1: Markers",
        m_items = "%d: Items (track %d)",
        t_mode = "Allows you to select display mode based on available regions or items on tracks",
        -- Window flags
        c_pin = "Pin",
        t_pin = "Disables window dragging",
        c_hide_title = "Hide title",
        t_hide_title = "Disables window title",
        c_hide_bg = "Hide background",
        t_hide_bg = "Completely removes window background, making it transparent",
        c_border = "Border under text",
        t_border = "Enables background under each line. The color is the window background color",
        c_bg_color = "Window background color",
        t_bg_color = "Sets background and border color",
        c_h_center = "Horizontal center",
        t_h_center = "Aligns lines to the center of the window (horizontally)",
        c_v_center = "Vertical center",
        t_v_center = "Aligns lines vertically",
        c_wrap = "Text wrapping",
        t_wrap = "Does not allow lines to go outside the window, breaking them into equal segments",
        c_wrap_margin = "Wrap offset",
        t_wrap_margin = "Offset from edge when wrapping (pixels)\nApplied on both sides",
        c_ignore_nl = "Ignore breaks",
        t_ignore_nl = "Ignore line break characters \\n when reading text from regions/items",
        c_fill_gaps = "Fill gaps",
        t_fill_gaps = "Allows displaying lines outside regions/items",
        c_no_resize = "No resize",
        t_no_resize = "Disables window resizing",
        c_auto_resize = "Auto resize",
        t_auto_resize = "Automatically adjusts window size to text length and progress bar",
        c_attach_video = "Attach to video",
        t_attach_video = "Automatically positions window relative to REAPER video window\nRequires js_ReaScriptAPI",
        c_attach_bottom = "Attach to bottom",
        t_attach_bottom = "Choose attachment side",
        c_attach_offset = "Offset##attach",
        t_attach_offset = "Position as percentage of video window height",
        c_no_dock = "No docking",
        t_no_dock = "Disables embedding and snapping windows. Dragging must be done by title or top edge",
        c_tooltips = "Tooltips",
        t_tooltips = "Enables floating tooltips",
        -- First line styling
        h_first_line = "First line",
        c_font = "Font",
        c_scale = "Scale",
        c_color = "Color",
        c_shadow = "Shadow",
        -- Progress bar
        h_progress = "Progress bar",
        c_progress = "Progress bar",
        t_progress = "Enables current region/item duration animation",
        c_length = "Length",
        c_thickness = "Thickness",
        c_offset = "Offset",
        -- Second line styling
        h_second_line = "Second line",
        c_second_line = "Second line",
        t_second_line = "Enables displaying the next region/item line",
        c_font2 = "Font 2",
        c_scale2 = "Scale 2",
        c_offset2 = "Offset 2",
        c_color2 = "Color 2",
        c_shadow2 = "Shadow 2",
        -- Language
        c_language = "Language",
        -- Buttons
        b_close = "Close window",
        c_subtitle_advance = "Subtitle advance (s)",
        t_subtitle_advance = "Shows subtitles slightly earlier to give time to read them aloud",
        c_auto_accent = "Auto-accent (stress)",
        t_auto_accent = "Automatically put stress accent marks on capitalized vowels inside words (e.g. RimUru -> Риму́ру)",
        c_reset_colors = "Reset Colors to Default"
    },
    DE = {
        err_reaimgui = "ReaImGui nicht gefunden. Installieren Sie ReaImGui.",
        m_mode = "Modus",
        m_regions = "0: Regionen",
        m_markers = "-1: Marker",
        m_items = "%d: Elemente (Spur %d)",
        t_mode = "Ermöglicht die Auswahl des Anzeigemodus basierend auf verfügbaren Regionen oder Elementen auf Spuren",
        c_pin = "Befestigen",
        t_pin = "Deaktiviert das Verschieben von Fenstern",
        c_hide_title = "Titel verbergen",
        t_hide_title = "Deaktiviert den Fenstertitel",
        c_hide_bg = "Hintergrund verbergen",
        t_hide_bg = "Entfernt den Fensterhintergrund vollständig und macht ihn transparent",
        c_border = "Rand unter dem Text",
        t_border = "Aktiviert einen Hintergrund unter jeder Zeile. Die Farbe ist die Fensterhintergrundfarbe",
        c_bg_color = "Fensterhintergrundfarbe",
        t_bg_color = "Setzt Hintergrund- und Randfarbe",
        c_h_center = "Horizontale Zentrierung",
        t_h_center = "Richtet Zeilen zur Mitte des Fensters aus (horizontal)",
        c_v_center = "Vertikale Zentrierung",
        t_v_center = "Richtet Zeilen vertikal aus",
        c_wrap = "Textumbruch",
        t_wrap = "Verhindert, dass Zeilen die Grenzen des Fensters überschreiten",
        c_wrap_margin = "Umbruchabstand",
        t_wrap_margin = "Abstand vom Rand beim Umbruch (Pixel)\nWird auf beiden Seiten angewendet",
        c_ignore_nl = "Umbrüche ignorieren",
        t_ignore_nl = "Zeilenumbruchzeichen \\n beim Lesen von Text aus Regionen/Elementen ignorieren",
        c_fill_gaps = "Lücken füllen",
        t_fill_gaps = "Ermöglicht die Anzeige von Zeilen außerhalb von Regionen/Elementen",
        c_no_resize = "Keine Größenänderung",
        t_no_resize = "Deaktiviert die Fenstergrößenanpassung",
        c_auto_resize = "Automatische Größenanpassung",
        t_auto_resize = "Passt die Fenstergröße automatisch an die Textlänge und Fortschrittsleiste an",
        c_attach_video = "An Video anheften",
        t_attach_video = "Positioniert das Fenster automatisch relativ zum REAPER-Videofenster\nErfordert js_ReaScriptAPI",
        c_attach_bottom = "Am unten anheften",
        t_attach_bottom = "Anheftungsseite wählen",
        c_attach_offset = "Abstand##attach",
        t_attach_offset = "Position in Prozent der Videofensterhöhe",
        c_no_dock = "Kein Andocken",
        t_no_dock = "Deaktiviert das Einbetten und Einrasten von Fenstern",
        c_tooltips = "Tooltips",
        t_tooltips = "Aktiviert schwebende Tooltips",
        h_first_line = "Erste Zeile",
        c_font = "Schriftart",
        c_scale = "Skalierung",
        c_color = "Farbe",
        c_shadow = "Schatten",
        h_progress = "Fortschrittsleiste",
        c_progress = "Fortschrittsleiste",
        t_progress = "Aktiviert die Animationsanimation der aktuellen Region/Elementdauer",
        c_length = "Länge",
        c_thickness = "Dicke",
        c_offset = "Abstand",
        h_second_line = "Zweite Zeile",
        c_second_line = "Zweite Zeile",
        t_second_line = "Aktiviert die Anzeige der nächsten Region/Elementzeile",
        c_font2 = "Schriftart 2",
        c_scale2 = "Skalierung 2",
        c_offset2 = "Abstand 2",
        c_color2 = "Farbe 2",
        c_shadow2 = "Schatten 2",
        -- Sprache
        c_language = "Sprache",
        -- Schaltflächen
        b_close = "Fenster schließen",
        c_auto_accent = "Auto-accent (stress)",
        t_auto_accent = "Automatically put stress accent marks on capitalized vowels inside words (e.g. RimUru -> Риму́ру)",
        c_reset_colors = "Farben auf Standard zurücksetzen"
    },
    FR = {
        err_reaimgui = "ReaImGui non trouvé. Installez ReaImGui.",
        m_mode = "Mode",
        m_regions = "0 : Régions",
        m_markers = "-1 : Marqueurs",
        m_items = "%d : Éléments (piste %d)",
        t_mode = "Vous permet de sélectionner le mode d'affichage en fonction des régions ou éléments disponibles sur les pistes",
        c_pin = "Épingler",
        t_pin = "Désactive le déplacement de la fenêtre",
        c_hide_title = "Masquer le titre",
        t_hide_title = "Désactive le titre de la fenêtre",
        c_hide_bg = "Masquer le fond",
        t_hide_bg = "Supprime complètement l'arrière-plan de la fenêtre, le rendant transparent",
        c_border = "Bordure sous le texte",
        t_border = "Active un arrière-plan sous chaque ligne. La couleur est la couleur d'arrière-plan de la fenêtre",
        c_bg_color = "Couleur d'arrière-plan de la fenêtre",
        t_bg_color = "Définit la couleur d'arrière-plan et de bordure",
        c_h_center = "Centrage horizontal",
        t_h_center = "Aligne les lignes au centre de la fenêtre (horizontalement)",
        c_v_center = "Centrage vertical",
        t_v_center = "Aligne les lignes verticalement",
        c_wrap = "Retour à la ligne",
        t_wrap = "Empêche les lignes de dépasser les limites de la fenêtre",
        c_wrap_margin = "Décalage de retour",
        t_wrap_margin = "Décalage par rapport au bord lors du retour à la ligne (pixels)\nS'applique des deux côtés",
        c_ignore_nl = "Ignorer les sauts",
        t_ignore_nl = "Ignorer les caractères de saut de ligne \\n lors de la lecture du texte à partir des régions/éléments",
        c_fill_gaps = "Remplir les espaces",
        t_fill_gaps = "Permet d'afficher les lignes en dehors des régions/éléments",
        c_no_resize = "Pas de redimensionnement",
        t_no_resize = "Désactive le redimensionnement de la fenêtre",
        c_auto_resize = "Redimensionnement automatique",
        t_auto_resize = "Ajuste automatiquement la taille de la fenêtre à la longueur du texte et à la barre de progression",
        c_attach_video = "Joindre à la vidéo",
        t_attach_video = "Positionne automatiquement la fenêtre par rapport à la fenêtre vidéo REAPER\nNécessite js_ReaScriptAPI",
        c_attach_bottom = "Joindre au bas",
        t_attach_bottom = "Choisir le côté d'attachement",
        c_attach_offset = "Décalage##attach",
        t_attach_offset = "Position en pourcentage de la hauteur de la fenêtre vidéo",
        c_no_dock = "Pas d'amarrage",
        t_no_dock = "Désactive l'intégration et l'amarrage des fenêtres",
        c_tooltips = "Astuces",
        t_tooltips = "Active les astuces flottantes",
        h_first_line = "Première ligne",
        c_font = "Police",
        c_scale = "Échelle",
        c_color = "Couleur",
        c_shadow = "Ombre",
        h_progress = "Barre de progression",
        c_progress = "Barre de progression",
        t_progress = "Active l'animation de la durée de la région/élément actuelle",
        c_length = "Longueur",
        c_thickness = "Épaisseur",
        c_offset = "Décalage",
        h_second_line = "Deuxième ligne",
        c_second_line = "Deuxième ligne",
        t_second_line = "Active l'affichage de la ligne du prochain région/élément",
        c_font2 = "Police 2",
        c_scale2 = "Échelle 2",
        c_offset2 = "Décalage 2",
        c_color2 = "Couleur 2",
        c_shadow2 = "Ombre 2",
        -- Langue
        c_language = "Langue",
        -- Boutons
        b_close = "Fermer la fenêtre",
        c_auto_accent = "Auto-accent (stress)",
        t_auto_accent = "Automatically put stress accent marks on capitalized vowels inside words (e.g. RimUru -> Риму́ру)",
        c_reset_colors = "Réinitialiser les couleurs par défaut"
    },
    RU = {
        err_reaimgui = "ReaImGui не найден. Установите ReaImGui.",
        m_mode = "Режим",
        m_regions = "0: Регионы",
        m_markers = "-1: Маркеры",
        m_items = "%d: Итемы (трек %d)",
        t_mode = "Позволяет выбрать режим отображения исходя из доступности регионов или итемов на треках",
        c_pin = "Закрепить",
        t_pin = "Отключает возможность перетаскивать окно",
        c_hide_title = "Скрыть заголовок",
        t_hide_title = "Отключает заголовок окна",
        c_hide_bg = "Скрыть фон",
        t_hide_bg = "Полностью убирает фон окна, делая его прозрачным",
        c_border = "Фон под текстом",
        t_border = "Включает подложку под каждой строкой. Цветом выступает цвет фона",
        c_bg_color = "Цвет фона окна",
        t_bg_color = "Задает цвет фона и подложки",
        c_h_center = "Центрирование по горизонтали",
        t_h_center = "Выравнивает строки по центру окна (горизонтально)",
        c_v_center = "Центрирование по вертикали",
        t_v_center = "Выравнивает строки по вертикали",
        c_wrap = "Перенос строк",
        t_wrap = "Не позволяет строкам вылезать за пределы окна, разбивая их на равные отрезки",
        c_wrap_margin = "отступ переноса",
        t_wrap_margin = "Отступ от края окна при автопереносе (пиксели)\nУчитывается с обеих сторон",
        c_ignore_nl = "Игнорировать переносы",
        t_ignore_nl = "Игнорировать символы переноса строки \\n при чтении текста из регионов/итемов",
        c_fill_gaps = "Заполнять пробелы",
        t_fill_gaps = "Позволяет отображать строки и за пределами регионов/итемов",
        c_no_resize = "Не менять размеры",
        t_no_resize = "Отключает возможность изменять размеры окна",
        c_auto_resize = "Авторесайз окна",
        t_auto_resize = "Автоматически подбирает размер окна под длину строк и прогрессбара",
        c_attach_video = "Привязать к видеоокну",
        t_attach_video = "Автоматически позиционирует окно относительно видеоокна REAPER\nТребуется js_ReaScriptAPI",
        c_attach_bottom = "Привязать к нижней границе видеоокна",
        t_attach_bottom = "Выбор стороны привязки",
        c_attach_offset = "отступ##attach",
        t_attach_offset = "Позиция в процентах относительно высоты видеоокна",
        c_no_dock = "Не стыковать",
        t_no_dock = "Отключает возможность встраивания и прилипания окна. Перетаскивать необходимо за заголовок или верхнюю границу окна",
        c_tooltips = "Подсказки",
        t_tooltips = "Включает отображение всплывающих подсказок",
        h_first_line = "Первая строка",
        c_font = "шрифт",
        c_scale = "масштаб",
        c_color = "цвет",
        c_shadow = "тень",
        h_progress = "Прогрессбар",
        c_progress = "Прогрессбар",
        t_progress = "Включает анимацию длительности текущего региона/итема",
        c_length = "длина",
        c_thickness = "толщина",
        c_offset = "отступ",
        h_second_line = "Вторая строка",
        c_second_line = "Вторая строка",
        t_second_line = "Включает отображение строки следующего региона/итема",
        c_font2 = "шрифт 2",
        c_scale2 = "масштаб 2",
        c_offset2 = "отступ 2",
        c_color2 = "цвет 2",
        c_shadow2 = "тень 2",
        -- Язык
        c_language = "Язык",
        -- Кнопки
        b_close = "Закрыть окно",
        c_subtitle_advance = "Опережение (сек)",
        t_subtitle_advance = "Показывает субтитры немного раньше, чтобы успевать читать их вслух",
        c_auto_accent = "Автоударение",
        t_auto_accent = "Автоматически ставить знак ударения над заглавными гласными внутри слов (например, РимУру -> Риму́ру)",
        c_reset_colors = "Сбросить цвета к стандартным"
    },
    UK = {
        err_reaimgui = "ReaImGui не знайдено. Встановіть ReaImGui.",
        m_mode = "Режим",
        m_regions = "0: Регіони",
        m_markers = "-1: Маркери",
        m_items = "%d: Елементи (доріжка %d)",
        t_mode = "Дозволяє вибрати режим відображення на основі доступних регіонів або елементів на доріжках",
        c_pin = "Закріпити",
        t_pin = "Вимикає можливість перетягування вікна",
        c_hide_title = "Приховати заголовок",
        t_hide_title = "Вимикає заголовок вікна",
        c_hide_bg = "Приховати фон",
        t_hide_bg = "Повністю видаляє фон вікна, робячи його прозорим",
        c_border = "Межа під текстом",
        t_border = "Включає фон під кожною строкою. Колір - це колір фону вікна",
        c_bg_color = "Колір фону вікна",
        t_bg_color = "Установлює колір фону та межі",
        c_h_center = "Центрування по горизонталі",
        t_h_center = "Вирівнює рядки до центру вікна (горизонтально)",
        c_v_center = "Центрування по вертикалі",
        t_v_center = "Вирівнює рядки вертикально",
        c_wrap = "Перенесення тексту",
        t_wrap = "Запобігає виходу рядків за межі вікна",
        c_wrap_margin = "Відступ переносу",
        t_wrap_margin = "Відступ від краю при переносі (пікселів)\nЗастосовується з обох сторін",
        c_ignore_nl = "Ігнорувати розриви",
        t_ignore_nl = "Ігнорувати символи розриву рядка \\n при зчитуванні тексту з регіонів/елементів",
        c_fill_gaps = "Заповнювати прогалини",
        t_fill_gaps = "Дозволяє відображувати рядки за межами регіонів/елементів",
        c_no_resize = "Без зміни розміру",
        t_no_resize = "Вимикає можливість змінювати розмір вікна",
        c_auto_resize = "Автоматична зміна розміру",
        t_auto_resize = "Автоматично підбирає розмір вікна під довжину тексту та смугу прогресу",
        c_attach_video = "Приєднати до відео",
        t_attach_video = "Автоматично позиціонує вікно відносно вікна відео REAPER\nВимагає js_ReaScriptAPI",
        c_attach_bottom = "Приєднати до нижньої межі",
        t_attach_bottom = "Виберіть сторону приєднання",
        c_attach_offset = "Відступ##attach",
        t_attach_offset = "позиція у відсотках від висоти вікна відео",
        c_no_dock = "Не стиковувати",
        t_no_dock = "Вимикає можливість вбудовування та прикріплення вікон",
        c_tooltips = "Підказки",
        t_tooltips = "Включає плаваючі підказки",
        h_first_line = "Перший рядок",
        c_font = "шрифт",
        c_scale = "масштаб",
        c_color = "колір",
        c_shadow = "тінь",
        h_progress = "Смуга прогресу",
        c_progress = "Смуга прогресу",
        t_progress = "Включає анімацію тривалості поточного регіону/елемента",
        c_length = "довжина",
        c_thickness = "товщина",
        c_offset = "відступ",
        h_second_line = "Другий рядок",
        c_second_line = "Другий рядок",
        t_second_line = "Включає відображення рядка наступного регіону/елемента",
        c_font2 = "шрифт 2",
        c_scale2 = "масштаб 2",
        c_offset2 = "відступ 2",
        c_color2 = "колір 2",
        c_shadow2 = "тінь 2",
        -- Мова
        c_language = "Мова",
        -- Кнопки
        b_close = "Закрити вікно",
        c_auto_accent = "Автонаголос",
        t_auto_accent = "Автоматично ставити знак наголосу над великими голосними всередині слів (наприклад, РимУру -> Риму́ру)",
        c_reset_colors = "Скинути кольори до стандартних"
    }
}


-- ==========================
-- БЛОК ФУНКЦИЙ
-- ==========================

-- Функция загрузки строк текущего языка
local function load_language_strings(lang_code)
    local trans = i18n[lang_code] or i18n["EN"]
    str.err_reaimgui = trans.err_reaimgui
    str.m_mode = trans.m_mode
    str.m_regions = trans.m_regions
    str.m_markers = trans.m_markers
    str.m_items = trans.m_items
    str.t_mode = trans.t_mode
    str.c_pin = trans.c_pin
    str.t_pin = trans.t_pin
    str.c_hide_title = trans.c_hide_title
    str.t_hide_title = trans.t_hide_title
    str.c_hide_bg = trans.c_hide_bg
    str.t_hide_bg = trans.t_hide_bg
    str.c_border = trans.c_border
    str.t_border = trans.t_border
    str.c_bg_color = trans.c_bg_color
    str.t_bg_color = trans.t_bg_color
    str.c_h_center = trans.c_h_center
    str.t_h_center = trans.t_h_center
    str.c_v_center = trans.c_v_center
    str.t_v_center = trans.t_v_center
    str.c_wrap = trans.c_wrap
    str.t_wrap = trans.t_wrap
    str.c_wrap_margin = trans.c_wrap_margin
    str.t_wrap_margin = trans.t_wrap_margin
    str.c_ignore_nl = trans.c_ignore_nl
    str.t_ignore_nl = trans.t_ignore_nl
    str.c_fill_gaps = trans.c_fill_gaps
    str.t_fill_gaps = trans.t_fill_gaps
    str.c_no_resize = trans.c_no_resize
    str.t_no_resize = trans.t_no_resize
    str.c_auto_resize = trans.c_auto_resize
    str.t_auto_resize = trans.t_auto_resize
    str.c_attach_video = trans.c_attach_video
    str.t_attach_video = trans.t_attach_video
    str.c_attach_bottom = trans.c_attach_bottom
    str.t_attach_bottom = trans.t_attach_bottom
    str.c_attach_offset = trans.c_attach_offset
    str.t_attach_offset = trans.t_attach_offset
    str.c_no_dock = trans.c_no_dock
    str.t_no_dock = trans.t_no_dock
    str.c_tooltips = trans.c_tooltips
    str.t_tooltips = trans.t_tooltips
    str.h_first_line = trans.h_first_line
    str.c_font = trans.c_font
    str.c_scale = trans.c_scale
    str.c_color = trans.c_color
    str.c_shadow = trans.c_shadow
    str.h_progress = trans.h_progress
    str.c_progress = trans.c_progress
    str.t_progress = trans.t_progress
    str.c_length = trans.c_length
    str.c_thickness = trans.c_thickness
    str.c_offset = trans.c_offset
    str.h_second_line = trans.h_second_line
    str.c_second_line = trans.c_second_line
    str.t_second_line = trans.t_second_line
    str.c_font2 = trans.c_font2
    str.c_scale2 = trans.c_scale2
    str.c_offset2 = trans.c_offset2
    str.c_color2 = trans.c_color2
    str.c_shadow2 = trans.c_shadow2
    str.c_language = trans.c_language
    str.b_close = trans.b_close
    str.c_subtitle_advance = trans.c_subtitle_advance
    str.t_subtitle_advance = trans.t_subtitle_advance
    str.c_auto_accent = trans.c_auto_accent
    str.t_auto_accent = trans.t_auto_accent
    str.c_reset_colors = trans.c_reset_colors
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

-- Сохраняем/загружаем настройки
local SETTINGS_SECTION = "SubOverlay"

local function get_overlay_source_guid()
    if source_mode == 0 then
        return "regions"
    elseif source_mode == -1 then
        return "markers"
    elseif source_mode > 0 then
        local tr = reaper.GetTrack(0, source_mode - 1)
        if tr then
            return "items_" .. tostring(reaper.GetTrackGUID(tr))
        end
    end
    return nil
end

local function save_settings()
    reaper.SetExtState(SETTINGS_SECTION, "NoTitle", tostring(flags.NoTitle), true)
    reaper.SetExtState(SETTINGS_SECTION, "HideBackground", tostring(flags.HideBackground), true)
    reaper.SetExtState(SETTINGS_SECTION, "NoResize", tostring(flags.NoResize), true)
    reaper.SetExtState(SETTINGS_SECTION, "AlwaysAutoResize", tostring(flags.AlwaysAutoResize), true)
    reaper.SetExtState(SETTINGS_SECTION, "NoMove", tostring(flags.NoMove), true)
    reaper.SetExtState(SETTINGS_SECTION, "NoDocking", tostring(flags.NoDocking), true)  
    reaper.SetExtState(SETTINGS_SECTION, "current_font_index", tostring(current_font_index), true)
    reaper.SetExtState(SETTINGS_SECTION, "font_scale", tostring(font_scale), true)
    reaper.SetExtState(SETTINGS_SECTION, "text_color", string.format("%08X", text_color), true)
    reaper.SetExtState(SETTINGS_SECTION, "shadow_color", string.format("%08X", shadow_color), true)
    reaper.SetExtState(SETTINGS_SECTION, "second_font_index", tostring(second_font_index), true)
    reaper.SetExtState(SETTINGS_SECTION, "second_font_scale", tostring(second_font_scale), true)
    reaper.SetExtState(SETTINGS_SECTION, "next_region_offset", tostring(next_region_offset), true)
    reaper.SetExtState(SETTINGS_SECTION, "second_text_color", string.format("%08X", second_text_color), true)
    reaper.SetExtState(SETTINGS_SECTION, "second_shadow_color", string.format("%08X", second_shadow_color), true)
    reaper.SetExtState(SETTINGS_SECTION, "window_bg_color", string.format("%08X", window_bg_color), true)
    reaper.SetExtState(SETTINGS_SECTION, "border", tostring(border), true)
    reaper.SetExtState(SETTINGS_SECTION, "enable_wrap", tostring(enable_wrap), true)
    reaper.SetExtState(SETTINGS_SECTION, "wrap_margin", tostring(wrap_margin), true)
    reaper.SetExtState(SETTINGS_SECTION, "enable_second_line", tostring(enable_second_line), true)
    reaper.SetExtState(SETTINGS_SECTION, "show_progress", tostring(show_progress), true)
    reaper.SetExtState(SETTINGS_SECTION, "progress_width", tostring(progress_width), true)
    reaper.SetExtState(SETTINGS_SECTION, "progress_height", tostring(progress_height), true)
    reaper.SetExtState(SETTINGS_SECTION, "progress_offset", tostring(progress_offset), true)
    reaper.SetExtState(SETTINGS_SECTION, "align_center", tostring(align_center), true)
    reaper.SetExtState(SETTINGS_SECTION, "align_vertical", tostring(align_vertical), true)
    reaper.SetExtState(SETTINGS_SECTION, "fill_gaps", tostring(fill_gaps), true)
    reaper.SetExtState(SETTINGS_SECTION, "show_tooltips", tostring(show_tooltips), true)
    reaper.SetExtState(SETTINGS_SECTION, "attach_to_video", tostring(attach_to_video), true)
    reaper.SetExtState(SETTINGS_SECTION, "attach_bottom", tostring(attach_bottom), true)
    reaper.SetExtState(SETTINGS_SECTION, "attach_offset", tostring(attach_offset), true)
    reaper.SetExtState(SETTINGS_SECTION, "ignore_newlines", tostring(ignore_newlines), true)
    reaper.SetExtState(SETTINGS_SECTION, "lang", lang, true)
    reaper.SetExtState(SETTINGS_SECTION, "subtitle_advance", tostring(subtitle_advance), true)
    reaper.SetExtState(SETTINGS_SECTION, "auto_accent_enabled", tostring(auto_accent_enabled), true)
    reaper.SetExtState(SETTINGS_SECTION, "source_mode", tostring(source_mode), true)
    
    -- Sync active source to global variable for Prompter
    _G.SubtitleOverlay_ActiveSourceGuid = get_overlay_source_guid()
    
    -- Save shared settings to Prompter section too
    reaper.SetExtState("SubtitlePrompter", "region_font_idx", tostring(current_font_index), true)
    reaper.SetExtState("SubtitlePrompter", "region_scale", tostring(font_scale), true)
    reaper.SetExtState("SubtitlePrompter", "item_font_idx", tostring(current_font_index), true)
    reaper.SetExtState("SubtitlePrompter", "item_scale", tostring(font_scale), true)
    reaper.SetExtState("SubtitlePrompter", "auto_accent_enabled", tostring(auto_accent_enabled), true)
    reaper.SetExtState("SubtitlePrompter", "ignore_newlines", tostring(ignore_newlines), true)

    -- Сохраняем высоту только если включена привязка к видеоокну
    if attach_to_video then
        reaper.SetExtState(SETTINGS_SECTION, "win_h", tostring(win_h), true)
    end
    
    -- Инвалидируем кэш координат при сохранении настроек
    video_cache_valid = false
end

local function load_settings()
    flags.NoTitle = reaper.GetExtState(SETTINGS_SECTION, "NoTitle") == "true"
    flags.HideBackground = reaper.GetExtState(SETTINGS_SECTION, "HideBackground") == "true"
    flags.NoResize = reaper.GetExtState(SETTINGS_SECTION, "NoResize") == "true"
    flags.AlwaysAutoResize = reaper.GetExtState(SETTINGS_SECTION, "AlwaysAutoResize") == "true"
    flags.NoMove = reaper.GetExtState(SETTINGS_SECTION, "NoMove") == "true"
    flags.NoDocking = reaper.GetExtState(SETTINGS_SECTION, "NoDocking") == "true"
    
    local f_idx = reaper.GetExtState(SETTINGS_SECTION, "current_font_index")
    if f_idx == "" then f_idx = reaper.GetExtState("SubtitlePrompter", "region_font_idx") end
    current_font_index = tonumber(f_idx) or 1
    
    local f_scale = reaper.GetExtState(SETTINGS_SECTION, "font_scale")
    if f_scale == "" then f_scale = reaper.GetExtState("SubtitlePrompter", "region_scale") end
    font_scale = tonumber(f_scale) or 24
    
    local f2_idx = reaper.GetExtState(SETTINGS_SECTION, "second_font_index")
    if f2_idx == "" then f2_idx = reaper.GetExtState("SubtitlePrompter", "region_font_idx") end
    second_font_index = tonumber(f2_idx) or 1
    
    local f2_scale = reaper.GetExtState(SETTINGS_SECTION, "second_font_scale")
    if f2_scale == "" then f2_scale = reaper.GetExtState("SubtitlePrompter", "region_scale") end
    second_font_scale = tonumber(f2_scale) or 24
    
    next_region_offset = tonumber(reaper.GetExtState(SETTINGS_SECTION, "next_region_offset")) or 40
    local txt_col = reaper.GetExtState(SETTINGS_SECTION, "text_color")
    if txt_col ~= "" then text_color = tonumber(txt_col,16) or text_color end
    local shd_col = reaper.GetExtState(SETTINGS_SECTION, "shadow_color")
    if shd_col ~= "" then shadow_color = tonumber(shd_col,16) or shadow_color end
    local txt2_col = reaper.GetExtState(SETTINGS_SECTION, "second_text_color")
    if txt2_col ~= "" then second_text_color = tonumber(txt2_col,16) or second_text_color end
    local shd2_col = reaper.GetExtState(SETTINGS_SECTION, "second_shadow_color")
    if shd2_col ~= "" then second_shadow_color = tonumber(shd2_col,16) or second_shadow_color end
    local winbg_col = reaper.GetExtState(SETTINGS_SECTION, "window_bg_color")
    if winbg_col ~= "" then window_bg_color = tonumber(winbg_col,16) or window_bg_color end
    border = (reaper.GetExtState(SETTINGS_SECTION, "border") == "true")
    enable_wrap = (reaper.GetExtState(SETTINGS_SECTION, "enable_wrap") ~= "false")
    wrap_margin = tonumber(reaper.GetExtState(SETTINGS_SECTION, "wrap_margin")) or 0
    enable_second_line = (reaper.GetExtState(SETTINGS_SECTION, "enable_second_line") == "true")
    show_progress = (reaper.GetExtState(SETTINGS_SECTION, "show_progress") == "true")
    progress_width = tonumber(reaper.GetExtState(SETTINGS_SECTION, "progress_width")) or 400
    progress_height = tonumber(reaper.GetExtState(SETTINGS_SECTION, "progress_height")) or 4
    progress_offset = tonumber(reaper.GetExtState(SETTINGS_SECTION, "progress_offset")) or 20
    align_center = (reaper.GetExtState(SETTINGS_SECTION, "align_center") ~= "false")
    align_vertical = (reaper.GetExtState(SETTINGS_SECTION, "align_vertical") == "true")
    local fg_val = reaper.GetExtState(SETTINGS_SECTION, "fill_gaps")
    if fg_val == "" then
        fill_gaps = false
    else
        fill_gaps = (fg_val == "true")
    end
    show_tooltips = (reaper.GetExtState(SETTINGS_SECTION, "show_tooltips") ~= "false")
    attach_to_video = (reaper.GetExtState(SETTINGS_SECTION, "attach_to_video") == "true")
    attach_bottom = (reaper.GetExtState(SETTINGS_SECTION, "attach_bottom") == "true")
    attach_offset = tonumber(reaper.GetExtState(SETTINGS_SECTION, "attach_offset")) or 0
    
    local ignore_nl_val = reaper.GetExtState(SETTINGS_SECTION, "ignore_newlines")
    if ignore_nl_val == "" then
        ignore_nl_val = reaper.GetExtState("SubtitlePrompter", "ignore_newlines")
    end
    if ignore_nl_val == "" then
        ignore_newlines = true
    else
        ignore_newlines = (ignore_nl_val == "true")
    end
    
    lang = reaper.GetExtState(SETTINGS_SECTION, "lang") or lang
    subtitle_advance = tonumber(reaper.GetExtState(SETTINGS_SECTION, "subtitle_advance")) or 0.35
    
    local accent_val = reaper.GetExtState(SETTINGS_SECTION, "auto_accent_enabled")
    if accent_val == "" then
        accent_val = reaper.GetExtState("SubtitlePrompter", "auto_accent_enabled")
    end
    if accent_val == "" then
        auto_accent_enabled = true
    else
        auto_accent_enabled = (accent_val == "true")
    end
    
    local saved_mode = reaper.GetExtState(SETTINGS_SECTION, "source_mode")
    if saved_mode ~= "" then
        source_mode = tonumber(saved_mode) or source_mode
    end
    
    load_language_strings(lang)
    -- Загружаем высоту только если включена привязка к видеоокну
    if attach_to_video then
        win_h = tonumber(reaper.GetExtState(SETTINGS_SECTION, "win_h")) or 300
    end
end

load_settings()

-- Функция сбора списка источников
local function collect_source_modes()
    local modes = {}

    -- сначала проверяем наличие регионов
    local _, num_markers, num_regions = reaper.CountProjectMarkers(0)
    if num_regions > 0 then
        table.insert(modes, { id = 0, label = str.m_regions })
    end

    -- затем проверяем наличие маркеров
    if num_markers > 0 then
        table.insert(modes, { id = -1, label = str.m_markers or "-1: Markers" })
    end

    -- пробегаем все треки и ищем итемы с текстом
    local track_count = reaper.CountTracks(0)
    for t = 0, track_count-1 do
        local tr = reaper.GetTrack(0, t)
        if tr and reaper.ValidatePtr(tr, "MediaTrack*") then
            local items = reaper.CountTrackMediaItems(tr)
            local has_text = false
            for i = 0, items-1 do
                local it = reaper.GetTrackMediaItem(tr, i)
                if it and reaper.ValidatePtr(it, "MediaItem*") then
                    local take = reaper.GetActiveTake(it)
                    if not (take and reaper.ValidatePtr(take, "MediaItem_Take*")) then
                        local _, notes = reaper.GetSetMediaItemInfo_String(it, "P_NOTES", "", false)
                        if notes and notes ~= "" then
                            has_text = true
                            break
                        end
                    end
                end
            end
            if has_text then
                table.insert(modes, {
                    id = t+1,
                    label = string.format(str.m_items, t+1, t+1)
                })
            end
        end
    end

    return modes
end

-- убедиться, что выбранный source_mode реально доступен
local function ensure_valid_source_mode()
    local modes = collect_source_modes()
    local valid = false
    for _, m in ipairs(modes) do
        if m.id == source_mode then
            valid = true
            break
        end
    end
    if not valid then
        if #modes > 0 then
            source_mode = modes[1].id
        else
            source_mode = 0 -- fallback: ничего нет
        end
    end
    _G.SubtitleOverlay_ActiveSourceGuid = get_overlay_source_guid()
end
ensure_valid_source_mode()

-- функция отображения подсказки
local function tooltip(text)
    if not show_tooltips then return end  -- глобальное отключение

    if reaper.ImGui_IsItemHovered(ctx) then
        local now = reaper.time_precise()
        local state = tooltip_state[text]

        if not state then
            -- первый раз навели на этот элемент
            tooltip_state[text] = { start = now }
        else
            -- проверяем глобальную задержку
            if now - state.start >= tooltip_delay then
                reaper.ImGui_SetTooltip(ctx, text)
            end
        end
    else
        -- сброс, когда уводим мышь
        tooltip_state[text] = nil
    end
end

local function reset_to_defaults()
    flags.NoTitle = false
    flags.HideBackground = false
    flags.NoResize = false
    flags.AlwaysAutoResize = false
    flags.NoMove = false
    flags.NoDocking = true
    
    current_font_index = 1
    font_scale = 24
    second_font_index = 1
    second_font_scale = 24
    next_region_offset = 20
    
    text_color = 0xFFBB00FF
    shadow_color = 0x000000FF
    second_text_color = 0x99BB22FF
    second_shadow_color = 0x000000FF
    window_bg_color = 0x00000088
    
    border = false
    enable_wrap = true
    wrap_margin = 0
    enable_second_line = true
    show_progress = true
    progress_width = 400
    progress_height = 4
    progress_offset = 20
    align_center = true
    align_vertical = false
    fill_gaps = false
    show_tooltips = true
    attach_to_video = false
    attach_bottom = false
    attach_offset = 0
    ignore_newlines = true
    subtitle_advance = 0.35
    auto_accent_enabled = true
    
    save_settings()
    last_pos = nil
end

local function save_preset_to_file(path)
    local fh = io.open(path, "w")
    if not fh then return false end
    
    fh:write("NoTitle=" .. tostring(flags.NoTitle) .. "\n")
    fh:write("HideBackground=" .. tostring(flags.HideBackground) .. "\n")
    fh:write("NoResize=" .. tostring(flags.NoResize) .. "\n")
    fh:write("AlwaysAutoResize=" .. tostring(flags.AlwaysAutoResize) .. "\n")
    fh:write("NoMove=" .. tostring(flags.NoMove) .. "\n")
    fh:write("NoDocking=" .. tostring(flags.NoDocking) .. "\n")
    fh:write("current_font_index=" .. tostring(current_font_index) .. "\n")
    fh:write("font_scale=" .. tostring(font_scale) .. "\n")
    fh:write("text_color=" .. string.format("%08X", text_color) .. "\n")
    fh:write("shadow_color=" .. string.format("%08X", shadow_color) .. "\n")
    fh:write("second_font_index=" .. tostring(second_font_index) .. "\n")
    fh:write("second_font_scale=" .. tostring(second_font_scale) .. "\n")
    fh:write("next_region_offset=" .. tostring(next_region_offset) .. "\n")
    fh:write("second_text_color=" .. string.format("%08X", second_text_color) .. "\n")
    fh:write("second_shadow_color=" .. string.format("%08X", second_shadow_color) .. "\n")
    fh:write("window_bg_color=" .. string.format("%08X", window_bg_color) .. "\n")
    fh:write("border=" .. tostring(border) .. "\n")
    fh:write("enable_wrap=" .. tostring(enable_wrap) .. "\n")
    fh:write("wrap_margin=" .. tostring(wrap_margin) .. "\n")
    fh:write("enable_second_line=" .. tostring(enable_second_line) .. "\n")
    fh:write("show_progress=" .. tostring(show_progress) .. "\n")
    fh:write("progress_width=" .. tostring(progress_width) .. "\n")
    fh:write("progress_height=" .. tostring(progress_height) .. "\n")
    fh:write("progress_offset=" .. tostring(progress_offset) .. "\n")
    fh:write("align_center=" .. tostring(align_center) .. "\n")
    fh:write("align_vertical=" .. tostring(align_vertical) .. "\n")
    fh:write("fill_gaps=" .. tostring(fill_gaps) .. "\n")
    fh:write("show_tooltips=" .. tostring(show_tooltips) .. "\n")
    fh:write("attach_to_video=" .. tostring(attach_to_video) .. "\n")
    fh:write("attach_bottom=" .. tostring(attach_bottom) .. "\n")
    fh:write("attach_offset=" .. tostring(attach_offset) .. "\n")
    fh:write("ignore_newlines=" .. tostring(ignore_newlines) .. "\n")
    fh:write("subtitle_advance=" .. tostring(subtitle_advance) .. "\n")
    fh:write("auto_accent_enabled=" .. tostring(auto_accent_enabled) .. "\n")
    
    -- Write companion keys for SubPrompter interoperability
    fh:write("region_font_idx=" .. tostring(current_font_index) .. "\n")
    fh:write("region_scale=" .. tostring(font_scale) .. "\n")
    fh:write("item_font_idx=" .. tostring(second_font_index) .. "\n")
    fh:write("item_scale=" .. tostring(second_font_scale) .. "\n")
    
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

    if preset_data.NoTitle then flags.NoTitle = parse_bool(preset_data.NoTitle, flags.NoTitle) end
    if preset_data.HideBackground then flags.HideBackground = parse_bool(preset_data.HideBackground, flags.HideBackground) end
    if preset_data.NoResize then flags.NoResize = parse_bool(preset_data.NoResize, flags.NoResize) end
    if preset_data.AlwaysAutoResize then flags.AlwaysAutoResize = parse_bool(preset_data.AlwaysAutoResize, flags.AlwaysAutoResize) end
    if preset_data.NoMove then flags.NoMove = parse_bool(preset_data.NoMove, flags.NoMove) end
    if preset_data.NoDocking then flags.NoDocking = parse_bool(preset_data.NoDocking, flags.NoDocking) end
    
    local f_idx = preset_data.current_font_index or preset_data.region_font_idx
    if f_idx then current_font_index = parse_num(f_idx, current_font_index) end
    
    local f_scale = preset_data.font_scale or preset_data.region_scale
    if f_scale then font_scale = parse_num(f_scale, font_scale) end
    
    local f2_idx = preset_data.second_font_index or preset_data.item_font_idx
    if f2_idx then second_font_index = parse_num(f2_idx, second_font_index) end
    
    local f2_scale = preset_data.second_font_scale or preset_data.item_scale
    if f2_scale then second_font_scale = parse_num(f2_scale, second_font_scale) end
    
    if preset_data.text_color then text_color = parse_color(preset_data.text_color, text_color) end
    if preset_data.shadow_color then shadow_color = parse_color(preset_data.shadow_color, shadow_color) end
    if preset_data.next_region_offset then next_region_offset = parse_num(preset_data.next_region_offset, next_region_offset) end
    if preset_data.second_text_color then second_text_color = parse_color(preset_data.second_text_color, second_text_color) end
    if preset_data.second_shadow_color then second_shadow_color = parse_color(preset_data.second_shadow_color, second_shadow_color) end
    if preset_data.window_bg_color then window_bg_color = parse_color(preset_data.window_bg_color, window_bg_color) end
    
    if preset_data.border then border = parse_bool(preset_data.border, border) end
    if preset_data.enable_wrap then enable_wrap = parse_bool(preset_data.enable_wrap, enable_wrap) end
    if preset_data.wrap_margin then wrap_margin = parse_num(preset_data.wrap_margin, wrap_margin) end
    if preset_data.enable_second_line then enable_second_line = parse_bool(preset_data.enable_second_line, enable_second_line) end
    if preset_data.show_progress then show_progress = parse_bool(preset_data.show_progress, show_progress) end
    if preset_data.progress_width then progress_width = parse_num(preset_data.progress_width, progress_width) end
    if preset_data.progress_height then progress_height = parse_num(preset_data.progress_height, progress_height) end
    if preset_data.progress_offset then progress_offset = parse_num(preset_data.progress_offset, progress_offset) end
    
    if preset_data.align_center then align_center = parse_bool(preset_data.align_center, align_center) end
    if preset_data.align_vertical then align_vertical = parse_bool(preset_data.align_vertical, align_vertical) end
    if preset_data.fill_gaps then fill_gaps = parse_bool(preset_data.fill_gaps, fill_gaps) end
    if preset_data.show_tooltips then show_tooltips = parse_bool(preset_data.show_tooltips, show_tooltips) end
    if preset_data.attach_to_video then attach_to_video = parse_bool(preset_data.attach_to_video, attach_to_video) end
    if preset_data.attach_bottom then attach_bottom = parse_bool(preset_data.attach_bottom, attach_bottom) end
    if preset_data.attach_offset then attach_offset = parse_num(preset_data.attach_offset, attach_offset) end
    
    if preset_data.ignore_newlines then ignore_newlines = parse_bool(preset_data.ignore_newlines, ignore_newlines) end
    if preset_data.subtitle_advance then subtitle_advance = parse_num(preset_data.subtitle_advance, subtitle_advance) end
    if preset_data.auto_accent_enabled then auto_accent_enabled = parse_bool(preset_data.auto_accent_enabled, auto_accent_enabled) end
    
    save_settings()
    last_pos = nil
    return true
end

-- Контекстное меню
local function draw_context_menu()
    if reaper.ImGui_BeginPopup(ctx, "context_menu",
        reaper.ImGui_WindowFlags_NoResize() | reaper.ImGui_WindowFlags_NoSavedSettings()) then
        reaper.ImGui_PushItemWidth(ctx, CONTEXT_MENU_MIN_WIDTH)

        local changes = 0
        local function add_change(changed, new_value)
            changes = changes + (changed and 1 or 0)
            return new_value
        end

        -- Режим источника
        local label = (source_mode == 0) and str.m_regions
                    or (source_mode == -1) and (str.m_markers or "-1: Markers")
                    or string.format(str.m_items, source_mode, source_mode)

        if reaper.ImGui_BeginCombo(ctx, str.m_mode, label) then
            local modes = collect_source_modes() -- <== вот тут собираем список
            for _, mode in ipairs(modes) do
                if reaper.ImGui_Selectable(ctx, mode.label, source_mode == mode.id) then
                    source_mode = mode.id
                    ensure_valid_source_mode()
                    save_settings()
                end
            end
            reaper.ImGui_EndCombo(ctx)
        end
        tooltip(str.t_mode)

        -- Флаги окна
        reaper.ImGui_Separator(ctx)
        flags.NoMove          = add_change(reaper.ImGui_Checkbox(ctx, str.c_pin, flags.NoMove))
        tooltip(str.t_pin)
        flags.NoTitle         = add_change(reaper.ImGui_Checkbox(ctx, str.c_hide_title, flags.NoTitle))
        tooltip(str.t_hide_title)
        flags.HideBackground  = add_change(reaper.ImGui_Checkbox(ctx, str.c_hide_bg, flags.HideBackground))
        tooltip(str.t_hide_bg)
        border                = add_change(reaper.ImGui_Checkbox(ctx, str.c_border, border))
        tooltip(str.t_border)
        window_bg_color       = add_change(reaper.ImGui_ColorEdit4(ctx, str.c_bg_color, window_bg_color, reaper.ImGui_ColorEditFlags_NoInputs() | reaper.ImGui_ColorEditFlags_AlphaBar()))
        tooltip(str.t_bg_color)
        align_center          = add_change(reaper.ImGui_Checkbox(ctx, str.c_h_center, align_center))
        tooltip(str.t_h_center)
        align_vertical        = add_change(reaper.ImGui_Checkbox(ctx, str.c_v_center, align_vertical))
        tooltip(str.t_v_center)
        enable_wrap           = add_change(reaper.ImGui_Checkbox(ctx, str.c_wrap, enable_wrap))
        tooltip(str.t_wrap)
        if enable_wrap then
            local changed_wm, new_wm = reaper.ImGui_InputInt(ctx, str.c_wrap_margin, wrap_margin)
            if changed_wm then
                wrap_margin = add_change(true, math.max(0, math.min(300, new_wm)))
            end
            tooltip(str.t_wrap_margin)
            -- Показываем направляющие если слайдер активен или на него наведена мышь
            show_wrap_guides = reaper.ImGui_IsItemActive(ctx) or reaper.ImGui_IsItemHovered(ctx)
        else
            show_wrap_guides = false
        end
        local old_ignore_newlines = ignore_newlines
        ignore_newlines       = add_change(reaper.ImGui_Checkbox(ctx, str.c_ignore_nl, ignore_newlines))
        tooltip(str.t_ignore_nl)
        if old_ignore_newlines ~= ignore_newlines then
            last_pos = nil -- Сбрасываем кэш при изменении опции
        end
        fill_gaps             = add_change(reaper.ImGui_Checkbox(ctx, str.c_fill_gaps, fill_gaps))
        tooltip(str.t_fill_gaps)
        
        local old_auto_accent = auto_accent_enabled
        auto_accent_enabled = add_change(reaper.ImGui_Checkbox(ctx, str.c_auto_accent or "Auto-accent (stress)", auto_accent_enabled))
        tooltip(str.t_auto_accent)
        if old_auto_accent ~= auto_accent_enabled then
            last_pos = nil -- сбрасываем кэш
        end
        local old_sub_adv = subtitle_advance
        local changed_sa, new_sa = reaper.ImGui_InputDouble(ctx, str.c_subtitle_advance or "Subtitle advance (s)", subtitle_advance, 0.05, 0.1, "%.2f")
        if changed_sa then
            subtitle_advance = add_change(true, math.max(0.0, math.min(2.0, new_sa)))
        end
        tooltip(str.t_subtitle_advance)
        if old_sub_adv ~= subtitle_advance then
            last_pos = nil
        end
        flags.NoResize        = add_change(reaper.ImGui_Checkbox(ctx, str.c_no_resize, flags.NoResize))
        tooltip(str.t_no_resize)
        flags.AlwaysAutoResize= add_change(reaper.ImGui_Checkbox(ctx, str.c_auto_resize, flags.AlwaysAutoResize))
        tooltip(str.t_auto_resize)
        attach_to_video       = add_change(reaper.ImGui_Checkbox(ctx, str.c_attach_video, attach_to_video))
        tooltip(str.t_attach_video)
        -- Дополнительные настройки привязки (показываем только если attach_to_video = true)
        if attach_to_video then
            -- Чекбокс режима привязки
            attach_bottom = add_change(reaper.ImGui_Checkbox(ctx, str.c_attach_bottom, attach_bottom))
            tooltip(str.t_attach_bottom)
            
            -- Слайдер отступа (заменен на поле ввода)
            local changed_ao, new_ao = reaper.ImGui_InputInt(ctx, str.c_attach_offset, attach_offset)
            if changed_ao then
                attach_offset = add_change(true, math.max(0, math.min(100, new_ao)))
            end
            tooltip(str.t_attach_offset)
        end
        
        
        -- Стиль первой строки
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Text(ctx, str.h_first_line)
        if reaper.ImGui_BeginCombo(ctx, str.c_font, available_fonts[current_font_index]) then
            for i, name in ipairs(available_fonts) do
                if reaper.ImGui_Selectable(ctx, name, i == current_font_index) then
                    current_font_index = i
                    changes = 1
                end
            end
            reaper.ImGui_EndCombo(ctx)
        end
        local changed_fs, new_fs = reaper.ImGui_InputInt(ctx, str.c_scale, font_scale, 1, 5)
        if changed_fs then
            font_scale = add_change(true, math.max(10, math.min(100, new_fs)))
        end
        text_color      = add_change(reaper.ImGui_ColorEdit4(ctx, str.c_color, text_color, reaper.ImGui_ColorEditFlags_NoInputs() | reaper.ImGui_ColorEditFlags_AlphaBar()))
        shadow_color    = add_change(reaper.ImGui_ColorEdit4(ctx, str.c_shadow, shadow_color, reaper.ImGui_ColorEditFlags_NoInputs() | reaper.ImGui_ColorEditFlags_AlphaBar()))

        -- Прогрессивный бар
        reaper.ImGui_Separator(ctx)
        show_progress = add_change(reaper.ImGui_Checkbox(ctx, str.c_progress, show_progress))
        tooltip(str.t_progress)
        if show_progress then
            local changed_pw, new_pw = reaper.ImGui_InputInt(ctx, str.c_length, progress_width, 10, 50)
            if changed_pw then
                progress_width = add_change(true, math.max(200, math.min(2000, new_pw)))
            end
            local changed_ph, new_ph = reaper.ImGui_InputInt(ctx, str.c_thickness, progress_height, 1, 2)
            if changed_ph then
                progress_height = add_change(true, math.max(1, math.min(10, new_ph)))
            end
            local changed_po, new_po = reaper.ImGui_InputInt(ctx, str.c_offset, progress_offset, 5, 10)
            if changed_po then
                progress_offset = add_change(true, math.max(0, math.min(200, new_po)))
            end
        end
        
        -- Стиль второй строки
        reaper.ImGui_Separator(ctx)
        enable_second_line = add_change(reaper.ImGui_Checkbox(ctx, str.c_second_line, enable_second_line))
        tooltip(str.t_second_line)
        if enable_second_line then
            if reaper.ImGui_BeginCombo(ctx, str.c_font2, available_fonts[second_font_index]) then
                for i, name in ipairs(available_fonts) do
                    if reaper.ImGui_Selectable(ctx, name, i == second_font_index) then
                        second_font_index = i
                        changes = 1
                    end
                end
                reaper.ImGui_EndCombo(ctx)
            end
            local changed_sfs, new_sfs = reaper.ImGui_InputInt(ctx, str.c_scale2, second_font_scale, 1, 5)
            if changed_sfs then
                second_font_scale = add_change(true, math.max(10, math.min(100, new_sfs)))
            end
            local changed_nro, new_nro = reaper.ImGui_InputInt(ctx, str.c_offset2, next_region_offset, 5, 10)
            if changed_nro then
                next_region_offset = add_change(true, math.max(0, math.min(200, new_nro)))
            end
            second_text_color   = add_change(reaper.ImGui_ColorEdit4(ctx, str.c_color2, second_text_color, reaper.ImGui_ColorEditFlags_NoInputs() | reaper.ImGui_ColorEditFlags_AlphaBar()))
            second_shadow_color = add_change(reaper.ImGui_ColorEdit4(ctx, str.c_shadow2, second_shadow_color, reaper.ImGui_ColorEditFlags_NoInputs() | reaper.ImGui_ColorEditFlags_AlphaBar()))
        end

        reaper.ImGui_Separator(ctx)
        flags.NoDocking = add_change(reaper.ImGui_Checkbox(ctx, str.c_no_dock, flags.NoDocking))
        tooltip(str.t_no_dock)
        show_tooltips   = add_change(reaper.ImGui_Checkbox(ctx, str.c_tooltips, show_tooltips))
        tooltip(str.t_tooltips)

        -- язык
        reaper.ImGui_Separator(ctx)
        if reaper.ImGui_BeginCombo(ctx, str.c_language, lang) then
            for _, l in ipairs(languages) do
                if reaper.ImGui_Selectable(ctx, l, lang == l) then
                    lang = l
                    load_language_strings(lang)
                    changes = 1
                end
            end
            reaper.ImGui_EndCombo(ctx)
        end

        -- Presets & Defaults submenu
        reaper.ImGui_Separator(ctx)
        if reaper.ImGui_BeginMenu(ctx, "Presets & Defaults") then
            -- Reset button
            if reaper.ImGui_MenuItem(ctx, "Reset to Default") then
                reset_to_defaults()
            end
            if reaper.ImGui_MenuItem(ctx, str.c_reset_colors or "Reset Colors to Default") then
                text_color = 0xFFBB00FF
                shadow_color = 0x000000FF
                second_text_color = 0x99BB22FF
                second_shadow_color = 0x000000FF
                window_bg_color = 0x00000088
                save_settings()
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

        -- Сохраняем настройки, если были изменения
        if changes > 0 then save_settings() end

        -- кнопка закрытия
        reaper.ImGui_Separator(ctx)
        if reaper.ImGui_Button(ctx, str.b_close) then
            close_requested = true
            reaper.ImGui_CloseCurrentPopup(ctx)
        end

        reaper.ImGui_PopItemWidth(ctx)
        reaper.ImGui_EndPopup(ctx)
    end
end

-- Функция для сбалансированного переноса текста
local function balanced_wrap(ctx, text, max_w)
    local words = {}
    for word in string.gmatch(text, "%S+") do
        table.insert(words, word)
    end
    if #words <= 1 then return {text} end

    -- если строка помещается целиком → без переноса
    local total_w = reaper.ImGui_CalcTextSize(ctx, text)
    if total_w <= max_w then
        return {text}
    end

    -- ищем оптимальное место для разрыва
    local best_diff = math.huge
    local best_idx = nil
    for i = 1, #words-1 do
        local left = table.concat(words, " ", 1, i)
        local right = table.concat(words, " ", i+1, #words)
        local w_left = reaper.ImGui_CalcTextSize(ctx, left)
        local w_right = reaper.ImGui_CalcTextSize(ctx, right)

        -- обе половины должны иметь шанс влезть
        if w_left <= max_w and w_right <= max_w * 1.5 then
            local diff = math.abs(w_left - w_right)
            if diff < best_diff then
                best_diff = diff
                best_idx = i
            end
        end
    end

    if not best_idx then
        -- fallback: обычный wrap по max_w
        local lines, current = {}, ""
        for _, word in ipairs(words) do
            local test_line = (current == "") and word or (current .. " " .. word)
            local w = reaper.ImGui_CalcTextSize(ctx, test_line)
            if w > max_w and current ~= "" then
                table.insert(lines, current)
                current = word
            else
                current = test_line
            end
        end
        if current ~= "" then table.insert(lines, current) end
        return lines
    end

    -- делим строку на две части
    local left = table.concat(words, " ", 1, best_idx)
    local right = table.concat(words, " ", best_idx+1, #words)

    -- рекурсивно обрабатываем обе части
    local left_lines = balanced_wrap(ctx, left, max_w)
    local right_lines = balanced_wrap(ctx, right, max_w)

    -- объединяем
    for i = 1, #right_lines do table.insert(left_lines, right_lines[i]) end
    return left_lines
end

-- Функция отрисовки текста
local function draw_centered_text(ctx, text, font_index, font_scale, text_color, shadow_color, win_w)
    text = process_accents(text)
    local font_to_push = font_objects[font_index] or font_objects[1]
    reaper.ImGui_PushFont(ctx, font_to_push, font_scale)

    local lines = {}
    for line in string.gmatch(text .. "\n", "(.-)\n") do
        if enable_wrap and line ~= "" then
            -- Учитываем отступы padding и wrap_margin с обеих сторон
            local max_wrap_width = win_w - padding_x*2 - wrap_margin*2
            local wrapped = balanced_wrap(ctx, line, max_wrap_width)
            for _, l in ipairs(wrapped) do
                table.insert(lines, l)
            end
        else
            table.insert(lines, line)
        end

    end
    if #lines == 0 then lines = {" "} end

    local max_w = 0
    for _, line in ipairs(lines) do
        local w = reaper.ImGui_CalcTextSize(ctx, line) or 0
        if w > max_w then max_w = w end
    end

    local shadow_offset = 2
    local line_h = reaper.ImGui_GetTextLineHeight(ctx)
    local draw_list = reaper.ImGui_GetWindowDrawList(ctx)

    for _, line in ipairs(lines) do
        local w = reaper.ImGui_CalcTextSize(ctx, line) or 0
        local cur_y = reaper.ImGui_GetCursorPosY(ctx)
        local cur_x
        if align_center then
            cur_x = (win_w - max_w)/2 + (max_w - w)/2
        else
            cur_x = wrap_margin  -- выравнивание влево с учетом отступа
        end

        if line ~= "" then
            if border then
                local win_x, win_y = reaper.ImGui_GetWindowPos(ctx)
                local rect_x1 = win_x + cur_x - padding_x
                local rect_y1 = win_y + cur_y - padding_y
                local rect_x2 = rect_x1 + w + padding_x*2
                local rect_y2 = rect_y1 + line_h + padding_y*2
                reaper.ImGui_DrawList_AddRectFilled(draw_list, rect_x1, rect_y1, rect_x2, rect_y2, window_bg_color or 0x000000AA, 4)
            end

            reaper.ImGui_SetCursorPosX(ctx, cur_x + shadow_offset)
            reaper.ImGui_SetCursorPosY(ctx, cur_y + shadow_offset)
            reaper.ImGui_TextColored(ctx, shadow_color, line)

            reaper.ImGui_SetCursorPosX(ctx, cur_x)
            reaper.ImGui_SetCursorPosY(ctx, cur_y)
            reaper.ImGui_TextColored(ctx, text_color, line)
        else
            reaper.ImGui_Dummy(ctx, 1, line_h)
        end
    end

    reaper.ImGui_PopFont(ctx)
end

-- Получение текущего и следующего регионов
local function get_current_and_next_region_names(pos)
    local _, num_markers, num_regions = reaper.CountProjectMarkers(0)

    local regions = {}
    for i = 0, (num_markers + num_regions) - 1 do
        local ret, isrgn, startpos, endpos, name = reaper.EnumProjectMarkers3(0, i)
        if ret and ret > 0 and isrgn and startpos then
            if ignore_newlines then name = string.gsub(name or "", "\n", " ") end
            table.insert(regions, {start = startpos, stop = endpos, name = name or ""})
        end
    end

    table.sort(regions, function(a,b) return a.start < b.start end)

    local current, nextreg = "", ""
    local nearest_dist = math.huge
    local nearest_idx = nil

    for i, r in ipairs(regions) do
        -- если внутри региона → он становится текущим
        if pos >= r.start and pos < r.stop then
            current = r.name
            if regions[i+1] then
                nextreg = regions[i+1].name
            end
            return current, nextreg, r.start, r.stop
        end

        -- иначе ищем ближайший регион по старту/концу
        local dist = math.min(math.abs(pos - r.start), math.abs(pos - r.stop))
        if dist < nearest_dist then
            nearest_dist = dist
            nearest_idx = i
        end
    end

    -- если не внутри региона → ближайший становится текущим
    if fill_gaps and nearest_idx then
        current = regions[nearest_idx].name
        if regions[nearest_idx+1] then
            nextreg = regions[nearest_idx+1].name
        end
        return current, nextreg, regions[nearest_idx].start, regions[nearest_idx].stop
    end

    -- fallback: регионов нет или fill_gaps выключен
    return "", "", 0, 0
end

-- Получение текущего и следующего маркеров
local function get_current_and_next_marker_names(pos)
    local _, num_markers, num_regions = reaper.CountProjectMarkers(0)

    local markers = {}
    for i = 0, (num_markers + num_regions) - 1 do
        local ret, isrgn, startpos, endpos, name = reaper.EnumProjectMarkers3(0, i)
        if ret and ret > 0 and not isrgn and startpos then
            if ignore_newlines then name = string.gsub(name or "", "\n", " ") end
            table.insert(markers, {start = startpos, stop = startpos, name = name or ""})
        end
    end

    table.sort(markers, function(a,b) return a.start < b.start end)

    local all_starts = {}
    for i = 0, (num_markers + num_regions) - 1 do
        local ret, isrgn, startpos = reaper.EnumProjectMarkers3(0, i)
        if ret and ret > 0 and startpos then
            table.insert(all_starts, startpos)
        end
    end
    table.sort(all_starts)

    for _, m in ipairs(markers) do
        local next_t = nil
        for _, t in ipairs(all_starts) do
            if t > m.start then
                next_t = t
                break
            end
        end
        if next_t then
            m.stop = math.min(m.start + 3.0, next_t)
        else
            m.stop = m.start + 3.0
        end
    end

    local current, nextreg = "", ""
    local nearest_dist = math.huge
    local nearest_idx = nil

    for i, m in ipairs(markers) do
        if pos >= m.start and pos < m.stop then
            current = m.name
            if markers[i+1] then
                nextreg = markers[i+1].name
            end
            return current, nextreg, m.start, m.stop
        end

        local dist = math.min(math.abs(pos - m.start), math.abs(pos - m.stop))
        if dist < nearest_dist then
            nearest_dist = dist
            nearest_idx = i
        end
    end

    if fill_gaps and nearest_idx then
        current = markers[nearest_idx].name
        if markers[nearest_idx+1] then
            nextreg = markers[nearest_idx+1].name
        end
        return current, nextreg, markers[nearest_idx].start, markers[nearest_idx].stop
    end

    return "", "", 0, 0
end

-- Получение текущего и следующего текстового итема на заданном треке
local function get_text_item_name(item)
    if not item or not reaper.ValidatePtr(item, "MediaItem*") then return nil end
    local take = reaper.GetActiveTake(item)
    if take and reaper.ValidatePtr(take, "MediaItem_Take*") then
        return nil
    end
    local _, notes = reaper.GetSetMediaItemInfo_String(item, "P_NOTES", "", false)
    if notes and notes ~= "" then
        if ignore_newlines then notes = string.gsub(notes, "\n", " ") end
        return notes
    end
    return nil
end
-- Вспомогательная функция для поиска следующего текстового итема
local function find_next_text_item(track, start_idx)
    local items = reaper.CountTrackMediaItems(track)
    for j = start_idx, items-1 do
        local it = reaper.GetTrackMediaItem(track, j)
        if it and reaper.ValidatePtr(it, "MediaItem*") then
            local name = get_text_item_name(it)
            if name then
                return name
            end
        end
    end
    return ""
end

local function get_current_and_next_items(track, pos)
    local items = reaper.CountTrackMediaItems(track)
    local current, next_item = "", ""
    local nearest_dist, nearest_idx = math.huge, nil
    local start_pos, stop_pos = 0, 0

    for i = 0, items-1 do
        local it = reaper.GetTrackMediaItem(track, i)
        if it and reaper.ValidatePtr(it, "MediaItem*") then
            local it_start = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
            local len = reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
            local it_stop = it_start + len
            local name = get_text_item_name(it)

            if name then
                if pos >= it_start and pos < it_stop then
                    current = name
                    next_item = find_next_text_item(track, i+1)
                    return current, next_item, it_start, it_stop
                end
                local dist = math.min(math.abs(pos - it_start), math.abs(pos - it_stop))
                if dist < nearest_dist then
                    nearest_dist = dist
                    nearest_idx = i
                end
            end
        end
    end

    if fill_gaps and nearest_idx then
        local it = reaper.GetTrackMediaItem(track, nearest_idx)
        if it and reaper.ValidatePtr(it, "MediaItem*") then
            local name = get_text_item_name(it)
            if name then
                current = name
                next_item = find_next_text_item(track, nearest_idx+1)
                start_pos = reaper.GetMediaItemInfo_Value(it, "D_POSITION")
                local len = reaper.GetMediaItemInfo_Value(it, "D_LENGTH")
                stop_pos = start_pos + len
            end
        end
        return current, next_item, start_pos, stop_pos
    end

    return "", "", 0, 0
end

-- Функция для получения координат видеоокна REAPER
local function get_video_window_pos()
    if not reaper.JS_Window_Find then
        return nil, nil, nil, nil  -- js_ReaScriptAPI не установлен
    end
    
    -- Ищем видеоокно (Video Window)
    local video_hwnd = reaper.JS_Window_Find("Video Window", true)
    
    if video_hwnd then
        local retval, x1, y1, x2, y2 = reaper.JS_Window_GetRect(video_hwnd)
        if retval then
            return x1, y1, x2, y2
        end
    end
    
    return nil, nil, nil, nil
end

-- Проверка изменения позиции видеоокна и пересчет координат привязки
local function check_video_window_moved()
    -- Получаем текущие координаты видеоокна
    local x1, y1, x2, y2 = get_video_window_pos()
    
    -- Если видеоокна нет - выходим
    if not x1 then
        video_cache_valid = false
        return false
    end
    
    -- Проверяем, изменились ли координаты
    if video_cache_valid and cached_video_x1 == x1 and cached_video_y1 == y1 and 
       cached_video_x2 == x2 and cached_video_y2 == y2 then
        -- Координаты не изменились, используем кэш
        return true
    end
    
    -- Координаты изменились или кэш невалиден - пересчитываем позиции
    local video_width = x2 - x1
    local video_height = y2 - y1
    
    -- Окно растягивается по ширине видеоокна
    attach_x = x1
    attach_w = video_width
    
    -- Рассчитываем Y позицию в зависимости от режима привязки
    -- Ограничиваем offset, чтобы окно не выходило за границы видеоокна
    local max_offset = math.max(0, video_height - win_h)
    local offset_pixels = math.min(attach_offset * video_height / 100, max_offset)
    
    if attach_bottom then
        -- Привязка к низу: y2 - высота окна - offset
        attach_y = y2 - win_h - offset_pixels
    else
        -- Привязка к верху: y1 + offset
        attach_y = y1 + offset_pixels
    end
    
    -- Сохраняем в кэш
    cached_video_x1, cached_video_y1, cached_video_x2, cached_video_y2 = x1, y1, x2, y2
    cached_attach_x, cached_attach_y, cached_attach_w = attach_x, attach_y, attach_w
    video_cache_valid = true
    
    return true
end

local function debug_window()
    local debugger_visible, debugger_open = reaper.ImGui_Begin(ctx, "Debugger", true)
    if debugger_visible then
        reaper.ImGui_Text(ctx, "=== Video Window Coordinates ===")
        reaper.ImGui_Separator(ctx)
        
        local x1, y1, x2, y2 = get_video_window_pos()
        if x1 then
            local video_width = x2 - x1
            local video_height = y2 - y1
            reaper.ImGui_Text(ctx, string.format("Size: %.0f x %.0f", video_width, video_height))
            reaper.ImGui_Text(ctx, string.format("X: %.0f, %.0f", x1, x2))
            reaper.ImGui_Text(ctx, string.format("Y: %.0f, %.0f", y1, y2))
        else
            reaper.ImGui_Text(ctx, "Video Window NOT FOUND")
            reaper.ImGui_Separator(ctx)
            if not reaper.JS_Window_Find then
                reaper.ImGui_TextWrapped(ctx, "js_ReaScriptAPI not installed")
                reaper.ImGui_TextWrapped(ctx, "Install via ReaPack -> ReaTeam Extensions")
            else
                reaper.ImGui_TextWrapped(ctx, "Video Window is not open")
                reaper.ImGui_Text(ctx, "or window title is different")
            end
        end

        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Text(ctx, "=== Cache Status ===")
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Text(ctx, string.format("Video Cache: %s", video_cache_valid and "VALID (using cache)" or "INVALID (recalculating)"))
        reaper.ImGui_Text(ctx, string.format("User Resizing: %s", is_user_resizing and "YES (attach disabled)" or "NO"))
        reaper.ImGui_TextWrapped(ctx, "Cache invalidates on: 1st run, video window moved, settings changed, SubOverlay resized")
        
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Text(ctx, "=== Current SubOverlay Window ===")
        reaper.ImGui_Separator(ctx)
        if win_w and win_h then
            reaper.ImGui_Text(ctx, string.format("Position: %.0f x %.0f", win_X, win_Y))
            reaper.ImGui_Text(ctx, string.format("Size: %.0f x %.0f", win_w, win_h))
        else
            reaper.ImGui_Text(ctx, "Window size not available yet")
        end
        
        reaper.ImGui_Separator(ctx)
        reaper.ImGui_Text(ctx, "=== Current Attach Position ===")
        reaper.ImGui_Separator(ctx)
        if attach_x and attach_y then
            reaper.ImGui_Text(ctx, string.format("Attach X: %.0f", attach_x))
            reaper.ImGui_Text(ctx, string.format("Attach Y: %.0f", attach_y))
            reaper.ImGui_Text(ctx, string.format("Attach W: %.0f", attach_w or 0))
        else
            reaper.ImGui_Text(ctx, "Not attached or video window not found")
        end
    end
    reaper.ImGui_End(ctx)
end

local last_accent_check_time = 0

local function sync_source_from_prompter()
    local guid = _G.SubtitlePrompter_ActiveSourceGuid
    if not guid then return end

    if guid == "regions" or guid == "combined" then
        source_mode = 0
    elseif guid == "markers" then
        source_mode = -1
    elseif guid:sub(1, 6) == "items_" then
        local target_guid = guid:sub(7)
        local num_tracks = reaper.CountTracks(0)
        for i = 0, num_tracks - 1 do
            local tr = reaper.GetTrack(0, i)
            if tr then
                local tr_guid = reaper.GetTrackGUID(tr)
                if tr_guid == target_guid then
                    source_mode = i + 1
                    break
                end
            end
        end
    end
end

-- =========================
-- Остальной основной цикл
-- =========================
local safe_loop

local function loop()
    -- Check shared settings from prompter periodically
    local cur_time = reaper.time_precise()
    if cur_time - last_accent_check_time > 1.0 then
        last_accent_check_time = cur_time
        local changed = false
        
        -- Sync active source from Prompter
        local old_source_mode = source_mode
        sync_source_from_prompter()
        if source_mode ~= old_source_mode then
            last_pos = nil
        end
        
        local prom_accent = reaper.GetExtState("SubtitlePrompter", "auto_accent_enabled")
        if prom_accent ~= "" then
            local new_val = (prom_accent == "true")
            if new_val ~= auto_accent_enabled then
                auto_accent_enabled = new_val
                changed = true
            end
        end
        
        local prom_ignore_nl = reaper.GetExtState("SubtitlePrompter", "ignore_newlines")
        if prom_ignore_nl ~= "" then
            local new_val = (prom_ignore_nl == "true")
            if new_val ~= ignore_newlines then
                ignore_newlines = new_val
                changed = true
            end
        end
        
        local prom_font_idx = reaper.GetExtState("SubtitlePrompter", "region_font_idx")
        if prom_font_idx ~= "" then
            local new_idx = tonumber(prom_font_idx) or 1
            if new_idx ~= current_font_index then
                current_font_index = new_idx
                second_font_index = new_idx
                changed = true
            end
        end
        
        local prom_font_scale = reaper.GetExtState("SubtitlePrompter", "region_scale")
        if prom_font_scale ~= "" then
            local new_scale = tonumber(prom_font_scale) or 24
            if new_scale ~= font_scale then
                font_scale = new_scale
                second_font_scale = new_scale
                changed = true
            end
        end
        
        if changed then
            last_pos = nil -- force update/redraw
        end
    end

    reaper.ImGui_PushFont(ctx, ui_font, UI_FONT_SCALE)
    reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_WindowBorderSize(), 0)
    reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_WindowBg(), window_bg_color)
    
    local window_flags = reaper.ImGui_WindowFlags_NoScrollbar()
    if flags.NoTitle then window_flags = window_flags | reaper.ImGui_WindowFlags_NoTitleBar() end
    if flags.NoResize then window_flags = window_flags | reaper.ImGui_WindowFlags_NoResize() end
    if flags.AlwaysAutoResize then window_flags = window_flags | reaper.ImGui_WindowFlags_AlwaysAutoResize() end
    if flags.NoDocking then window_flags = window_flags | reaper.ImGui_WindowFlags_NoDocking() end
    if flags.NoMove then window_flags = window_flags | reaper.ImGui_WindowFlags_NoMove() end

    if flags.HideBackground and reaper.ImGui_SetNextWindowBgAlpha then
        reaper.ImGui_SetNextWindowBgAlpha(ctx, 0)
    end

    -- Устанавливаем начальный размер и позицию окна (только при первом запуске)
    reaper.ImGui_SetNextWindowSize(ctx, win_w, win_h, reaper.ImGui_Cond_FirstUseEver())
    reaper.ImGui_SetNextWindowPos(ctx, win_X, win_Y, reaper.ImGui_Cond_FirstUseEver())
    
    -- Если включена привязка к видеоокну и пользователь НЕ изменяет размер - применяем позиции
    if attach_to_video and not is_user_resizing and check_video_window_moved() then
        reaper.ImGui_SetNextWindowPos(ctx, attach_x, attach_y)
        reaper.ImGui_SetNextWindowSize(ctx, attach_w, win_h)
    end

    local visible, open = reaper.ImGui_Begin(ctx, "SubOverlay", win_open, window_flags)

    if visible then
        local new_win_w, new_win_h = reaper.ImGui_GetWindowSize(ctx)
        
        -- Проверяем, изменился ли размер окна
        local size_changed = (new_win_w ~= win_w or new_win_h ~= win_h)
        
        -- Определяем, изменяет ли пользователь размер окна (зажата левая кнопка мыши + размер меняется)
        local mouse_down = reaper.ImGui_IsMouseDown(ctx, 0)
        
        if size_changed and mouse_down then
            -- Пользователь изменяет размер окна
            is_user_resizing = true
        elseif not mouse_down then
            -- Кнопка мыши отпущена - завершаем ресайз
            if is_user_resizing then
                is_user_resizing = false
                if attach_to_video then
                    video_cache_valid = false -- Инвалидируем кэш для пересчета позиций
                    save_settings() -- Сохраняем высоту окна для привязки к видео
                end
            end
        end
        
        if size_changed then
            win_w, win_h = new_win_w, new_win_h
            if attach_to_video and not is_user_resizing then
                video_cache_valid = false -- Инвалидируем кэш при изменении размера
            end
        end
        
        ensure_valid_source_mode()

        
        -- Определяем текущую позицию плейхеда/курсора
        local play_state = reaper.GetPlayState()
        local raw_pos = (play_state & 1) == 1 and reaper.GetPlayPosition() or reaper.GetCursorPosition()
        local pos = raw_pos + (subtitle_advance or 0.0)
        
        -- Проверяем, нужно ли обновлять данные
        local current, nextreg, start_pos, stop_pos
        if pos ~= last_pos then
            -- Позиция изменилась - обновляем данные
            last_pos = pos
            if source_mode == 0 then
                current, nextreg, start_pos, stop_pos = get_current_and_next_region_names(pos)
            elseif source_mode == -1 then
                current, nextreg, start_pos, stop_pos = get_current_and_next_marker_names(pos)
            else
                local tr = reaper.GetTrack(0, source_mode-1)
                if tr and reaper.ValidatePtr(tr, "MediaTrack*") then
                    current, nextreg, start_pos, stop_pos = get_current_and_next_items(tr, pos)
                else
                    current, nextreg, start_pos, stop_pos = "", "", 0, 0
                end
            end
            -- Сохраняем в кэш
            cached_current, cached_next, cached_start, cached_stop = current, nextreg, start_pos, stop_pos
        else
            -- Позиция не изменилась - используем кэш
            current, nextreg, start_pos, stop_pos = cached_current, cached_next, cached_start, cached_stop
        end

        local progress = 0.0
        if start_pos and stop_pos and stop_pos > start_pos then
            if pos >= start_pos and pos <= stop_pos then
                local rel = (pos - start_pos) / (stop_pos - start_pos)
                progress = math.max(0, math.min(1, rel))
            end
        end

        -- Вертикальное центрирование (если включено)
        if align_vertical then
            -- Рассчитываем общую высоту контента
            local total_height = 0
            
            -- Высота первой строки
            reaper.ImGui_PushFont(ctx, font_objects[current_font_index] or font_objects[1], font_scale)
            local calc_width = win_w - padding_x*2 - wrap_margin*2
            local _, first_line_height = reaper.ImGui_CalcTextSize(ctx, current or " ", 0, 0, false, calc_width)
            reaper.ImGui_PopFont(ctx)
            total_height = total_height + first_line_height
            
            -- Высота прогресс-бара (если включен)
            if show_progress then
                total_height = total_height + progress_offset + progress_height
            end
            
            -- Высота второй строки (если включена)
            if enable_second_line then
                reaper.ImGui_PushFont(ctx, font_objects[second_font_index] or font_objects[1], second_font_scale)
                local _, second_line_height = reaper.ImGui_CalcTextSize(ctx, nextreg or " ", 0, 0, false, calc_width)
                reaper.ImGui_PopFont(ctx)
                total_height = total_height + next_region_offset + second_line_height
            end
            
            -- Устанавливаем начальную позицию Y для центрирования
            local start_y = math.max(0, (win_h - total_height) / 2)
            reaper.ImGui_SetCursorPosY(ctx, start_y)
        end
        
        -- отрисовка текста
        draw_centered_text(ctx, current, current_font_index, font_scale, text_color, shadow_color, win_w) -- первая строка

        -- прогресс-бар
        if show_progress then
            local cur_y = reaper.ImGui_GetCursorPosY(ctx)
            reaper.ImGui_SetCursorPosY(ctx, cur_y + progress_offset)
            if progress > 0 then
                if align_center then
                    reaper.ImGui_SetCursorPosX(ctx, (win_w - progress_width) / 2)
                end
                reaper.ImGui_PushStyleVar(ctx, reaper.ImGui_StyleVar_FrameRounding(), 6)
                reaper.ImGui_ProgressBar(ctx, progress, progress_width, progress_height, "")
                reaper.ImGui_PopStyleVar(ctx)
            else
                -- если бар "невидимый" (между регионами/итемами)
                reaper.ImGui_Dummy(ctx, progress_width, progress_height)
            end
        end

        if enable_second_line then -- проверка на включение второй строки
            local cur_y = reaper.ImGui_GetCursorPosY(ctx)
            reaper.ImGui_SetCursorPosY(ctx, cur_y + next_region_offset) -- отступ до второй строки
            draw_centered_text(ctx, nextreg, second_font_index, second_font_scale, second_text_color, second_shadow_color, win_w) -- вторая строка
        end


        
        win_X, win_Y = reaper.ImGui_GetWindowPos(ctx)
        local hovered = reaper.ImGui_IsWindowHovered(ctx)
        -- Кнопка закрытия в правом верхнем углу
        if flags.NoTitle then
            local button_size = 20
            local button_x = win_w - button_size - 10
            local button_y = 10
            reaper.ImGui_SetCursorPos(ctx, button_x, button_y)
            -- Прозрачная кнопка с крестиком
            reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Button(), 0x00000000)  -- прозрачная
            reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonHovered(), 0xFF000088)  -- красноватая при наведении
            reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_ButtonActive(), 0xFF0000FF)  -- красная при клике
            if reaper.ImGui_IsWindowHovered(ctx) then
                reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Text(), 0xFFFFFFFF)  -- белый при наведении
            else
                reaper.ImGui_PushStyleColor(ctx, reaper.ImGui_Col_Text(), 0xFFFFFF00)  -- полупрозрачный
            end
            if reaper.ImGui_Button(ctx, "✕##close", button_size, button_size) then
                close_requested = true
            end
            reaper.ImGui_PopStyleColor(ctx, 4)
        end

        if hovered and reaper.ImGui_IsMouseClicked(ctx, 1, false) then
            reaper.ImGui_SetNextWindowSize(ctx, 200, 0, reaper.ImGui_Cond_Appearing())
            reaper.ImGui_OpenPopup(ctx, "context_menu")
        end

        -- Отрисовка направляющих линий для отступа переноса
        if show_wrap_guides and wrap_margin > 0 then
            local draw_list = reaper.ImGui_GetWindowDrawList(ctx)
            local guide_color = 0x00FFFFFF  -- яркий бирюзовый (cyan)
            
            -- Левая линия
            local left_x = win_X + wrap_margin
            reaper.ImGui_DrawList_AddLine(draw_list, left_x, win_Y, left_x, win_Y + win_h, guide_color, 1.0)
            
            -- Правая линия
            local right_x = win_X + win_w - wrap_margin
            reaper.ImGui_DrawList_AddLine(draw_list, right_x, win_Y, right_x, win_Y + win_h, guide_color, 1.0)
        end
        
        --debug_window()
        draw_context_menu()
    end
    reaper.ImGui_End(ctx)

    reaper.ImGui_PopStyleColor(ctx)
    reaper.ImGui_PopStyleVar(ctx)
    reaper.ImGui_PopFont(ctx)
    
    local continue_running = (open ~= false) and not close_requested and not _G.SubOverlay_CloseRequested
    if continue_running then
        _G.SubOverlay_Running = true
        reaper.defer(safe_loop)
    else
        _G.SubOverlay_Running = nil
        _G.SubOverlay_CloseRequested = nil
        close_requested = false
    end
end

function safe_loop()
    local ok, err = xpcall(loop, debug.traceback)
    if not ok then
        reaper.ShowMessageBox(tostring(err), "SubOverlay Error", 0)
        local f = io.open(reaper.GetResourcePath() .. "/Scripts/SubMaster/suboverlay_crash.txt", "w")
        if f then
            f:write(tostring(err))
            f:close()
        end
    end
end

sync_source_from_prompter()
ensure_valid_source_mode()

_G.SubOverlay_Running = true
reaper.defer(safe_loop)

