-- Merge Da Bags 1.1.0 for ViceHook (Lua mod, GTA VI 1.0.2.1)
--
--   PAGE DOWN : puts the loot of your stash bags together.
--   Controller: D-pad right, only at the trunk of an own car.
--
-- Also in ViceMenu under Lua mods. Only bags in the same place are merged: in the same trunk, or carried by the
-- same character. A bag is filled until nothing more fits, the rest stays where it is. The game itself removes a bag
-- that gets empty. Loot whose size is not known is left alone.
--
-- Install: unzip into the mods folder, so that this is scripts\merge-da-bags\main.lua. Needs ViceHook 0.16.0.
--
-- Credits: the layout of the inventory and most item hashes come from Maxello1's Stash Bag addon and Kerosene's
-- inventory.cpp (github.com/ACDevkit/Kerosene, MIT). A prompt at the trunk was jnsdias' idea, in Smart Trunk
-- (github.com/jnsdias/smart-trunk, MIT). The check whether the player stands behind the car is from there too.

local KEY = "PAGEDOWN"
-- The controller only counts at the trunk of an own car. Everywhere else its buttons belong to the game.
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
local PAD_NAMES = { DPAD_RIGHT = "right", DPAD_LEFT = "left", DPAD_DOWN = "down", RB = "rb", LS = "ls", RS = "rs" } -- in vh.pad()
local LINES_PER_TICK = 8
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
-- INVENTORY::_INVENTORY_TRANSFER_ITEM. ViceHook has no name for it, so it is called by its id.
local TRANSFER_ITEM = 0x7145869C1D7EF209
local ITEM_HAS_ANY_TAG = 0x3B4847F6025E2FB2 -- ITEMDATABASE::_ITEMDATABASE_DOES_ITEM_HAVE_ANY_TAG
local ITEM_MAX_COUNT = 0x1D895AB517F1AF41 -- ITEMDATABASE::_ITEMDATABASE_GET_ITEM_MAX_COUNT_IN_SLOT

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
        pad_desc = "Merges your bags when you stand at the trunk of your own car. Off also hides the prompt there. Select for the next button.",
        merge_desc = "Moves your loot into as few bags as possible. Works for bags in the same trunk or carried by the same character.",
        list = "Write bag contents to the log",
        list_desc = "Lists all stash bags with their loot in ViceHook.log. Changes nothing.",
        searching = "Looking for bags...",
        moving = "Moving loot...",
        merged = "Bags merged - bags freed: %d",
        partial = "Bags merged, left alone (size unknown): %s",
        unknown = "Nothing merged, size unknown: %s",
        nothing = "Nothing to merge",
        no_pair = "No two bags in the same place",
        listed = "Bags written to ViceHook.log: %d",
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
        pad_desc = "Legt die Taschen zusammen, wenn du am Kofferraum deines eigenen Autos stehst. Aus blendet auch den Hinweis dort aus. Auswählen für den nächsten Knopf.",
        merge_desc = "Packt deine Beute in möglichst wenige Taschen. Gilt für Taschen im selben Kofferraum oder bei derselben Figur.",
        list = "Tascheninhalt ins Log schreiben",
        list_desc = "Listet alle Beutetaschen mit Inhalt in ViceHook.log auf. Ändert nichts.",
        searching = "Suche Taschen...",
        moving = "Verschiebe Beute...",
        merged = "Taschen zusammengelegt - frei geworden: %d",
        partial = "Zusammengelegt, liegen geblieben (Größe unbekannt): %s",
        unknown = "Nichts zusammengelegt, Größe unbekannt: %s",
        nothing = "Nichts zum Zusammenlegen",
        no_pair = "Keine zwei Taschen am selben Ort",
        listed = "Taschen in ViceHook.log geschrieben: %d",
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
        pad_desc = "Regroupe les sacs quand tu es au coffre de ta propre voiture. Désactivé masque aussi l'indication. Sélectionner pour le bouton suivant.",
        merge_desc = "Range votre butin dans le moins de sacs possible. Pour les sacs dans le même coffre ou portés par le même personnage.",
        list = "Écrire le contenu des sacs dans le journal",
        list_desc = "Liste tous les sacs et leur butin dans ViceHook.log. Ne modifie rien.",
        searching = "Recherche des sacs...",
        moving = "Déplacement du butin...",
        merged = "Sacs regroupés - sacs libérés : %d",
        partial = "Sacs regroupés, laissé sur place (taille inconnue) : %s",
        unknown = "Rien regroupé, taille inconnue : %s",
        nothing = "Rien à regrouper",
        no_pair = "Pas deux sacs au même endroit",
        listed = "Sacs écrits dans ViceHook.log : %d",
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
        pad_desc = "Junta las bolsas cuando estás en el maletero de tu propio coche. Desactivado también oculta el aviso. Selecciona para el siguiente botón.",
        merge_desc = "Pasa tu botín al menor número de bolsas posible. Para bolsas en el mismo maletero o que lleva el mismo personaje.",
        list = "Escribir el contenido en el registro",
        list_desc = "Muestra todas las bolsas y su botín en ViceHook.log. No cambia nada.",
        searching = "Buscando bolsas...",
        moving = "Moviendo el botín...",
        merged = "Bolsas juntadas - bolsas liberadas: %d",
        partial = "Bolsas juntadas, sin mover (tamaño desconocido): %s",
        unknown = "Nada juntado, tamaño desconocido: %s",
        nothing = "Nada que juntar",
        no_pair = "No hay dos bolsas en el mismo sitio",
        listed = "Bolsas escritas en ViceHook.log: %d",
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
        pad_desc = "Unisce le borse quando sei al bagagliaio della tua auto. Disattivato nasconde anche il suggerimento. Seleziona per il pulsante successivo.",
        merge_desc = "Sposta il tuo bottino nel minor numero di borse possibile. Vale per borse nello stesso bagagliaio o portate dallo stesso personaggio.",
        list = "Scrivi il contenuto delle borse nel log",
        list_desc = "Elenca tutte le borse e il bottino in ViceHook.log. Non cambia nulla.",
        searching = "Ricerca delle borse...",
        moving = "Spostamento del bottino...",
        merged = "Borse unite - borse liberate: %d",
        partial = "Borse unite, lasciato dov'era (dimensione ignota): %s",
        unknown = "Niente unito, dimensione ignota: %s",
        nothing = "Niente da unire",
        no_pair = "Non ci sono due borse nello stesso posto",
        listed = "Borse scritte in ViceHook.log: %d",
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
        pad_desc = "Junta as bolsas quando você está no porta-malas do seu carro. Desativado também oculta o aviso. Selecione para o próximo botão.",
        merge_desc = "Passa seu saque para o menor número de bolsas possível. Vale para bolsas no mesmo porta-malas ou com o mesmo personagem.",
        list = "Gravar o conteúdo das bolsas no log",
        list_desc = "Lista todas as bolsas e o saque em ViceHook.log. Não altera nada.",
        searching = "Procurando bolsas...",
        moving = "Movendo o saque...",
        merged = "Bolsas juntadas - bolsas liberadas: %d",
        partial = "Bolsas juntadas, não movido (tamanho desconhecido): %s",
        unknown = "Nada juntado, tamanho desconhecido: %s",
        nothing = "Nada para juntar",
        no_pair = "Não há duas bolsas no mesmo lugar",
        listed = "Bolsas gravadas em ViceHook.log: %d",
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
        pad_desc = "Łączy torby, gdy stoisz przy bagażniku własnego auta. Wyłączenie ukrywa też podpowiedź. Wybierz, aby zmienić przycisk.",
        merge_desc = "Przenosi twój łup do jak najmniejszej liczby toreb. Dotyczy toreb w tym samym bagażniku lub noszonych przez tę samą postać.",
        list = "Zapisz zawartość toreb w logu",
        list_desc = "Wypisuje wszystkie torby i łupy w ViceHook.log. Niczego nie zmienia.",
        searching = "Szukanie toreb...",
        moving = "Przenoszenie łupu...",
        merged = "Torby połączone - zwolnione torby: %d",
        partial = "Torby połączone, pozostawiono (nieznany rozmiar): %s",
        unknown = "Nic nie połączono, nieznany rozmiar: %s",
        nothing = "Nie ma czego łączyć",
        no_pair = "Brak dwóch toreb w tym samym miejscu",
        listed = "Torby zapisane w ViceHook.log: %d",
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
        pad_desc = "Объединяет сумки у багажника вашей машины. Выкл. также скрывает подсказку. Выберите, чтобы сменить кнопку.",
        merge_desc = "Перекладывает вашу добычу в как можно меньшее число сумок. Для сумок в одном багажнике или у одного персонажа.",
        list = "Записать содержимое сумок в журнал",
        list_desc = "Выводит все сумки и добычу в ViceHook.log. Ничего не меняет.",
        searching = "Поиск сумок...",
        moving = "Перемещение добычи...",
        merged = "Сумки объединены - освобождено: %d",
        partial = "Объединено, не тронуто (размер неизвестен): %s",
        unknown = "Не объединено, размер неизвестен: %s",
        nothing = "Нечего объединять",
        no_pair = "Нет двух сумок в одном месте",
        listed = "Сумок записано в ViceHook.log: %d",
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
        pad_desc = "Kendi arabanın bagajında dururken çantaları birleştirir. Kapalıyken ipucu da gizlenir. Sonraki düğme için seç.",
        merge_desc = "Ganimetini mümkün olan en az sayıda çantaya taşır. Aynı bagajdaki veya aynı karakterin taşıdığı çantalar için.",
        list = "Çanta içeriğini günlüğe yaz",
        list_desc = "Tüm çantaları ve ganimeti ViceHook.log dosyasına yazar. Hiçbir şeyi değiştirmez.",
        searching = "Çantalar aranıyor...",
        moving = "Ganimet taşınıyor...",
        merged = "Çantalar birleştirildi - boşalan çanta: %d",
        partial = "Birleştirildi, dokunulmayan (boyutu bilinmiyor): %s",
        unknown = "Birleştirilmedi, boyutu bilinmiyor: %s",
        nothing = "Birleştirilecek bir şey yok",
        no_pair = "Aynı yerde iki çanta yok",
        listed = "ViceHook.log dosyasına yazılan çanta: %d",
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
        pad_desc = "站在自己车辆的后备箱旁时合并袋子。 关闭后提示也会隐藏。选择以切换到下一个按键。",
        merge_desc = "将你的赃物集中到尽可能少的袋子里。适用于同一后备箱内或同一角色携带的袋子。",
        list = "将袋子内容写入日志",
        list_desc = "在 ViceHook.log 中列出所有袋子及赃物。不做任何更改。",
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
        pad_desc = "站在自己車輛的後車廂旁時合併袋子。 關閉後提示也會隱藏。選擇以切換到下一個按鍵。",
        merge_desc = "將你的贓物集中到盡可能少的袋子裡。適用於同一後車廂內或同一角色攜帶的袋子。",
        list = "將袋子內容寫入記錄檔",
        list_desc = "在 ViceHook.log 中列出所有袋子及贓物。不做任何變更。",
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

