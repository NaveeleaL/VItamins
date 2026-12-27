-- Merge Da Bags 1.1.0 for VISE (Luau, GTA VI 1.0.2.1)
--
--   PAGE DOWN : puts the loot of your stash bags together.
--   Controller: D-pad right, only at the trunk of an own car or at a trailer.
--
-- Also in the VISE menu under Extensions. Only bags in the same place are merged: in the same trunk, or carried by the
-- same character. Trailers near the player count as trunks too (for Hitch Your Stash). A bag is filled until nothing more fits, the rest stays where it is. The game itself removes a bag
-- that gets empty, only in a trailer the mod has to do it. Loot whose size is not known is left alone.
--
-- Install: copy this file to the "scripts" folder of VISE. Needs scripts/lib/menu_bridge.luau (part of VISE).
--
-- Credits: the layout of the inventory and most item hashes come from Maxello1's Stash Bag addon and Kerosene's
-- inventory.cpp (github.com/ACDevkit/Kerosene, MIT). A prompt at the trunk was jnsdias' idea, in Smart Trunk
-- (github.com/jnsdias/smart-trunk).

local MenuBridge = require("menu_bridge")

local KEY = "PAGEDOWN"
-- The controller only counts at the trunk of an own car or at a trailer. Everywhere else its buttons belong to the game.
local PAD_ORDER = { "DPAD_RIGHT", "DPAD_LEFT", "DPAD_DOWN", "RB", "LS", "RS", "OFF" }
local PAD_LABELS = { RB = "RB / R1", LS = "LS / L3", RS = "RS / R3" }
-- What the D-pad does in the game (character wheel with slow motion, HUD), measured. Off while the prompt is there.
local WHEEL = { 0x972F8D1E, 0xAC4BD4F1, 0xE8342FF2, 0x580C4473 }
local PAD_QUIET = {
    DPAD_RIGHT = { 0x9E9C0EE4, 0x73846677, 0xEED15F18, 0x08BD758C, 0x28725E5D, 0x20190AB4, 0x6D1319BE, 0xC1989F95, 0x52BE9169,
        0x35FE20E3, 0x51B5B887, 0xF72F6DE8, 0x50BA1A77, 0x3E7CF9A4, 0xB985AA5E, 0x41E80497, 0x24E94299, 0xE3238029, 0xC870B7ED,
        0x23B3BDBA },
    DPAD_LEFT = { 0x827E9EE8, 0x80F28E95, 0x9EDC8D65, 0x877F1027, 0xE0D75B00, 0xC97792B7, 0x540B2C5C, 0x7851FB31, 0x1C69712E,
        0xF2B5002A, 0x3C99CA5C, 0xC7083798, 0x7D7CF35A, 0x9046260A, 0x73AE2036 },
    DPAD_DOWN = { 0x0F39B3D4 },
}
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

-- A trailer has an inventory of its own, apart from the player's. Only these models near the player are looked at.
local TRAILERS = { "quadtrailer", "trailersmall", "trailerbox", "trailerfood", "trailerlivestock" }
local NEAR = 12 -- metres
local SLOT_TRUNK = 0x23C538BE
local SLOT_HOLDER = 0x5E21B84F -- holds the two bags a character carries
local CARRY_SLOTS = { 0x2A0DE6F6, 0x42ED18B0 }
local BAG_ITEMS = { [0x0F8B3AA4] = true, [0x8C703474] = true } -- the stash bags seen so far, for bags with nothing in them
-- The four places the game itself knows in a trailer. Only bags there put the trailer on the map, so they are filled first.
local FIRST_PLACES = { [0x334BDC73] = true, [0x4161789E] = true, [0x487186BE] = true, [0x56FC23D3] = true }

-- How the game itself counts: every kind of loot carries one of these 19 size tags, and a bag holds 100000. The mod asks the
-- game for the tag each time, so it also gets the changed sizes when another mod makes the loot smaller.
local BAG_UNITS = 100000
local SIZE_TAGS = {
    { 0x58229D71, 100 }, { 0xC4836E43, 130 }, { 0xA26A31FF, 200 }, { 0x3ECCEAC2, 400 }, { 0x8D2B51EB, 1000 },
    { 0x3F31C960, 1900 }, { 0xA2497C27, 2000 }, { 0x341B1FCC, 3000 }, { 0x57ADE6F1, 5000 }, { 0x645834EA, 6250 },
    { 0xE8B60903, 8000 }, { 0x244693E3, 8500 }, { 0x3EB51C2C, 8333 }, { 0x907E0278, 10000 }, { 0x69C14280, 12500 },
    { 0x1CCC1B16, 15000 }, { 0x598C1565, 20000 }, { 0xC53769A2, 30000 }, { 0xC656D24C, 100000 },
}
local STACK_LIMIT = 99 -- of one kind per bag, when the game does not tell

