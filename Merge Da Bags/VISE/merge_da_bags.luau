-- Merge Da Bags 1.0.4 for VISE (Luau, GTA VI 1.0.2.1)
--
--   PAGE DOWN : puts the loot of your stash bags together.
--
-- Also in the VISE menu under Extensions. Only bags in the same place are merged: in the same trunk, or carried by the
-- same character. A bag is filled until nothing more fits, the rest stays where it is. The game itself removes a bag
-- that gets empty. Loot whose size is not known (see SIZE) is left alone.
--
-- Install: copy this file to the "scripts" folder of VISE. Needs scripts/lib/menu_bridge.luau (part of VISE).
--
-- Credits: the layout of the inventory and most item hashes come from Maxello1's Stash Bag addon and Kerosene's
-- inventory.cpp (github.com/ACDevkit/Kerosene, MIT).

local MenuBridge = require("menu_bridge")

local KEY = "PAGEDOWN"
local MENU_POLL_S = 0.1
local LINES_PER_TICK = 8 -- VISE drops lines when a script logs more than 16 per tick
local WAIT_AFTER_MOVE = 0.4 -- seconds, the game works a transfer off in a queue
local WAIT_BEFORE_CHECK = 1.5
local READS_PER_TICK = 150
local MAX_RECORDS = 40000
local MAX_DEPTH = 10

