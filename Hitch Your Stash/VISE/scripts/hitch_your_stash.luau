-- Hitch Your Stash 1.0.0 for VISE (Luau, GTA VI 1.0.2.1)
--
-- Stash bags in trailers, like in the trunk of a car. Stand at the back of a trailer and look at it:
--   E : open the storage (W/S or the arrows choose, Space or E picks, Backspace closes)
--   F : raise or lower the ramp of the quad trailer. The other flaps are the game's own.
-- How many bags each trailer holds and the language are set in the VISE menu under Extensions.
--
-- Install: this file goes to VISE's "scripts" folder, hitch-your-stash.asi to its "plugins" folder. Without the plugin a
-- trailer holds 4 bags. Needs ui_kit.luau and menu_bridge.luau in scripts/lib (part of VISE).
--
-- No bag is made and none is thrown away: the mod only moves what is there.
-- The inventory is a tree of records. A trunk is a record in slot 23C538BE, each bag in it has a slot of its own.
--
-- Credits: layout of the inventory from Maxello1's Stash Bag addon and Kerosene by ACDevkit (MIT), more bag places and where
-- the game keeps the list of them from Realistic Trunks by Tokochev23 (MIT). vise-trailer by bagelshootingvertigo showed which
-- of the game's functions hand out a bag; no code is taken from there.

local MenuBridge = require("menu_bridge")
local UIKit = require("ui_kit")

local NEAR = 12 -- metres to the trailer
local WAIT_AFTER_MOVE = 1.5 -- seconds, the game works a transfer off in a queue
local READS_PER_TICK = 150
local MAX_RECORDS = 40000
local LINES_PER_TICK = 8

local MODELS = { "quadtrailer", "trailersmall", "trailerbox", "trailerfood", "trailerlivestock" } -- order in the menu

local ITEM_WARDROBE = 0x350BCC77 -- thousands of clothes, never searched
local ITEM_CARS = 0x87C367A9
local SLOT_TRUNK = 0x23C538BE
local SLOT_LOOT = 0xE2F17C38
local BAG_SLOTS = {
    0x334BDC73, 0x4161789E, 0x487186BE, 0x56FC23D3, 0x69D54985,
    0x7A26EA28, 0x0082F6E2, 0xF2B8DB4E, 0xA4F5BFC9, 0xB566E0AB,
    -- from here on known from Realistic Trunks (Tokochev23, MIT)
    0x7B950A03, 0x81BF8242, 0xA62B4B19, 0xA9B06639, 0xB899EFF6,
    0xC2B8984D, 0xD5F03EBC, 0xDEED3C7C, 0xED23D8E9, 0xF0E9F4AF,
}
-- A trailer has the game's trunk kind with 4 places. The plugin hitch-your-stash.asi makes it longer for a few seconds when asked
-- through this script's store file.
local LISTS = { 20, 100, 250 } -- how long the plugin can make the list; the shortest that is enough is asked for
for i = #BAG_SLOTS + 1, LISTS[#LISTS] do
    BAG_SLOTS[i] = 0x48595300 + i -- names of the mod's own, the plugin has the same
end
local ITEM_SMALL = 0x53511513
local CATEGORY_SMALL = 0x7A36C7FA
local PLACES_SMALL = 4
-- kind of trunk -> bags the game gives it
local SPACES = {
    [0x95BFFB5E] = 0, [0x37055C7C] = 2, [0x7A2BBA25] = 3, [0x53511513] = 4, [0xB23CEF66] = 4, [0xD9F82267] = 6, [0x151E18AE] = 8, [0xC6986959] = 10,
}

-- Bags a trailer holds when nothing else is set in the menu
local ROOM = { quadtrailer = 8, trailersmall = 8, trailerbox = 12, trailerfood = 20, trailerlivestock = 20 }
-- Bags on the player: two places in the inventory, and where on the body the bag of each hangs
local SLOT_HOLDER = 0x5E21B84F
local CARRY_SLOTS = { 0x2A0DE6F6, 0x42ED18B0 }
local CARRY_POINTS = { 0x831E3BE5, 0xC9843C43 }
local UNLIMITED = 101 -- this number and more: as many as the longest list has
local settings = { language = "auto" }
for model, room in pairs(ROOM) do
    settings[model] = room
end
local PLACES_OF = { [SLOT_TRUNK] = {}, [SLOT_HOLDER] = {} } -- slot -> its number
for i, slot in ipairs(BAG_SLOTS) do
    PLACES_OF[SLOT_TRUNK][slot] = i
end
for i, slot in ipairs(CARRY_SLOTS) do
    PLACES_OF[SLOT_HOLDER][slot] = i
end

-- Dollars the game shows for one piece, measured in the game for Merge Da Bags. A bag with anything else in it (gems, gold,
-- cash stacks) shows its number of pieces instead.
local WORTH = {
    [0x8F07F1C7] = 50, [0x961EDE90] = 90, [0xF0C21B48] = 210, [0xC7E59BAC] = 1050, -- jewelry: imitation, plain, precious, #2
    [0x0E75D177] = 900, [0x20B875FC] = 3600, [0x38AA25DF] = 1800, [0x4D394EFD] = 360, [0xFAEF2A6A] = 180, -- marked bills, #2 to #5
    [0x8F9D8CFA] = 790, [0xBEFB879F] = 450, [0xE60D02F5] = 1200, [0xC4068DE5] = 600, -- pills, weed, cocaine, half brick
    [0x446B2FFD] = 830, [0xED5FEE9F] = 980, [0x2344AD8C] = 150, -- crystal, ecstasy, purple dank
    -- not measured: vise-trailer's list, which has the same price as measured for all seven drugs above
    [0xD298FD10] = 900, [0xF7E34C21] = 60, [0x849EFA14] = 450, [0x1447376B] = 560, [0xB86E6A13] = 680, -- skimmed brick, molly, shrooms, acid, anabolics
}
local fault = false
local wanted = nil -- the action chosen at the trailer
local running = false
local quiet = 0 -- seconds since the running action last did something
local lines = {}
local model_names = nil

local reload_hint = nil -- a function, further down
local T = nil -- the words on the screen, further down too

