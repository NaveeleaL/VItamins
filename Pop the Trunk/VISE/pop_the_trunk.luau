-- Pop the Trunk 1.0.0 (VISE, GTA VI 1.0.2.1): a place for more than one gas can. Stand at the open trunk of one of your own cars:
--   G (D-pad down): put the gas can away, or take one out. With several in it a list opens.
-- One storage for all of them, like the game's own weapon loadout.

local UIKit = require("ui_kit")
local MenuBridge = require("menu_bridge")
local Draw = UIKit.draw

local CAN_L = 20
local FUELCAN = 0xA2FB1CAE
local CAN_NAMES = { [FUELCAN] = true, [0x018F98F8] = true, [0x34A67B97] = true }
local GAS = 0x7E2CAA45 -- kind of ammo
local REMOVE_REASON = 0x3B8F078A
local TRUNK = 5
local NEAR, REACH = 8, 2

local fault, clock = false, 0
local cans = {} -- what is in the storage: litres, the fullest first
local spot = nil -- the open trunk the player stands at: { h, x, y, z, faces }
local wanted, running = nil, false -- wanted: { "stow" } or { "take", index }
local message, message_till = nil, 0
local pad = false -- the controller was used last
local capture = nil -- { till, ready }: the menu waits for a new key

local TEXTS = {
    ["en"] = {
        cans = "GAS CANS",
        close = "CLOSE",
        stored = "Gas can stored (%.1f l), %d/%d",
        taken = "Gas can taken (%.1f l), %d/%d",
        no_room = "The trunk has no room for another gas can",
        in_hand = "Take the gas can in your hand first",
        empty = "There are no gas cans in here",
        have = "You already have a gas can",
        stayed = "The gas can stayed in your hand, nothing was stored",
        not_come = "The gas can didn't come, it stays in the trunk",
        broken = "Something went wrong, the gas can storage is off until the next start",
        desc = "Store several gas cans in the trunk of your own cars.",
        max = "Gas cans in the storage: %d at most",
        max_desc = "One storage for all your cars. Select to change. With a smaller number the cans already in it stay.",
        key = "Key: %s",
        key_desc = "Select, then press the new key. Esc cancels. Other keys than G may also do something in the game.",
        pad = "Controller: %s",
        pad_desc = "Select for the next button. Only D-pad down and up are blocked in the game at the trunk.",
        off = "off",
        dpad_right = "D-pad right",
        dpad_left = "D-pad left",
        dpad_up = "D-pad up",
        dpad_down = "D-pad down",
        reset = "Reset settings",
        reset_desc = "Everything as it was at first, except the language. The stored gas cans stay.",
        press = "Press the new key",
        used = "The game uses %s at the trunk",
    },
    ["de"] = {
        cans = "BENZINKANISTER",
        close = "SCHLIESSEN",
        stored = "Kanister verstaut (%.1f l), %d/%d",
        taken = "Kanister genommen (%.1f l), %d/%d",
        no_room = "Im Kofferraum ist kein Platz für noch einen Kanister",
        in_hand = "Nimm den Kanister zuerst in die Hand",
        empty = "Hier sind keine Kanister",
        have = "Du hast schon einen Kanister",
        stayed = "Der Kanister blieb in der Hand, nichts wurde verstaut",
        not_come = "Der Kanister kam nicht an, er bleibt im Kofferraum",
        broken = "Etwas ging schief, das Kanisterlager ist bis zum nächsten Start aus",
        desc = "Mehrere Benzinkanister im Kofferraum deiner eigenen Autos lagern.",
        max = "Kanister im Lager: höchstens %d",
        max_desc = "Ein Lager für alle deine Autos. Auswählen zum Ändern. Bei einer kleineren Zahl bleiben die Kanister darin erhalten.",
        key = "Taste: %s",
        key_desc = "Auswählen, dann die neue Taste drücken. Esc bricht ab. Andere Tasten als G lösen im Spiel evtl. noch etwas aus.",
        pad = "Controller: %s",
        pad_desc = "Auswählen für die nächste Taste. Nur Steuerkreuz unten und oben sind am Kofferraum im Spiel gesperrt.",
        off = "aus",
        dpad_right = "Steuerkreuz rechts",
        dpad_left = "Steuerkreuz links",
        dpad_up = "Steuerkreuz oben",
        dpad_down = "Steuerkreuz unten",
        reset = "Einstellungen zurücksetzen",
        reset_desc = "Alles wie am Anfang, nur die Sprache bleibt. Die gelagerten Kanister bleiben auch.",
        press = "Neue Taste drücken",
        used = "%s benutzt das Spiel am Kofferraum",
    },
    ["fr"] = {
        cans = "BIDONS D'ESSENCE",
        close = "FERMER",
        stored = "Bidon rangé (%.1f l), %d/%d",
        taken = "Bidon pris (%.1f l), %d/%d",
        no_room = "Plus de place pour un autre bidon dans le coffre",
        in_hand = "Prenez d'abord le bidon en main",
        empty = "Il n'y a pas de bidon ici",
        have = "Vous avez déjà un bidon",
        stayed = "Le bidon est resté en main, rien n'a été rangé",
        not_come = "Le bidon n'est pas arrivé, il reste dans le coffre",
        broken = "Un problème est survenu, le rangement est coupé jusqu'au prochain lancement",
        desc = "Rangez plusieurs bidons d'essence dans le coffre de vos voitures.",
        max = "Bidons dans le coffre : %d au maximum",
        max_desc = "Un seul stock pour toutes vos voitures. Sélectionnez pour changer. Avec un nombre plus petit, les bidons rangés restent.",
        key = "Touche : %s",
        key_desc = "Sélectionnez, puis appuyez sur la nouvelle touche. Échap annule. Hors G, une touche peut aussi agir dans le jeu.",
        pad = "Manette : %s",
        pad_desc = "Sélectionnez pour le bouton suivant. Seules les directions bas et haut sont bloquées dans le jeu devant le coffre.",
        off = "désactivé",
        dpad_right = "Croix droite",
        dpad_left = "Croix gauche",
        dpad_up = "Croix haut",
        dpad_down = "Croix bas",
        reset = "Réinitialiser les réglages",
        reset_desc = "Tout comme au début, sauf la langue. Les bidons rangés restent.",
        press = "Appuyez sur la nouvelle touche",
        used = "Le jeu utilise %s devant le coffre",
    },
    ["es"] = {
        cans = "BIDONES DE GASOLINA",
        close = "CERRAR",
        stored = "Bidón guardado (%.1f l), %d/%d",
        taken = "Bidón cogido (%.1f l), %d/%d",
        no_room = "No cabe otro bidón en el maletero",
        in_hand = "Primero coge el bidón con la mano",
        empty = "Aquí no hay bidones",
        have = "Ya tienes un bidón",
        stayed = "El bidón se quedó en la mano, no se guardó nada",
        not_come = "El bidón no llegó, sigue en el maletero",
        broken = "Algo ha fallado, el almacén queda desactivado hasta el próximo inicio",
        desc = "Guarda varios bidones de gasolina en el maletero de tus coches.",
        max = "Bidones en el almacén: %d como máximo",
        max_desc = "Un almacén para todos tus coches. Selecciona para cambiar. Con un número menor, los bidones guardados se quedan.",
        key = "Tecla: %s",
        key_desc = "Selecciona y pulsa la nueva tecla. Esc cancela. Otras teclas que no sean G también pueden hacer algo en el juego.",
        pad = "Mando: %s",
        pad_desc = "Selecciona para el siguiente botón. Junto al maletero solo se bloquean en el juego la cruceta abajo y arriba.",
        off = "desactivado",
        dpad_right = "Cruceta derecha",
        dpad_left = "Cruceta izquierda",
        dpad_up = "Cruceta arriba",
        dpad_down = "Cruceta abajo",
        reset = "Restablecer ajustes",
        reset_desc = "Todo como al principio, excepto el idioma. Los bidones guardados se quedan.",
        press = "Pulsa la nueva tecla",
        used = "El juego usa %s junto al maletero",
    },
    ["it"] = {
        cans = "TANICHE DI BENZINA",
        close = "CHIUDI",
        stored = "Tanica riposta (%.1f l), %d/%d",
        taken = "Tanica presa (%.1f l), %d/%d",
        no_room = "Nel bagagliaio non c'è posto per un'altra tanica",
        in_hand = "Prendi prima la tanica in mano",
        empty = "Qui non ci sono taniche",
        have = "Hai già una tanica",
        stayed = "La tanica è rimasta in mano, non è stato riposto nulla",
        not_come = "La tanica non è arrivata, resta nel bagagliaio",
        broken = "Qualcosa è andato storto, il deposito è spento fino al prossimo avvio",
        desc = "Riponi più taniche di benzina nel bagagliaio delle tue auto.",
        max = "Taniche nel deposito: al massimo %d",
        max_desc = "Un deposito per tutte le tue auto. Seleziona per cambiare. Con un numero minore le taniche già riposte restano.",
        key = "Tasto: %s",
        key_desc = "Seleziona, poi premi il nuovo tasto. Esc annulla. I tasti diversi da G possono fare altro nel gioco.",
        pad = "Controller: %s",
        pad_desc = "Seleziona per il pulsante successivo. Al bagagliaio il gioco ignora solo croce giù e su.",
        off = "disattivato",
        dpad_right = "Croce direzionale destra",
        dpad_left = "Croce direzionale sinistra",
        dpad_up = "Croce direzionale su",
        dpad_down = "Croce direzionale giù",
        reset = "Ripristina impostazioni",
        reset_desc = "Tutto come all'inizio, tranne la lingua. Le taniche riposte restano.",
        press = "Premi il nuovo tasto",
        used = "Il gioco usa %s al bagagliaio",
    },
    ["pt-BR"] = {
        cans = "GALÕES DE GASOLINA",
        close = "FECHAR",
        stored = "Galão guardado (%.1f l), %d/%d",
        taken = "Galão retirado (%.1f l), %d/%d",
        no_room = "Não cabe outro galão no porta-malas",
        in_hand = "Pegue o galão na mão primeiro",
        empty = "Não há galões aqui",
        have = "Você já tem um galão",
        stayed = "O galão ficou na mão, nada foi guardado",
        not_come = "O galão não chegou, continua no porta-malas",
        broken = "Algo deu errado, o depósito fica desligado até o próximo início",
        desc = "Guarde vários galões de gasolina no porta-malas dos seus carros.",
        max = "Galões no depósito: no máximo %d",
        max_desc = "Um depósito para todos os seus carros. Selecione para mudar. Com um número menor, os galões guardados continuam lá.",
        key = "Tecla: %s",
        key_desc = "Selecione e pressione a nova tecla. Esc cancela. Teclas diferentes de G também podem fazer algo no jogo.",
        pad = "Controle: %s",
        pad_desc = "Selecione para o próximo botão. No porta-malas, só o direcional para baixo e para cima ficam bloqueados no jogo.",
        off = "desativado",
        dpad_right = "Direcional direito",
        dpad_left = "Direcional esquerdo",
        dpad_up = "Direcional para cima",
        dpad_down = "Direcional para baixo",
        reset = "Redefinir configurações",
        reset_desc = "Tudo como no início, exceto o idioma. Os galões guardados continuam.",
        press = "Pressione a nova tecla",
        used = "O jogo usa %s no porta-malas",
    },
    ["pl"] = {
        cans = "KANISTRY",
        close = "ZAMKNIJ",
        stored = "Kanister schowany (%.1f l), %d/%d",
        taken = "Kanister zabrany (%.1f l), %d/%d",
        no_room = "W bagażniku nie ma miejsca na kolejny kanister",
        in_hand = "Najpierw weź kanister do ręki",
        empty = "Nie ma tu kanistrów",
        have = "Masz już kanister",
        stayed = "Kanister został w ręce, nic nie schowano",
        not_come = "Kanister nie dotarł, zostaje w bagażniku",
        broken = "Coś poszło nie tak, schowek jest wyłączony do następnego uruchomienia",
        desc = "Przechowuj kilka kanistrów z benzyną w bagażniku swoich aut.",
        max = "Kanistry w schowku: najwyżej %d",
        max_desc = "Jeden schowek dla wszystkich twoich aut. Wybierz, aby zmienić. Przy mniejszej liczbie schowane kanistry zostają.",
        key = "Klawisz: %s",
        key_desc = "Wybierz, a potem naciśnij nowy klawisz. Esc anuluje. Klawisze inne niż G mogą też działać w grze.",
        pad = "Pad: %s",
        pad_desc = "Wybierz, aby zmienić przycisk. Przy bagażniku gra ignoruje tylko krzyżak w dół i w górę.",
        off = "wyłączone",
        dpad_right = "Krzyżak w prawo",
        dpad_left = "Krzyżak w lewo",
        dpad_up = "Krzyżak w górę",
        dpad_down = "Krzyżak w dół",
        reset = "Przywróć ustawienia",
        reset_desc = "Wszystko jak na początku, oprócz języka. Schowane kanistry zostają.",
        press = "Naciśnij nowy klawisz",
        used = "Gra używa %s przy bagażniku",
    },
    ["ru"] = {
        desc = "Храните несколько канистр с бензином в багажнике своих машин.",
        max = "Канистр в хранилище: не больше %d",
        max_desc = "Одно хранилище для всех ваших машин. Выберите, чтобы изменить. При меньшем числе уже убранные канистры остаются.",
        key = "Клавиша: %s",
        key_desc = "Выберите и нажмите новую клавишу. Esc - отмена. Кроме G, клавиши могут работать и в игре.",
        pad = "Геймпад: %s",
        pad_desc = "Выберите для следующей кнопки. У багажника игра блокирует только крестовину вниз и вверх.",
        off = "выкл",
        dpad_right = "Крестовина вправо",
        dpad_left = "Крестовина влево",
        dpad_up = "Крестовина вверх",
        dpad_down = "Крестовина вниз",
        reset = "Сбросить настройки",
        reset_desc = "Всё как в начале, кроме языка. Убранные канистры остаются.",
        press = "Нажмите новую клавишу",
        used = "Игра использует %s у багажника",
    },
    ["tr"] = {
        cans = "BENZİN BİDONLARI",
        close = "KAPAT",
        stored = "Bidon kondu (%.1f l), %d/%d",
        taken = "Bidon alındı (%.1f l), %d/%d",
        no_room = "Bagajda başka bidona yer yok",
        in_hand = "Önce bidonu eline al",
        empty = "Burada bidon yok",
        have = "Zaten bir bidonun var",
        stayed = "Bidon elinde kaldı, bagaja konmadı",
        not_come = "Bidon gelmedi, bagajda kaldı",
        broken = "Bir sorun oldu, bidon deposu sonraki başlatmaya kadar kapalı",
        desc = "Kendi arabalarının bagajında birden fazla benzin bidonu sakla.",
        max = "Depodaki bidonlar: en fazla %d",
        max_desc = "Tüm arabaların için tek depo. Değiştirmek için seç. Daha küçük sayıda içindeki bidonlar kalır.",
        key = "Tuş: %s",
        key_desc = "Seç, sonra yeni tuşa bas. Esc iptal eder. G dışındaki tuşlar oyunda başka bir şey de yapabilir.",
        pad = "Kontrolcü: %s",
        pad_desc = "Sonraki düğme için seç. Bagajda oyunda yalnızca yön tuşu aşağı ve yukarı engellenir.",
        off = "kapalı",
        dpad_right = "Yön tuşu sağ",
        dpad_left = "Yön tuşu sol",
        dpad_up = "Yön tuşu yukarı",
        dpad_down = "Yön tuşu aşağı",
        reset = "Ayarları sıfırla",
        reset_desc = "Dil dışında her şey ilk haline döner. Depodaki bidonlar kalır.",
        press = "Yeni tuşa bas",
        used = "Oyun bagajda %s tuşunu kullanıyor",
    },
    ["zh-CN"] = {
        desc = "在自己车辆的后备箱中存放多个汽油桶。",
        max = "汽油桶存放上限：%d",
        max_desc = "所有自有车辆共用一个仓库。选择可更改。调小数量时，已存放的汽油桶会保留。",
        key = "按键：%s",
        key_desc = "选择后按下新按键，Esc 取消。G 以外的按键在游戏中可能另有作用。",
        pad = "手柄：%s",
        pad_desc = "选择可切换到下一个按键。在后备箱旁，游戏只屏蔽方向键下和上。",
        off = "关闭",
        dpad_right = "方向键右",
        dpad_left = "方向键左",
        dpad_up = "方向键上",
        dpad_down = "方向键下",
        reset = "重置设置",
        reset_desc = "恢复初始设置，语言除外。已存放的汽油桶会保留。",
        press = "请按下新按键",
        used = "游戏在后备箱旁使用 %s",
    },
    ["zh-TW"] = {
        desc = "在自己車輛的後車廂中存放多個汽油桶。",
        max = "汽油桶存放上限：%d",
        max_desc = "所有自有車輛共用一個倉庫。選擇可變更。調小數量時，已存放的汽油桶會保留。",
        key = "按鍵：%s",
        key_desc = "選擇後按下新按鍵，Esc 取消。G 以外的按鍵在遊戲中可能另有作用。",
        pad = "手把：%s",
        pad_desc = "選擇可切換到下一個按鍵。在後車廂旁，遊戲只會封鎖方向鍵下和上。",
        off = "關閉",
        dpad_right = "方向鍵右",
        dpad_left = "方向鍵左",
        dpad_up = "方向鍵上",
        dpad_down = "方向鍵下",
        reset = "重設設定",
        reset_desc = "恢復初始設定，語言除外。已存放的汽油桶會保留。",
        press = "請按下新按鍵",
        used = "遊戲在後車廂旁使用 %s",
    },
}