local SLOTS_CHARACTER = { 0xD07C7F8D, 0xDEA71BFA } -- Jason, Lucia
local ITEM_CHARACTER = 0x4F31C2D3
local ITEM_WARDROBE = 0x350BCC77 -- thousands of clothes, never searched
-- There are several kinds of stash bag and of trunk (53511513, and D9F82267 in Lucia's Caracara), so a bag is anything with
-- loot in it that a character carries or that lies somewhere in one of the player's cars.
local ITEM_CARRIED = 0xADD53A2D
local ITEM_CARS = 0x87C367A9
local SLOT_LOOT = 0xE2F17C38

-- Share of a bag that one unit takes. The game does not refuse too much loot, so this script has to count.
-- Read off the capacity bar; a kind that is not in this list is never merged.
local SIZE = {
    [0x8F9D8CFA] = 0.08, -- Pills: 3 = 24 %, 4 = 32 %, 12 = 96 % and the game takes no 13th
    [0xBEFB879F] = 0.08, -- Weed: 3 = 24 %, 5 = 40 %
    [0x961EDE90] = 0.019, -- Jewelry: 2 on top of 12 Pills = FULL
    [0xF0C21B48] = 0.019, -- Precious Jewelry: 1 with 5 Jewelry = 11.4 %
    [0x8F07F1C7] = 0.019, -- Imitation Jewelry: 18 = 34.2 %
    [0xC7E59BAC] = 0.03, -- Jewelry #2: 2 = 5.9 %
    [0xE60D02F5] = 0.125, -- Cocaine: 7 = 87.5 %
    [0xC4068DE5] = 0.0625, -- Half Brick Cocaine: 2 with 1 Cocaine = 25 %
    [0x446B2FFD] = 0.08, -- Crystal: 3 = 24 %
    [0xED5FEE9F] = 0.08, -- Ecstasy: 4 = 32 %
    [0x0E75D177] = 0.05, -- Marked Bills: 4 = 20 %
    [0x20B875FC] = 0.1, -- Marked Bills #2 ($3600 each): 1 with 4 others = 30.0 %
    [0x38AA25DF] = 0.05, -- Marked Bills #3 (from ATMs, $1800 each): 2 = 10.0 %
    [0x4D394EFD] = 0.05, -- Marked Bills #4 ($360 each): 7 with 8 #5 = 75 %
    [0xFAEF2A6A] = 0.05, -- Marked Bills #5 (from a safe, $180 each): 11 = 54.9 %
    [0x2344AD8C] = 0.05, -- Purple Dank: 3 with 2 Crystal = 31 %
    -- Not measured. The biggest size seen so far, so that a bag gets too empty rather than too full:
    [0xD298FD10] = 0.125, -- Skimmed Brick of Cocaine
    [0xF7E34C21] = 0.125, -- Molly
    [0x849EFA14] = 0.125, -- Shrooms
    [0x1447376B] = 0.125, -- Acid
    [0xB86E6A13] = 0.125, -- Anabolics
}

local NAMES = {
    [0x961EDE90] = "Jewelry", [0xC7E59BAC] = "Jewelry #2", [0xF0C21B48] = "Precious Jewelry",
    [0xB705AF17] = "Gems", [0xB6FB86ED] = "Gold", [0x8F07F1C7] = "Imitation Jewelry",
    [0x0E75D177] = "Marked Bills", [0x20B875FC] = "Marked Bills #2", [0x38AA25DF] = "Marked Bills #3",
    [0x4D394EFD] = "Marked Bills #4", [0xFAEF2A6A] = "Marked Bills #5", [0x661B9048] = "Cash Stacks",
    [0xE60D02F5] = "Cocaine", [0xC4068DE5] = "Half Brick Cocaine", [0xD298FD10] = "Skimmed Brick of Cocaine",
    [0xBEFB879F] = "Weed", [0x8F9D8CFA] = "Pills", [0xED5FEE9F] = "Ecstasy", [0xF7E34C21] = "Molly",
    [0x446B2FFD] = "Crystal", [0x2344AD8C] = "Purple Dank", [0x849EFA14] = "Shrooms", [0x1447376B] = "Acid", [0xB86E6A13] = "Anabolics",
}

local TEXTS = {
    ["en"] = {
        title = "Merge Da Bags",
        desc = "Puts the loot of several stash bags together.",
        merge = "Merge bags (Page Down)",
        merge_desc = "Moves your loot into as few bags as possible. Works for bags in the same trunk or carried by the same character.",
        list = "Write bag contents to the log",
        list_desc = "Lists all stash bags with their loot in vise.log. Changes nothing.",
        searching = "Looking for bags...",
        moving = "Moving loot...",
        merged = "Bags merged - bags freed: %d",
        partial = "Bags merged, left alone (size unknown): %s",
        unknown = "Nothing merged, size unknown: %s",
        nothing = "Nothing to merge",
        no_pair = "No two bags in the same place",
        listed = "Bags written to vise.log: %d",
        stopped = "Stopped early, no loot lost",
        changed = "Loot amount changed! Check your bags before saving.",
        failed = "Bags could not be read",
        fault = "Merge Da Bags: error, mod disabled",
    },
    ["de"] = {
        title = "Merge Da Bags",
        desc = "Legt die Beute aus mehreren Taschen zusammen.",
        merge = "Taschen zusammenlegen (Bild ab)",
        merge_desc = "Packt deine Beute in möglichst wenige Taschen. Gilt für Taschen im selben Kofferraum oder bei derselben Figur.",
        list = "Tascheninhalt ins Log schreiben",
        list_desc = "Listet alle Beutetaschen mit Inhalt in vise.log auf. Ändert nichts.",
        searching = "Suche Taschen...",
        moving = "Verschiebe Beute...",
        merged = "Taschen zusammengelegt - frei geworden: %d",
        partial = "Zusammengelegt, liegen geblieben (Größe unbekannt): %s",
        unknown = "Nichts zusammengelegt, Größe unbekannt: %s",
        nothing = "Nichts zum Zusammenlegen",
        no_pair = "Keine zwei Taschen am selben Ort",
        listed = "Taschen in vise.log geschrieben: %d",
        stopped = "Vorzeitig beendet, keine Beute verloren",
        changed = "Beutemenge hat sich geändert! Taschen vor dem Speichern prüfen.",
        failed = "Taschen konnten nicht gelesen werden",
        fault = "Merge Da Bags: Fehler, Mod abgeschaltet",
    },
    ["fr"] = {
        title = "Merge Da Bags",
        desc = "Regroupe le butin de plusieurs sacs.",
        merge = "Regrouper les sacs (Page suiv.)",
        merge_desc = "Range votre butin dans le moins de sacs possible. Pour les sacs dans le même coffre ou portés par le même personnage.",
        list = "Écrire le contenu des sacs dans le journal",
        list_desc = "Liste tous les sacs et leur butin dans vise.log. Ne modifie rien.",
        searching = "Recherche des sacs...",
        moving = "Déplacement du butin...",
        merged = "Sacs regroupés - sacs libérés : %d",
        partial = "Sacs regroupés, laissé sur place (taille inconnue) : %s",
        unknown = "Rien regroupé, taille inconnue : %s",
        nothing = "Rien à regrouper",
        no_pair = "Pas deux sacs au même endroit",
        listed = "Sacs écrits dans vise.log : %d",
        stopped = "Arrêt anticipé, aucun butin perdu",
        changed = "La quantité de butin a changé ! Vérifiez vos sacs avant de sauvegarder.",
        failed = "Impossible de lire les sacs",
        fault = "Merge Da Bags: erreur, mod désactivé",
    },
    ["es"] = {
        title = "Merge Da Bags",
        desc = "Junta el botín de varias bolsas.",
        merge = "Juntar bolsas (Av Pág)",
        merge_desc = "Pasa tu botín al menor número de bolsas posible. Para bolsas en el mismo maletero o que lleva el mismo personaje.",
        list = "Escribir el contenido en el registro",
        list_desc = "Muestra todas las bolsas y su botín en vise.log. No cambia nada.",
        searching = "Buscando bolsas...",
        moving = "Moviendo el botín...",
        merged = "Bolsas juntadas - bolsas liberadas: %d",
        partial = "Bolsas juntadas, sin mover (tamaño desconocido): %s",
        unknown = "Nada juntado, tamaño desconocido: %s",
        nothing = "Nada que juntar",
        no_pair = "No hay dos bolsas en el mismo sitio",
        listed = "Bolsas escritas en vise.log: %d",
        stopped = "Detenido antes de tiempo, no se perdió botín",
        changed = "¡La cantidad de botín ha cambiado! Revisa tus bolsas antes de guardar.",
        failed = "No se pudieron leer las bolsas",
        fault = "Merge Da Bags: error, mod desactivado",
    },
    ["it"] = {
        title = "Merge Da Bags",
        desc = "Unisce il bottino di più borse.",
        merge = "Unisci borse (Pag giù)",
        merge_desc = "Sposta il tuo bottino nel minor numero di borse possibile. Vale per borse nello stesso bagagliaio o portate dallo stesso personaggio.",
        list = "Scrivi il contenuto delle borse nel log",
        list_desc = "Elenca tutte le borse e il bottino in vise.log. Non cambia nulla.",
        searching = "Ricerca delle borse...",
        moving = "Spostamento del bottino...",
        merged = "Borse unite - borse liberate: %d",
        partial = "Borse unite, lasciato dov'era (dimensione ignota): %s",
        unknown = "Niente unito, dimensione ignota: %s",
        nothing = "Niente da unire",
        no_pair = "Non ci sono due borse nello stesso posto",
        listed = "Borse scritte in vise.log: %d",
        stopped = "Interrotto in anticipo, nessun bottino perso",
        changed = "La quantità di bottino è cambiata! Controlla le borse prima di salvare.",
        failed = "Impossibile leggere le borse",
        fault = "Merge Da Bags: errore, mod disattivata",
    },
    ["pt-BR"] = {
        title = "Merge Da Bags",
        desc = "Junta o saque de várias bolsas.",
        merge = "Juntar bolsas (Page Down)",
        merge_desc = "Passa seu saque para o menor número de bolsas possível. Vale para bolsas no mesmo porta-malas ou com o mesmo personagem.",
        list = "Gravar o conteúdo das bolsas no log",
        list_desc = "Lista todas as bolsas e o saque em vise.log. Não altera nada.",
        searching = "Procurando bolsas...",
        moving = "Movendo o saque...",
        merged = "Bolsas juntadas - bolsas liberadas: %d",
        partial = "Bolsas juntadas, não movido (tamanho desconhecido): %s",
        unknown = "Nada juntado, tamanho desconhecido: %s",
        nothing = "Nada para juntar",
        no_pair = "Não há duas bolsas no mesmo lugar",
        listed = "Bolsas gravadas em vise.log: %d",
        stopped = "Interrompido antes do fim, nenhum saque perdido",
        changed = "A quantidade de saque mudou! Confira as bolsas antes de salvar.",
        failed = "Não foi possível ler as bolsas",
        fault = "Merge Da Bags: erro, mod desativado",
    },
    ["pl"] = {
        title = "Merge Da Bags",
        desc = "Łączy łupy z kilku toreb.",
        merge = "Połącz torby (Page Down)",
        merge_desc = "Przenosi twój łup do jak najmniejszej liczby toreb. Dotyczy toreb w tym samym bagażniku lub noszonych przez tę samą postać.",
        list = "Zapisz zawartość toreb w logu",
        list_desc = "Wypisuje wszystkie torby i łupy w vise.log. Niczego nie zmienia.",
        searching = "Szukanie toreb...",
        moving = "Przenoszenie łupu...",
        merged = "Torby połączone - zwolnione torby: %d",
        partial = "Torby połączone, pozostawiono (nieznany rozmiar): %s",
        unknown = "Nic nie połączono, nieznany rozmiar: %s",
        nothing = "Nie ma czego łączyć",
        no_pair = "Brak dwóch toreb w tym samym miejscu",
        listed = "Torby zapisane w vise.log: %d",
        stopped = "Przerwano wcześniej, łup nie przepadł",
        changed = "Ilość łupu się zmieniła! Sprawdź torby przed zapisem gry.",
        failed = "Nie udało się odczytać toreb",
        fault = "Merge Da Bags: błąd, mod wyłączony",
    },
    ["ru"] = {
        title = "Merge Da Bags",
        desc = "Складывает добычу из нескольких сумок вместе.",
        merge = "Объединить сумки (Page Down)",
        merge_desc = "Перекладывает вашу добычу в как можно меньшее число сумок. Для сумок в одном багажнике или у одного персонажа.",
        list = "Записать содержимое сумок в журнал",
        list_desc = "Выводит все сумки и добычу в vise.log. Ничего не меняет.",
        searching = "Поиск сумок...",
        moving = "Перемещение добычи...",
        merged = "Сумки объединены - освобождено: %d",
        partial = "Объединено, не тронуто (размер неизвестен): %s",
        unknown = "Не объединено, размер неизвестен: %s",
        nothing = "Нечего объединять",
        no_pair = "Нет двух сумок в одном месте",
        listed = "Сумок записано в vise.log: %d",
        stopped = "Остановлено раньше, добыча не потеряна",
        changed = "Количество добычи изменилось! Проверьте сумки перед сохранением.",
        failed = "Не удалось прочитать сумки",
        fault = "Merge Da Bags: ошибка, мод отключён",
    },
    ["tr"] = {
        title = "Merge Da Bags",
        desc = "Birden fazla çantadaki ganimeti birleştirir.",
        merge = "Çantaları birleştir (Page Down)",
        merge_desc = "Ganimetini mümkün olan en az sayıda çantaya taşır. Aynı bagajdaki veya aynı karakterin taşıdığı çantalar için.",
        list = "Çanta içeriğini günlüğe yaz",
        list_desc = "Tüm çantaları ve ganimeti vise.log dosyasına yazar. Hiçbir şeyi değiştirmez.",
        searching = "Çantalar aranıyor...",
        moving = "Ganimet taşınıyor...",
        merged = "Çantalar birleştirildi - boşalan çanta: %d",
        partial = "Birleştirildi, dokunulmayan (boyutu bilinmiyor): %s",
        unknown = "Birleştirilmedi, boyutu bilinmiyor: %s",
        nothing = "Birleştirilecek bir şey yok",
        no_pair = "Aynı yerde iki çanta yok",
        listed = "vise.log dosyasına yazılan çanta: %d",
        stopped = "Erken durduruldu, ganimet kaybolmadı",
        changed = "Ganimet miktarı değişti! Kaydetmeden önce çantaları kontrol et.",
        failed = "Çantalar okunamadı",
        fault = "Merge Da Bags: hata, mod devre dışı",
    },
    ["zh-CN"] = {
        title = "Merge Da Bags",
        desc = "将多个赃物袋中的赃物合并。",
        merge = "合并袋子 (Page Down)",
        merge_desc = "将你的赃物集中到尽可能少的袋子里。适用于同一后备箱内或同一角色携带的袋子。",
        list = "将袋子内容写入日志",
        list_desc = "在 vise.log 中列出所有袋子及赃物。不做任何更改。",
    },
    ["zh-TW"] = {
        title = "Merge Da Bags",
        desc = "將多個贓物袋中的贓物合併。",
        merge = "合併袋子 (Page Down)",
        merge_desc = "將你的贓物集中到盡可能少的袋子裡。適用於同一後車廂內或同一角色攜帶的袋子。",
        list = "將袋子內容寫入記錄檔",
        list_desc = "在 vise.log 中列出所有袋子及贓物。不做任何變更。",
    },
}

-- VISE 0.7.1 lists Japanese and Korean too, but has no translation or characters for them (only "???").
-- Order in the menu. "auto" follows the game's language (VISE does not tell scripts its menu language).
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

-- The HUD font of VISE has no Chinese characters, so the text on screen is English for these. That is why their
-- lists above stop after the menu texts.
local HUD_ENGLISH = { ["zh-CN"] = true, ["zh-TW"] = true }

local job = nil -- a search through the inventory that is running
local plan = nil -- moves still to be sent, then the check
local fault = false -- a native failed: the mod stays off until it is reloaded
local listing = {} -- lines of the bag list still to be written
local message = nil
local message_left = 0
local poll_timer = 0

local T = TEXTS["en"]
local HUD = TEXTS["en"]
local language = "auto" -- the choice made in the menu
local bridge = MenuBridge.new()
local page = nil

local function log(text)
    vise.log("merge_da_bags: " .. text)
end

-- A notice of the game itself: vise.ui draws nothing while VISE runs in its frame generation safe mode. The game cuts a
-- notice after two short lines, so a longer text gets several.
local function notice(text)
    local parts = { "" }
    for word in string.gmatch(text, "%S+") do
        local last = parts[#parts]
        local letters = string.gsub(last .. word, "[\128-\191]", "") -- counts letters, not bytes
        if last ~= "" and #letters > 50 then
            parts[#parts + 1] = word
        else
            parts[#parts] = last == "" and word or last .. " " .. word
        end
    end
    for _, part in ipairs(parts) do
        local shown = false
        for _, kind in ipairs({ "card", "toast", "tip" }) do
            local ok, id = pcall(vise.gameui.notice, kind, "Merge Da Bags", part, nil, 6)
            if ok and id then
                shown = true
                break
            end
        end
        if not shown then
            return false
        end
    end
    return true
end

local function say(text)
    message = nil
    log(text)
    local ok, shown = pcall(notice, text)
    if not (ok and shown) then -- the old way, for a VISE without notices
        message = text
        message_left = 8
    end
end

-- Stays on screen until the next message
local function busy(text)
    message = text
    message_left = 60
end

-- After the first failure nothing is called any more: a crashed native can leave locks behind in the
-- game, and further calls would only make that worse.
local function N(name, sig, ...)
    if fault then
        return nil
    end
    local ok, result = pcall(vise.native.call, name, sig, ...)
    if not ok then
        fault = true
        job = nil
        plan = nil
        log("disabled, " .. name .. " failed: " .. string.sub(tostring(result), 1, 150))
        say(HUD.fault)
        return nil
    end
    return result
end

local function hex(value)
    return string.format("%08X", value)
end

local function label(hash)
    if NAMES[hash] then
        return hex(hash) .. " " .. NAMES[hash]
    end
    return hex(hash)
end

local function guid_text(b, at)
    return hex(buffer.readu32(b, at)) .. "-" .. hex(buffer.readu32(b, at + 4)) .. "-"
        .. hex(buffer.readu32(b, at + 8)) .. "-" .. hex(buffer.readu32(b, at + 12))
end

local function guid_copy(b, at)
    local g = buffer.create(32)
    buffer.copy(g, 0, b, at, 16)
    return g
end

local function guid_empty(b, at)
    return buffer.readu32(b, at) == 0 and buffer.readu32(b, at + 4) == 0
        and buffer.readu32(b, at + 8) == 0 and buffer.readu32(b, at + 12) == 0
end

-- Record: 0x00 GUID, 0x10 item, 0x14 parent GUID, 0x24 slot, 0x30 quantity (64 bit), 0x38 children
local function parse(b)
    return {
        guid = guid_copy(b, 0),
        id = guid_text(b, 0),
        item = buffer.readu32(b, 0x10),
        parent = guid_copy(b, 0x14),
        has_parent = not guid_empty(b, 0x14),
        slot = buffer.readu32(b, 0x24),
        quantity = buffer.readu32(b, 0x30) + buffer.readu32(b, 0x34) * 4294967296,
        kids = math.min(buffer.readu32(b, 0x38), 8192),
    }
end

local function read_record(inv, guid)
    local out = buffer.create(256)
    if N("INVENTORY::INVENTORY_GET_INVENTORY_ITEM", "i32,buf,buf,b->b", inv, guid, out, false) == true then
        return parse(out)
    end
    return nil
end

local function read_child(inv, guid, index)
    local out = buffer.create(256)
    if N("INVENTORY::_INVENTORY_GET_INVENTORY_ITEM_CHILD", "i32,buf,i32,buf->b", inv, guid, index, out) == true
        and not guid_empty(out, 0) then
        return parse(out)
    end
    return nil
end

local function find_guid(inv, parent, item, slot)
    local out = buffer.create(32)
    if N("INVENTORY::INVENTORY_GET_GUID_FROM_ITEMID", "i32,buf,u32,u32,buf->b", inv, parent, item, slot, out) == true
        and not guid_empty(out, 0) then
        return out
    end
    return nil
end

local function read_bag(inv, bag)
    local stacks = {}
    for i = 0, math.min(bag.kids, 64) - 1 do
        local loot = read_child(inv, bag.guid, i)
        if loot and loot.slot == SLOT_LOOT then
            stacks[#stacks + 1] = loot
        end
    end
    return { r = bag, stacks = stacks }
end

-- Finds the root of the inventory; step() then reads the whole tree in small portions.
local function start(mode)
    if fault then
        say(HUD.fault)
        return
    end
    local ped = N("PLAYER::PLAYER_PED_ID", "->h")
    if fault or not vise.native.handle_valid(ped) then
        return
    end
    local inv = N("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED", "h->i32", ped)
    local root = nil
    if inv and inv ~= -1 and inv ~= 0 then
        for _, slot in ipairs(SLOTS_CHARACTER) do
            local who = find_guid(inv, buffer.create(32), ITEM_CHARACTER, slot)
            root = root or (who and read_record(inv, who))
        end
    end
    for _ = 1, 16 do
        if not root or not root.has_parent then
            break
        end
        root = read_record(inv, root.parent)
    end
    if fault then
        return
    end
    if not root then
        say(HUD.failed)
        return
    end
    job = { mode = mode, found = {}, inv = inv, stack = { { r = root, i = 0, depth = 0 } }, read = 0 }
    if mode ~= "check" then
        busy(HUD.searching)
    end
end

-- item -> units, over all bags
local function totals(found)
    local sum = {}
    for _, bag in ipairs(found) do
        for _, loot in ipairs(bag.stacks) do
            sum[loot.item] = (sum[loot.item] or 0) + loot.quantity
        end
    end
    return sum
end

-- 0 to 1, or nil when the bag holds something of unknown size
local function fill(bag)
    local sum = 0
    for _, loot in ipairs(bag.stacks) do
        if not SIZE[loot.item] then
            return nil
        end
        sum = sum + SIZE[loot.item] * loot.quantity
    end
    return sum
end

-- Bags with the same parent lie in the same trunk or are carried by the same character.
local function groups(found)
    local list, by_parent = {}, {}
    for _, bag in ipairs(found) do
        local id = guid_text(bag.r.parent, 0)
        if not by_parent[id] then
            by_parent[id] = {}
            list[#list + 1] = by_parent[id]
        end
        table.insert(by_parent[id], bag)
    end
    return list
end

local function plan_merge(found)
    local moves, unknown, pairs_seen = {}, nil, false
    for _, group in ipairs(groups(found)) do
        pairs_seen = pairs_seen or #group > 1
        -- Fullest bag first: it gets filled up from the emptiest one.
        local bags = {}
        for order, bag in ipairs(group) do
            local left = {}
            for i, loot in ipairs(bag.stacks) do
                left[i] = loot.quantity
                if not SIZE[loot.item] then
                    unknown = NAMES[loot.item] or hex(loot.item)
                end
            end
            bags[#bags + 1] = { bag = bag, left = left, fill = fill(bag), order = order }
        end
        table.sort(bags, function(x, y)
            local fx, fy = x.fill or -1, y.fill or -1
            if fx ~= fy then
                return fx > fy
            end
            return x.order < y.order
        end)
        for to = 1, #bags - 1 do
            local target = bags[to]
            if target.fill and target.fill > 0.000001 then
                for from = #bags, to + 1, -1 do
                    local source = bags[from]
                    for i, loot in ipairs(source.bag.stacks) do
                        local size = SIZE[loot.item]
                        if size and source.left[i] > 0 then
                            local n = math.min(source.left[i], math.floor((1 - target.fill) / size + 0.000001))
                            if n > 0 then
                                moves[#moves + 1] = { loot = loot, n = n, from = source.bag, to = target.bag }
                                source.left[i] = source.left[i] - n
                                target.fill = target.fill + n * size
                                if source.fill then
                                    source.fill = source.fill - n * size
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if #moves == 0 then
        if not pairs_seen then
            return nil, HUD.no_pair
        elseif unknown then
            return nil, string.format(HUD.unknown, unknown)
        end
        return nil, HUD.nothing
    end
    return moves, unknown and string.format(HUD.partial, unknown) or nil
end

local function send(inv, m)
    -- Look again right before the call: both records must still be what the search saw.
    local now, target = read_record(inv, m.loot.guid), read_record(inv, m.to.r.guid)
    if fault then
        return false
    end
    if not now or not target or now.item ~= m.loot.item or now.slot ~= SLOT_LOOT or now.quantity < m.n
        or guid_text(now.parent, 0) ~= m.from.r.id or target.item ~= m.to.r.item
        or guid_text(target.parent, 0) ~= guid_text(m.to.r.parent, 0) then
        log("the bags changed in between, rest skipped")
        return false
    end
    -- (from inventory, to inventory, loot GUID, quantity, target bag GUID, slot, 16 bytes result)
    local out = buffer.create(32)
    local ok = N("INVENTORY::_INVENTORY_TRANSFER_ITEM", "i32,i32,buf,i64,buf,u32,buf->b",
        inv, inv, m.loot.guid, m.n, m.to.r.guid, SLOT_LOOT, out)
    log(string.format("MOVE %.0fx %s from %s to %s: %s", m.n, label(m.loot.item), m.from.r.id, m.to.r.id, tostring(ok)))
    return ok == true
end

local function check(found)
    local p = plan
    plan = nil
    local now = totals(found)
    local same = true
    for item, n in pairs(p.totals) do
        if now[item] ~= n then
            same = false
            log(string.format("%s: %.0f before, %.0f now", label(item), n, now[item] or 0))
        end
    end
    for item in pairs(now) do
        same = same and p.totals[item] ~= nil
    end
    if not same then
        say(HUD.changed)
    elseif p.stopped then
        say(HUD.stopped)
    else
        say(p.text or string.format(HUD.merged, p.bags - #found))
    end
end

-- For kinds of loot that are not in SIZE yet: contents from here, share of the bag from the capacity bar.
local function list_bags(found)
    local function add(text)
        listing[#listing + 1] = text
    end
    for _, group in ipairs(groups(found)) do
        add("bags in one place: " .. tostring(#group))
        for _, bag in ipairs(group) do
            local f = fill(bag)
            add("  bag " .. bag.r.id .. ", " .. (f and string.format("about %.1f %% full", f * 100) or "holds loot of unknown size"))
            for _, loot in ipairs(bag.stacks) do
                add(string.format("    %.0fx %s", loot.quantity, label(loot.item)))
            end
        end
    end
    say(string.format(HUD.listed, #found))
end

local function finish()
    local done = job
    job = nil
    if done.read >= MAX_RECORDS then
        plan = nil
        say(HUD.failed)
    elseif done.mode == "check" then
        check(done.found)
    elseif done.mode == "list" then
        list_bags(done.found)
    else
        local moves, text = plan_merge(done.found)
        if not moves then
            say(text)
            return
        end
        plan = { inv = done.inv, moves = moves, text = text, totals = totals(done.found), bags = #done.found, i = 1, wait = 0 }
        busy(HUD.moving)
    end
end

local function step()
    for _ = 1, READS_PER_TICK do
        local top = job.stack[#job.stack]
        if not top or job.read >= MAX_RECORDS then
            finish()
            return
        end
        if top.i >= top.r.kids then
            table.remove(job.stack)
        else
            local child = read_child(job.inv, top.r.guid, top.i)
            if fault then
                return
            end
            top.i = top.i + 1
            job.read = job.read + 1
            if child and child.slot == SLOT_LOOT and top.bag then
                local bag = read_bag(job.inv, top.r)
                if fault then
                    return
                end
                job.found[#job.found + 1] = bag
                table.remove(job.stack)
            elseif child and child.kids > 0 then
                if top.depth < MAX_DEPTH and child.item ~= ITEM_WARDROBE then
                    job.stack[#job.stack + 1] = { r = child, i = 0, depth = top.depth + 1,
                        cars = top.cars or child.item == ITEM_CARS, bag = top.cars or top.r.item == ITEM_CARRIED }
                end
            end
        end
    end
end

-- One transfer at a time, then a new search that compares the loot with what was there before.
local function work_off(dt)
    plan.wait = plan.wait - dt
    if plan.wait > 0 then
        return
    end
    local m = plan.moves[plan.i]
    if m and not plan.stopped then
        local ok = send(plan.inv, m)
        if fault then
            return
        end
        plan.stopped = not ok
        plan.i = plan.i + 1
        plan.wait = (plan.stopped or plan.i > #plan.moves) and WAIT_BEFORE_CHECK or WAIT_AFTER_MOVE
        return
    end
    start("check")
    if not job and not fault then
        plan = nil
        say(HUD.failed)
    end
end

local function begin(mode)
    if not job and not plan and vise.native.available() then
        start(mode)
    end
end

local function game_language()
    local ok, hash = pcall(vise.native.call, "LOCALIZATION::GET_CURRENT_LANGUAGE", "->u32")
    if ok then
        for code, names in pairs(GAME_LANGUAGES) do
            for _, name in ipairs(names) do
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
local function apply_language()
    local auto = language == "auto"
    local code = auto and game_language() or language
    T = TEXTS[code]
    HUD = HUD_ENGLISH[code] and TEXTS["en"] or T
    log("language " .. code .. (auto and " (auto)" or ""))
    return "Language: " .. (auto and "Auto (" .. LANGUAGE_NAMES[code] .. ")" or LANGUAGE_NAMES[code])
end

local function next_language()
    local at = table.find(LANGUAGES, language) or 1
    language = LANGUAGES[at % #LANGUAGES + 1]
    pcall(vise.storage.set, "language", language)
    local row = apply_language()
    page.title = T.title
    page.description = T.desc
    page:set_label("merge", T.merge)
    page:set_label("list", T.list)
    page:set_label("language", row)
    -- menu_bridge has no function for changing a description
    local items = page._items_by_id
    if items and items["merge"] and items["list"] then
        items["merge"].description = T.merge_desc
        items["list"].description = T.list_desc
    end
    bridge:sync(true)
end

local function build_menu()
    local ok, saved = pcall(vise.storage.get, "language")
    if ok and type(saved) == "string" and TEXTS[saved] then
        language = saved
    end
    local row = apply_language()
    page = bridge:add_menu("merge_da_bags", T.title, T.desc)
    page:add_action("merge", T.merge, T.merge_desc, function()
        begin("merge")
    end)
    page:add_action("list", T.list, T.list_desc, function()
        begin("list")
    end)
    page:add_action("language", row, "Select to switch to the next language. Auto uses the game's language.", next_language)
    bridge:sync(true)
end

local key_pressed = MenuBridge.bind_key(KEY)

vise.on_tick(function(dt)
    if message_left > 0 then
        message_left = message_left - dt
    end
    if not vise.native.available() then
        return
    end
    if not page then
        build_menu()
    end
    poll_timer = poll_timer + dt
    if poll_timer >= MENU_POLL_S then
        poll_timer = 0
        bridge:poll()
    end
    if key_pressed() then
        begin("merge")
    end
    if bridge:is_dirty() then
        bridge:sync(false)
    end
    for _ = 1, math.min(#listing, LINES_PER_TICK) do
        log(table.remove(listing, 1))
    end
    if job then
        step()
    elseif plan then
        work_off(dt)
    end
end)

vise.ui.on_hud(function()
    if message and message_left > 0 then
        -- Below the line of Frozen Rivals
        vise.ui.draw_rect(24, 60, math.max(vise.ui.measure_text(message), 200) + 20, 30, 0.05, 0.07, 0.12, 0.8, 6.0)
        vise.ui.draw_text(34, 67, message, 1.0, 0.75, 0.25, 1.0)
    end
end)

log("1.0.4 loaded")