-- Only used when the game does not answer. Read off the capacity bar of the unchanged game.
local MEASURED = {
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
        pad = "Controller",
        pad_off = "off",
        pad_right = "D-pad right",
        pad_left = "D-pad left",
        pad_down = "D-pad down",
        pad_desc = "Merges your bags when you stand at the trunk of your own car or at a trailer. Off also hides the prompt there. Select for the next button.",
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
        pad = "Controller",
        pad_off = "aus",
        pad_right = "Steuerkreuz rechts",
        pad_left = "Steuerkreuz links",
        pad_down = "Steuerkreuz unten",
        pad_desc = "Legt die Taschen zusammen, wenn du am Kofferraum deines eigenen Autos oder an einem Anhänger stehst. Aus blendet auch den Hinweis dort aus. Auswählen für den nächsten Knopf.",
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
        pad = "Manette",
        pad_off = "désactivé",
        pad_right = "Croix droite",
        pad_left = "Croix gauche",
        pad_down = "Croix bas",
        pad_desc = "Regroupe les sacs quand tu es au coffre de ta propre voiture ou derrière une remorque. Désactivé masque aussi l'indication. Sélectionner pour le bouton suivant.",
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
        pad = "Mando",
        pad_off = "desactivado",
        pad_right = "Cruceta derecha",
        pad_left = "Cruceta izquierda",
        pad_down = "Cruceta abajo",
        pad_desc = "Junta las bolsas cuando estás en el maletero de tu propio coche o en un remolque. Desactivado también oculta el aviso. Selecciona para el siguiente botón.",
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
        pad = "Controller",
        pad_off = "disattivato",
        pad_right = "Croce direzionale destra",
        pad_left = "Croce direzionale sinistra",
        pad_down = "Croce direzionale giù",
        pad_desc = "Unisce le borse quando sei al bagagliaio della tua auto o a un rimorchio. Disattivato nasconde anche il suggerimento. Seleziona per il pulsante successivo.",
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
        pad = "Controle",
        pad_off = "desativado",
        pad_right = "Direcional direito",
        pad_left = "Direcional esquerdo",
        pad_down = "Direcional para baixo",
        pad_desc = "Junta as bolsas quando você está no porta-malas do seu carro ou em um reboque. Desativado também oculta o aviso. Selecione para o próximo botão.",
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
        pad = "Pad",
        pad_off = "wyłączone",
        pad_right = "Krzyżak w prawo",
        pad_left = "Krzyżak w lewo",
        pad_down = "Krzyżak w dół",
        pad_desc = "Łączy torby, gdy stoisz przy bagażniku własnego auta lub przy przyczepie. Wyłączenie ukrywa też podpowiedź. Wybierz, aby zmienić przycisk.",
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
        pad = "Геймпад",
        pad_off = "выкл",
        pad_right = "Крестовина вправо",
        pad_left = "Крестовина влево",
        pad_down = "Крестовина вниз",
        pad_desc = "Объединяет сумки у багажника вашей машины или у прицепа. Выкл. также скрывает подсказку. Выберите, чтобы сменить кнопку.",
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
        pad = "Kontrolcü",
        pad_off = "kapalı",
        pad_right = "Yön tuşu sağ",
        pad_left = "Yön tuşu sol",
        pad_down = "Yön tuşu aşağı",
        pad_desc = "Kendi arabanın bagajında veya bir römorkta dururken çantaları birleştirir. Kapalıyken ipucu da gizlenir. Sonraki düğme için seç.",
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
        pad = "手柄",
        pad_off = "关闭",
        pad_right = "方向键右",
        pad_left = "方向键左",
        pad_down = "方向键下",
        pad_desc = "站在自己车辆的后备箱或拖车旁时合并袋子。 关闭后提示也会隐藏。选择以切换到下一个按键。",
        merge_desc = "将你的赃物集中到尽可能少的袋子里。适用于同一后备箱内或同一角色携带的袋子。",
        list = "将袋子内容写入日志",
        list_desc = "在 vise.log 中列出所有袋子及赃物。不做任何更改。",
    },
    ["zh-TW"] = {
        title = "Merge Da Bags",
        desc = "將多個贓物袋中的贓物合併。",
        merge = "合併袋子 (Page Down)",
        pad = "手把",
        pad_off = "關閉",
        pad_right = "方向鍵右",
        pad_left = "方向鍵左",
        pad_down = "方向鍵下",
        pad_desc = "站在自己車輛的後車廂或拖車旁時合併袋子。 關閉後提示也會隱藏。選擇以切換到下一個按鍵。",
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

local SIZE, LIMIT = {}, {} -- by item, see read_sizes()
local asks = true -- false: the game did not answer, MEASURED is used
local trailers_ok = true -- false: a call for the trailers failed, the mod goes on without them
local job = nil -- a search through the inventory that is running
local plan = nil -- moves still to be sent, then the check
local fault = false -- a native failed: the mod stays off until it is reloaded
local listing = {} -- lines of the bag list still to be written
local message = nil
local message_left = 0
local poll_timer = 0
local button = "DPAD_RIGHT"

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
    return { r = bag, stacks = stacks, inv = inv }
end

-- Like N, but a failure only ends the search for trailers: see near_trailers()
local function C(name, sig, ...)
    return vise.native.call(name, sig, ...)
end

local function model_text(value)
    if type(value) == "number" then
        value = string.format("0x%016X", value)
    end
    return string.upper(tostring(value))
end

local function trailer_inventory(h)
    if not vise.native.handle_valid(h) or C("ENTITY::DOES_ENTITY_EXIST", "h->b", h) ~= true then
        return nil
    end
    local inv = C("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_VEHICLE", "h->i32", h)
    return inv and inv ~= 0 and inv ~= -1 and inv or nil
end

-- Not GET_CLOSEST_VEHICLE: that one can crash inside the game.
local function search_trailers(ped, own)
    local names = {}
    for _, name in ipairs(TRAILERS) do
        names[model_text(vise.mm3_64(name))] = name
    end
    local x, y, z = C("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    local set = C("ITEMSETS::CREATE_ITEMSET", "b->i32", true)
    if not set or set == 0 or set == -1 then
        return {}
    end
    C("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,i32,i32->i32", x, y, z, NEAR, set, 2) -- 2 = vehicles
    local near = {}
    for i = 0, math.min(C("ITEMSETS::GET_ITEMSET_SIZE", "i32->i32", set) or 0, 64) - 1 do
        local item = C("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i, set)
        near[#near + 1] = item and C("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", "i32->h", item) or nil
    end
    C("ITEMSETS::DESTROY_ITEMSET", "i32->", set)
    local list, seen = {}, { [own] = true }
    for _, h in ipairs(near) do
        local inv = trailer_inventory(h)
        local name = inv and not seen[inv] and names[model_text(C("ENTITY::GET_ENTITY_MODEL", "h->u64", h))]
        if name then
            seen[inv] = true
            local tops, known = {}, {}
            for at = 0, 3 do
                local out = buffer.create(32)
                if C("INVENTORY::_INVENTORY_FIND_GUID_AT_SLOT", "i32,i32,buf->b", inv, at, out) == true
                    and not guid_empty(out, 0) and not known[guid_text(out, 0)] then
                    known[guid_text(out, 0)] = true
                    tops[#tops + 1] = out
                end
            end
            list[#list + 1] = { h = h, inv = inv, name = name, tops = tops }
        end
    end
    return list
end

local function near_trailers(ped, own)
    if not trailers_ok then
        return {}
    end
    local ok, list = pcall(search_trailers, ped, own)
    if not ok then
        trailers_ok = false
        log("going on without trailers: " .. string.sub(tostring(list), 1, 150))
        return {}
    end
    return list
end

-- False when the trailer is no longer there, or no longer the same one
local function still_there(trailer)
    local ok, inv = pcall(trailer_inventory, trailer.h)
    return ok and inv == trailer.inv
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
    -- The check looks into the same trailers as the search before, wherever they are now.
    local trailers = mode == "check" and plan.trailers or near_trailers(ped, inv)
    local stack = {}
    for _, trailer in ipairs(trailers) do
        trailer.gone = not still_there(trailer)
        local tops = 0
        for _, guid in ipairs(trailer.gone and {} or trailer.tops) do
            local top = read_record(trailer.inv, guid)
            if top then
                tops = tops + 1
                stack[#stack + 1] = { r = top, i = 0, depth = 0, inv = trailer.inv, trailer = trailer }
            end
        end
        trailer.gone = tops == 0
    end
    if fault then
        return
    end
    stack[#stack + 1] = { r = root, i = 0, depth = 0, inv = inv } -- the last one is read first
    job = { mode = mode, found = {}, seen = {}, trailers = trailers, stack = stack, read = 0 }
    if mode ~= "check" then
        busy(HUD.searching)
    end
end

-- Share of a bag that one unit takes right now, or nil when the game does not say
local tag_list = nil
local function ask_size(item)
    if not asks then
        return nil
    end
    if not tag_list then
        tag_list = buffer.create(#SIZE_TAGS * 4)
        for i, entry in ipairs(SIZE_TAGS) do
            buffer.writeu32(tag_list, (i - 1) * 4, entry[1])
        end
    end
    local out = buffer.create(16)
    local ok, hit = pcall(vise.native.call, "ITEMDATABASE::_ITEMDATABASE_DOES_ITEM_HAVE_ANY_TAG", "u32,buf,i32,buf,u32->b",
        item, tag_list, #SIZE_TAGS, out, 0)
    if not ok then
        asks = false
        log("the game does not tell the loot sizes: " .. string.sub(tostring(hit), 1, 120))
        return nil
    end
    local entry = hit == true and SIZE_TAGS[buffer.readu32(out, 0) + 1]
    return entry and entry[2] / BAG_UNITS or nil
end

local function ask_limit(item)
    local ok, count = pcall(vise.native.call, "ITEMDATABASE::_ITEMDATABASE_GET_ITEM_MAX_COUNT_IN_SLOT", "u32,u32,u32->i32",
        item, SLOT_LOOT, 0)
    return ok and type(count) == "number" and count > 0 and count or STACK_LIMIT
end

-- For everything that was found, asked again on every search: such mods can be switched while the game runs.
local function read_sizes(found)
    SIZE, LIMIT = {}, {}
    local kinds, told = 0, 0
    for _, bag in ipairs(found) do
        for _, loot in ipairs(bag.stacks) do
            if LIMIT[loot.item] == nil then
                local size = ask_size(loot.item)
                kinds, told = kinds + 1, told + (size and 1 or 0)
                SIZE[loot.item] = size or MEASURED[loot.item]
                LIMIT[loot.item] = ask_limit(loot.item)
            end
        end
    end
    log(string.format("loot sizes: %d of %d kinds from the game", told, kinds))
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
            local left, count = {}, {}
            for i, loot in ipairs(bag.stacks) do
                left[i] = loot.quantity
                count[loot.item] = (count[loot.item] or 0) + loot.quantity
                if not SIZE[loot.item] then
                    unknown = NAMES[loot.item] or hex(loot.item)
                end
            end
            bags[#bags + 1] = { bag = bag, left = left, count = count, fill = fill(bag), order = order }
        end
        table.sort(bags, function(x, y)
            local px, py = x.bag.trailer and FIRST_PLACES[x.bag.r.slot], y.bag.trailer and FIRST_PLACES[y.bag.r.slot]
            if px ~= py then
                return px == true
            end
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
                            local has = target.count[loot.item] or 0
                            local n = math.min(source.left[i], math.floor((1 - target.fill) / size + 0.000001),
                                LIMIT[loot.item] - has)
                            if n > 0 then
                                moves[#moves + 1] = { loot = loot, n = n, from = source.bag, to = target.bag }
                                source.left[i] = source.left[i] - n
                                target.fill = target.fill + n * size
                                target.count[loot.item] = has + n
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

-- Units of one kind in a bag as it is now, 0 when the bag is gone
local function units_in(inv, guid, item)
    local bag, sum = read_record(inv, guid), 0
    for _, loot in ipairs(bag and read_bag(inv, bag).stacks or {}) do
        sum = sum + (loot.item == item and loot.quantity or 0)
    end
    return sum
end

local function units_of(m)
    return units_in(m.from.inv, m.from.r.guid, m.loot.item) + units_in(m.to.inv, m.to.r.guid, m.loot.item)
end

local function send(m)
    local inv = m.from.inv
    if m.from.trailer and not still_there(m.from.trailer) then
        log("the trailer is gone, rest skipped")
        return false
    end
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
    m.units = m.from.trailer and units_of(m) or nil
    if fault then
        return false
    end
    -- (from inventory, to inventory, loot GUID, quantity, target bag GUID, slot, 16 bytes result)
    local out = buffer.create(32)
    local ok = N("INVENTORY::_INVENTORY_TRANSFER_ITEM", "i32,i32,buf,i64,buf,u32,buf->b",
        inv, inv, m.loot.guid, m.n, m.to.r.guid, SLOT_LOOT, out)
    log(string.format("MOVE %.0fx %s from %s to %s: %s", m.n, label(m.loot.item), m.from.r.id, m.to.r.id, tostring(ok)))
    return ok == true
end

-- In a trailer the game keeps a bag that got empty, and it refuses all three calls for removing one. In the player's own
-- inventory it removes a bag by itself at the moment the last piece leaves it. So an empty bag goes to the player for a
-- moment, one piece of loot goes into it and back out again.

local function transfer(from_inv, guid, to_inv, target, slot)
    local where = buffer.create(32) -- target record and slot
    buffer.copy(where, 0, target, 0, 16)
    buffer.writeu32(where, 16, slot)
    return C("INVENTORY::_INVENTORY_TRANSFER_ITEM", "i32,i32,buf,i64,buf,u32,buf->b", from_inv, to_inv, guid, 1, where, slot,
        buffer.create(32)) == true
end

-- The two places on the player: { inv, guid, bags = { slot = record } }, or nil
local function carried()
    local ped = C("PLAYER::PLAYER_PED_ID", "->h")
    local inv = vise.native.handle_valid(ped) and C("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED", "h->i32", ped)
    if not inv or inv == 0 or inv == -1 then
        return nil
    end
    for at = 0, 3 do
        local top, out = buffer.create(32), buffer.create(256)
        if C("INVENTORY::_INVENTORY_FIND_GUID_AT_SLOT", "i32,i32,buf->b", inv, at, top) == true and not guid_empty(top, 0)
            and (C("INVENTORY::INVENTORY_GET_CHILDREN_IN_SLOT_COUNT", "i32,buf,u32->i32", inv, top, SLOT_HOLDER) or 0) > 0
            and C("INVENTORY::_INVENTORY_GET_CHILDREN_IN_SLOT_ITEM", "i32,buf,u32,i32,buf->b", inv, top, SLOT_HOLDER, 0, out) == true then
            local holder = read_record(inv, guid_copy(out, 0))
            local me = holder and { inv = inv, guid = holder.guid, bags = {} }
            for i = 0, (me and holder.kids or 0) - 1 do
                local kid = read_child(inv, holder.guid, i)
                if kid then
                    me.bags[kid.slot] = kid
                end
            end
            return me
        end
    end
    return nil
end

-- What is in a trailer now: its empty bags, the taken places, the units of loot, and the bag that can lend a piece: one that
-- does not get empty by it and is not too full to take the piece back.
local function look_into(trailer)
    local look = { empty = {}, used = {}, units = 0 }
    local trunk = trailer.trunk and still_there(trailer) and read_record(trailer.inv, trailer.trunk)
    for i = 0, (trunk and trunk.kids or 0) - 1 do
        local kid = read_child(trailer.inv, trailer.trunk, i)
        if kid then
            look.used[kid.slot] = true
            local bag, units, piece = read_bag(trailer.inv, kid), 0, nil
            for _, loot in ipairs(bag.stacks) do
                units = units + loot.quantity
                piece = (not piece or loot.quantity > piece.quantity) and loot or piece
            end
            local f = fill(bag)
            if piece and units >= 2 and f and f <= 1.000001 and (not look.lender or f < look.lender.fill) then
                look.lender = { bag = kid, piece = piece, fill = f }
            end
            look.units = look.units + units
            if kid.kids == 0 and BAG_ITEMS[kid.item] then
                look.empty[#look.empty + 1] = kid
            end
        end
    end
    return look
end

-- The next empty bag that can be removed now, or nil
local function next_empty(trailers)
    for _, trailer in ipairs(trailers) do
        local look = look_into(trailer)
        if look.empty[1] and look.lender then
            local me = carried()
            for _, slot in ipairs(CARRY_SLOTS) do
                if me and not me.bags[slot] then
                    return { trailer = trailer, look = look, bag = look.empty[1], slot = slot, step = "take", time = 0 }
                end
            end
            log("empty bags stay in the trailer: " .. (me and "no free place on the player" or "the player's bags could not be read"))
            return nil
        end
    end
    return nil
end

-- One step, called again every WAIT_AFTER_MOVE. Goes on as soon as the game shows the last step done. Returns "wait", "done"
-- or "failed".
local function tidy_step(e)
    local trailer, lender = e.trailer, e.look.lender
    if e.step == "take" then
        e.step = "lend"
        return transfer(trailer.inv, e.bag.guid, carried().inv, carried().guid, e.slot) and "wait" or "failed"
    end
    local me = carried()
    local mine = me and me.bags[e.slot]
    local stacks = mine and read_bag(me.inv, mine).stacks or {}
    e.time = e.time + 1
    if not me or not still_there(trailer) or mine and mine.item ~= e.bag.item then
        return "failed"
    elseif e.step == "lend" and mine and mine.kids == 0 then
        e.step, e.time = "return", 0
        return transfer(trailer.inv, lender.piece.guid, me.inv, mine.guid, SLOT_LOOT) and "wait" or "back"
    elseif e.step == "return" and #stacks == 1 and stacks[1].item == lender.piece.item and stacks[1].quantity == 1 then
        e.step, e.time = "gone", 0
        return transfer(me.inv, stacks[1].guid, trailer.inv, lender.bag.guid, SLOT_LOOT) and "wait" or "back"
    elseif e.step == "gone" and not mine then
        local units = look_into(trailer).units
        if units == e.look.units then
            return "done"
        end
    end
    return e.time < 10 and "wait" or mine and "back" or "failed"
end

-- The bag goes back into the trailer, with the piece if that is still in it.
local function put_back(e)
    local me, look = carried(), look_into(e.trailer)
    local mine = me and me.bags[e.slot]
    if not mine or mine.item ~= e.bag.item or #read_bag(me.inv, mine).stacks > 1 then
        return
    end
    local slot = e.bag.slot
    for first in pairs(FIRST_PLACES) do
        slot = not look.used[first] and first or slot
    end
    log("the bag goes back into the trailer: " .. tostring(transfer(me.inv, mine.guid, e.trailer.inv, e.trailer.trunk, slot)))
end

-- True when nothing is left to do
local function tidy()
    if plan.tidied or not trailers_ok then
        return true
    end
    local ok, how = pcall(function()
        local e = plan.empty or next_empty(plan.trailers)
        plan.empty = e
        if not e then
            return "end"
        end
        local result = tidy_step(e)
        if result == "done" then
            plan.empty = nil
            plan.cleared = plan.cleared + 1
        elseif result ~= "wait" then
            log("an empty bag could not be removed, step " .. e.step)
            if result == "back" then
                put_back(e)
            end
            return "end"
        end
        return result
    end)
    if not ok then
        trailers_ok = false
        log("going on without trailers: " .. string.sub(tostring(how), 1, 150))
    end
    plan.tidied = not ok or how == "end"
    if plan.tidied and plan.cleared > 0 then
        log(string.format("empty bags removed from trailers: %d", plan.cleared))
    end
    return false
end

local function check(found)
    local p = plan
    plan = nil
    -- A trailer that is gone took its bags along: they are not missing, but nobody can count them either.
    local before, unseen = {}, false
    for _, bag in ipairs(p.found) do
        if not (bag.trailer and bag.trailer.gone) then
            before[#before + 1] = bag
        end
    end
    for i = 1, p.i - 1 do
        local trailer = p.moves[i].from.trailer
        unseen = unseen or trailer ~= nil and trailer.gone
    end
    local was, now = p.totals, totals(found)
    if #before < #p.found then
        was = {}
        for item in pairs(p.totals) do
            was[item] = 0
        end
        for item, n in pairs(totals(before)) do
            was[item] = n
        end
    end
    local same = true
    for item, n in pairs(was) do
        if (now[item] or 0) ~= n then
            same = false
            log(string.format("%s: %.0f before, %.0f now", label(item), n, now[item] or 0))
        end
    end
    for item in pairs(now) do
        same = same and was[item] ~= nil
    end
    if not same then
        say(HUD.changed)
    elseif unseen then
        log("the trailer is gone, its bags could not be counted again")
        say(HUD.failed)
    elseif p.stopped then
        say(HUD.stopped)
    else
        -- In a trailer a bag is free only when it is really gone.
        local freed = p.cleared
        for _, bag in ipairs(before) do
            freed = freed + (bag.trailer and 0 or 1)
        end
        for _, bag in ipairs(found) do
            freed = freed - (bag.trailer and 0 or 1)
        end
        freed = math.max(freed, 0) -- a bag that could not go back counts as carried now
        say(p.text or freed == 0 and p.none or string.format(HUD.merged, freed))
    end
end

-- For questions about a bag: its contents and the sizes the mod counts with
local function list_bags(found)
    local function add(text)
        listing[#listing + 1] = text
    end
    for _, group in ipairs(groups(found)) do
        local trailer = group[1].trailer
        add("bags in one place: " .. tostring(#group) .. (trailer and " (" .. trailer.name .. ")" or ""))
        for _, bag in ipairs(group) do
            local f = fill(bag)
            add("  bag " .. bag.r.id .. ", " .. (f and string.format("about %.1f %% full", f * 100) or "holds loot of unknown size"))
            for _, loot in ipairs(bag.stacks) do
                local size = SIZE[loot.item]
                add(string.format("    %.0fx %s", loot.quantity, label(loot.item))
                    .. (size and string.format(" (%.2f %% each, up to %.0f)", size * 100, LIMIT[loot.item]) or ""))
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
        read_sizes(done.found)
        list_bags(done.found)
    else
        read_sizes(done.found)
        local moves, text = plan_merge(done.found)
        local none = nil
        if not moves then
            local ok, empty = pcall(next_empty, trailers_ok and done.trailers or {})
            if fault then
                return
            elseif not ok or not empty then
                say(text)
                return
            end
            moves, none, text = {}, text, nil -- nothing to merge, but empty bags to remove
        end
        plan = { moves = moves, text = text, none = none, cleared = 0, found = done.found, trailers = done.trailers, totals = totals(done.found), i = 1, wait = 0 }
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
        if top.trailer and top.r.slot == SLOT_TRUNK then
            top.trailer.trunk = top.r.guid
        end
        if top.i >= top.r.kids then
            table.remove(job.stack)
        else
            local child = read_child(top.inv, top.r.guid, top.i)
            if fault then
                return
            end
            top.i = top.i + 1
            job.read = job.read + 1
            if child and child.slot == SLOT_LOOT and top.bag then
                local bag = read_bag(top.inv, top.r)
                if fault then
                    return
                end
                bag.trailer = top.trailer
                if not job.seen[bag.r.id] then -- a trailer of the player's own could turn up twice
                    job.seen[bag.r.id] = true
                    job.found[#job.found + 1] = bag
                end
                table.remove(job.stack)
            elseif child and child.kids > 0 then
                if top.depth < MAX_DEPTH and child.item ~= ITEM_WARDROBE then
                    job.stack[#job.stack + 1] = { r = child, i = 0, depth = top.depth + 1, inv = top.inv, trailer = top.trailer,
                        cars = top.cars or child.item == ITEM_CARS,
                        bag = top.cars or top.r.item == ITEM_CARRIED or (top.trailer ~= nil and top.r.slot == SLOT_TRUNK) }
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
    -- In a trailer each move is counted before the next one: should the game ever lose something there, it stays at one.
    local last = plan.moves[plan.i - 1]
    if last and last.units and not plan.stopped then
        local units = still_there(last.from.trailer) and units_of(last)
        if fault then
            return
        end
        if units ~= last.units then
            log(string.format("%s: %.0f before the move, %s now, rest skipped", label(last.loot.item), last.units, tostring(units)))
            plan.stopped = true
        end
        last.units = nil
    end
    local m = plan.moves[plan.i]
    if m and not plan.stopped then
        local ok = send(m)
        if fault then
            return
        end
        plan.stopped = not ok
        plan.i = plan.i + 1
        plan.wait = (plan.stopped or plan.i > #plan.moves) and WAIT_BEFORE_CHECK or WAIT_AFTER_MOVE
        return
    end
    if not plan.stopped and not tidy() then
        if not fault then
            plan.wait = plan.tidied and WAIT_BEFORE_CHECK or WAIT_AFTER_MOVE
        end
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

local PLAIN = { ["Ç"] = "C", ["ç"] = "c", ["é"] = "e", ["è"] = "e", ["à"] = "a", ["ü"] = "ue", ["ö"] = "oe", ["Ã"] = "A", ["Í"] = "I", ["Ó"] = "O", ["Õ"] = "O", ["Ö"] = "Oe", ["Ü"] = "Ue", ["á"] = "a", ["ã"] = "a", ["ê"] = "e", ["í"] = "i", ["ó"] = "o", ["õ"] = "o", ["ù"] = "u", ["ú"] = "u", ["Ą"] = "A", ["ą"] = "a", ["ć"] = "c", ["ę"] = "e", ["ğ"] = "g", ["İ"] = "I", ["ı"] = "i", ["ł"] = "l", ["ń"] = "n", ["ś"] = "s", ["ş"] = "s", ["ź"] = "z", ["ż"] = "z" }
-- ---------------------------------------------------------------------------------------------------------------------
-- The prompt at the trunk, for the controller. How the trunk is found and the prompt is drawn comes from Pop the Trunk, the
-- place at a trailer from Hitch Your Stash. A failure in here turns only the prompt off.
-- ---------------------------------------------------------------------------------------------------------------------
local at_trunk
do
    local BOOT, LOCK = 5, vise.joaat("boot_lock")
    local SPRITE, SPRITE_SIG = "0x9F47B86CD5A28148", "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"
    local FRAME_COUNT = "0x030EFF3E882056A7"
    local ICONS = { DPAD_RIGHT = "btn_dpad_right", DPAD_LEFT = "btn_dpad_left", DPAD_DOWN = "btn_dpad_down", RB = "btn_rb", LS = "btn_ls", RS = "btn_rs" }
    local KEY_PICTURE = "merge_da_bags/key.png"
    local WHITE, INK, SHADOW = { 249, 249, 249, 1 }, { 12, 12, 14, 1 }, { 0, 0, 0, 0.75 }
    local found, UIKit = pcall(require, "ui_kit")
    local Draw = found and UIKit.draw
    local off = not found
    local clock, look, kit_wait = 0, 0, 0
    local spot = nil -- { h, side, x, y, z, faces, down }
    local sizes, trailers = {}, nil
    local pad, was_down = false, false
    local ready, last_frame = nil, -1
    local LINE = 44 -- height of a line
    -- Other mods that draw at the same place. Only while they run does the prompt go below their lines.
    local AT_TRUNK, AT_TRAILER = { "pop_the_trunk" }, "hitch_your_stash"
    local others, others_till = {}, 0
    if off then
        log("no prompt at the trunk, ui_kit is missing: " .. string.sub(tostring(UIKit), 1, 120))
    end

    local function P(name, sig, ...)
        if off then
            return nil
        end
        local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
        if not ok then
            off, spot = true, nil
            log("prompt at the trunk is off, " .. name .. " failed: " .. string.sub(tostring(a), 1, 150))
            return nil
        end
        return a, b, c
    end

    local function there(h)
        return h ~= nil and vise.native.handle_valid(h) and P("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
    end

    local function model_text(value)
        return string.upper(type(value) == "number" and string.format("0x%016X", value) or tostring(value))
    end

    local function vehicles(x, y, z)
        local list = {}
        local set = P("ITEMSETS::CREATE_ITEMSET", "b->i32", true)
        if not set or set == 0 or set == -1 then
            return list
        end
        P("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,i32,i32->i32", x, y, z, NEAR, set, 2) -- 2 = vehicles
        for i = 0, math.min(P("ITEMSETS::GET_ITEMSET_SIZE", "i32->i32", set) or 0, 64) - 1 do
            local item = P("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i, set)
            local h = item and P("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", "i32->h", item)
            if h then
                list[#list + 1] = h
            end
        end
        P("ITEMSETS::DESTROY_ITEMSET", "i32->", set)
        return list
    end

    -- Where a model's back is, and where the prompt goes: at a car under the game's STORAGE, at a trailer under the lines of
    -- Hitch Your Stash.
    local function size_of(h, model, trailer)
        local key = model_text(model)
        if sizes[key] then
            return sizes[key]
        end
        local lo, hi = buffer.create(16), buffer.create(16)
        P("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", model, lo, hi)
        if off then
            return nil
        end
        local back, high = math.max(1, math.min(8, -buffer.readf32(lo, 4))), buffer.readf32(hi, 8)
        local s = { back = back }
        if trailer then
            s.x, s.y, s.z = 0, -back, math.max(0.3, math.min(1.2, high * 0.6))
            s.side, s.down, s.flap = -110, 0, trailer == "quadtrailer"
        else
            s.x, s.y, s.z, s.side, s.down = 0.4, -back + 0.45, 0.17, -17, 27
            local bone = P("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", h, LOCK)
            if bone and bone >= 0 then
                local x, y, z = P("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", h, bone)
                if x and (x ~= 0 or y ~= 0) then
                    x, y, z = P("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", h, x, y, z)
                    if x and math.abs(x) < 1.5 and math.abs(y) < 8 and math.abs(z) < 3 then
                        s.x, s.y, s.z = x + 0.4, y + 0.3, z + 0.03
                    end
                end
            end
        end
        sizes[key] = s
        return s
    end

    -- The scripts that run now, by name
    local function look_for_others()
        if clock < others_till then
            return
        end
        others, others_till = {}, clock + 3
        local ok, stats = pcall(function()
            return vise.perf.stats()
        end)
        for _, script in ipairs(ok and type(stats) == "table" and stats.scripts or {}) do
            for _, name in ipairs({ AT_TRAILER, table.unpack(AT_TRUNK) }) do
                if string.find(string.lower(tostring(script.name)), name, 1, true) then
                    others[name] = true
                end
            end
        end
    end

    local function look_for_spot()
        local ped = P("PLAYER::PLAYER_PED_ID", "->h")
        if not there(ped) or P("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, true, false, false) == true then
            return nil
        end
        if not trailers then
            trailers = {}
            for _, name in ipairs(TRAILERS) do
                trailers[model_text(vise.mm3_64(name))] = name
            end
        end
        local px, py, pz = P("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
        if not px then
            return nil
        end
        look_for_others()
        local best = nil
        for _, h in ipairs(vehicles(px, py, pz)) do
            local model = there(h) and P("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
            local trailer = model and trailers[model_text(model)]
            -- without Hitch Your Stash there are no bags in a trailer
            if trailer and not others[AT_TRAILER] then
                model = nil
            end
            if model and (trailer or (P("VEHICLE::GET_VEHICLE_DOOR_ANGLE_RATIO", "h,i32->f32", h, BOOT) or 0) > 0.1) then
                local size = size_of(h, model, trailer)
                local x, y, z = P("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", h, 0, size and -size.back or 0, 0)
                local far = x and math.sqrt((x - px) ^ 2 + (y - py) ^ 2)
                if far and far < 2 and math.abs(pz - z) < 2.5 and (not best or far < best.far) then
                    best = { h = h, far = far, size = size, trailer = trailer }
                end
            end
        end
        -- the game keeps the player's own cars as mission entities, cars from the street not
        if off or not best or (not best.trailer and P("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", best.h) ~= true) then
            return nil
        end
        local mx, my = P("ENTITY::GET_ENTITY_COORDS", "h,b->v3", best.h, true)
        local fx, fy = P("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", ped)
        if off or not mx or not fx then
            return nil
        end
        mx, my = mx - px, my - py
        if fx * mx + fy * my <= 0.5 * math.sqrt(mx * mx + my * my) * math.sqrt(fx * fx + fy * fy)
            or (P("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped) or 0) > 0 or P("PED::IS_PED_IN_MELEE_COMBAT", "h->b", ped) == true then
            return nil
        end
        local s = best.size
        best.x, best.y, best.z = P("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", best.h, s.x, s.y, s.z)
        return best.x and best or nil
    end

    local function lines_above()
        if spot.trailer then
            return spot.size.flap and 2 or 1
        end
        local n = 0
        for _, name in ipairs(AT_TRUNK) do
            n = n + (others[name] and 1 or 0)
        end
        return n
    end

    local function plain(text)
        return string.upper((string.gsub(text, "[\194-\244][\128-\191]*", PLAIN)))
    end

    -- The prompt in pieces (the game's own letters and buttons, and the key's picture). They are laid out once and then only
    -- put in their place, which costs next to nothing.
    local function lay_out()
        local gameui = vise.gameui
        if type(gameui) ~= "table" or type(gameui.game_atlas) ~= "function" then
            return nil
        end
        local ok, atlas = pcall(gameui.game_atlas)
        if not ok or type(atlas) ~= "table" or type(atlas.fonts) ~= "table" then
            return nil
        end
        local W, H = Draw.width(), Draw.height()
        local pieces = {}
        local function add(key, hash, x, y, w, h, c, u1, v1, u2, v2)
            pieces[#pieces + 1] = { key, hash, (x + w / 2) / W, (y + h / 2) / H, w / W, h / H, c[1], c[2], c[3], math.floor(c[4] * 255 + 0.5), u1, v1, u2, v2 }
        end
        local function letters(text, x, y, size, c)
            local px, font = size * (Draw.state.screen_h or H) / H, nil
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
        local words, key = string.match(HUD.merge, "^(.-)%s*%((.-)%)")
        if string.find(plain(HUD.merge), "[\128-\255]") then -- the font has no Cyrillic
            words, key = string.match(TEXTS["en"].merge, "^(.-)%s*%((.-)%)")
        end
        local icon, wide = pad and atlas.icons and atlas.icons[ICONS[button]], 34
        if icon then
            local w, h = icon[3] * 34 / 40, icon[4] * 34 / 40
            wide = w
            add(atlas.key, atlas.hash, 0, 17 - h / 2, w, h, WHITE, icon[1] / atlas.width, icon[2] / atlas.height, (icon[1] + icon[3]) / atlas.width, (icon[2] + icon[4]) / atlas.height)
        else
            local text = pad and button or plain(key or KEY)
            local long = letters(text, 0, 0, 19, nil)
            if not long then
                return nil
            end
            wide = math.max(36, long + 16)
            local cap = Draw.picture(KEY_PICTURE)
            if cap then -- both ends and what is between them
                local hash = vise.joaat(cap.name)
                add(cap.key, hash, -1, -1, 18, 36, WHITE, 0, 0, 0.5, 1)
                add(cap.key, hash, 17, -1, wide - 34, 36, WHITE, 0.49, 0, 0.51, 1)
                add(cap.key, hash, wide - 17, -1, 18, 36, WHITE, 0.5, 0, 1, 1)
            end
            letters(text, (wide - long) / 2, 6, 19, cap and INK or WHITE)
        end
        words = plain(words or HUD.merge)
        if not letters(words, wide + 16, 4, 28, SHADOW) then
            return nil
        end
        letters(words, wide + 14, 2, 28, WHITE)
        return pieces
    end

    -- Which device was used last. Only what would change it is looked at.
    local function watch_device()
        if pad then
            for _, key in ipairs({ "W", "A", "S", "D" }) do
                if vise.input.is_down(key) == true then
                    pad = false
                    return
                end
            end
            return
        end
        for _, axis in ipairs({ "LX", "LY", "RX", "RY" }) do
            if math.abs(vise.input.pad_axis(axis) or 0) > 0.3 then
                pad = true
                return
            end
        end
    end

    local function put()
        local project = UIKit.hooks.world_to_screen
        if not project then
            return
        end
        local x, y = project(spot.x, spot.y, spot.z)
        if not x or x < 0.1 or x > 0.9 or y < 0.05 or y > 0.95 then
            return
        end
        if not ready or clock > ready.till or ready.pad ~= pad or ready.button ~= button or ready.words ~= HUD.merge then
            ready = { pieces = lay_out(), till = clock + 2, pad = pad, button = button, words = HUD.merge }
        end
        local frame = vise.native.call(FRAME_COUNT, "->i32")
        if not ready.pieces or frame == last_frame then -- twice in one picture would be drawn double
            return
        end
        last_frame = frame
        x, y = x + spot.size.side / Draw.width(), y + (spot.size.down + lines_above() * LINE) / Draw.height()
        for _, p in ipairs(ready.pieces) do
            vise.native.call(SPRITE, SPRITE_SIG, p[1], p[2], x + p[3], y + p[4], p[5], p[6], 0, p[7], p[8], p[9], p[10], p[11], p[12], p[13], p[14])
        end
    end

    local function run(dt)
        clock = clock + dt
        look = look - dt
        if look <= 0 then
            spot = look_for_spot()
            look = spot and 0.2 or 0.4
        end
        if not spot then
            was_down = true -- a button that is down on the way here does nothing
            return false
        end
        kit_wait = kit_wait - dt
        if kit_wait <= 0 then -- keeps the size of the screen up to date
            kit_wait = 0.25
            UIKit.tick(0.25)
        end
        watch_device()
        local down = vise.input.pad_is_down(button) == true
        local pressed = down and not was_down
        was_down = down
        pad = pad or down
        if vise.input.is_down("TAB") == true or vise.input.pad_is_down("LB") == true then -- the loadout is open
            return false
        end
        if pad and PAD_QUIET[button] then
            for _, list in ipairs({ PAD_QUIET[button], button ~= "DPAD_DOWN" and WHEEL or {} }) do
                for _, action in ipairs(list) do
                    P("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, action, false)
                end
            end
        end
        if job or plan or fault then
            return false
        end
        put()
        return pressed
    end

    -- True once when the button is pressed at a trunk
    function at_trunk(dt)
        if off or button == "OFF" then
            return false
        end
        local ok, pressed = pcall(run, dt)
        if not ok then
            off = true
            log("prompt at the trunk is off: " .. string.sub(tostring(pressed), 1, 200))
            return false
        end
        return pressed and not off
    end
end

local function pad_name(words)
    if button == "OFF" then
        return words.pad_off
    end
    return PAD_LABELS[button] or words[button == "DPAD_RIGHT" and "pad_right" or button == "DPAD_LEFT" and "pad_left" or "pad_down"]
end

local function pad_label()
    return T.pad .. ": " .. pad_name(T)
end

local function next_button()
    button = PAD_ORDER[(table.find(PAD_ORDER, button) or #PAD_ORDER) % #PAD_ORDER + 1]
    pcall(vise.storage.set, "pad", button)
    page:set_label("pad", pad_label())
    bridge:sync(true)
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
    page:set_label("pad", pad_label())
    page:set_label("language", row)
    -- menu_bridge has no function for changing a description
    local items = page._items_by_id
    if items and items["merge"] and items["list"] and items["pad"] then
        items["pad"].description = T.pad_desc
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
    ok, saved = pcall(vise.storage.get, "pad")
    if ok and table.find(PAD_ORDER, saved) then
        button = saved
    end
    local row = apply_language()
    page = bridge:add_menu("merge_da_bags", T.title, T.desc)
    page:add_action("merge", T.merge, T.merge_desc, function()
        begin("merge")
    end)
    page:add_action("list", T.list, T.list_desc, function()
        begin("list")
    end)
    page:add_action("pad", pad_label(), T.pad_desc, next_button)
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
    local by_pad = at_trunk(dt)
    if key_pressed() or by_pad then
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

log("1.1.0 loaded")
