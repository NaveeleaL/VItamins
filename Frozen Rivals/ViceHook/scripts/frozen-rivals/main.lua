-- Frozen Rivals 1.0.0 for ViceHook (Lua mod, GTA VI 1.0.2.1)
--
--   HOME : race opponents off/on. "Off" = frozen in place and without collision.
--
-- Also in ViceMenu under Lua mods. Always starts switched on (normal opponents).
-- An opponent is any script-created vehicle with an AI driver, so only use this in races.
-- Normal traffic keeps driving. Opponents are released after 3 s on foot.
--
-- Install: unzip into the mods folder, so that this is scripts\frozen-rivals\main.lua. Needs ViceHook 0.16.0.

local KEY = "HOME"
local STEP_MS = 60 -- one driver's surroundings are searched per step
local STEPS_PER_CYCLE = 8 -- more steps = longer range
local ON_FOOT_RELEASE_MS = 3000
local TOAST_MS = 3000
local MAX_VEHICLES = 64
local ARRAY_HEADER = 0x28 -- game array: count at 0x08, element size at 0x10, elements from 0x28

local TEXTS = {
    ["en"] = {
        title = "Frozen Rivals",
        desc = "Stops the opponents in races.",
        toggle = "Opponents OFF (Home)",
        toggle_desc = "Freezes race opponents and lets you drive through them. Only use in races.",
        off = "Opponents OFF - stopped: %d",
        on = "Opponents ON",
        fault = "Frozen Rivals: error, mod disabled",
    },
    ["de"] = {
        title = "Frozen Rivals",
        desc = "Stoppt die Gegner in Rennen.",
        toggle = "Gegner AUS (Pos1)",
        toggle_desc = "Friert Renngegner ein und macht sie durchfahrbar. Nur in Rennen verwenden.",
        off = "Gegner AUS - gestoppt: %d",
        on = "Gegner AN",
        fault = "Frozen Rivals: Fehler, Mod abgeschaltet",
    },
    ["fr"] = {
        title = "Frozen Rivals",
        desc = "Arrête les adversaires pendant les courses.",
        toggle = "Adversaires DÉSACTIVÉS (Origine)",
        toggle_desc = "Fige les adversaires et permet de rouler à travers eux. À utiliser uniquement en course.",
        off = "Adversaires DÉSACTIVÉS - arrêtés : %d",
        on = "Adversaires ACTIVÉS",
        fault = "Frozen Rivals: erreur, mod désactivé",
    },
    ["es"] = {
        title = "Frozen Rivals",
        desc = "Detiene a los rivales en las carreras.",
        toggle = "Rivales DESACTIVADOS (Inicio)",
        toggle_desc = "Congela a los rivales y permite atravesarlos. Úsalo solo en carreras.",
        off = "Rivales DESACTIVADOS - detenidos: %d",
        on = "Rivales ACTIVADOS",
        fault = "Frozen Rivals: error, mod desactivado",
    },
    ["it"] = {
        title = "Frozen Rivals",
        desc = "Ferma gli avversari nelle gare.",
        toggle = "Avversari DISATTIVATI (Home)",
        toggle_desc = "Blocca gli avversari e permette di attraversarli. Da usare solo nelle gare.",
        off = "Avversari DISATTIVATI - fermati: %d",
        on = "Avversari ATTIVATI",
        fault = "Frozen Rivals: errore, mod disattivata",
    },
    ["pt-BR"] = {
        title = "Frozen Rivals",
        desc = "Para os adversários nas corridas.",
        toggle = "Adversários DESATIVADOS (Home)",
        toggle_desc = "Congela os adversários e permite atravessá-los. Use apenas em corridas.",
        off = "Adversários DESATIVADOS - parados: %d",
        on = "Adversários ATIVADOS",
        fault = "Frozen Rivals: erro, mod desativado",
    },
    ["pl"] = {
        title = "Frozen Rivals",
        desc = "Zatrzymuje przeciwników w wyścigach.",
        toggle = "Przeciwnicy WYŁĄCZENI (Home)",
        toggle_desc = "Zamraża przeciwników i pozwala przez nich przejeżdżać. Używaj tylko w wyścigach.",
        off = "Przeciwnicy WYŁĄCZENI - zatrzymani: %d",
        on = "Przeciwnicy WŁĄCZENI",
        fault = "Frozen Rivals: błąd, mod wyłączony",
    },
    ["ru"] = {
        title = "Frozen Rivals",
        desc = "Останавливает соперников в гонках.",
        toggle = "Соперники ВЫКЛ (Home)",
        toggle_desc = "Замораживает соперников, сквозь них можно проехать. Только для гонок.",
        off = "Соперники ВЫКЛ - остановлено: %d",
        on = "Соперники ВКЛ",
        fault = "Frozen Rivals: ошибка, мод отключён",
    },
    ["tr"] = {
        title = "Frozen Rivals",
        desc = "Yarışlarda rakipleri durdurur.",
        toggle = "Rakipler KAPALI (Home)",
        toggle_desc = "Rakipleri dondurur ve içlerinden geçmenizi sağlar. Yalnızca yarışlarda kullanın.",
        off = "Rakipler KAPALI - durdurulan: %d",
        on = "Rakipler AÇIK",
        fault = "Frozen Rivals: hata, mod devre dışı",
    },
    ["zh-CN"] = {
        title = "Frozen Rivals",
        desc = "在比赛中停住对手。",
        toggle = "关闭对手 (Home)",
        toggle_desc = "冻结比赛对手，并可直接穿过他们。请仅在比赛中使用。",
        off = "对手已关闭 - 已停住: %d",
        on = "对手已开启",
        fault = "Frozen Rivals: 出错，模组已停用",
    },
    ["zh-TW"] = {
        title = "Frozen Rivals",
        desc = "在比賽中停住對手。",
        toggle = "關閉對手 (Home)",
        toggle_desc = "凍結比賽對手，並可直接穿過他們。請僅在比賽中使用。",
        off = "對手已關閉 - 已停住: %d",
        on = "對手已開啟",
        fault = "Frozen Rivals: 發生錯誤，模組已停用",
    },
}