-- Order in the menu. "auto" follows the game's language.
local LANGUAGES = { "auto", "en", "de", "fr", "es", "it", "pt-BR", "pl", "ru", "tr", "zh-CN", "zh-TW" }
local LANGUAGE_NAMES = {
    ["en"] = "English", ["de"] = "Deutsch", ["fr"] = "Français", ["es"] = "Español", ["it"] = "Italiano",
    ["pt-BR"] = "Português (BR)", ["pl"] = "Polski", ["ru"] = "Русский", ["tr"] = "Türkçe", ["zh-CN"] = "简体中文",
    ["zh-TW"] = "繁體中文",
}
-- The game reports its language as a hash of the short name ("de") or the Windows one ("de-de").
local GAME_LANGUAGES = {
    ["en"] = { "en", "en-us", "en-gb" }, ["de"] = { "de", "de-de" }, ["fr"] = { "fr", "fr-fr" },
    ["es"] = { "es", "es-es", "es-mx" }, ["it"] = { "it", "it-it" }, ["pt-BR"] = { "pt", "pt-br" },
    ["pl"] = { "pl", "pl-pl" }, ["ru"] = { "ru", "ru-ru" }, ["tr"] = { "tr", "tr-tr" },
    ["zh-CN"] = { "zh", "zh-cn", "zh-hans" }, ["zh-TW"] = { "zh-tw", "zh-hant" },
}
-- What is drawn uses a font without Cyrillic, Chinese (English there) and some accents (plain letters there).
local PLAIN = { ["Ã"] = "A", ["Í"] = "I", ["Ó"] = "O", ["Õ"] = "O", ["Ö"] = "Oe", ["Ü"] = "Ue", ["á"] = "a", ["ã"] = "a", ["ê"] = "e", ["í"] = "i", ["ó"] = "o", ["õ"] = "o", ["ù"] = "u", ["ú"] = "u", ["Ą"] = "A", ["ą"] = "a", ["ć"] = "c", ["ę"] = "e", ["ğ"] = "g", ["İ"] = "I", ["ı"] = "i", ["ł"] = "l", ["ń"] = "n", ["ś"] = "s", ["ş"] = "s", ["ź"] = "z", ["ż"] = "z" }