-- There are no Chinese texts for the messages on screen, those are English. That is why the lists above stop after
-- the menu texts.
local HUD_ENGLISH = { ["zh-CN"] = true, ["zh-TW"] = true }

local SIZE, LIMIT = {}, {} -- by item, see read_sizes()
local asks = true -- false: the game did not answer, MEASURED is used
local job = nil -- a search through the inventory that is running
local plan = nil -- moves still to be sent, then the check
local fault = false -- a native failed: the mod stays off until it is reloaded
local listing = {} -- lines of the bag list still to be written
local message = nil
local message_left = 0
local button = "DPAD_RIGHT"
local last_ticks = nil
local auto_code = "en"
local ready = false

local T = TEXTS["en"]
local HUD = TEXTS["en"]
local language = "auto" -- the choice made in the menu
local page = vh.page("Merge Da Bags")

local function log(text)
    vh.log(text)
end

local function say(text)
    message = text
    message_left = 8
    log(text)
end

-- Stays on screen until the next message
local function busy(text)
    message = text
    message_left = 60
end

-- After the first failure nothing is called any more: a crashed native can leave locks behind in the
-- game, and further calls would only make that worse.
local function N(name, ...)
    if fault then
        return nil
    end
    local ok, result = pcall(vh.native, name, ...)
    if not ok then
        fault = true
        job = nil
        plan = nil
        log("disabled, " .. tostring(name) .. " failed: " .. string.sub(tostring(result), 1, 150))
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
    return hex(b:u32(at)) .. "-" .. hex(b:u32(at + 4)) .. "-"
        .. hex(b:u32(at + 8)) .. "-" .. hex(b:u32(at + 12))