-- Order in the menu. "auto" follows the game's language.
local LANGUAGES = { "auto", "en", "de", "fr", "es", "it", "pt-BR", "pl", "ru", "tr", "zh-CN", "zh-TW" }
local LANGUAGE_NAMES = {
    ["en"] = "English",
    ["de"] = "Deutsch",
    ["fr"] = "Français",
    ["es"] = "Español",
    ["it"] = "Italiano",
    ["pt-BR"] = "Português (BR)",
    ["pl"] = "Polski",
    ["ru"] = "Русский",
    ["tr"] = "Türkçe",
    ["zh-CN"] = "简体中文",
    ["zh-TW"] = "繁體中文",
}

-- The game reports its language as a hash of the short name ("de") or the Windows one ("de-de").
local GAME_LANGUAGES = {
    ["en"] = { "en", "en-us", "en-gb" },
    ["de"] = { "de", "de-de" },
    ["fr"] = { "fr", "fr-fr" },
    ["es"] = { "es", "es-es", "es-mx" },
    ["it"] = { "it", "it-it" },
    ["pt-BR"] = { "pt", "pt-br" },
    ["pl"] = { "pl", "pl-pl" },
    ["ru"] = { "ru", "ru-ru" },
    ["tr"] = { "tr", "tr-tr" },
    ["zh-CN"] = { "zh", "zh-cn", "zh-hans" },
    ["zh-TW"] = { "zh-tw", "zh-hant" },
}

local opponents_off = false
local stopped = {} -- by tostring(vehicle)
local stopped_count = 0
local drivers = {} -- drivers whose surroundings are still to be searched in this cycle
local seen = {} -- vehicles already checked in this cycle
local step = 0
local next_step = 0
local on_foot_since = nil
local toast_until = 0
local fault = false -- a native failed: the mod stays off until it is reloaded