local function log(text)
    lines[#lines + 1] = text
end

-- What the mod says goes in a panel of its own, as in Running on Fumes: the game's notices are cut after about 50 letters and
-- several of them look as if they had nothing to do with each other. A new text takes the place of the old one.
local message = nil -- { title, lines, left }
local function say(text, seconds)
    log((string.gsub(text, "\n", " ")))
    local lines = {}
    for part in string.gmatch(text, "[^\n]+") do
        local line = ""
        for word in string.gmatch(part, "%S+") do
            if line ~= "" and #line + #word > 100 then
                lines[#lines + 1] = line
                line = word
            else
                line = line == "" and word or line .. " " .. word
            end
        end
        lines[#lines + 1] = line
    end
    message = { title = "Hitch Your Stash", lines = lines, left = seconds or 6 }
end

local panel = UIKit.panel({ title = "", anchor = "bottom", width = 520 })
panel:hide()
local function draw_message(dt)
    if message then
        message.left = message.left - dt
        if message.left <= 0 then
            message = nil
        end
    end
    if not message or vise.input.is_down("TAB") == true then
        panel:hide()
        return
    end
    -- as wide as the longest line, the kit would cut it
    local look, draw = UIKit.look.hud, UIKit.draw
    local wide = 520
    for _, line in ipairs(message.lines) do
        wide = math.max(wide, draw.measure(line, draw.cap_size(look.line_cap, "plain"), "plain") + look.pad * 2 + 8)
    end
    panel.width = math.min(wide, 1500)
    panel.title, panel.lines = message.title, message.lines
    panel:show()
end

-- After the first failure nothing is called any more.
local function N(name, sig, ...)
    if fault then
        return nil
    end
    local r = table.pack(pcall(vise.native.call, name, sig, ...))
    if not r[1] then
        fault = true
        log("disabled, " .. name .. " failed: " .. string.sub(tostring(r[2]), 1, 150))
        say(T.broken, 12)
        return nil
    end
    return table.unpack(r, 2, r.n)
end

-- For natives the mod can do without: nil when the call fails, and the mod goes on.
local soft_told = {}
local function soft(name, sig, ...)
    local r = table.pack(pcall(vise.native.call, name, sig, ...))
    if r[1] then
        return table.unpack(r, 2, r.n)
    end
    if not soft_told[name] then
        soft_told[name] = true
        log("not usable, going on without: " .. name .. " " .. string.sub(tostring(r[2]), 1, 120))
    end
    return nil
end

local function wait(seconds)
    quiet = 0
    vise.wait(math.floor(seconds * 1000)) -- VISE scripts have no coroutine library; 0 = until the next tick
    quiet = 0
end

local function hex(value)
    return string.format("%08X", value)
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

-- What is in a trunk now: { inv, r = record, bags = { [number of the place] = { r, loot, units } }, count, units }, or nil
local function read_trunk(inv, guid)
    local r = read_record(inv, guid)
    local slots = r and PLACES_OF[r.slot]
    if not slots then
        return nil
    end
    local trunk = { inv = inv, r = r, slots = r.slot == SLOT_TRUNK and BAG_SLOTS or CARRY_SLOTS, bags = {}, count = 0, units = 0 }
    for i = 0, math.min(r.kids, 400) - 1 do
        local kid = read_child(inv, r.guid, i)
        local at = kid and slots[kid.slot]
        if at then
            local bag = { r = kid, units = 0, worth = 0 }
            local stacks = {}
            for k = 0, math.min(kid.kids, 64) - 1 do
                local loot = read_child(inv, kid.guid, k)
                if loot and loot.slot == SLOT_LOOT then
                    bag.units = bag.units + loot.quantity
                    bag.worth = bag.worth and WORTH[loot.item] and bag.worth + WORTH[loot.item] * loot.quantity
                    stacks[#stacks + 1] = string.format("%.0fx %s", loot.quantity, hex(loot.item))
                end
            end
            table.sort(stacks)
            bag.loot = #stacks > 0 and table.concat(stacks, ", ") or "empty"
            trunk.bags[at] = bag
            trunk.count = trunk.count + 1
            trunk.units = trunk.units + bag.units
        end
    end
    return trunk
end

local function print_trunk(where, trunk)
    log(string.format("%s: trunk %s, inventory %d, trunk kind %s (%s bags by the game), %d bags, %.0f units", where, trunk.r.id, trunk.inv,
        hex(trunk.r.item), tostring(SPACES[trunk.r.item] or "?"), trunk.count, trunk.units))
    for i = 1, #BAG_SLOTS do
        if trunk.bags[i] then
            log(string.format("   place %d: bag %s (%s): %s", i, hex(trunk.bags[i].r.item), trunk.bags[i].r.id, trunk.bags[i].loot))
        end
    end
end

-- All trunks at or below the records in stack. Only below the cars when cars_only. Spread over several ticks.
local function find_trunks(inv, stack, cars_only)
    local found, read = {}, 0
    while #stack > 0 and not fault do
        local top = stack[#stack]
        if top.r.slot == SLOT_TRUNK and (top.cars or not cars_only) then
            found[#found + 1] = top.r.guid
            table.remove(stack)
        elseif top.i >= top.r.kids then
            table.remove(stack)
        else
            local kid = read_child(inv, top.r.guid, top.i)
            top.i = top.i + 1
            read = read + 1
            if kid and (kid.kids > 0 or kid.slot == SLOT_TRUNK) and #stack < 10 and kid.item ~= ITEM_WARDROBE then
                stack[#stack + 1] = { r = kid, i = 0, cars = top.cars or kid.item == ITEM_CARS }
            end
            if read >= MAX_RECORDS then
                log("search stopped, too many records")
                return found
            elseif read % READS_PER_TICK == 0 then
                wait(0)
            end
        end
    end
    return found
end

local function player()
    local ped = N("PLAYER::PLAYER_PED_ID", "->h")
    if fault or not vise.native.handle_valid(ped) then
        return nil
    end
    return ped
end

local function model_text(value)
    if type(value) == "number" then
        value = string.format("0x%016X", value)
    end
    return string.upper(tostring(value))
end

local function exists(h)
    return h ~= nil and vise.native.handle_valid(h) and N("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end

-- Vehicles around a point. The game's list of vehicles near a ped has no trailers in it, and GET_CLOSEST_VEHICLE can crash
-- inside the game when it is asked over and over.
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
local function distance(ax, ay, az, bx, by, bz)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2)
end

-- The nearest trailer: { h, model, x, y, z, far }, or nil
local function find_trailer(silent)
    if not model_names then
        model_names = {}
        for _, name in ipairs(MODELS) do
            model_names[model_text(vise.mm3_64(name))] = name
        end
    end
    local ped = player()
    if not ped then
        return nil
    end
    local px, py, pz = N("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    local best, others = nil, 0
    local function look(h)
        if not exists(h) then
            return
        end
        local model = model_text(N("ENTITY::GET_ENTITY_MODEL", "h->u64", h))
        local x, y, z = N("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
        if fault then
            return
        end
        local far = distance(px, py, pz, x, y, z)
        if far > NEAR then
            return
        elseif not model_names[model] then
            others = others + 1
            if others <= 5 and not silent then
                log(string.format("other vehicle near: model %s, %.1f m", model, far))
            end
        elseif not best or far < best.far then
            best = { h = h, model = model_names[model], x = x, y = y, z = z, far = far }
        end
    end
    for _, h in ipairs(nearby_vehicles(px, py, pz)) do
        look(h)
    end
    if best and not silent then
        log(string.format("trailer: %s, %.1f m away, at %.1f %.1f %.1f", best.model, best.far, best.x, best.y, best.z))
    end
    return best
end

-- The trailer's trunk as it is now, or nil
local function trunk_of(t, silent)
    local can = N("INVENTORY::_INVENTORY_CAN_VEHICLE_HAVE_INVENTORY", "h->b", t.h)
    local inv = N("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_VEHICLE", "h->i32", t.h)
    if not silent then
        log("can have an inventory: " .. tostring(can) .. ", inventory: " .. tostring(inv))
    end
    if fault then
        return nil
    elseif not inv or inv == -1 or inv == 0 then
        if not silent then
            log(t.model .. ": no inventory")
        end
        return nil
    end
    for at = 0, 3 do
        local out = buffer.create(32)
        if N("INVENTORY::_INVENTORY_FIND_GUID_AT_SLOT", "i32,i32,buf->b", inv, at, out) == true and not guid_empty(out, 0) then
            local top = read_record(inv, out)
            local guid = top and find_trunks(inv, { { r = top, i = 0 } }, false)[1]
            local trunk = guid and read_trunk(inv, guid)
            if trunk then
                if not silent then
                    print_trunk(t.model, trunk)
                end
                return trunk
            end
        end
    end
    if not fault and not silent then
        log(t.model .. ": no trunk in its inventory")
    end
    return nil
end

-- Places the game now has in its list for a trailer's kind of trunk (one of them is not for bags), or nil
local function places_now()
    local ok, n = pcall(vise.native.call, "ITEMDATABASE::_ITEMDATABASE_GET_HAS_SLOT_COUNT", "u32,i32->i32", CATEGORY_SMALL, 0)
    return ok and tonumber(n) or nil
end

-- Asks the plugin for a list with this place in it (false: the game's own again) and waits until the game shows it. True when
-- it did.
local function gate(place)
    local open, size = place ~= false, LISTS[1]
    for _, n in ipairs(LISTS) do
        if open and size < place then
            size = n
        end
    end
    local ok, old = pcall(vise.storage.get, "gate")
    local n = ok and type(old) == "string" and tonumber(string.match(old, "%d+")) or 0
    pcall(vise.storage.set, "gate", string.format(open and "open %d %d" or "closed %d", (n + 1) % 1000000, size))
    for _ = 1, 30 do
        wait(0.1)
        local places = places_now()
        if places and (places > size) == open then
            return true
        end
    end
    log((open and "gate did not open" or "gate did not close") .. ", places: " .. tostring(places_now()))
    return false
end

-- Moves one bag and looks whether it arrived. Returns the two trunks as they are now and "ok", "refused", "lost" or
-- "no plugin" (nothing moved).
local function move(from, from_at, to, to_at)
    if (to.r.item == ITEM_SMALL and to_at > PLACES_SMALL) or (from.r.item == ITEM_SMALL and from_at > PLACES_SMALL) then
        if not gate(math.max(to.r.item == ITEM_SMALL and to_at or 1, from.r.item == ITEM_SMALL and from_at or 1)) then
            return from, to, "no plugin"
        end
    end
    local bag = from.bags[from_at]
    local now, target = read_record(from.inv, bag.r.guid), read_trunk(to.inv, to.r.guid)
    if not now or not target or now.slot ~= bag.r.slot or guid_text(now.parent, 0) ~= from.r.id or target.bags[to_at] then
        log("the bags changed in between, nothing moved")
        return from, to, "refused"
    end
    local where = buffer.create(32) -- target record and slot
    buffer.copy(where, 0, to.r.guid, 0, 16)
    buffer.writeu32(where, 16, to.slots[to_at])
    -- (from inventory, to inventory, bag GUID, quantity, target GUID, slot, 16 bytes result)
    local ok = N("INVENTORY::_INVENTORY_TRANSFER_ITEM", "i32,i32,buf,i64,buf,u32,buf->b",
        from.inv, to.inv, bag.r.guid, 1, where, to.slots[to_at], buffer.create(32))
    if fault then
        return from, to, "lost"
    end
    wait(WAIT_AFTER_MOVE)
    local a = read_trunk(from.inv, from.r.guid)
    local b = from.r.id == to.r.id and a or read_trunk(to.inv, to.r.guid)
    local result = "lost"
    if a and b then
        local there = b.bags[to_at]
        local gone = a.bags[from_at] == nil
        if gone and there and there.loot == bag.loot then
            result = "ok"
        elseif not gone and a.bags[from_at].loot == bag.loot and not there then
            result = "refused"
        end
    end
    log(string.format("MOVE place %d -> place %d (%s): game said %s, result: %s", from_at, to_at, bag.loot, tostring(ok), result))
    if result == "lost" and not fault then
        if a then
            print_trunk("from", a)
        end
        if b then
            print_trunk("to", b)
        end
        say(T.lost, 12)
    end
    return a or from, b or to, result
end

local function first_bag(trunk)
    for i = 1, #BAG_SLOTS do
        if trunk.bags[i] then
            return i
        end
    end
    return nil
end

local function free_place(trunk, max)
    for i = 1, max do
        if not trunk.bags[i] then
            return i
        end
    end
    return nil
end

local ACTIONS = {}

-- ===== The storage at the trailer's back, as at a car's trunk =====
-- The game itself plays the animation and makes the bag you see; the item is moved here, because the game's own scripts do
-- that only for the player's cars. How the game wants to be asked for it (the natives and their data) was found out by
-- vise-trailer (bagelshootingvertigo); no code is taken from there.
local TAKE, STOW = 2, 3 -- kinds of the game's trunk task
local BEHIND = 0.7 -- metres behind the trailer's back where the player stands for it
local REACH = 2 -- metres from the middle of the trailer's back to the prompt
local spot = nil -- the trailer whose back the player stands at: { t, x, y, z, back, trunk, me, room }
local job = nil -- what was chosen: { t, back, place, loot }
local backs = {} -- model -> { back, up }
local held = {} -- trailers the game may not take away, by handle

-- What the player carries: { bags = { [1..2] } ... } as a trunk, or nil
local function carried()
    local ped = player()
    local inv = ped and N("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED", "h->i32", ped)
    if not inv or inv == -1 or inv == 0 then
        return nil
    end
    for at = 0, 3 do
        local top = buffer.create(32)
        if N("INVENTORY::_INVENTORY_FIND_GUID_AT_SLOT", "i32,i32,buf->b", inv, at, top) == true and not guid_empty(top, 0) then
            local n = N("INVENTORY::INVENTORY_GET_CHILDREN_IN_SLOT_COUNT", "i32,buf,u32->i32", inv, top, SLOT_HOLDER)
            local out = buffer.create(256)
            if n and n > 0 and N("INVENTORY::_INVENTORY_GET_CHILDREN_IN_SLOT_ITEM", "i32,buf,u32,i32,buf->b",
                inv, top, SLOT_HOLDER, 0, out) == true then
                return read_trunk(inv, guid_copy(out, 0))
            end
        end
    end
    return nil
end

-- The bag object that hangs on the player at place 1 or 2, or nil
local function bag_on(ped, place)
    local e = N("ENTITY::_GET_ENTITY_ATTACHED_AT_SLOT", "h,u32->h", ped, CARRY_POINTS[place])
    return exists(e) and e or nil
end

local function handle_buffer(e)
    local b = buffer.create(16)
    buffer.writestring(b, 0, e)
    return b
end

local function delete_bag(e)
    if exists(e) then
        N("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", e, true, true)
        N("ENTITY::DETACH_ENTITY", "h,b,b->", e, false, true)
        N("ENTITY::_DELETE_CARRIABLE", "buf->", handle_buffer(e))
    end
end

-- The bag object must be gone, also when it hangs on the hand of an animation that did not play.
local function remove_bag(ped, e)
    for i = 1, 8 do
        if fault or not exists(e) then
            return
        end
        if i > 1 then
            N("TASK::CLEAR_PED_TASKS", "h,b->", ped, true)
        end
        delete_bag(e)
        wait(0.25)
    end
    log("the bag object could not be removed")
end

-- A bag object belongs to an item of the inventory; a car's trunk takes the bag only when it knows which. The item gets a
-- new id whenever it is moved, also when the game moves the second bag up to the first place.
local ours = {} -- objects made for bags out of a trailer: object -> how often its tie was found broken
local function tied_to(e)
    local inv, guid = buffer.create(16), buffer.create(32)
    if not pcall(vise.native.call, "ENTITY::_GET_INFO_FOR_ITEM_ON_ENTITY", "h,buf,buf->", e, inv, guid) then
        return nil
    end
    return guid_text(guid, 0)
end

local function tie(e, place)
    for i = 1, 20 do
        local me = carried()
        local item = me and me.bags[place]
        if item then
            N("INVENTORY::_SET_ITEM_FOR_ENTITY", "i32,h,buf->", me.inv, e, item.r.guid)
            local id = tied_to(e)
            if id == nil or id == item.r.id then
                log("bag object tied to its item, try " .. i)
                return
            end
        end
        if fault or not exists(e) then
            return
        end
        wait(0.3)
    end
    log("bag object could not be tied to its item")
end

-- The place of the item with this id among the player's bags, or nil
local function place_of(me, id)
    for i = 1, #CARRY_SLOTS do
        if id and me.bags[i] and me.bags[i].r.id == id then
            return i
        end
    end
    return nil
end

local function mend_ties()
    local ped = player()
    local me = next(ours) and ped and carried()
    if not me then
        return
    end
    for e in pairs(ours) do
        local place = bag_on(ped, 1) == e and 1 or bag_on(ped, 2) == e and 2 or nil
        local item = place and me.bags[place]
        if not exists(e) then
            ours[e] = nil
        elseif item and not place_of(me, tied_to(e)) then
            ours[e] = ours[e] + 1
            if ours[e] >= 2 then -- not while the game is moving it
                ours[e] = 0
                N("INVENTORY::_SET_ITEM_FOR_ENTITY", "i32,h,buf->", me.inv, e, item.r.guid)
                log("bag object at place " .. place .. " tied to its item again")
            end
        else
            ours[e] = 0
        end
    end
end

-- The game's walk to the trunk and its animation. True when the game took it on.
local function storage_task(ped, kind, bag, side, quick)
    local b = buffer.create(96)
    -- What the game itself does at a car (read along): flags 0, 0x100 when it
    -- takes two bags, and the vehicle itself as the target (kind 2).
    -- At a car she stands in the middle, at a trailer with a flap 0.83 m left of it, with the very same call;
    -- offsets, a heading (0x80, radians at 0x40), 0x800 and a bone (target 4) change nothing.
    -- With 2 (at once) or 0x100 the bag only vanishes. The second try asks for a place behind the trailer instead.
    -- A trailer without a flap has no such place at its back: the game then walks her into the middle of it, whatever offset
    -- is asked for. There only the quick way is left: no animation and no walk.
    local style = quick and { flags = 2, target = 3 } or side and side ~= 0 and { flags = 0, target = 3 }
        or { flags = 0, target = 2 }
    buffer.writeu32(b, 0x00, style.flags)
    buffer.writeu32(b, 0x04, kind)
    buffer.writestring(b, 0x10, job.t.h)
    if style.target == 3 then -- 3 = an offset seen from the trailer counts
        buffer.writef32(b, 0x20, side or 0)
        buffer.writef32(b, 0x24, -(job.back + BEHIND))
        buffer.writef32(b, 0x54, 1)
    end
    buffer.writeu32(b, 0x34, style.target)
    if bag then
        buffer.writestring(b, 0x44, bag)
    end
    local ok = N("TASK::_TASK_VEHICLE_STORAGE_INTERACTION", "h,buf->b", ped, b)
    log((kind == TAKE and "take" or "stow") .. " animation: " .. tostring(ok))
    return ok == true
end

-- Waits until done() gives something, at most so many seconds. With a flap the player may walk through the trailer meanwhile.
local function wait_for(ped, seconds, done)
    local left = seconds
    while left > 0 and not fault do
        local r = done()
        if r then
            return r
        end
        if not exists(job.t.h) or not exists(ped) then
            return nil
        end
        if job.door then
            N("ENTITY::SET_ENTITY_NO_COLLISION_ENTITY", "h,h,b->", ped, job.t.h, true)
        end
        wait(0.03)
        left = left - 0.03
    end
    return nil
end

-- A trailer with bags in it stays in the world, an empty one goes back to the game. One that already belongs to a script of the
-- game (the player's own, or in a mission) is left alone.
local function hold(t, trunk)
    if trunk.count > 0 and not held[t.h] then
        if soft("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", t.h) == true then
            return
        end
        held[t.h] = true
        N("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", t.h, true, true)
        log("trailer held")
    elseif trunk.count == 0 and held[t.h] then
        held[t.h] = nil
        N("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", handle_buffer(t.h))
        log("trailer let go")
    end
end

-- The game moves the item as soon as the bag is off the back, but its animation goes on with the bag in the hand. Deleting
-- the bag then cut the animation off: first the game may finish.
local STORAGE_TASK = vise.joaat("SCRIPT_TASK_VEHICLE_STORAGE_INTERACTION")
local function let_finish(ped, bag)
    local time, busy = 0, false
    local how = wait_for(ped, 6, function()
        time = time + 0.03
        if not exists(bag) then
            return "bag gone"
        end
        local status = soft("TASK::GET_SCRIPT_TASK_STATUS", "h,u32->i32", ped, STORAGE_TASK)
        if status == 0 or status == 1 then
            busy = true
        end
        return busy and status == 7 and "task over" or nil
    end)
    log(string.format("animation finished: %s, after %.1f s", tostring(how), time))
end

-- The trailer's flap: the game's storage task opens it, and nothing closes it for a trailer that is not the player's.
local FLAP = 5
local function flap_open(h)
    return (N("VEHICLE::GET_VEHICLE_DOOR_ANGLE_RATIO", "h,i32->f32", h, FLAP) or 0) > 0.1
end

function ACTIONS.flap()
    local open = flap_open(job.t.h)
    if open then
        N("VEHICLE::SET_VEHICLE_DOOR_SHUT", "h,i32,b->", job.t.h, FLAP, false)
    else
        N("VEHICLE::SET_VEHICLE_DOOR_OPEN", "h,i32,b,b->", job.t.h, FLAP, false, false)
    end
    wait(1.5)
    log(string.format("flap was %s, now %s", open and "open" or "shut", flap_open(job.t.h) and "open" or "shut"))
end

-- The place where a bag with this loot lies that was not there before, or nil
local function arrived(before, now, loot)
    for i = 1, #BAG_SLOTS do
        if not before.bags[i] and now.bags[i] and now.bags[i].loot == loot then
            return i
        end
    end
    return nil
end

-- The game puts a bag, with its animation, only on its own four places. So the mod moves bags on to its places until so many
-- of the four are free. Two bags stay there: the game shows a trailer on the map only for those.
local way_shut = false -- no plugin: not tried again after every bag
local function make_way(trunk, want)
    if trunk.r.item ~= ITEM_SMALL or way_shut then
        return trunk
    end
    local opened = false
    for _ = 1, PLACES_SMALL do
        local free, give, to = 0, nil, nil
        for i = 1, PLACES_SMALL do
            free, give = free + (trunk.bags[i] and 0 or 1), trunk.bags[i] and i or give
        end
        for i = PLACES_SMALL + 1, math.min(job.room, #BAG_SLOTS) do
            to = to or not trunk.bags[i] and i or nil
        end
        if fault or free >= want or not give or not to then
            break
        end
        local now, result, _ = nil, nil, nil
        opened = true
        _, now, result = move(trunk, give, trunk, to)
        if result == "refused" then
            -- by way of the player, when there is a place
            local me = carried()
            local hand = me and free_place(me, #CARRY_SLOTS)
            if not hand then
                break
            end
            now, me, result = move(trunk, give, me, hand)
            if result == "ok" then
                me, now, result = move(me, hand, now, to)
                if result ~= "ok" and result ~= "lost" then
                    _, now = move(me, hand, now, give)
                    result = "refused"
                end
            end
        end
        trunk = now or trunk
        if result ~= "ok" then
            way_shut = result == "no plugin"
            break
        end
    end
    if opened and not way_shut and places_now() and places_now() > LISTS[1] then
        gate(false) -- the game must find only its own places
    end
    return trunk
end

-- The bag on the player (at job.place, or the first) goes into the trailer. True when it did.
function ACTIONS.stow()
    local ped, me = player(), carried()
    local trunk = trunk_of(job.t)
    local from = me and (job.place and me.bags[job.place] and job.place or first_bag(me))
    if fault or not ped or not trunk then
        return
    elseif not from then
        say(T.no_bag)
        return
    end
    if trunk.count >= job.room then
        say(T.full)
        return
    end
    if not free_place(trunk, PLACES_SMALL) then
        trunk = make_way(trunk, 1)
        if fault then
            return
        end
    end
    local at = free_place(trunk, #BAG_SLOTS)
    -- before anything is seen: is there room without the plugin?
    if at > PLACES_SMALL and trunk.r.item == ITEM_SMALL and not gate(at) then
        say(T.plugin, 10)
        return
    end
    -- The game knows only its own places in a trailer. When those are full its animation throws the bag away, and the second
    -- one on the back with it. make_way keeps some free; should that ever fail, nothing of the game's is used: the item is
    -- moved, then the object goes.
    local by_game = at <= PLACES_SMALL or trunk.r.item ~= ITEM_SMALL
    -- The object that belongs to this item; with two bags on the back it can hang at the other point.
    -- An item can be without one: then it is only moved.
    local bag, loose = nil, nil
    for i = 1, #CARRY_POINTS do
        local e = bag_on(ped, i)
        local id = e and tied_to(e)
        if e and id == me.bags[from].r.id then
            bag = e
        elseif e and not place_of(me, id) and (i == from or not loose) then
            loose = e
        end
    end
    bag = bag or loose
    log("stow place " .. from .. " of the player, bag object: " .. tostring(bag ~= nil))
    local off = nil
    for try = 1, bag and by_game and 2 or 0 do
        -- Where she stands, seen from the trailer. The game plays no animation when she is there already: then once more, from
        -- the other side, looking at the trailer.
        local px, py, pz = N("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
        local lx, ly = soft("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", job.t.h, px, py, pz)
        lx, ly = lx or 0, ly or 0
        local side = 0
        if try == 2 then
            N("TASK::CLEAR_PED_TASKS", "h,b->", ped, true)
            wait(0.3)
            side = lx > 0 and -0.6 or 0.6
            local heading = soft("ENTITY::GET_ENTITY_HEADING", "h->f32", job.t.h)
            if heading then
                soft("ENTITY::SET_ENTITY_HEADING", "h,f32->", ped, heading)
            end
        end
        log(string.format("try %d from %.2f, %.2f, to %.1f, %.2f", try, lx, ly, side, -(job.back + BEHIND)))
        if not storage_task(ped, STOW, bag, side, not job.door) then
            break
        end
        local still, time = 0, 0
        off = wait_for(ped, 8, function()
            time = time + 0.03
            still = (N("ENTITY::GET_ENTITY_SPEED", "h->f32", ped) or 0) < 0.15 and still + 0.03 or 0
            return bag_on(ped, 1) ~= bag and bag_on(ped, 2) ~= bag and "yes" or still > 2.5 and "no, no animation" or nil
        end)
        log(string.format("bag off the player: %s, after %.1f s", tostring(off), time))
        if off == "yes" then
            let_finish(ped, bag)
            break
        end
    end
    if bag and by_game and off ~= "yes" then
        N("TASK::CLEAR_PED_TASKS", "h,b->", ped, true)
    end
    -- The game's own scripts may move the item themselves: they get some time for it.
    for _ = 1, bag and by_game and (off == "yes" and 15 or 5) or 0 do
        local now = read_trunk(trunk.inv, trunk.r.guid)
        local place = now and arrived(trunk, now, me.bags[from].loot)
        if place then
            log("the game moved the bag itself, to place " .. place)
            remove_bag(ped, bag)
            now = make_way(now, job.more and 1 or 2)
            hold(job.t, now)
            reload_hint()
            return true
        end
        wait(0.2)
    end
    if fault then
        return
    end
    local _, now, result = move(me, from, trunk, at)
    if result == "ok" then
        if bag then
            remove_bag(ped, bag)
        end
        now = make_way(now, job.more and 1 or 2)
        hold(job.t, now)
        reload_hint()
        return true
    elseif result ~= "lost" then
        local mine = carried()
        if mine and place_of(mine, me.bags[from].r.id) then
            say(T.still_on)
        else
            say(T.lost, 12)
        end
    end
end

function ACTIONS.stow_all()
    for _ = 1, #CARRY_SLOTS do
        local me = carried()
        -- another one follows: the bags in the trailer are moved on after that one, so that there is no wait between the two
        job.place, job.more = nil, me ~= nil and me.count > 1
        if fault or not me or not first_bag(me) or not ACTIONS.stow() then
            return
        end
        wait(0.8)
    end
end

-- A bag from the trailer goes onto the player.
function ACTIONS.fetch()
    local ped, me = player(), carried()
    local trunk = trunk_of(job.t)
    if fault or not ped or not trunk then
        return
    elseif not me then
        say(T.still_in)
        return
    elseif not trunk.bags[job.place] or trunk.bags[job.place].loot ~= job.loot then
        say(T.gone)
        return
    elseif not free_place(me, #CARRY_SLOTS) then
        say(T.two)
        return
    end
    local before = { bag_on(ped, 1), [2] = bag_on(ped, 2) }
    -- a new bag object on the player: { object, place }
    local function new_bag()
        for i = 1, #CARRY_POINTS do
            local e = bag_on(ped, i)
            if e and e ~= before[1] and e ~= before[2] then
                return { e = e, place = i }
            end
        end
        return nil
    end
    local function ask()
        local b = buffer.create(48) -- the bag the trailer hands out
        buffer.writeu32(b, 0x00, 0x037E818D) -- its model, 64 bits
        buffer.writeu32(b, 0x04, 0xCC8B2EC5)
        buffer.writeu32(b, 0x08, 0xF381087C)
        buffer.writeu32(b, 0x10, 0xFFFFFFFF)
        buffer.writeu32(b, 0x14, 0xFFFFFFFF)
        -- What the game gives for a bag from a car. By this it knows the bag as one of its own and moves the item itself; with
        -- 8BCE06CA, as vise-trailer has it, the bag is black and the game leaves the item alone.
        buffer.writeu32(b, 0x28, 0x49817119)
        N("ENTITY::_SET_EXTRA_ITEM_FOR_ENTITY", "h,buf,i32,i32->", job.t.h, b, 1, 0)
        N("INVENTORY::_SET_ITEM_FOR_ENTITY", "i32,h,buf->", -1, ped, buffer.create(16))
        return not fault and storage_task(ped, TAKE, nil, nil, not job.door)
    end
    if not ask() then
        say(T.still_in)
        return
    end
    local new = wait_for(ped, job.door and 10 or 5, new_bag)
    if type(new) ~= "table" and not fault then
        N("TASK::CLEAR_PED_TASKS", "h,b->", ped, true)
        wait(0.5)
        new = new_bag()
        if new then
            delete_bag(new.e)
        end
        say(T.still_in)
        return
    elseif fault then
        return
    end
    log("bag object at place " .. new.place .. " of the player")
    -- The game moves an item itself, always the one that has been in the trailer longest. Moving one here as well gave the
    -- player a second bag that nobody sees.
    local at, now, result = nil, nil, nil
    for _ = 1, 25 do
        local mine, rest = carried(), read_trunk(trunk.inv, trunk.r.guid)
        if fault then
            return
        end
        if mine and rest and mine.count == me.count + 1 and rest.count == trunk.count - 1 then
            for i = 1, #CARRY_SLOTS do
                if mine.bags[i] and not me.bags[i] then
                    at = i
                end
            end
            if at then
                now, result = rest, "ok"
                local came = nil
                for i = 1, #BAG_SLOTS do
                    if trunk.bags[i] and not rest.bags[i] then
                        came = i
                    end
                end
                log("the game moved the bag from place " .. tostring(came) .. " to place " .. at .. " of the player")
                wait(0.5)
                if came and job.any then
                    job.place = came -- both are taken: the order does not matter
                elseif came and came ~= job.place then
                    -- another one was chosen: change them over
                    mine = carried()
                    local _, back, r1 = move(mine, at, rest, came)
                    if r1 ~= "ok" then
                        say(T.other)
                        job.place = came
                    else
                        now, _, result = move(back, job.place, carried(), at)
                        if result ~= "ok" then
                            remove_bag(ped, new.e)
                            say(T.still_in)
                            return
                        end
                    end
                end
                break
            end
        end
        wait(0.2)
    end
    if not at then
        log("the game did not move the bag")
        at = me.bags[new.place] and free_place(me, #CARRY_SLOTS) or new.place
        now, _, result = move(trunk, job.place, me, at)
    end
    if result == "ok" then
        ours[new.e] = 0
        local mine = carried()
        if not mine or not mine.bags[at] or tied_to(new.e) ~= mine.bags[at].r.id then
            tie(new.e, at)
        else
            log("bag object already tied to its item")
        end
        hold(job.t, now)
        return true
    elseif not fault then
        remove_bag(ped, new.e)
        if result == "no plugin" then
            say(T.plugin, 10)
        elseif result == "refused" then
            say(T.still_in)
        end
    end
end

-- The first two of the list
function ACTIONS.fetch_all()
    for _ = 1, #CARRY_SLOTS do
        local trunk, me = trunk_of(job.t, true), carried()
        local place = trunk and first_bag(trunk)
        if fault or not place or not me or not free_place(me, #CARRY_SLOTS) then
            return
        end
        job.place, job.loot, job.any = place, trunk.bags[place].loot, true
        if not ACTIONS.fetch() then
            return
        end
        wait(0.5)
    end
end

-- Says in the log why there is a prompt or none, once per change
local told = ""
local function tell(why, detail)
    if why ~= told then
        told = why
        log("storage: " .. why .. (detail or ""))
    end
end

-- In a fight E and F stay the game's: no prompt then, and for a few seconds after (as in Running on Fumes).
local clock, danger_till, last_health = 0, 0, nil
local function fighting(ped, x, y, z)
    local health = N("ENTITY::GET_ENTITY_HEALTH", "h->i32", ped)
    if health and last_health and health < last_health then
        danger_till = math.max(danger_till, clock + 8)
    end
    last_health = health
    if N("PED::IS_PED_IN_MELEE_COMBAT", "h->b", ped) == true then
        danger_till = math.max(danger_till, clock + 2)
    elseif (N("PED::COUNT_PEDS_IN_COMBAT_WITH_TARGET_WITHIN_RADIUS", "h,v3,f32,i32->i32", ped, x, y, z, 12.0, 0) or 0) > 0 then
        danger_till = math.max(danger_till, clock + 4)
    end
    return clock < danger_till
end

-- Is the player at the back of a trailer? Several looks a second, so nothing is logged.
local function look_for_spot()
    local ped = player()
    if not ped or N("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, true, false, false) == true then
        tell("not on foot")
        return nil
    end
    local t = find_trailer(true)
    if not t then
        tell("no trailer near")
        return nil
    end
    local size = backs[t.model]
    if not size then
        local lo, hi = buffer.create(16), buffer.create(16)
        N("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", vise.mm3_64(t.model), lo, hi)
        if fault then
            return nil
        end
        size = { back = math.max(1, math.min(8, -buffer.readf32(lo, 4))), up = math.max(0.3, math.min(1.2, buffer.readf32(hi, 8) * 0.6)) }
        backs[t.model] = size
        log(string.format("%s: back %.2f m behind its middle, prompt %.2f m up", t.model, size.back, size.up))
    end
    local x, y, z = N("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", t.h, 0, -size.back, size.up)
    local px, py, pz = N("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if fault then
        return nil
    end
    local off = distance(px, py, 0, x, y, 0)
    local detail = string.format(" (%s, %.1f m from its back, %.1f m from its middle, %.1f m up)",
        t.model, off, t.far, pz - z)
    if off > REACH or math.abs(pz - z) > 2.5 then
        tell(off > REACH + 1 and "trailer near, player not at its back" or "player almost at the back", detail)
        return nil
    end
    -- She has to look at the trailer herself, at most 60 degrees past its middle
    local fx, fy = N("ENTITY::GET_ENTITY_FORWARD_VECTOR", "h->v3", ped)
    if fault then
        return nil
    end
    local mx, my = t.x - px, t.y - py
    local faces = fx * mx + fy * my > 0.5 * math.sqrt(mx * mx + my * my) * math.sqrt(fx * fx + fy * fy)
    if fighting(ped, px, py, pz) then
        tell("a fight, no prompt")
        return nil
    end
    local trunk = trunk_of(t, true)
    if not trunk then
        tell("trailer without a trunk", detail)
        return nil
    end
    local room = trunk.r.item == ITEM_SMALL and (settings[t.model] == UNLIMITED and #BAG_SLOTS or settings[t.model]) or SPACES[trunk.r.item] or 0
    if room == 0 then
        return nil
    end
    -- As at a car: the storage shows only while the flap is open. A trailer without one is always open.
    local has = soft("VEHICLE::_DOES_VEHICLE_HAVE_DOOR", "h,i32->b", t.h, FLAP)
    if has == nil then
        has = t.model == "quadtrailer"
    end
    local me, flap = carried(), flap_open(t.h)
    tell("prompt" .. (has and (flap and ", flap open" or ", flap shut") or ", no flap") .. (me and "" or ", but the player's own bag place was not found"), detail)
    return { t = t, x = x, y = y, z = z, back = size.back, trunk = trunk, me = me, room = room, flap = flap, open = flap or not has, door = has, faces = faces,
        -- at the others the game has a prompt of its own for it
        flap_key = has and t.model == "quadtrailer" }
end

local function choose(name, place)
    if spot and not wanted and not running and not fault then
        local bag = place and name == "fetch" and spot.trunk.bags[place]
        job = { t = spot.t, back = spot.back, door = spot.door, room = spot.room, place = place, loot = bag and bag.loot }
        wanted = name
        log("===== " .. name .. (place and " " .. place or "") .. " =====")
    end
end

-- What the menu and the screen say. The box is English for Russian and Chinese, see PANEL_ENGLISH.
local TEXTS = {
    ["en"] = {
        desc = "Stow stash bags in trailers, like in the trunk of a car.",
        quadtrailer = "Quad trailer: %d bags",
        trailersmall = "Small trailer: %d bags",
        trailerbox = "Box trailer: %d bags",
        trailerfood = "Food trailer: %d bags",
        trailerlivestock = "Livestock trailer: %d bags",
        room_desc = "Select, type a number from 1 to 100 and press Enter. From 101 on it's unlimited. More than 4 need the plugin from the download. Bags inside stay there.",
        typing_desc = "Type 1 to 100 with the number keys above the letters, 101 and more is unlimited. Enter saves, X clears it, up or down cancels.",
        reset = "Reset numbers",
        reset_desc = "Back to 8, 8, 12, 20 and 20 bags. The language stays.",
        quadtrailer_name = "Quad trailer",
        quadtrailer_max = "Quad trailer: unlimited",
        trailersmall_name = "Small trailer",
        trailersmall_max = "Small trailer: unlimited",
        trailerbox_name = "Box trailer",
        trailerbox_max = "Box trailer: unlimited",
        trailerfood_name = "Food trailer",
        trailerfood_max = "Food trailer: unlimited",
        trailerlivestock_name = "Livestock trailer",
        trailerlivestock_max = "Livestock trailer: unlimited",
        storage = "STORAGE",
        lower = "LOWER",
        raise = "RAISE",
        take2 = "TAKE STASH BAGS",
        take = "TAKE STASH BAG (%s)",
        stow2 = "STOW STASH BAGS",
        stow = "STOW STASH BAG (%s)",
        close = "CLOSE",
        items = "%s ITEMS",
        empty = "The trailer is empty and you're not carrying a bag.",
        full = "The trailer is full.",
        no_bag = "You're not carrying a bag.",
        two = "You're already carrying two bags.",
        still_in = "That didn't work. The bag is still in the trailer.",
        still_on = "That didn't work. You still have the bag.",
        gone = "That bag isn't there anymore.",
        other = "The game handed out a different bag.",
        plugin = "More than 4 bags only work with hitch-your-stash.asi in VISE's plugins folder.\nRestart the game after copying it there.",
        lost = "The mod can't find the bag again.\nBetter not save, and load your last save.",
        broken = "Something went wrong, the mod has switched itself off.\nBetter not save, and load your last save.",
        reload = "Bags in a trailer you don't own are lost when you load a save.\nMove them to your own car before you do.",
    },
    ["de"] = {
        desc = "Beutetaschen in Anhängern verstauen, wie im Kofferraum.",
        quadtrailer = "Quad-Anhänger: %d Taschen",
        trailersmall = "Kleiner Anhänger: %d Taschen",
        trailerbox = "Kofferanhänger: %d Taschen",
        trailerfood = "Imbissanhänger: %d Taschen",
        trailerlivestock = "Viehanhänger: %d Taschen",
        room_desc = "Auswählen, eine Zahl von 1 bis 100 eintippen, Enter. Ab 101 ist es unbegrenzt. Mehr als 4 brauchen das Plugin aus dem Download. Taschen, die drin sind, bleiben drin.",
        typing_desc = "Tippe 1 bis 100 mit den Zahlen über den Buchstaben, ab 101 unbegrenzt. Enter speichert, X löscht sie, hoch oder runter bricht ab.",
        reset = "Zahlen zurücksetzen",
        reset_desc = "Zurück auf 8, 8, 12, 20 und 20 Taschen. Die Sprache bleibt.",
        quadtrailer_name = "Quad-Anhänger",
        quadtrailer_max = "Quad-Anhänger: unbegrenzt",
        trailersmall_name = "Kleiner Anhänger",
        trailersmall_max = "Kleiner Anhänger: unbegrenzt",
        trailerbox_name = "Kofferanhänger",
        trailerbox_max = "Kofferanhänger: unbegrenzt",
        trailerfood_name = "Imbissanhänger",
        trailerfood_max = "Imbissanhänger: unbegrenzt",
        trailerlivestock_name = "Viehanhänger",
        trailerlivestock_max = "Viehanhänger: unbegrenzt",
        storage = "STAURAUM",
        lower = "ABSENKEN",
        raise = "ANHEBEN",
        take2 = "BEUTETASCHEN NEHMEN",
        take = "BEUTETASCHE NEHMEN (%s)",
        stow2 = "BEUTETASCHEN VERSTAUEN",
        stow = "BEUTETASCHE VERSTAUEN (%s)",
        close = "SCHLIESSEN",
        items = "%s TEILE",
        empty = "Der Anhänger ist leer, und du trägst keine Tasche.",
        full = "Der Anhänger ist voll.",
        no_bag = "Du trägst keine Tasche.",
        two = "Du trägst schon zwei Taschen.",
        still_in = "Das hat nicht geklappt. Die Tasche liegt noch im Anhänger.",
        still_on = "Das hat nicht geklappt. Du hast die Tasche noch.",
        gone = "Diese Tasche ist nicht mehr da.",
        other = "Das Spiel hat eine andere Tasche herausgegeben.",
        plugin = "Mehr als 4 Taschen gehen nur mit hitch-your-stash.asi im Ordner plugins von VISE.\nStarte das Spiel neu, nachdem du sie dorthin kopiert hast.",
        lost = "Die Mod findet die Tasche nicht wieder.\nSpeichere besser nicht und lade deinen letzten Spielstand.",
        broken = "Da ist etwas schiefgegangen, die Mod hat sich abgeschaltet.\nSpeichere besser nicht und lade deinen letzten Spielstand.",
        reload = "Taschen in einem fremden Anhänger gehen beim Neuladen verloren.\nLeg sie vorher in dein eigenes Auto.",
    },
    ["fr"] = {
        desc = "Ranger les sacs de butin dans les remorques, comme dans un coffre.",
        quadtrailer = "Remorque à quad : %d sacs",
        trailersmall = "Petite remorque : %d sacs",
        trailerbox = "Remorque fourgon : %d sacs",
        trailerfood = "Remorque snack : %d sacs",
        trailerlivestock = "Remorque à bétail : %d sacs",
        room_desc = "Sélectionne, tape un nombre de 1 à 100, puis Entrée. À partir de 101, c'est illimité. Au-delà de 4, il faut le plugin fourni. Les sacs déjà rangés restent en place.",
        typing_desc = "Tape de 1 à 100 avec les chiffres au-dessus des lettres, 101 et plus : illimité. Entrée enregistre, X efface, haut ou bas annule.",
        reset = "Réinitialiser les nombres",
        reset_desc = "Retour à 8, 8, 12, 20 et 20 sacs. La langue ne change pas.",
        quadtrailer_name = "Remorque à quad",
        quadtrailer_max = "Remorque à quad : illimité",
        trailersmall_name = "Petite remorque",
        trailersmall_max = "Petite remorque : illimité",
        trailerbox_name = "Remorque fourgon",
        trailerbox_max = "Remorque fourgon : illimité",
        trailerfood_name = "Remorque snack",
        trailerfood_max = "Remorque snack : illimité",
        trailerlivestock_name = "Remorque à bétail",
        trailerlivestock_max = "Remorque à bétail : illimité",
        storage = "RANGEMENT",
        lower = "ABAISSER",
        raise = "RELEVER",
        take2 = "PRENDRE LES SACS",
        take = "PRENDRE LE SAC (%s)",
        stow2 = "RANGER LES SACS",
        stow = "RANGER LE SAC (%s)",
        close = "FERMER",
        items = "%s OBJETS",
        empty = "La remorque est vide et tu ne portes pas de sac.",
        full = "La remorque est pleine.",
        no_bag = "Tu ne portes pas de sac.",
        two = "Tu portes déjà deux sacs.",
        still_in = "Ça n'a pas marché. Le sac est encore dans la remorque.",
        still_on = "Ça n'a pas marché. Tu as encore le sac.",
        gone = "Ce sac n'est plus là.",
        other = "Le jeu a donné un autre sac.",
        plugin = "Plus de 4 sacs : il faut hitch-your-stash.asi dans le dossier plugins de VISE.\nRedémarre le jeu après l'avoir copié.",
        lost = "Le mod ne retrouve pas le sac.\nMieux vaut ne pas sauvegarder et charger ta dernière partie.",
        broken = "Un problème est survenu, le mod s'est désactivé.\nMieux vaut ne pas sauvegarder et charger ta dernière partie.",
        reload = "Les sacs dans une remorque qui n'est pas à toi sont perdus au chargement.\nMets-les dans ta voiture avant de charger une partie.",
    },
    ["es"] = {
        desc = "Guarda las bolsas de botín en remolques, como en un maletero.",
        quadtrailer = "Remolque de quad: %d bolsas",
        trailersmall = "Remolque pequeño: %d bolsas",
        trailerbox = "Remolque cerrado: %d bolsas",
        trailerfood = "Remolque de comida: %d bolsas",
        trailerlivestock = "Remolque de ganado: %d bolsas",
        room_desc = "Selecciona, escribe un número del 1 al 100 y pulsa Intro. Desde 101 no hay límite. Más de 4 necesitan el plugin de la descarga. Las bolsas de dentro se quedan.",
        typing_desc = "Escribe de 1 a 100 con los números de encima de las letras; desde 101, sin límite. Intro guarda, X borra, arriba o abajo cancela.",
        reset = "Restablecer números",
        reset_desc = "Vuelve a 8, 8, 12, 20 y 20 bolsas. El idioma no cambia.",
        quadtrailer_name = "Remolque de quad",
        quadtrailer_max = "Remolque de quad: sin límite",
        trailersmall_name = "Remolque pequeño",
        trailersmall_max = "Remolque pequeño: sin límite",
        trailerbox_name = "Remolque cerrado",
        trailerbox_max = "Remolque cerrado: sin límite",
        trailerfood_name = "Remolque de comida",
        trailerfood_max = "Remolque de comida: sin límite",
        trailerlivestock_name = "Remolque de ganado",
        trailerlivestock_max = "Remolque de ganado: sin límite",
        storage = "MALETERO",
        lower = "BAJAR",
        raise = "SUBIR",
        take2 = "COGER LAS BOLSAS",
        take = "COGER BOLSA (%s)",
        stow2 = "GUARDAR LAS BOLSAS",
        stow = "GUARDAR BOLSA (%s)",
        close = "CERRAR",
        items = "%s OBJETOS",
        empty = "El remolque está vacío y no llevas ninguna bolsa.",
        full = "El remolque está lleno.",
        no_bag = "No llevas ninguna bolsa.",
        two = "Ya llevas dos bolsas.",
        still_in = "No ha funcionado. La bolsa sigue en el remolque.",
        still_on = "No ha funcionado. Todavía tienes la bolsa.",
        gone = "Esa bolsa ya no está.",
        other = "El juego ha entregado otra bolsa.",
        plugin = "Más de 4 bolsas solo funcionan con hitch-your-stash.asi en la carpeta plugins de VISE.\nReinicia el juego después de copiarlo.",
        lost = "El mod no encuentra la bolsa.\nMejor no guardes y carga tu última partida.",
        broken = "Algo ha fallado y el mod se ha desactivado.\nMejor no guardes y carga tu última partida.",
        reload = "Las bolsas en un remolque ajeno se pierden al cargar partida.\nPásalas a tu coche antes de cargar.",
    },
    ["it"] = {
        desc = "Riponi le borse del bottino nei rimorchi, come in un bagagliaio.",
        quadtrailer = "Rimorchio per quad: %d borse",
        trailersmall = "Rimorchio piccolo: %d borse",
        trailerbox = "Rimorchio chiuso: %d borse",
        trailerfood = "Rimorchio ristoro: %d borse",
        trailerlivestock = "Rimorchio bestiame: %d borse",
        room_desc = "Seleziona, scrivi un numero da 1 a 100 e premi Invio. Da 101 in poi è illimitato. Oltre 4 serve il plugin incluso nel download. Le borse già dentro restano lì.",
        typing_desc = "Scrivi da 1 a 100 con i numeri sopra le lettere, da 101 illimitato. Invio salva, X cancella, su o giù annulla.",
        reset = "Ripristina i numeri",
        reset_desc = "Torna a 8, 8, 12, 20 e 20 borse. La lingua resta.",
        quadtrailer_name = "Rimorchio per quad",
        quadtrailer_max = "Rimorchio per quad: illimitato",
        trailersmall_name = "Rimorchio piccolo",
        trailersmall_max = "Rimorchio piccolo: illimitato",
        trailerbox_name = "Rimorchio chiuso",
        trailerbox_max = "Rimorchio chiuso: illimitato",
        trailerfood_name = "Rimorchio ristoro",
        trailerfood_max = "Rimorchio ristoro: illimitato",
        trailerlivestock_name = "Rimorchio bestiame",
        trailerlivestock_max = "Rimorchio bestiame: illimitato",
        storage = "DEPOSITO",
        lower = "ABBASSA",
        raise = "SOLLEVA",
        take2 = "PRENDI LE BORSE",
        take = "PRENDI BORSA (%s)",
        stow2 = "RIPONI LE BORSE",
        stow = "RIPONI BORSA (%s)",
        close = "CHIUDI",
        items = "%s OGGETTI",
        empty = "Il rimorchio è vuoto e non porti nessuna borsa.",
        full = "Il rimorchio è pieno.",
        no_bag = "Non porti nessuna borsa.",
        two = "Porti già due borse.",
        still_in = "Non ha funzionato. La borsa è ancora nel rimorchio.",
        still_on = "Non ha funzionato. Hai ancora la borsa.",
        gone = "Quella borsa non c'è più.",
        other = "Il gioco ha dato un'altra borsa.",
        plugin = "Più di 4 borse funzionano solo con hitch-your-stash.asi nella cartella plugins di VISE.\nRiavvia il gioco dopo averlo copiato.",
        lost = "La mod non trova più la borsa.\nMeglio non salvare e caricare l'ultimo salvataggio.",
        broken = "Qualcosa è andato storto, la mod si è disattivata.\nMeglio non salvare e caricare l'ultimo salvataggio.",
        reload = "Le borse in un rimorchio non tuo vanno perse quando carichi una partita.\nSpostale nella tua auto prima di caricare.",
    },
    ["pt-BR"] = {
        desc = "Guarde as bolsas de saque em reboques, como em um porta-malas.",
        quadtrailer = "Reboque de quadriciclo: %d bolsas",
        trailersmall = "Reboque pequeno: %d bolsas",
        trailerbox = "Reboque baú: %d bolsas",
        trailerfood = "Trailer de comida: %d bolsas",
        trailerlivestock = "Reboque de gado: %d bolsas",
        room_desc = "Selecione, digite um número de 1 a 100 e aperte Enter. A partir de 101 é ilimitado. Mais de 4 precisam do plugin do download. As bolsas de dentro ficam lá.",
        typing_desc = "Digite de 1 a 100 com os números acima das letras; de 101 em diante, ilimitado. Enter salva, X apaga, para cima ou para baixo cancela.",
        reset = "Redefinir números",
        reset_desc = "Volta para 8, 8, 12, 20 e 20 bolsas. O idioma não muda.",
        quadtrailer_name = "Reboque de quadriciclo",
        quadtrailer_max = "Reboque de quadriciclo: ilimitado",
        trailersmall_name = "Reboque pequeno",
        trailersmall_max = "Reboque pequeno: ilimitado",
        trailerbox_name = "Reboque baú",
        trailerbox_max = "Reboque baú: ilimitado",
        trailerfood_name = "Trailer de comida",
        trailerfood_max = "Trailer de comida: ilimitado",
        trailerlivestock_name = "Reboque de gado",
        trailerlivestock_max = "Reboque de gado: ilimitado",
        storage = "PORTA-MALAS",
        lower = "BAIXAR",
        raise = "LEVANTAR",
        take2 = "PEGAR AS BOLSAS",
        take = "PEGAR BOLSA (%s)",
        stow2 = "GUARDAR AS BOLSAS",
        stow = "GUARDAR BOLSA (%s)",
        close = "FECHAR",
        items = "%s ITENS",
        empty = "O reboque está vazio e você não está carregando nenhuma bolsa.",
        full = "O reboque está cheio.",
        no_bag = "Você não está carregando nenhuma bolsa.",
        two = "Você já está carregando duas bolsas.",
        still_in = "Não funcionou. A bolsa ainda está no reboque.",
        still_on = "Não funcionou. Você ainda está com a bolsa.",
        gone = "Essa bolsa não está mais lá.",
        other = "O jogo entregou outra bolsa.",
        plugin = "Mais de 4 bolsas só funcionam com hitch-your-stash.asi na pasta plugins do VISE.\nReinicie o jogo depois de copiar.",
        lost = "O mod não encontra mais a bolsa.\nMelhor não salvar e carregar o último jogo salvo.",
        broken = "Algo deu errado, o mod se desativou.\nMelhor não salvar e carregar o último jogo salvo.",
        reload = "As bolsas em um reboque que não é seu se perdem ao carregar o jogo.\nPasse-as para o seu carro antes de carregar.",
    },
    ["pl"] = {
        desc = "Chowaj torby z łupem w przyczepach jak w bagażniku.",
        quadtrailer = "Przyczepa na quada, liczba toreb: %d",
        trailersmall = "Mała przyczepa, liczba toreb: %d",
        trailerbox = "Przyczepa zamknięta, liczba toreb: %d",
        trailerfood = "Przyczepa gastronomiczna, liczba toreb: %d",
        trailerlivestock = "Przyczepa na bydło, liczba toreb: %d",
        room_desc = "Wybierz, wpisz liczbę od 1 do 100 i naciśnij Enter. Od 101 nie ma limitu. Powyżej 4 potrzebna jest wtyczka z paczki. Torby w środku zostają.",
        typing_desc = "Wpisz od 1 do 100 cyframi nad literami, od 101 bez limitu. Enter zapisuje, X usuwa, w górę lub w dół anuluje.",
        reset = "Przywróć liczby",
        reset_desc = "Powrót do 8, 8, 12, 20 i 20 toreb. Język zostaje.",
        quadtrailer_name = "Przyczepa na quada",
        quadtrailer_max = "Przyczepa na quada: bez limitu",
        trailersmall_name = "Mała przyczepa",
        trailersmall_max = "Mała przyczepa: bez limitu",
        trailerbox_name = "Przyczepa zamknięta",
        trailerbox_max = "Przyczepa zamknięta: bez limitu",
        trailerfood_name = "Przyczepa gastronomiczna",
        trailerfood_max = "Przyczepa gastronomiczna: bez limitu",
        trailerlivestock_name = "Przyczepa na bydło",
        trailerlivestock_max = "Przyczepa na bydło: bez limitu",
        storage = "SCHOWEK",
        lower = "OPUSC",
        raise = "PODNIES",
        take2 = "WEZ TORBY",
        take = "WEZ TORBE (%s)",
        stow2 = "SCHOWAJ TORBY",
        stow = "SCHOWAJ TORBE (%s)",
        close = "ZAMKNIJ",
        items = "%s SZT.",
        empty = "Przyczepa jest pusta, a ty nie niesiesz żadnej torby.",
        full = "Przyczepa jest pełna.",
        no_bag = "Nie niesiesz żadnej torby.",
        two = "Niesiesz już dwie torby.",
        still_in = "Nie udało się. Torba nadal jest w przyczepie.",
        still_on = "Nie udało się. Nadal masz torbę.",
        gone = "Tej torby już tam nie ma.",
        other = "Gra wydała inną torbę.",
        plugin = "Więcej niż 4 torby działają tylko z hitch-your-stash.asi w folderze plugins VISE.\nPo skopiowaniu uruchom grę ponownie.",
        lost = "Mod nie może znaleźć torby.\nLepiej nie zapisuj i wczytaj ostatni zapis.",
        broken = "Coś poszło nie tak, mod się wyłączył.\nLepiej nie zapisuj i wczytaj ostatni zapis.",
        reload = "Torby w cudzej przyczepie przepadają po wczytaniu gry.\nPrzełóż je do swojego auta przed wczytaniem.",
    },
    ["ru"] = {
        desc = "Сумки с добычей в прицепах, как в багажнике.",
        quadtrailer = "Прицеп для квадроцикла, сумок: %d",
        trailersmall = "Малый прицеп, сумок: %d",
        trailerbox = "Прицеп-фургон, сумок: %d",
        trailerfood = "Прицеп-закусочная, сумок: %d",
        trailerlivestock = "Прицеп для скота, сумок: %d",
        room_desc = "Выберите, введите число от 1 до 100, Enter. От 101 без ограничений. Больше 4 только с плагином. Сумки внутри останутся.",
        typing_desc = "Введите 1–100 цифрами над буквами, от 101 без ограничений. Enter: сохранить, X: стереть, вверх/вниз: отмена.",
        reset = "Сбросить числа",
        reset_desc = "Снова 8, 8, 12, 20 и 20 сумок. Язык не изменится.",
        quadtrailer_name = "Прицеп для квадроцикла",
        quadtrailer_max = "Прицеп для квадроцикла: без ограничений",
        trailersmall_name = "Малый прицеп",
        trailersmall_max = "Малый прицеп: без ограничений",
        trailerbox_name = "Прицеп-фургон",
        trailerbox_max = "Прицеп-фургон: без ограничений",
        trailerfood_name = "Прицеп-закусочная",
        trailerfood_max = "Прицеп-закусочная: без ограничений",
        trailerlivestock_name = "Прицеп для скота",
        trailerlivestock_max = "Прицеп для скота: без ограничений",
    },
    ["tr"] = {
        desc = "Ganimet çantalarını bagaj gibi römorklara koy.",
        quadtrailer = "ATV römorku: %d çanta",
        trailersmall = "Küçük römork: %d çanta",
        trailerbox = "Kapalı römork: %d çanta",
        trailerfood = "Yemek römorku: %d çanta",
        trailerlivestock = "Hayvan römorku: %d çanta",
        room_desc = "Seç, 1 ile 100 arası bir sayı yaz, Enter'a bas. 101 ve üzeri sınırsızdır. 4'ten fazlası için indirmedeki eklenti gerekir. İçerideki çantalar kalır.",
        typing_desc = "Harflerin üstündeki rakamlarla 1-100 yaz, 101 ve üzeri sınırsız. Enter kaydeder, X siler, yukarı veya aşağı iptal eder.",
        reset = "Sayıları sıfırla",
        reset_desc = "8, 8, 12, 20 ve 20 çantaya döner. Dil değişmez.",
        quadtrailer_name = "ATV römorku",
        quadtrailer_max = "ATV römorku: sınırsız",
        trailersmall_name = "Küçük römork",
        trailersmall_max = "Küçük römork: sınırsız",
        trailerbox_name = "Kapalı römork",
        trailerbox_max = "Kapalı römork: sınırsız",
        trailerfood_name = "Yemek römorku",
        trailerfood_max = "Yemek römorku: sınırsız",
        trailerlivestock_name = "Hayvan römorku",
        trailerlivestock_max = "Hayvan römorku: sınırsız",
        storage = "BAGAJ",
        lower = "INDIR",
        raise = "KALDIR",
        take2 = "CANTALARI AL",
        take = "CANTAYI AL (%s)",
        stow2 = "CANTALARI KOY",
        stow = "CANTAYI KOY (%s)",
        close = "KAPAT",
        items = "%s ESYA",
        empty = "Römork boş ve üzerinde çanta yok.",
        full = "Römork dolu.",
        no_bag = "Üzerinde çanta yok.",
        two = "Zaten iki çanta taşıyorsun.",
        still_in = "Olmadı. Çanta hala römorkta.",
        still_on = "Olmadı. Çanta hala sende.",
        gone = "O çanta artık orada değil.",
        other = "Oyun başka bir çanta verdi.",
        plugin = "4'ten fazla çanta için VISE'ın plugins klasöründe hitch-your-stash.asi gerekir.\nKopyaladıktan sonra oyunu yeniden başlat.",
        lost = "Mod çantayı bulamıyor.\nKaydetme ve son kaydını yükle.",
        broken = "Bir şeyler ters gitti, mod kendini kapattı.\nKaydetme ve son kaydını yükle.",
        reload = "Sana ait olmayan römorktaki çantalar, kayıt yüklenince kaybolur.\nYüklemeden önce onları kendi arabana koy.",
    },
    ["zh-CN"] = {
        desc = "像后备箱一样，把赃物袋放进拖车。",
        quadtrailer = "沙滩车拖车：%d 个袋子",
        trailersmall = "小型拖车：%d 个袋子",
        trailerbox = "厢式拖车：%d 个袋子",
        trailerfood = "餐饮拖车：%d 个袋子",
        trailerlivestock = "牲畜拖车：%d 个袋子",
        room_desc = "选择后输入 1 到 100 的数字并按回车。101 及以上为无限制。超过 4 个需要下载包中的插件。已放入的袋子会保留。",
        typing_desc = "用字母上方的数字键输入 1 到 100，101 及以上为无限制。回车保存，X 键清除，上下方向键取消。",
        reset = "重置数量",
        reset_desc = "恢复为 8、8、12、20、20 个袋子。语言不变。",
        quadtrailer_name = "沙滩车拖车",
        quadtrailer_max = "沙滩车拖车：无限制",
        trailersmall_name = "小型拖车",
        trailersmall_max = "小型拖车：无限制",
        trailerbox_name = "厢式拖车",
        trailerbox_max = "厢式拖车：无限制",
        trailerfood_name = "餐饮拖车",
        trailerfood_max = "餐饮拖车：无限制",
        trailerlivestock_name = "牲畜拖车",
        trailerlivestock_max = "牲畜拖车：无限制",
    },
    ["zh-TW"] = {
        desc = "像後車廂一樣，把贓物袋放進拖車。",
        quadtrailer = "沙灘車拖車：%d 個袋子",
        trailersmall = "小型拖車：%d 個袋子",
        trailerbox = "廂式拖車：%d 個袋子",
        trailerfood = "餐飲拖車：%d 個袋子",
        trailerlivestock = "牲畜拖車：%d 個袋子",
        room_desc = "選擇後輸入 1 到 100 的數字並按 Enter。101 以上為無限制。超過 4 個需要下載包中的外掛。已放入的袋子會保留。",
        typing_desc = "用字母上方的數字鍵輸入 1 到 100，101 以上為無限制。Enter 儲存，X 鍵清除，上下方向鍵取消。",
        reset = "重設數量",
        reset_desc = "恢復為 8、8、12、20、20 個袋子。語言不變。",
        quadtrailer_name = "沙灘車拖車",
        quadtrailer_max = "沙灘車拖車：無限制",
        trailersmall_name = "小型拖車",
        trailersmall_max = "小型拖車：無限制",
        trailerbox_name = "廂式拖車",
        trailerbox_max = "廂式拖車：無限制",
        trailerfood_name = "餐飲拖車",
        trailerfood_max = "餐飲拖車：無限制",
        trailerlivestock_name = "牲畜拖車",
        trailerlivestock_max = "牲畜拖車：無限制",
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
-- The font on the screen has 122 letters: no Cyrillic, no Chinese (English there), and not every accent (plain letters there).
local PANEL_ENGLISH = { ["ru"] = true, ["zh-CN"] = true, ["zh-TW"] = true }
local PLAIN = { ["Ã"] = "A", ["Í"] = "I", ["Ó"] = "O", ["Ö"] = "Oe", ["Ü"] = "Ue", ["á"] = "a", ["ã"] = "a", ["ê"] = "e", ["í"] = "i", ["ó"] = "o", ["ù"] = "u", ["ú"] = "u", ["Ą"] = "A", ["ą"] = "a", ["ć"] = "c", ["ę"] = "e", ["ğ"] = "g", ["İ"] = "I", ["ı"] = "i", ["ł"] = "l", ["ś"] = "s", ["ş"] = "s", ["ź"] = "z", ["ż"] = "z", ["Ç"] = "C", ["ñ"] = "n", ["ń"] = "n", ["ò"] = "o", ["ß"] = "ss" }

local M = TEXTS["en"] -- the menu

local function one_of(values, value)
    return table.find(values, value) ~= nil
end

local function clamp(n)
    return math.max(1, math.min(UNLIMITED, n))
end

local function load_settings()
    local ok, text = pcall(vise.storage.get, "settings")
    for k, v in string.gmatch(ok and type(text) == "string" and text or "", "([%a_]+)=([^;]*);") do
        if k == "language" and one_of(LANGUAGES, v) then
            settings.language = v
        elseif ROOM[k] and string.match(v, "^%d+$") then
            settings[k] = clamp(tonumber(v))
        end
    end
end

local function save_settings()
    local parts = { "language=" .. settings.language .. ";" }
    for _, model in ipairs(MODELS) do
        parts[#parts + 1] = string.format("%s=%d;", model, settings[model])
    end
    pcall(vise.storage.set, "settings", table.concat(parts))
end

local function game_language()
    local hash = soft("LOCALIZATION::GET_CURRENT_LANGUAGE", "->u32")
    for _, code in ipairs(LANGUAGES) do
        for _, name in ipairs(GAME_LANGUAGES[code] or {}) do
            if vise.joaat(name) == hash then
                return code
            end
        end
    end
    return "en"
end

local function apply_language()
    local code = settings.language == "auto" and game_language() or settings.language
    M, T = TEXTS[code], {}
    for k, v in pairs(PANEL_ENGLISH[code] and TEXTS["en"] or M) do
        T[k] = string.gsub(v, "[\194-\244][\128-\191]*", PLAIN)
    end
    return code
end
T = TEXTS["en"] -- until the menu is there: the game cannot be asked yet while this file loads

-- Once ever, at the first bag that goes in: the game drops what is in a vehicle that is not the player's when a save is
-- loaded. Bags in the trunk of a car found on the street go the same way without any mod.
function reload_hint()
    local ok, shown = pcall(vise.storage.get, "hint")
    if ok and shown == "shown" then
        return
    end
    pcall(vise.storage.set, "hint", "shown")
    say(T.reload, 8)
end

local function worth_text(bag)
    if not bag.worth or bag.worth == 0 then
        return string.format(T.items, string.format("%.0f", bag.units))
    end
    local text, n = string.format("%.0f", bag.worth), 1
    while n > 0 do
        text, n = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
    end
    return "$" .. text
end

-- What is drawn looks like the game's own prompts: a white key, then the words; in the list a line with a dot for each row.
local Draw = UIKit.draw
local WHITE, INK, TEAL, DARK = { 249, 249, 249, 1 }, { 12, 12, 14, 1 }, { 40, 224, 200, 1 }, { 14, 20, 24, 0.8 }
local FLAP_KEY = "F" -- as at the game's own trailers
local function faded(color, a)
    return { color[1], color[2], color[3], color[4] * a }
end

local function draw_words(text, x, y, size, a)
    Draw.text(text, x + 2, y + 2, { size = size, face = "heavy", color = { 0, 0, 0, 0.75 * a } })
    Draw.text(text, x, y, { size = size, face = "heavy", color = faded(WHITE, a) })
end

local function draw_key(letter, x, y)
    Draw.round_rect(x, y, 34, 34, 6, WHITE)
    if letter == "SPACE" then
        Draw.rect(x + 8, y + 20, 18, 3, INK)
        Draw.rect(x + 8, y + 15, 3, 6, INK)
        Draw.rect(x + 23, y + 15, 3, 6, INK)
    else
        Draw.text(letter, x + 17, y + 3, { size = 24, face = "heavy", color = INK, align = "center" })
    end
end

-- The game's sign for a stash bag: a small teal bag on a dark disc
local function draw_bag(x, y, a)
    Draw.shape("circle", x, y, 32, 32, faded(DARK, a))
    Draw.shape("ring", x + 10, y + 6, 12, 14, faded(TEAL, a))
    Draw.round_rect(x + 6, y + 13, 20, 11, 3, faded(TEAL, a))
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
    return sx * Draw.width(), sy * Draw.height(), sx > 0.2 and sx < 0.8 and sy > 0.1 and sy < 0.95
end

-- The prompt is there while the player stands at the back, looks at it and is left alone.
local function prompt_place()
    if not spot or not spot.faces or wanted or running or fault or UIKit.busy() or vise.input.is_down("TAB") == true then
        return nil
    end
    local x, y, seen = screen_place()
    if not seen then
        return nil
    end
    return x, y
end

local function draw_prompt()
    local x, y = prompt_place()
    if not x then
        return
    end
    x = x - 110
    if spot.open then
        draw_key("E", x, y)
        draw_words(string.format(spot.room == #BAG_SLOTS and "%s (%d)" or "%s (%d/%d)", T.storage, spot.trunk.count, spot.room), x + 48, y + 2, 28, 1)
        y = y + 44
    end
    if spot.flap_key then
        draw_key(FLAP_KEY, x, y)
        draw_words(spot.flap and T.raise or T.lower, x + 48, y + 2, 28, 1)
    end
end
UIKit.hud(draw_prompt)

-- The list: W and S or the arrows choose, Space (as in the game's list), E or Enter picks, Backspace closes. The kit keeps the game's own
-- controls still.
UIKit.input.bind("accept", { "RETURN", "SPACE", "E" })
UIKit.input.bind("alt", {})
UIKit.input.bind("up", { "UP", "W" })
UIKit.input.bind("down", { "DOWN", "S" })
UIKit.input.bind("tab_right", {})
local SHOWN = 5
local list = { rows = {}, at = 1 }

function list.update(self)
    local input = UIKit.input
    if not spot or fault or input.pressed("back") then
        return false
    end
    if input.pressed("up") then
        self.at = (self.at - 2) % #self.rows + 1
    elseif input.pressed("down") then
        self.at = self.at % #self.rows + 1
    elseif input.pressed("accept") then
        local row = self.rows[self.at]
        if row.action then
            choose(row.action, row.place)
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
    x = math.max(40, math.min(Draw.width() - 520, x - 110))
    y = math.max(60, math.min(Draw.height() - 60 - SHOWN * 42, y - 60))
    local first = math.max(1, math.min(self.at - 2, #self.rows - SHOWN + 1))
    local last = math.min(#self.rows, first + SHOWN - 1)
    Draw.rect(x + 15, y + 17, 4, (last - first) * 42, faded(WHITE, 0.55))
    for i = first, last do
        local ry, row = y + (i - first) * 42, self.rows[i]
        local a = i == self.at and 1 or i == last and i < #self.rows and 0.35 or 0.9 -- more below
        if i == self.at then
            draw_key("SPACE", x, ry)
        else
            Draw.shape("circle", x + 10, ry + 10, 14, 14, faded(WHITE, a))
        end
        local in_by = i == self.at and 0 or 6
        if row.action then
            draw_bag(x + 48 + in_by, ry + 1, a)
        end
        draw_words(row.text, x + 88 + in_by, ry + (i == self.at and 2 or 4), i == self.at and 28 or 25, a)
    end
end

local function open_list()
    local rows = {}
    local carries = spot.me and spot.me.count or 0
    local free = spot.room - spot.trunk.count
    if carries >= 2 and free >= 2 then
        rows[1] = { text = T.stow2, action = "stow_all" }
    end
    for i = 1, #CARRY_SLOTS do
        local bag = spot.me and spot.me.bags[i]
        if bag and free > 0 then
            rows[#rows + 1] = { text = string.format(T.stow, worth_text(bag)), action = "stow", place = i }
        end
    end
    if carries == 0 and spot.trunk.count >= 2 then
        rows[#rows + 1] = { text = T.take2, action = "fetch_all" }
    end
    for i = 1, #BAG_SLOTS do
        local bag = spot.trunk.bags[i]
        if bag and carries < #CARRY_SLOTS then
            rows[#rows + 1] = { text = string.format(T.take, worth_text(bag)), action = "fetch", place = i }
        end
    end
    rows[#rows + 1] = { text = T.close }
    list.rows, list.at = rows, 1
    UIKit.focus(list)
end

-- E also talks and punches, F gets into cars: not while the prompt is there, not until the key is let go, and not while a bag
-- is on its way.
local QUIET = { 0x7DCA9C75, 0xB73BCA77, 0xF19BE385, 0xB2F377E8, vise.joaat("INPUT_MELEE_ATTACK_LIGHT"),
    vise.joaat("INPUT_MELEE_ATTACK_HEAVY"), vise.joaat("INPUT_MELEE_GRAPPLE") }
local QUIET_FLAP = { 0xCEFD9220, vise.joaat("INPUT_ENTER") }
local key_down = false -- E or F was pressed for the prompt and is not up yet
local block_left = 0

local function storage_keys(dt)
    local x = prompt_place()
    block_left = math.max(0, block_left - dt)
    if key_down then
        if vise.input.is_down("E") == true or vise.input.is_down(FLAP_KEY) == true then
            block_left = 0.3
        else
            key_down = false
        end
    end
    if x or running or wanted or (spot and UIKit.busy()) or key_down or block_left > 0 then
        for _, action in ipairs(QUIET) do
            N("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, action, false)
        end
        if key_down or block_left > 0 or running or (spot and spot.flap_key) then
            for _, action in ipairs(QUIET_FLAP) do
                N("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, action, false)
            end
        end
    end
    if not x then
        return
    end
    if spot.flap_key and vise.input.just_pressed(FLAP_KEY) then
        key_down, block_left = true, 0.3
        choose("flap")
    elseif spot.open and vise.input.just_pressed("E") then
        key_down, block_left = true, 0.3
        local carries = spot.me and spot.me.count or 0
        if carries == 1 and spot.trunk.count == 0 then
            choose("stow", first_bag(spot.me))
        elseif carries == 0 and spot.trunk.count == 0 then
            say(T.empty)
        else
            open_list()
        end
    end
end

vise.on_tick(function(dt)
    if vise.native.available() then
        clock = clock + dt
        storage_keys(dt)
        draw_message(dt)
        UIKit.tick(dt)
    end
end)

local bridge = MenuBridge.new()
local page = nil

local typing = nil -- the row a number is typed in now: { id, text }

local function row_label(id)
    if typing and typing.id == id then
        return M[id .. "_name"] .. ": " .. typing.text .. "_"
    end
    if id == "language" then
        -- starts with the English word, so that it is found again after a wrong pick
        local auto = settings.language == "auto"
        return "Language: " .. (auto and "Auto (" .. LANGUAGE_NAMES[game_language()] .. ")" or LANGUAGE_NAMES[settings.language])
    end
    if settings[id] == UNLIMITED then
        return M[id .. "_max"]
    end
    return ROOM[id] and string.format(M[id], settings[id]) or M[id]
end

local function row_text(id)
    if typing and typing.id == id then
        return M.typing_desc
    end
    return id == "language" and "Select for the next language. Auto uses the game's language." or M[id == "reset" and "reset_desc" or "room_desc"]
end

local ROWS = { "quadtrailer", "trailersmall", "trailerbox", "trailerfood", "trailerlivestock", "reset", "language" }

local function refresh_menu()
    page.description = M.desc
    local items = page._items_by_id -- menu_bridge has no function for changing a description
    for _, id in ipairs(ROWS) do
        page:set_label(id, row_label(id))
        if items and items[id] then
            items[id].description = row_text(id)
        end
    end
    bridge:sync(true)
end

local function next_of(values, value)
    return values[(table.find(values, value) or 0) % #values + 1]
end

-- A number is typed right in its row of the menu, which has no text field for other mods. The VISE menu goes on listening to
-- the keys: what it reports meanwhile, or right after, does not count, or the Enter would start it all again. The pad numbers
-- work the menu itself and are left alone.
local deaf_till = 0

-- Only keys count here: the game turns some of them into buttons of a pad as well, and those must not end the typing.
local TYPING_ENDS = { "UP", "DOWN", "BACK", "INSERT", "F4", "NUMPAD0", "NUMPAD2", "NUMPAD8" } -- the menu's own keys

-- A screen of the kit that shows nothing: the game does not get the keys then
local field = { update = function() return typing ~= nil end, draw = function() end }

local function type_number(id)
    typing = { id = id, text = "", idle = 0 }
    UIKit.focus(field)
    refresh_menu()
end

local function end_typing(save, why)
    local n = save and tonumber(typing.text)
    log("typed '" .. typing.text .. "' for " .. typing.id .. ", ended by " .. why)
    if n then
        settings[typing.id] = clamp(n)
        save_settings()
    end
    typing, deaf_till = nil, clock + 0.7
    refresh_menu()
end

local function typing_keys(dt)
    typing.idle = typing.idle + dt
    for i = 0, 9 do
        if vise.input.just_pressed(tostring(i)) and #typing.text < 3 then
            typing.text, typing.idle = typing.text .. i, 0
            refresh_menu()
        end
    end
    if vise.input.just_pressed("X") then -- the VISE menu has no use for this key; Backspace leaves its page
        typing.text, typing.idle = "", 0
        refresh_menu()
    elseif vise.input.just_pressed("RETURN") then
        return end_typing(true, "RETURN")
    end
    for _, key in ipairs(TYPING_ENDS) do
        if vise.input.just_pressed(key) then
            return end_typing(false, key)
        end
    end
    if typing.idle > 15 then
        end_typing(false, "waiting")
    end
end

local function pick(id)
    if typing or UIKit.busy() or clock < deaf_till then
        return
    end
    if id == "language" then
        settings.language = next_of(LANGUAGES, settings.language)
        apply_language()
    elseif id == "reset" then
        for model, room in pairs(ROOM) do
            settings[model] = room
        end
    else
        type_number(id)
        return
    end
    save_settings()
    refresh_menu()
end

local function build_menu()
    load_settings()
    log("language " .. apply_language())
    page = bridge:add_menu("hitch_your_stash", "Hitch Your Stash", M.desc)
    for _, id in ipairs(ROWS) do
        page:add_action(id, row_label(id), row_text(id), function()
            pick(id)
        end)
    end
    bridge:sync(true)
end

local poll_timer = 0

vise.on_tick(function(dt)
    if not vise.native.available() then
        return
    end
    if not page then
        build_menu()
    end
    poll_timer = poll_timer + dt
    if poll_timer >= 0.1 then
        poll_timer = 0
        bridge:poll()
    end
    if typing then
        typing_keys(dt)
    end
    for _ = 1, math.min(#lines, LINES_PER_TICK) do
        vise.log("hitch_your_stash: " .. table.remove(lines, 1))
    end
    if running then
        quiet = quiet + dt
        if quiet > 10 and not fault then
            fault = true
            running = false
            say(T.broken, 12)
        end
    end
end)

-- The actions run in a handler of their own, so that they can wait while the others go on.
local look_timer, mend_timer = 0, 0
vise.on_tick(function(dt)
    if wanted and not fault then
        local name = wanted
        wanted = nil
        running = true
        quiet = 0
        ACTIONS[name]()
        if places_now() and places_now() > LISTS[1] then
            gate(false)
        end
        spot = nil
        running = false
    elseif page and not fault then
        look_timer = look_timer + dt
        if look_timer >= 0.25 then
            look_timer = 0
            spot = look_for_spot()
        end
        mend_timer = mend_timer + dt
        if mend_timer >= 0.5 then
            mend_timer = 0
            mend_ties()
        end
    end
end)
log("1.0.0 loaded")