local MAX_ORDER = { "1", "2", "4", "6", "8", "10", "15", "20" }
local PAD_ORDER = { "DPAD_DOWN", "DPAD_UP", "DPAD_LEFT", "DPAD_RIGHT", "RB", "LS", "RS", "X", "Y", "OFF" }
local PAD_LABELS = { RB = "RB / R1", LS = "LS / L3", RS = "RS / R3", X = "X", Y = "Y" }
-- Keys that can be chosen. Enter, Backspace, Esc and the arrows work the menu, Tab is the game's loadout.
local KEYS = { "SPACE", "PAGEUP", "PAGEDOWN", "END", "HOME", "INSERT", "DELETE", "LSHIFT", "RSHIFT", "LCTRL", "RCTRL", "LALT",
    "RALT", "MULTIPLY", "ADD", "SUBTRACT", "DECIMAL", "DIVIDE", "COMMA", "PERIOD", "MINUS", "MMB", "XBUTTON1", "XBUTTON2" }
for c in string.gmatch("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789", ".") do
    KEYS[#KEYS + 1] = c
end
for i = 0, 9 do
    KEYS[#KEYS + 1] = "NUMPAD" .. i
end
for i = 1, 12 do
    KEYS[#KEYS + 1] = "F" .. i
end
local GAME_KEYS = { E = true, F = true, W = true, A = true, S = true, D = true } -- needed at the trunk and in the list

local DEFAULTS = { max = "4", key = "G", pad = "DPAD_DOWN", language = "auto" }
local settings = {}
for name, value in pairs(DEFAULTS) do
    settings[name] = value
end
local T, S = TEXTS["en"], TEXTS["en"] -- the words in the menu, the words that are drawn

local function log(text)
    vise.log("pop_the_trunk: " .. text)
end

local function say(text)
    message, message_till = text, clock + 4
    log(text)
end

-- After the first failure nothing is called any more.
local function N(name, sig, ...)
    if fault then
        return nil
    end
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if not ok then
        fault = true
        log("disabled, " .. name .. " failed: " .. string.sub(tostring(a), 1, 150))
        say(S.broken)
        return nil
    end
    return a, b, c
end

local function exists(h)
    return h ~= nil and vise.native.handle_valid(h) and N("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end

local function player()
    local ped = N("PLAYER::PLAYER_PED_ID", "->h")
    return exists(ped) and ped or nil
end

-- ---- settings ----

local function one_of(list, value)
    for _, v in ipairs(list) do
        if v == value then
            return true
        end
    end
    return false
end

local function save_settings()
    local s = settings
    pcall(vise.storage.set, "settings", string.format("max=%s;key=%s;pad=%s;language=%s;", s.max, s.key, s.pad, s.language))
end

local function load_settings()
    local lists = { max = MAX_ORDER, key = KEYS, pad = PAD_ORDER, language = LANGUAGES }
    local ok, text = pcall(vise.storage.get, "settings")
    for name, value in string.gmatch(ok and type(text) == "string" and text or "", "(%a+)=([^;]*);") do
        if lists[name] and one_of(lists[name], value) and not (name == "key" and GAME_KEYS[value]) then
            settings[name] = value
        end
    end
end

local function room()
    return tonumber(settings.max)
end

local function game_language()
    local ok, hash = pcall(vise.native.call, "LOCALIZATION::GET_CURRENT_LANGUAGE", "->u32")
    for code, names in pairs(GAME_LANGUAGES) do
        for _, name in ipairs(names) do
            if ok and vise.joaat(name) == hash then
                return code
            end
        end
    end
    return "en"
end

local function apply_language()
    local code = settings.language == "auto" and game_language() or settings.language
    T, S = TEXTS[code], {}
    for name, text in pairs(TEXTS["en"]) do
        S[name] = string.gsub(T.cans and T[name] or text, "[\194-\244][\128-\191]*", PLAIN)
    end
    return code
end

-- The key that opens the list also picks in it.
local function bind_keys()
    UIKit.input.bind("accept", { "RETURN", "SPACE", "E", settings.key })
end

-- ---- the storage ----

local function save()
    table.sort(cans, function(a, b) return a > b end)
    local parts = {}
    for i, litres in ipairs(cans) do
        parts[i] = string.format("%.2f", litres)
    end
    pcall(vise.storage.set, "cans", table.concat(parts, ";"))
end

local function load_cans()
    local ok, text = pcall(vise.storage.get, "cans")
    for part in string.gmatch(ok and type(text) == "string" and text or "", "[^;]+") do
        local litres = tonumber(part)
        if litres and litres >= 0 and litres <= CAN_L then
            cans[#cans + 1] = litres
        end
    end
    table.sort(cans, function(a, b) return a > b end)
end

-- ---- the can in the hand (as measured for Running on Fumes) ----

local function has_can(ped)
    return N("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", ped, FUELCAN, 0, false) == true
end

local function gas_kind(ped)
    local kind = N("WEAPON::GET_PED_AMMO_TYPE_FROM_WEAPON", "h,u32->u32", ped, FUELCAN) or 0
    return kind ~= 0 and kind or GAS
end

local function stock(ped)
    return N("WEAPON::GET_PED_AMMO_BY_TYPE", "h,u32->i32", ped, gas_kind(ped)) or 0
end

-- The game takes less only with a reason for removing.
local function set_stock(ped, amount)
    N("WEAPON::SET_PED_AMMO_BY_TYPE", "h,u32,i32,u32->", ped, gas_kind(ped), amount, amount < stock(ped) and REMOVE_REASON or 0)
end

-- { guid, litres, max, text }, or nil without a can in the hand
local function can_in_hand(ped)
    local hash = buffer.create(16)
    N("WEAPON::GET_CURRENT_PED_WEAPON", "h,buf,i32,b->b", ped, hash, 0, false)
    if not CAN_NAMES[buffer.readu32(hash, 0)] then
        return nil
    end
    local guid, out, most = buffer.create(16), buffer.create(16), buffer.create(16)
    if N("WEAPON::_GET_CURRENT_PED_WEAPON_GUID", "h,buf->b", ped, guid) ~= true then
        return nil
    end
    local loaded = N("WEAPON::GET_AMMO_IN_CLIP_BY_INVENTORY_UID", "h,buf,buf->b", ped, out, guid) == true and buffer.readu32(out, 0) or 0
    local max_loaded = N("WEAPON::GET_MAX_AMMO_IN_CLIP", "h,u32->i32", ped, FUELCAN) or 0
    local spare = N("WEAPON::_GET_AMMO_COUNT_FOR_PED_WEAPON_GUID", "h,buf->i32", ped, guid) or 0
    local max_spare = N("WEAPON::GET_MAX_AMMO", "h,buf,u32->b", ped, most, FUELCAN) == true and buffer.readu32(most, 0) or 0
    local kind = N("WEAPON::_GET_CURRENT_AMMO_TYPE_FROM_GUID", "h,buf->u32", ped, guid) or 0
    local ammo, max = spare, max_spare
    if kind == 0 or max_spare < 10 then
        ammo, max = loaded, math.max(max_loaded, max_spare)
    end
    if fault or max <= 0 or max > 10000000 then
        return nil
    end
    return { guid = guid, max = max, litres = math.max(0, math.min(1, ammo / max)) * CAN_L,
        text = string.format("loaded %d of %d, spare %d of %d, kind %08X", loaded, max_loaded, spare, max_spare, kind) }
end

local function wait_for(seconds, done)
    for _ = 1, math.floor(seconds * 20) do
        vise.wait(50)
        local ped = player()
        if fault or not ped then
            return false
        elseif done(ped) then
            return true
        end
    end
    return false
end

-- The can counts as stored only when the game has really taken it out of the hand.
local function stow()
    local ped = player()
    local can = ped and can_in_hand(ped)
    if not can or #cans >= room() then
        return
    end
    log(string.format("stowing %.2f l: %s, stock %d", can.litres, can.text, stock(ped)))
    local result = N("WEAPON::_REMOVE_WEAPON_FROM_PED_BY_GUID", "h,buf,u32->i32", ped, can.guid, REMOVE_REASON)
    if not wait_for(4, function(p) return not has_can(p) end) then
        log("result " .. tostring(result))
        say(S.stayed)
        return
    end
    cans[#cans + 1] = can.litres
    save()
    -- what is left in stock would fill the next can for free
    ped = player()
    if ped and stock(ped) > 0 then
        set_stock(ped, 0)
        vise.wait(200)
    end
    say(string.format(S.stored, can.litres, #cans, room()))
    ped = player()
    log("stock now " .. tostring(ped and stock(ped)))
end

local function take(index)
    local ped = player()
    local litres = cans[index]
    if not ped or not litres then
        return
    elseif has_can(ped) then
        say(S.have)
        return
    end
    -- A new can comes filled with what is in stock; at 0 the character would put it down.
    local before, amount = stock(ped), math.max(1, math.floor(litres / CAN_L * 1000 + 0.5))
    set_stock(ped, amount)
    log(string.format("taking %.2f l, stock %d -> %d", litres, before, stock(ped)))
    N("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", ped, FUELCAN, 1, 0)
    local got = wait_for(3, has_can)
    if not got and not fault and player() then
        -- no room: what the player holds goes to the ground
        N("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", player(), FUELCAN, 1, 1)
        got = wait_for(4, has_can)
    end
    ped = player()
    if not got then
        if ped then
            set_stock(ped, before)
        end
        say(S.not_come)
        return
    end
    table.remove(cans, index)
    save()
    vise.wait(700)
    ped = player()
    local can = ped and can_in_hand(ped)
    if can and math.abs(can.litres - litres) > 0.1 then
        log(string.format("content is %.2f l, set again: %s", can.litres, can.text))
        set_stock(ped, amount)
        N("WEAPON::SET_AMMO_IN_CLIP", "h,buf,i32->b", ped, can.guid, amount)
        vise.wait(200)
        can = can_in_hand(ped)
    end
    say(string.format(S.taken, litres, #cans, room()))
    log("in hand: " .. (can and string.format("%.2f l, %s", can.litres, can.text) or "no can seen"))
end

-- ---- where the player stands ----

local sizes, told_cars, told = {}, {}, ""
-- The game hangs its STORAGE prompt on the trunk's lock (a point of the car's model): 0.4 m to the right of it (LOADOUT as far
-- to the left), 0.3 m into the car, 3 cm up. Worked out from pictures of three cars.
local LOCK = vise.joaat("boot_lock")
local LOCK_SIDE, LOCK_IN, LOCK_UP = 0.4, 0.3, 0.03
local places = {} -- by model: the prompt's place on the car, { x, y, z }

local function prompt_on(h, model, back)
    if places[model] then
        return places[model]
    end
    local place, how = { LOCK_SIDE, -back + 0.45, 0.17 }, "no lock found, guessed"
    local bone = N("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", h, LOCK)
    if bone and bone >= 0 then
        local x, y, z = N("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", h, bone)
        if x and (x ~= 0 or y ~= 0) then
            x, y, z = N("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", h, x, y, z)
            if x and math.abs(x) < 1.5 and math.abs(y) < 8 and math.abs(z) < 3 then
                place, how = { x + LOCK_SIDE, y + LOCK_IN, z + LOCK_UP }, string.format("lock is point %d at %.2f %.2f %.2f", bone, x, y, z)
            end
        end
    end
    log(string.format("model %s: prompt at %.2f %.2f %.2f, %s", model, place[1], place[2], place[3], how))
    places[model] = place
    return place
end

local function tell(why)
    if why ~= told then
        told = why
        log("spot: " .. why)
    end
end

-- The game keeps the player's own cars as mission entities, cars from the street not (seen at two own cars and a stolen one).
-- Hitch Your Stash does the same with trailers, they don't count.
local trailers = nil
local function model_text(value)
    return string.upper(type(value) == "number" and string.format("0x%016X", value) or tostring(value))
end
local function own_car(h, model)
    if not trailers then
        trailers = {}
        for _, name in ipairs({ "quadtrailer", "trailersmall", "trailerbox", "trailerfood", "trailerlivestock" }) do
            trailers[model_text(vise.mm3_64(name))] = true
        end
    end
    return not trailers[model_text(model)] and N("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", h) == true
end

local function tell_car(h, own, model)
    local key = tostring(h) .. tostring(own)
    if told_cars[key] then
        return
    end
    told_cars[key] = true
    log(string.format("CAR model %s: %s", model, own and "the player's own" or "not the player's"))
end

local function nearby_vehicles(x, y, z)
    local list = {}
    local set = N("ITEMSETS::CREATE_ITEMSET", "b->i32", true)
    if not set or set == 0 or set == -1 then
        return list
    end
    N("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,i32,i32->i32", x, y, z, NEAR, set, 2) -- 2 = vehicles
    for i = 0, math.min(N("ITEMSETS::GET_ITEMSET_SIZE", "i32->i32", set) or 0, 64) - 1 do
        local item = N("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i, set)
        local h = item and N("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", "i32->h", item)
        if h then
            list[#list + 1] = h
        end
    end
    N("ITEMSETS::DESTROY_ITEMSET", "i32->", set)
    return list
end

local search_next = 0
local function look_for_spot()
    local ped = player()
    if not ped or N("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, true, false, false) == true then
        return nil
    end
    local px, py, pz = N("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not px then
        return nil
    end
    local best = nil
    -- the car once found is kept for a second before all around are looked through again
    local around = spot and clock < search_next and { spot.h }
    if not around then
        search_next = clock + 1
        around = nearby_vehicles(px, py, pz)
    end
    for _, h in ipairs(around) do
        if exists(h) and (N("VEHICLE::GET_VEHICLE_DOOR_ANGLE_RATIO", "h,i32->f32", h, TRUNK) or 0) > 0.1 then
            local model = N("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
            local key = tostring(model)
            if model and not sizes[key] then
                local lo, hi = buffer.create(16), buffer.create(16)
                N("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", model, lo, hi)
                sizes[key] = { back = math.max(1, math.min(8, -buffer.readf32(lo, 4))), side = math.max(0.5, math.min(1.3, buffer.readf32(hi, 0))),
                    up = math.max(0.4, math.min(1.6, buffer.readf32(hi, 8))) }
                log(string.format("model %s: rear %.2f m behind the middle, %.2f m to the side, %.2f m up", key, sizes[key].back, sizes[key].side, sizes[key].up))
            end
            local x, y, z = N("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", h, 0, -(sizes[key] and sizes[key].back or 2.3), 0)
            local off = x and math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
            if off and off < REACH and math.abs(pz - z) < 2.5 and (not best or off < best.off) then
                best = { h = h, off = off, model = key, raw = model }
            end
        end
    end
    if fault or not best then
        tell("no open trunk")
        return nil
    end
    local own = own_car(best.h, best.raw)
    tell_car(best.h, own, best.model)
    if not own then
        tell("not the player's car")
        return nil
    end
    -- the same place as the game's STORAGE; ours is drawn right below it
    local size = sizes[best.model] or { back = 2.3 }
    best.place = prompt_on(best.h, best.model, size.back)
    best.x, best.y, best.z = N("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", best.h, best.place[1], best.place[2], best.place[3])
    local mx, my = N("ENTITY::GET_ENTITY_COORDS", "h,b->v3", best.h, true)
    local fx, fy = N("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", ped)
    if fault or not best.x then
        return nil
    end
    mx, my = mx - px, my - py
    best.faces = fx * mx + fy * my > 0.5 * math.sqrt(mx * mx + my * my) * math.sqrt(fx * fx + fy * fy)
    if (N("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped) or 0) > 0 or N("PED::IS_PED_IN_MELEE_COMBAT", "h->b", ped) == true then
        tell("police or a fight")
        return nil
    end
    tell("open trunk")
    return best
end

-- ---- what is drawn ----

local WHITE, INK, TEAL, DARK, GREY = { 249, 249, 249, 1 }, { 12, 12, 14, 1 }, { 40, 224, 200, 1 }, { 14, 20, 24, 0.8 }, { 160, 160, 160, 1 }

local function words(text, x, y, size, color)
    Draw.text(text, x + 2, y + 2, { size = size, face = "heavy", color = { 0, 0, 0, 0.75 } })
    Draw.text(text, x, y, { size = size, face = "heavy", color = color or WHITE })
end

-- Returns how wide the key is.
local ARMS = { DPAD_DOWN = { 13, 19, 8, 10 }, DPAD_UP = { 13, 5, 8, 10 }, DPAD_LEFT = { 5, 13, 10, 8 }, DPAD_RIGHT = { 19, 13, 10, 8 } }
local function draw_key(x, y)
    local arm = pad and ARMS[settings.pad]
    if arm then -- a D-pad with one arm filled
        Draw.round_rect(x, y, 34, 34, 6, WHITE)
        Draw.rect(x + 13, y + 5, 8, 24, GREY)
        Draw.rect(x + 5, y + 13, 24, 8, GREY)
        Draw.rect(x + arm[1], y + arm[2], arm[3], arm[4], INK)
        return 34
    end
    local text = pad and settings.pad ~= "OFF" and settings.pad or settings.key
    local wide = #text == 1 and 34 or 14 + #text * 12
    Draw.round_rect(x, y, wide, 34, 6, WHITE)
    Draw.text(text, x + wide / 2, y + (#text == 1 and 3 or 6), { size = #text == 1 and 24 or 19, face = "heavy", color = INK, align = "center" })
    return wide
end

local function screen_place()
    local project = UIKit.hooks.world_to_screen
    local sx, sy = nil, nil
    if spot and project then
        sx, sy = project(spot.x, spot.y, spot.z)
    end
    if not sx then
        return nil
    end
    return sx * Draw.width(), sy * Draw.height(), sx > 0.1 and sx < 0.9 and sy > 0.05 and sy < 0.95
end

local function wheel_open()
    return vise.input.is_down("TAB") == true or vise.input.pad_is_down("LB") == true
end

local function prompt_place()
    if not spot or not spot.faces or wanted or running or fault or capture or UIKit.busy() or wheel_open() then
        return nil
    end
    local x, y, seen = screen_place()
    if not seen then
        return nil
    end
    return x, y
end

-- ---- the prompt, drawn without the kit ----

-- The prompt is there in every picture, and the way through the kit is what costs, not the drawing. So its pieces (the game's
-- own letters and buttons, and our key) are laid out once and then only put in their place.
local SPRITE, SPRITE_SIG = "0x9F47B86CD5A28148", "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"
local FRAME_COUNT = "0x030EFF3E882056A7"
local ICONS = { DPAD_DOWN = "btn_dpad_down", DPAD_UP = "btn_dpad_up", DPAD_LEFT = "btn_dpad_left", DPAD_RIGHT = "btn_dpad_right",
    RB = "btn_rb", LS = "btn_ls", RS = "btn_rs", X = "btn_x", Y = "btn_y" }
local KEY_PICTURE = "pop_the_trunk/key.png"
local SHADOW, SHADOW_BY = { 0, 0, 0, 0.75 }, 2
local direct_off = false
local ready = nil -- { pieces, till, and what they were made for }
local last_frame = -1

local function lay_out()
    local gameui = vise.gameui
    if type(gameui) ~= "table" or type(gameui.game_atlas) ~= "function" then
        return nil
    end
    local ok, atlas = pcall(gameui.game_atlas)
    local cap = Draw.picture(KEY_PICTURE)
    if not ok or type(atlas) ~= "table" or type(atlas.fonts) ~= "table" or not cap then
        return nil
    end
    local W, H = Draw.width(), Draw.height()
    local pieces = {}
    local function add(key, hash, x, y, w, h, c, u1, v1, u2, v2)
        pieces[#pieces + 1] = { key, hash, (x + w / 2) / W, (y + h / 2) / H, w / W, h / H, c[1], c[2], c[3], math.floor(c[4] * 255 + 0.5), u1, v1, u2, v2 }
    end
    local function letters(text, x, y, size, c)
        local px, font = size * Draw.state.screen_h / H, nil
        for _, f in ipairs(atlas.fonts) do -- the smallest that is big enough, else the biggest
            if f.face == "heavy" and (not font or (font.size < px * 0.95 and f.size > font.size) or (f.size >= px * 0.95 and f.size < font.size)) then
                font = f
            end
        end
        if not font then
            return nil
        end
        local at, g, scale = {}, font.glyphs, size / font.size
        for i = 1, #g, 7 do
            at[g[i]] = i
        end
        for n = 1, #text do
            local code = string.byte(text, n)
            local i = at[code] or at[63]
            if i then
                if code ~= 32 and c then
                    add(atlas.key, atlas.hash, x + g[i + 5] * scale, y - font.pad * scale, g[i + 3] * scale, g[i + 4] * scale, c,
                        g[i + 1] / atlas.width, g[i + 2] / atlas.height, (g[i + 1] + g[i + 3]) / atlas.width, (g[i + 2] + g[i + 4]) / atlas.height)
                end
                x = x + g[i + 6] * scale
            end
        end
        return x
    end
    local wide = 34
    local button = pad and settings.pad ~= "OFF" and settings.pad
    local icon = button and atlas.icons and atlas.icons[ICONS[button]]
    if icon then
        local w, h = icon[3] * 34 / 40, icon[4] * 34 / 40
        wide = w
        add(atlas.key, atlas.hash, 0, 17 - h / 2, w, h, WHITE, icon[1] / atlas.width, icon[2] / atlas.height, (icon[1] + icon[3]) / atlas.width, (icon[2] + icon[4]) / atlas.height)
    else
        local text = button or settings.key
        local size = #text == 1 and 24 or 19
        local long = letters(text, 0, 0, size, nil)
        if not long then
            return nil
        end
        wide = math.max(34, long + 16)
        local hash = vise.joaat(cap.name)
        if wide == 34 then
            add(cap.key, hash, -1, -1, 36, 36, WHITE, 0, 0, 1, 1)
        else -- both ends and what is between them
            add(cap.key, hash, -1, -1, 18, 36, WHITE, 0, 0, 0.5, 1)
            add(cap.key, hash, 17, -1, wide - 34, 36, WHITE, 0.49, 0, 0.51, 1)
            add(cap.key, hash, wide - 17, -1, 18, 36, WHITE, 0.5, 0, 1, 1)
        end
        letters(text, (wide - long) / 2, #text == 1 and 3 or 6, size, INK)
    end
    local text = string.format("%s (%d/%d)", S.cans, #cans, room())
    if not letters(text, wide + 14 + SHADOW_BY, 2 + SHADOW_BY, 28, SHADOW) then
        return nil
    end
    letters(text, wide + 14, 2, 28, WHITE)
    return pieces
end

local function direct_ready()
    if direct_off then
        return false
    end
    local n, most, width = #cans, room(), Draw.width()
    if not ready or clock > ready.till or ready.n ~= n or ready.most ~= most or ready.pad ~= pad or ready.key ~= settings.key
        or ready.button ~= settings.pad or ready.word ~= S.cans or ready.width ~= width then
        ready = { pieces = lay_out(), till = clock + 2, n = n, most = most, pad = pad, key = settings.key, button = settings.pad, word = S.cans, width = width }
    end
    return ready.pieces ~= nil
end

local function put(pieces, x, y)
    local call = vise.native.call
    local frame = call(FRAME_COUNT, "->i32")
    if frame == last_frame then -- twice in one picture would be drawn double
        return
    end
    last_frame = frame
    for i = 1, #pieces do
        local p = pieces[i]
        call(SPRITE, SPRITE_SIG, p[1], p[2], x + p[3], y + p[4], p[5], p[6], 0, p[7], p[8], p[9], p[10], p[11], p[12], p[13], p[14])
    end
end

-- True: the prompt needs no kit now.
local function direct_prompt()
    if not direct_ready() then
        return false
    end
    local x, y = prompt_place()
    if x then
        local ok, err = pcall(put, ready.pieces, (x - 17) / Draw.width(), (y + 27) / Draw.height())
        if not ok then
            direct_off = true
            log("drawing without the kit failed, the kit does it: " .. tostring(err))
            return false
        end
    end
    return true
end

UIKit.hud(function()
    local x, y = nil, nil
    if not direct_ready() then
        x, y = prompt_place()
    end
    if x then
        x, y = x - 17, y + 27 -- STORAGE's key is 30 high and its middle is at y
        words(string.format("%s (%d/%d)", S.cans, #cans, room()), x + draw_key(x, y) + 14, y + 2, 28)
    end
    if message and clock < message_till and not wheel_open() then
        words(message, (Draw.width() - Draw.measure(message, 28, "heavy")) / 2, Draw.height() - 120, 28)
    end
end)

UIKit.input.bind("alt", {})
UIKit.input.bind("up", { "UP", "W" })
UIKit.input.bind("down", { "DOWN", "S" })
UIKit.input.bind("tab_right", {})
local SHOWN = 6
local list = { at = 1 }

function list.update(self)
    local input = UIKit.input
    if not spot or fault or input.pressed("back") then
        return false
    end
    if input.pressed("up") then
        self.at = (self.at - 2) % (#cans + 1) + 1
    elseif input.pressed("down") then
        self.at = self.at % (#cans + 1) + 1
    elseif input.pressed("accept") then
        if cans[self.at] then
            wanted = { "take", self.at }
        end
        return false
    end
    return true
end

function list.draw(self)
    local x, y = screen_place()
    if not x then
        x, y = Draw.width() / 2, Draw.height() / 2
    end
    x = math.max(40, math.min(Draw.width() - 420, x - 110))
    y = math.max(60, math.min(Draw.height() - 80 - math.min(SHOWN, #cans + 1) * 46, y - 40))
    local first = math.max(1, math.min(self.at - 2, #cans + 2 - SHOWN))
    for i = first, math.min(#cans + 1, first + SHOWN - 1) do
        local ry, on = y + (i - first) * 46, i == self.at
        Draw.round_rect(x, ry, 360, 40, 4, on and WHITE or DARK)
        if cans[i] then
            Draw.rect(x + 14, ry + 16, 210, 8, GREY)
            Draw.rect(x + 14, ry + 16, math.max(1, 210 * cans[i] / CAN_L), 8, TEAL)
        end
        Draw.text(cans[i] and string.format("%.1f L", cans[i]) or S.close, cans[i] and x + 244 or x + 14, ry + 6, { size = 25, face = "heavy", color = on and INK or WHITE })
    end
end

-- ---- keys ----

local let_go = false
-- What the D-pad does in the game itself, off at the trunk: down shows the HUD, up the phone
local PAD_QUIET = { DPAD_DOWN = 0x0F39B3D4, DPAD_UP = 0x4CF871D0 }

-- Which key the prompt shows. Only what would change it is looked at, in every picture, so the shortest push counts. (The
-- game's own native for this, IS_USING_KEYBOARD_AND_MOUSE, always gives the same answer in this version.)
local STICKS, WALK = { "LX", "LY", "RX", "RY" }, { "W", "A", "S", "D" }
local function watch_device()
    if pad then
        for _, key in ipairs(WALK) do
            if vise.input.is_down(key) == true then
                pad = false
                return
            end
        end
        return
    end
    for _, axis in ipairs(STICKS) do
        if math.abs(vise.input.pad_axis(axis) or 0) > 0.3 then
            pad = true
            return
        end
    end
end

local function keys()
    if not spot or capture then
        return
    end
    watch_device()
    local by_key = vise.input.is_down(settings.key) == true
    local by_pad = settings.pad ~= "OFF" and vise.input.pad_is_down(settings.pad) == true
    if by_key or by_pad then
        pad = not by_key
    end
    local down = by_key or by_pad
    if pad and PAD_QUIET[settings.pad] and (let_go or running or prompt_place()) then
        N("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, PAD_QUIET[settings.pad], false)
    end
    if not down then
        let_go = false
    elseif not let_go and prompt_place() then
        let_go = true
        log("key pressed with the " .. (pad and "controller" or "keyboard"))
        local ped = player()
        if ped and can_in_hand(ped) then
            if #cans >= room() then
                say(S.no_room)
            else
                wanted = { "stow" }
            end
        elseif ped and has_can(ped) then
            say(S.in_hand)
        elseif #cans == 0 then
            say(S.empty)
        elseif #cans == 1 then
            wanted = { "take", 1 }
        else
            list.at = 1
            UIKit.focus(list)
        end
    end
end

-- ---- the menu ----

local bridge = MenuBridge.new()
local page = nil
local ROWS = { { "max", "max_desc" }, { "key", "key_desc" }, { "pad", "pad_desc" }, { "reset", "reset_desc" }, { "language", nil } }

local function row_label(id)
    if id == "max" then
        return string.format(T.max, room())
    elseif id == "key" then
        return string.format(T.key, settings.key)
    elseif id == "pad" then
        local button = settings.pad
        return string.format(T.pad, button == "OFF" and T.off or PAD_LABELS[button] or T[string.lower(button)])
    elseif id == "language" then
        -- starts with the English word, so that it is found again after a wrong pick
        return "Language: " .. (settings.language == "auto" and "Auto (" .. LANGUAGE_NAMES[game_language()] .. ")" or LANGUAGE_NAMES[settings.language])
    end
    return T[id]
end

local function row_text(row)
    return row[2] and T[row[2]] or "Select for the next language. Auto uses the game's language."
end

local function refresh_menu()
    page.description = T.desc
    local items = page._items_by_id -- menu_bridge has no function for changing a description
    for _, row in ipairs(ROWS) do
        page:set_label(row[1], row_label(row[1]))
        if items and items[row[1]] then
            items[row[1]].description = row_text(row)
        end
    end
    bridge:sync(true)
end

local function next_of(values, value)
    for i, v in ipairs(values) do
        if v == value then
            return values[i % #values + 1]
        end
    end
    return values[1]
end

local function pick(id)
    if id == "key" then
        capture = { till = clock + 10, ready = false }
        say(S.press)
        return
    elseif id == "max" then
        settings.max = next_of(MAX_ORDER, settings.max)
    elseif id == "pad" then
        settings.pad = next_of(PAD_ORDER, settings.pad)
    elseif id == "language" then
        settings.language = next_of(LANGUAGES, settings.language)
        apply_language()
    elseif id == "reset" then
        for name, value in pairs(DEFAULTS) do
            settings[name] = name == "language" and settings.language or value
        end
        bind_keys()
    end
    save_settings()
    refresh_menu()
end

local function build_menu()
    load_settings()
    log("language " .. apply_language())
    bind_keys()
    page = bridge:add_menu("pop_the_trunk", "Pop the Trunk", T.desc)
    for _, row in ipairs(ROWS) do
        page:add_action(row[1], row_label(row[1]), row_text(row), function()
            pick(row[1])
        end)
    end
    bridge:sync(true)
end

-- Takes the first key pressed after everything was let go once.
local function capture_key()
    local down = nil
    for _, key in ipairs(KEYS) do
        if vise.input.is_down(key) == true then
            down = key
            break
        end
    end
    if vise.input.is_down("ESCAPE") == true or clock > capture.till then
        capture, message = nil, nil
    elseif not capture.ready then
        capture.ready = down == nil and vise.input.is_down("ENTER") ~= true
    elseif down then
        capture, let_go = nil, true -- the key does nothing until it is let go
        if GAME_KEYS[down] then
            say(string.format(S.used, down))
            return
        end
        settings.key = down
        bind_keys()
        save_settings()
        refresh_menu()
        say(string.format(S.key, down))
    end
end

local look, since_kit = 0, 0
-- Asking for a click in the menu is the dearest call of all, so it is rare until somebody uses the menu.
local poll_timer, poll_fast = 0, 0
vise.on_tick(function(dt)
    dt = dt or 0
    clock = clock + dt
    if not vise.native.available() then
        return
    end
    if not page then
        build_menu()
    end
    poll_timer = poll_timer - dt
    if poll_timer <= 0 then
        if bridge:poll() then
            poll_fast = clock + 20
        end
        poll_timer = clock < poll_fast and 0.1 or 0.5
    end
    if capture then
        capture_key()
    end
    keys()
    local alone = spot and direct_prompt()
    -- nothing to show for the kit: a look now and then is enough
    since_kit = since_kit + dt
    if (spot and not alone) or UIKit.busy() or clock < message_till + 0.5 or since_kit >= 0.25 then
        UIKit.tick(since_kit)
        since_kit = 0
    end
end)

-- What takes time runs in a handler of its own, so that it can wait while the other one goes on.
vise.on_tick(function(dt)
    if fault or not vise.native.available() then
        return
    end
    if wanted then
        local what = wanted
        wanted, running = nil, true
        if what[1] == "stow" then
            stow()
        else
            take(what[2])
        end
        spot, running, look = nil, false, 0
        return
    end
    look = look - (dt or 0)
    if look <= 0 then
        spot = look_for_spot()
        look = spot and 0.2 or 0.4
    end
end)

load_cans()
log(string.format("1.0.0 loaded, %d cans in the storage", #cans))