local T = TEXTS["en"]
local language = "auto" -- the choice made in the menu
local auto_code = "en"
local ready = false
local page = vh.page("Frozen Rivals")

-- After the first failure nothing is called any more.
local function N(name, ...)
    if fault then
        return nil
    end
    local ok, result = pcall(vh.native, name, ...)
    if not ok then
        fault = true
        vh.log("disabled, " .. name .. " failed: " .. tostring(result))
        return nil
    end
    return result
end

local function exists(entity)
    return entity ~= nil and N("ENTITY::DOES_ENTITY_EXIST", entity) == true
end

local function hold(veh)
    N("ENTITY::FREEZE_ENTITY_POSITION", veh, true)
    N("ENTITY::SET_ENTITY_COLLISION", veh, false, false, false)
end

local function release(veh)
    if exists(veh) then
        N("ENTITY::SET_ENTITY_COLLISION", veh, true, true, false)
        N("ENTITY::FREEZE_ENTITY_POSITION", veh, false)
    end
end

local function release_all()
    for _, veh in pairs(stopped) do
        release(veh)
    end
    stopped = {}
    stopped_count = 0
end

local rebuild_page

-- The page can't be rebuilt while one of its own items is running, so that waits for the next frame.
local function refresh_page()
    vh.after(0, function()
        rebuild_page()
    end)
end

local function set_opponents(off)
    if off == opponents_off then
        return
    end
    opponents_off = off
    if off then
        step = 0
        next_step = 0
        on_foot_since = nil
        vh.log("opponents off")
    else
        vh.log(string.format("opponents on (%d released)", stopped_count))
        release_all()
        toast_until = vh.ticks() + TOAST_MS
    end
end

local function game_language()
    local ok, hash = pcall(vh.native, "LOCALIZATION::GET_CURRENT_LANGUAGE")
    if ok and math.type(hash) == "integer" then
        hash = hash & 0xFFFFFFFF
        for code, short_names in pairs(GAME_LANGUAGES) do
            for _, name in ipairs(short_names) do
                if vh.joaat(name) & 0xFFFFFFFF == hash then
                    return code
                end
            end
        end
    end
    return "en"
end

local function apply_language()
    local code = language
    if language == "auto" then
        auto_code = game_language()
        code = auto_code
    end
    T = TEXTS[code]
    vh.log("language " .. code .. (language == "auto" and " (auto)" or ""))
end

rebuild_page = function()
    local options, index = {}, 1
    for i, code in ipairs(LANGUAGES) do
        options[i] = code == "auto" and "Auto (" .. LANGUAGE_NAMES[auto_code] .. ")" or LANGUAGE_NAMES[code]
        if code == language then
            index = i
        end
    end
    page:clear()
    page:toggle(T.toggle, opponents_off, set_opponents)
    page:choice("Language", options, index, function(i)
        language = LANGUAGES[i]
        vh.store.set("language", language)
        apply_language()
        refresh_page()
    end)
    page:info(T.toggle_desc)
end

