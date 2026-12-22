-- Frozen Rivals 1.0.0 for VISE (Luau, GTA VI 1.0.2.1)
--
--   HOME : race opponents off/on. "Off" = frozen in place and without collision.
--
-- Also in the VISE menu under Extensions. Always starts switched on (normal opponents).
-- An opponent is any script-created vehicle with an AI driver, so only use this in races.
-- Normal traffic keeps driving. Opponents are released after 3 s on foot.
--
-- Install: copy this file to the "scripts" folder of VISE. Needs scripts/lib/menu_bridge.luau (part of VISE).


local MenuBridge = require("menu_bridge")

local KEY = "HOME"
local STEP_S = 0.06 -- one driver's surroundings are searched per step
local STEPS_PER_CYCLE = 8 -- more steps = longer range
local MENU_POLL_S = 0.1
local ON_FOOT_RELEASE_S = 3.0
local MAX_VEHICLES = 64
local ARRAY_HEADER = 0x28 -- game array: count at 0x08, element size at 0x10, elements from 0x28

type Texts = { title: string, desc: string, toggle: string, toggle_desc: string, off: string, on: string, fault: string }

local TEXTS: { [string]: Texts } = {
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

-- VISE 0.7.1 lists Japanese and Korean too, but has no translation or characters for them (only "???").
-- Order in the menu. "auto" follows the game's language (VISE does not tell scripts its menu language).
local LANGUAGES = { "auto", "en", "de", "fr", "es", "it", "pt-BR", "pl", "ru", "tr", "zh-CN", "zh-TW" }
local LANGUAGE_NAMES: { [string]: string } = {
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
local GAME_LANGUAGES: { [string]: { string } } = {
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

-- The HUD font of VISE has no Chinese characters, so the text on screen is English for these.
local HUD_ENGLISH: { [string]: boolean } = { ["zh-CN"] = true, ["zh-TW"] = true }

local opponents_off = false
local stopped: { [string]: boolean } = {}
local stopped_count = 0
local drivers: { string } = {} -- drivers whose surroundings are still to be searched in this cycle
local seen: { [string]: boolean } = {} -- vehicles already checked in this cycle
local step = 0
local step_timer = 0.0
local poll_timer = 0.0
local on_foot_s = 0.0
local toast_s = 0.0
local fault = false -- a native failed: the mod stays off until it is reloaded

local T: Texts = TEXTS["en"]
local HUD: Texts = TEXTS["en"]
local language = "auto" -- the choice made in the menu
local bridge = MenuBridge.new()
local page: any = nil

-- After the first failure nothing is called any more: a crashed native can leave locks behind in the
-- game, and further calls would only make that worse.
local function N(name: string, sig: string, ...: any): ...any
    if fault then
        return nil
    end
    local r = table.pack(pcall(vise.native.call, name, sig, ...))
    if not r[1] then
        fault = true
        vise.log("frozen_rivals: disabled, " .. name .. " failed: " .. string.sub(tostring(r[2]), 1, 150))
        return nil
    end
    return table.unpack(r, 2, r.n)
end

local function exists(h: any): boolean
    return vise.native.handle_valid(h) and N("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end

local function hold(veh: string)
    N("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", veh, true)
    N("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", veh, false, false, false)
end

local function release(veh: string)
    if exists(veh) then
        N("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", veh, true, true, false)
        N("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", veh, false)
    end
end

local function release_all()
    for veh in stopped do
        release(veh)
    end
    stopped = {}
    stopped_count = 0
end

local function set_opponents(off: boolean)
    if off == opponents_off then
        return
    end
    opponents_off = off
    if off then
        step = 0
        step_timer = STEP_S
        on_foot_s = 0.0
        vise.log("frozen_rivals: opponents off")
    else
        vise.log(string.format("frozen_rivals: opponents on (%d released)", stopped_count))
        release_all()
        toast_s = 3.0
    end
    if page then
        page:set_toggle("opponents_off", off)
    end
end

local function game_language(): string
    local ok, hash = pcall(vise.native.call, "LOCALIZATION::GET_CURRENT_LANGUAGE", "->u32")
    if ok then
        for code, names in GAME_LANGUAGES do
            for _, name in names do
                if vise.joaat(name) == hash then
                    return code
                end
            end
        end
    end
    return "en"
end

-- Loads the texts for the current choice. Returns the label of the language row, which always starts with
-- the English word so that it can be found again after a wrong pick.
local function apply_language(): string
    local code = if language == "auto" then game_language() else language
    T = TEXTS[code]
    HUD = if HUD_ENGLISH[code] then TEXTS["en"] else T
    vise.log("frozen_rivals: language " .. code .. (if language == "auto" then " (auto)" else ""))
    local name = LANGUAGE_NAMES[code]
    return "Language: " .. (if language == "auto" then "Auto (" .. name .. ")" else name)
end

local function next_language()
    local i = table.find(LANGUAGES, language) or 1
    language = LANGUAGES[i % #LANGUAGES + 1]
    pcall(vise.storage.set, "language", language)
    local label = apply_language()
    page.title = T.title
    page.description = T.desc
    page:set_label("opponents_off", T.toggle)
    page:set_label("language", label)
    -- menu_bridge has no function for changing a description
    local item = page._items_by_id and page._items_by_id["opponents_off"]
    if item then
        item.description = T.toggle_desc
    end
    bridge:sync(true)
end

local function build_menu()
    local ok, saved = pcall(vise.storage.get, "language")
    if ok and type(saved) == "string" and TEXTS[saved] then
        language = saved
    end
    local label = apply_language()
    page = bridge:add_menu("frozen_rivals", T.title, T.desc)
    page:add_toggle("opponents_off", T.toggle, T.toggle_desc, opponents_off, set_opponents)
    page:add_action("language", label, "Select to switch to the next language. Auto uses the game's language.", next_language)
    bridge:sync(true)
end
local key_pressed = MenuBridge.bind_key(KEY)

-- Vehicles the game lists as near this ped. Not GET_CLOSEST_VEHICLE: that one can crash inside the game
-- while a vehicle is streaming in or out.
local function nearby_vehicles(ped: string): { string }
    local list: { string } = {}
    local out = buffer.create(16)
    N("PED::GET_PED_NEARBY_VEHICLES", "h,buf->", ped, out)
    local lo, hi = buffer.readu32(out, 0), buffer.readu32(out, 4)
    if fault or (lo == 0 and hi == 0) then
        return list
    end
    local ptr = string.format("0x%08X%08X", hi, lo)
    local header = vise.memory.read(ptr, ARRAY_HEADER)
    if not header then
        return list
    end
    local count, stride = buffer.readu32(header, 8), buffer.readu32(header, 16)
    if count == 0 then
        return list
    end
    if stride ~= 16 or count > 4096 then
        fault = true
        vise.log(string.format("frozen_rivals: disabled, unexpected array (count %d, size %d)", count, stride))
        return list
    end
    count = math.min(count, MAX_VEHICLES)
    local data = vise.memory.read(ptr, ARRAY_HEADER + count * 16)
    if data then
        for i = 0, count - 1 do
            table.insert(list, buffer.readstring(data, ARRAY_HEADER + i * 16, 16))
        end
    end
    return list
end

local function check_vehicle(veh: string, my_ped: string)
    if not exists(veh) then
        return
    end
    local driver = N("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", veh, -1)
    if driver == my_ped or not exists(driver) or N("PED::IS_PED_A_PLAYER", "h->b", driver) ~= false then
        return
    end
    table.insert(drivers, driver)
    if stopped[veh] or N("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", veh) ~= true then
        return
    end
    stopped[veh] = true
    stopped_count += 1
    hold(veh)
    vise.log(string.format("frozen_rivals: opponent %d stopped (step %d)", stopped_count, step))
end

-- Freezes the known opponents again and forgets those the game has removed.
local function refresh_stopped()
    local gone: { string } = {}
    for veh in stopped do
        if exists(veh) then
            hold(veh)
        else
            table.insert(gone, veh)
        end
    end
    for _, veh in gone do
        stopped[veh] = nil
        stopped_count -= 1
    end
end

-- Range: the first step searches around the player, the next ones around randomly picked drivers found
-- so far. That reaches further than the player's own list.
local function search_step(my_ped: string, my_veh: string)
    if step == 0 or step >= STEPS_PER_CYCLE or #drivers == 0 then
        refresh_stopped()
        step = 0
        drivers = { my_ped }
        seen = { [my_veh] = true }
    end
    step += 1
    local i = math.random(#drivers)
    local ped = drivers[i]
    drivers[i] = drivers[#drivers]
    drivers[#drivers] = nil
    if not exists(ped) then
        return
    end
    for _, veh in nearby_vehicles(ped) do
        if fault then
            return
        end
        if not seen[veh] then
            seen[veh] = true
            check_vehicle(veh, my_ped)
        end
    end
end

vise.on_tick(function(dt: number)
    if not page then
        if not vise.native.available() then
            return
        end
        build_menu()
    end

    poll_timer += dt
    if poll_timer >= MENU_POLL_S then
        poll_timer = 0.0
        bridge:poll()
    end
    if key_pressed() then
        set_opponents(not opponents_off)
    end
    if bridge:is_dirty() then
        bridge:sync(false)
    end
    toast_s = math.max(0.0, toast_s - dt)

    if fault or not opponents_off or not vise.native.available() then
        return
    end

    local ped = N("PLAYER::PLAYER_PED_ID", "->h")
    local veh = if exists(ped) then N("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false) else nil
    if not exists(veh) then
        on_foot_s += dt
        if on_foot_s >= ON_FOOT_RELEASE_S then
            set_opponents(false)
        end
        return
    end
    on_foot_s = 0.0

    -- If the player now sits in a stopped car, it has to drive again.
    if stopped[veh] then
        release(veh)
        stopped[veh] = nil
        stopped_count -= 1
    end

    step_timer += dt
    if step_timer >= STEP_S then
        step_timer = 0.0
        search_step(ped, veh)
    end
end)

vise.on_unload(function(reason: string)
    if reason ~= "shutdown" then
        release_all()
    end
end)

vise.ui.on_hud(function()
    local line: string
    if fault then
        line = HUD.fault
    elseif opponents_off then
        line = string.format(HUD.off, stopped_count)
    elseif toast_s > 0.0 then
        line = HUD.on
    else
        return
    end
    local width = vise.ui.measure_text(line)
    vise.ui.draw_rect(24, 24, math.max(width, 200) + 20, 30, 0.05, 0.07, 0.12, 0.8, 6.0)
    vise.ui.draw_text(34, 31, line, 1.0, 0.75, 0.25, 1.0)
end)

vise.log("frozen_rivals: 1.0.0 loaded")