end

local function guid_copy(b, at)
    local g = vh.buffer(32)
    for i = 0, 12, 4 do
        g:set_u32(i, b:u32(at + i))
    end
    return g
end

local function guid_empty(b, at)
    return b:u32(at) == 0 and b:u32(at + 4) == 0
        and b:u32(at + 8) == 0 and b:u32(at + 12) == 0
end

-- Record: 0x00 GUID, 0x10 item, 0x14 parent GUID, 0x24 slot, 0x30 quantity (64 bit), 0x38 children
local function parse(b)
    return {
        guid = guid_copy(b, 0),
        id = guid_text(b, 0),
        item = b:u32(0x10),
        parent = guid_copy(b, 0x14),
        has_parent = not guid_empty(b, 0x14),
        slot = b:u32(0x24),
        quantity = b:u32(0x30) + b:u32(0x34) * 4294967296,
        kids = math.min(b:u32(0x38), 8192),
    }
end

local function read_record(inv, guid)
    local out = vh.buffer(256)
    if N("INVENTORY::INVENTORY_GET_INVENTORY_ITEM", inv, guid, out, false) == true then
        return parse(out)
    end
    return nil
end

local function read_child(inv, guid, index)
    local out = vh.buffer(256)
    if N("INVENTORY::_INVENTORY_GET_INVENTORY_ITEM_CHILD", inv, guid, index, out) == true
        and not guid_empty(out, 0) then
        return parse(out)
    end
    return nil