-- Vehicles the game lists as near this ped. Not GET_CLOSEST_VEHICLE: that one can crash inside the game
-- while a vehicle is streaming in or out.
local function nearby_vehicles(ped)
    local list = {}
    local out = vh.buffer(16)
    N("PED::GET_PED_NEARBY_VEHICLES", ped, out)
    local ptr = out:i64(0)
    if fault or ptr == 0 then
        return list
    end
    local header = vh.mem_read(ptr, ARRAY_HEADER)
    if not header then
        return list
    end
    local count = string.unpack("<I4", header, 0x08 + 1)
    local stride = string.unpack("<I4", header, 0x10 + 1)
    if count == 0 then
        return list
    end
    if stride ~= 16 or count > 4096 then
        fault = true
        vh.log(string.format("disabled, unexpected array (count %d, size %d)", count, stride))
        return list
    end
    count = math.min(count, MAX_VEHICLES)
    local data = vh.mem_read(ptr + ARRAY_HEADER, count * 16)
    if data then
        local cell = vh.buffer(16)
        for i = 0, count - 1 do
            local a, b = string.unpack("<i8i8", data, i * 16 + 1)
            if a ~= 0 then
                cell:set_i64(0, a)
                cell:set_i64(8, b)
                list[#list + 1] = cell:entity(0)
            end
        end
    end
    return list
end

local function check_vehicle(veh, my_ped)
    if not exists(veh) then
        return
    end
    local driver = N("VEHICLE::GET_PED_IN_VEHICLE_SEAT", veh, -1)
    if not exists(driver) or driver == my_ped or N("PED::IS_PED_A_PLAYER", driver) ~= false then
        return
    end
    drivers[#drivers + 1] = driver
    local key = tostring(veh)
    if stopped[key] or N("ENTITY::IS_ENTITY_A_MISSION_ENTITY", veh) ~= true then
        return
    end
    stopped[key] = veh
    stopped_count = stopped_count + 1
    hold(veh)
    vh.log(string.format("opponent %d stopped (step %d)", stopped_count, step))
end

-- Freezes the known opponents again and forgets those the game has removed.
local function refresh_stopped()
    local gone = {}
    for key, veh in pairs(stopped) do
        if exists(veh) then
            hold(veh)
        else
            gone[#gone + 1] = key
        end
    end
    for _, key in ipairs(gone) do
        stopped[key] = nil
        stopped_count = stopped_count - 1
    end
end

-- Range: the first step searches around the player, the next ones around randomly picked drivers found
-- so far. That reaches further than the player's own list.
local function search_step(my_ped, my_veh)
    if step == 0 or step >= STEPS_PER_CYCLE or #drivers == 0 then
        refresh_stopped()
        step = 0
        drivers = { my_ped }
        seen = { [tostring(my_veh)] = true }
    end
    step = step + 1
    local i = math.random(#drivers)
    local ped = drivers[i]
    drivers[i] = drivers[#drivers]
    drivers[#drivers] = nil
    if not exists(ped) then
        return
    end
    for _, veh in ipairs(nearby_vehicles(ped)) do
        if fault then
            return
        end
        local key = tostring(veh)
        if not seen[key] then
            seen[key] = true
            check_vehicle(veh, my_ped)
        end
    end
end

local function draw_hud(now)
    local line
    if fault then
        line = T.fault
    elseif opponents_off then
        line = string.format(T.off, stopped_count)
    elseif now < toast_until then
        line = T.on
    else
        return
    end
    vh.draw.rect(0.012, 0.022, math.max(vh.text_width(line, 0.02), 0.10) + 0.012, 0.030, 0x0D121FCC)
    vh.draw.text(line, 0.018, 0.026, 0.02, 0xFFBF40FF)
end

local function update(now)
    if fault or not opponents_off then
        return
    end
    local ped = N("PLAYER::PLAYER_PED_ID")
    local veh = nil
    if exists(ped) then
        veh = N("PED::GET_VEHICLE_PED_IS_USING", ped, false)
    end
    if not exists(veh) then
        on_foot_since = on_foot_since or now
        if now - on_foot_since >= ON_FOOT_RELEASE_MS then
            set_opponents(false)
            refresh_page()
        end
        return
    end
    on_foot_since = nil

    -- If the player now sits in a stopped car, it has to drive again.
    local key = tostring(veh)
    if stopped[key] then
        release(veh)
        stopped[key] = nil
        stopped_count = stopped_count - 1
    end

    if now >= next_step then
        next_step = now + STEP_MS
        search_step(ped, veh)
    end
end

vh.hotkey(KEY, function()
    set_opponents(not opponents_off)
    refresh_page()
end)

vh.on_frame(function()
    if not ready then
        ready = true
        local saved = vh.store.get("language", "auto")
        if type(saved) == "string" and TEXTS[saved] then
            language = saved
        end
        auto_code = game_language()
        apply_language()
        rebuild_page()
    end
    local now = vh.ticks()
    update(now)
    draw_hud(now)
end)

vh.on_unload(function()
    release_all()
end)

vh.log("1.0.0 loaded")