end

local function find_guid(inv, parent, item, slot)
    local out = vh.buffer(32)
    if N("INVENTORY::INVENTORY_GET_GUID_FROM_ITEMID", inv, parent, item, slot, out) == true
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
    local ped = N("PLAYER::PLAYER_PED_ID")
    if fault or ped == nil then
        return
    end
    local inv = N("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED", ped)
    local root = nil
    if inv and inv ~= -1 and inv ~= 0 then
        for _, slot in ipairs(SLOTS_CHARACTER) do
            local who = find_guid(inv, vh.buffer(32), ITEM_CHARACTER, slot)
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

-- Share of a bag that one unit takes right now, or nil when the game does not say
local tag_list = nil
local function ask_size(item)
    if not asks then
        return nil
    end
    if not tag_list then
        tag_list = vh.buffer(#SIZE_TAGS * 4)
        for i, entry in ipairs(SIZE_TAGS) do
            tag_list:set_u32((i - 1) * 4, entry[1])
        end
    end
    local out = vh.buffer(16)
    local ok, hit = pcall(vh.native, ITEM_HAS_ANY_TAG, item, tag_list, #SIZE_TAGS, out, 0)
    if not ok then
        asks = false
        log("the game does not tell the loot sizes: " .. string.sub(tostring(hit), 1, 120))
        return nil
    end
    local entry = (hit == true or (math.type(hit) == "integer" and hit & 0xFF ~= 0)) and SIZE_TAGS[out:u32(0) + 1]
    return entry and entry[2] / BAG_UNITS or nil
end

local function ask_limit(item)
    local ok, count = pcall(vh.native, ITEM_MAX_COUNT, item, SLOT_LOOT, 0)
    if not ok or math.type(count) ~= "integer" then
        return STACK_LIMIT
    end
    count = count & 0xFFFFFFFF -- the raw cell, see send()
    return count > 0 and count < 0x80000000 and count or STACK_LIMIT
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
    local out = vh.buffer(32)
    local result = N(TRANSFER_ITEM, inv, inv, m.loot.guid, math.tointeger(m.n), m.to.r.guid, SLOT_LOOT, out)
    -- Called by id, the result is the raw cell instead of a boolean
    local ok = result == true or (math.type(result) == "integer" and result & 0xFFFFFFFF ~= 0)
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

-- For questions about a bag: its contents and the sizes the mod counts with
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
    if not job and not plan then
        start(mode)
    end
end

local function game_language()
    local ok, hash = pcall(vh.native, "LOCALIZATION::GET_CURRENT_LANGUAGE")
    if ok and math.type(hash) == "integer" then
        hash = hash & 0xFFFFFFFF
        for code, names in pairs(GAME_LANGUAGES) do
            for _, name in ipairs(names) do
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
    HUD = HUD_ENGLISH[code] and TEXTS["en"] or T
    log("language " .. code .. (language == "auto" and " (auto)" or ""))
end

-- ---------------------------------------------------------------------------------------------------------------------
-- The controller at the trunk of an own car. A failure in here turns only this off.
-- ---------------------------------------------------------------------------------------------------------------------
local pad_off, near_trunk, was_down, pad_there, look_left = false, false, true, false, 0

-- The nearest car the player stands behind and looks at, if it is an own one
local function behind_own_car()
    local ped = vh.native("PLAYER::PLAYER_PED_ID")
    if not ped or vh.native("PED::IS_PED_IN_ANY_VEHICLE", ped, true, false, false) then
        return false
    end
    local me = vh.native("ENTITY::GET_ENTITY_COORDS", ped, true)
    local ahead = vh.native("ENTITY::GET_ENTITY_FORWARD_VECTOR", ped)
    local set = vh.native("ITEMSETS::CREATE_ITEMSET", true)
    if not set or set == 0 or set == -1 then
        return false
    end
    vh.native("ENTITY::_GET_ENTITIES_NEAR_POINT", me, 8.0, set, 2) -- 2 = vehicles
    local cars = {}
    for i = 0, math.min(vh.native("ITEMSETS::GET_ITEMSET_SIZE", set), 64) - 1 do
        cars[#cars + 1] = vh.native("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", vh.native("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", i, set))
    end
    vh.native("ITEMSETS::DESTROY_ITEMSET", set)
    local best, nearest = nil, 100
    for _, car in ipairs(cars) do
        local middle = vh.native("ENTITY::GET_ENTITY_COORDS", car, true)
        local rear = vh.native("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", car, { x = 0.0, y = -1.0, z = 0.0 })
        local dx, dy, bx, by = me.x - middle.x, me.y - middle.y, rear.x - middle.x, rear.y - middle.y
        local back, side = dx * bx + dy * by, math.abs(dx * by - dy * bx)
        local faces = -(ahead.x * dx + ahead.y * dy) > 0.5 * math.sqrt(dx * dx + dy * dy)
        if back > 1.5 and back < 4.5 and side < 1.3 and math.abs(me.z - middle.z) < 2 and faces and back + side < nearest then
            best, nearest = car, back + side
        end
    end
    -- the game keeps the player's own cars as mission entities, cars from the street not
    return best ~= nil and vh.native("ENTITY::IS_ENTITY_A_MISSION_ENTITY", best) == true
end

local function look_at_pad(dt)
    local p = vh.pad() -- nil without a controller
    pad_there = p ~= nil
    if not p then
        near_trunk = false
        return false
    end
    look_left = look_left - dt
    if look_left <= 0 then
        near_trunk = behind_own_car()
        look_left = near_trunk and 0.2 or 0.4
    end
    local down = p[PAD_NAMES[button]] == true
    local pressed = near_trunk and down and not was_down and not p.lb
    was_down = down or not near_trunk
    if near_trunk and not p.lb and PAD_QUIET[button] then
        for _, list in ipairs({ PAD_QUIET[button], button ~= "DPAD_DOWN" and WHEEL or {} }) do
            for _, action in ipairs(list) do
                vh.native("PAD::DISABLE_CONTROL_ACTION", 0, action, false)
            end
        end
    end
    return pressed
end

-- True once when the button is pressed at a trunk
local function at_trunk(dt)
    if pad_off or button == "OFF" then
        return false
    end
    local ok, pressed = pcall(look_at_pad, dt)
    if not ok then
        pad_off = true
        log("controller at the trunk is off: " .. tostring(pressed):sub(1, 200))
        return false
    end
    return pressed
end

local function prompt_shown()
    return near_trunk and pad_there and not pad_off and button ~= "OFF" and not (job or plan or fault)
end

local function pad_name(words)
    if button == "OFF" then
        return words.pad_off
    end
    return PAD_LABELS[button] or words[button == "DPAD_RIGHT" and "pad_right" or button == "DPAD_LEFT" and "pad_left" or "pad_down"]
end

local function rebuild_page()
    local options, index = {}, 1
    for i, code in ipairs(LANGUAGES) do
        options[i] = code == "auto" and "Auto (" .. LANGUAGE_NAMES[auto_code] .. ")" or LANGUAGE_NAMES[code]
        if code == language then
            index = i
        end
    end
    page:clear()
    page:action(T.merge, function()
        begin("merge")
    end)
    page:info(T.merge_desc)
    page:action(T.list, function()
        begin("list")
    end)
    page:info(T.list_desc)
    local names, at, chosen = {}, 1, button
    for i, b in ipairs(PAD_ORDER) do
        button = b
        names[i] = pad_name(T)
        at = b == chosen and i or at
    end
    button = chosen
    page:choice(T.pad, names, at, function(i)
        button = PAD_ORDER[i]
        vh.store.set("pad", button)
    end)
    page:info(T.pad_desc)
    page:choice("Language", options, index, function(i)
        language = LANGUAGES[i]
        vh.store.set("language", language)
        apply_language()
        -- The page can't be rebuilt while one of its own items is running, so that waits for the next frame.
        vh.after(0, rebuild_page)
    end)
end

local function draw_hud()
    if message and message_left > 0 then
        -- Below the line of Frozen Rivals
        vh.draw.rect(0.012, 0.058, math.max(vh.text_width(message, 0.02), 0.10) + 0.012, 0.030, 0x0D121FCC)
        vh.draw.text(message, 0.018, 0.062, 0.02, 0xFFBF40FF)
    elseif prompt_shown() then
        local text = pad_name(HUD) .. ": " .. (HUD.merge:gsub("%s*%(.*", ""))
        vh.draw.rect(0.012, 0.058, vh.text_width(text, 0.02) + 0.012, 0.030, 0x0D121FCC)
        vh.draw.text(text, 0.018, 0.062, 0.02, 0xFFFFFFFF)
    end
end

vh.hotkey(KEY, function()
    begin("merge")
end)

vh.on_frame(function()
    if not ready then
        ready = true
        local saved = vh.store.get("language", "auto")
        if type(saved) == "string" and TEXTS[saved] then
            language = saved
        end
        saved = vh.store.get("pad", button)
        for _, b in ipairs(PAD_ORDER) do
            button = b == saved and b or button
        end
        apply_language()
        rebuild_page()
    end
    -- Seconds since the last frame. At most 0.1, so that a pause does not count as waiting time.
    local now = vh.ticks()
    local dt = math.min((now - (last_ticks or now)) / 1000, 0.1)
    last_ticks = now
    if message_left > 0 then
        message_left = message_left - dt
    end
    if at_trunk(dt) then
        begin("merge")
    end
    for _ = 1, math.min(#listing, LINES_PER_TICK) do
        log(table.remove(listing, 1))
    end
    if job then
        step()
    elseif plan then
        work_off(dt)
    end
    draw_hud()
end)

log("1.1.0 loaded")
