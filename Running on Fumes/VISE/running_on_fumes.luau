-- Running on Fumes 1.0.3 for VISE (Luau, GTA VI 1.0.2.1)
--
--   Hold E (D-pad right) : refuel a boat or seaplane at a marina, a plane at an airfield, a helicopter at an airfield, at a helipad or
--                          next to the pumps of a marina, sitting in it or standing next to it. Or pour a gas can into the vehicle next to you.
--   Hold H (D-pad left)  : buy or refill a gas can, on foot at a gas station, marina or airfield
--   Delete               : waypoint to the nearest marina, airfield and gas station, one after the other
--
-- Keys, prices, map icons and language are set in the VISE menu under Extensions.
--
-- Install: copy this file and the folder "running_on_fumes" (the map icons) to the "scripts" folder of VISE. Needs ui_kit.luau,
-- menu_bridge.luau and game_ui.luau in scripts/lib (part of VISE).
--
-- Credits: marinas, airfields and helipads were measured in the game. The gas stations come from the place catalog of VISE (MIT), which
-- is based on github.com/shyncf-source/gta6-runtime-hashes.

local UIKit = require("ui_kit")
local MenuBridge = require("menu_bridge")
local GameUI = require("game_ui")

local FILL_S = 10 -- seconds for a whole tank at a pump
local CAN_L = 20 -- litres in a full can
local STILL_S = 0.7 -- a vehicle has to stand this long before anything is offered
local CAN_S = 4 -- seconds to pour a whole can
local HOLD_BUY_S = 0.8
local BUY_M = 25 -- how near to the middle of a gas station a can is offered
local PRICE = { boat = 90, heli = 160, plane = 220 } -- whole tank
local CAN_NEW, CAN_REFILL = 40, 15
local WALLET, BANK = 0x96F2DE61, 0x545AA73A
local FUELCAN = 0xA2FB1CAE -- weaponspec_tool_fuelcan_default, the game's "Gas Can"
-- What the game may call the can in the hand; a name met after buying one is added.
local CAN_NAMES = { [FUELCAN] = true, [0x018F98F8] = true, [0x34A67B97] = true }

local PUMP = "0x7DB8C4D4A2163E56" -- vise-validate: model-hash (marina_gaspump_01a)
-- Measured in the game. north: how far it reaches to the north and south, if that is less; factor: what fuel costs there;
-- sea: for seaplanes; pad: a heliport
local AIRFIELDS = { -- x, y, radius, name
    { -7191.6, 3474.5, 50, "Wild Hog Airfield" }, -- hangars
    { -7319.3, 3223.8, 50, "Wild Hog Airfield", pad = true }, -- heliport
    { -4397.4, 4045.1, 150, "Ambrosia Aviators", north = 50 }, -- west hangars, a long row from west to east
    { -4040.1, 4063.8, 50, "Ambrosia Aviators" }, -- east hangars
    { -4469.9, 5551.5, 50, "Avery Allen & Co. Aviation Services" }, -- fuel tank
    { -4370.4, 5604.7, 150, "Avery Allen & Co. Aviation Services" }, -- service area
    { -3569.0, 7879.7, 50, "Saunders Airfield" }, -- hangar
    { -788.4, 4369.4, 50, "Sundown Private Airfield" },
    { -1572.3, 3531.3, 50, "Belville Landing Strip", factor = 3 }, -- north, private
    { -1572.7, 3224.4, 50, "Belville Landing Strip", factor = 3 }, -- south, private
    { -1929.9, -349.7, 150, "Vice City International Airport" }, -- HSV hangar
    { -2892.4, -1232.9, 150, "Vice City International Airport" }, -- Wayfarer Logistics 1
    { -2830.0, -1276.1, 150, "Vice City International Airport" }, -- Wayfarer Logistics 2
    { -2612.4, -90.0, 150, "Vice City International Airport" }, -- Autograph Aviation
    { -5910.0, -2371.4, 50, "Henry J. Edwards Airport" }, -- fuel tank
    { -5884.5, -2447.9, 150, "Henry J. Edwards Airport" }, -- hangar
    { -4153.3, -2918.2, 50, "Mariana County Airfield" },
    { -2765.8, -4256.8, 50, "Southpoint Airfield" }, -- north
    { -2795.0, -4498.3, 50, "Southpoint Airfield" }, -- south
    { -6364.1, -6677.7, 50, "Sherwin Boatworks", sea = true }, -- seaplane strip
    { -6640.3, -6814.0, 150, "Mile Zero Air Station", pad = true }, -- heliport 1
    { -6728.3, -6579.9, 150, "Mile Zero Air Station", pad = true }, -- heliport 2
    { -6763.4, -6468.7, 150, "Mile Zero Air Station" }, -- jet hangar
    { -7200.0, -6449.2, 150, "Mile Zero Air Station", pad = true }, -- heliport 3
    { -7111.9, -6892.7, 150, "Mile Zero Air Station" }, -- large hangars west
    { -6956.3, -6842.1, 150, "Mile Zero Air Station" }, -- large hangars east
}
-- Only the ones with a brand. The catalog also has 26 places called just "Gas Station" that are a gym, a mini golf course or a
-- parked car; a real one among them is learned when the player fills up a car there (watch_car).
local GAS_STATIONS = {
    { -4038.9, 7182.9 }, { -1825.8, 2707.3 }, { -321.3, 4232.3 }, { -3357.0, 2797.6 }, { -2015.7, -5346.5 },
    { -1426.3, 6359.4 }, { -4488.6, 224.2 }, { -797.6, 2942.1 }, { -5294.7, 3565.4 }, { -781.3, 2837.6 },
    { -24.2, 2220.0 }, { -2361.4, -3480.9 }, { -985.0, 1598.7 }, { -6342.6, 3516.9 }, { -1592.0, -666.2 },
    { -6330.9, 2775.2 }, { -3986.7, 2123.4 }, { -755.5, 669.5 }, { -5765.9, 6619.7 }, { -2806.1, -3423.0 },
    { -4827.0, -3392.8 }, { -6864.8, 544.1 }, { -2584.0, -3035.1 }, { 1625.2, 132.9 }, { -6547.9, 3122.1 },
    { -3155.3, 6972.4 }, { -2759.0, 916.8 }, { -2058.7, 1134.2 }, { -68.9, 1928.4 }, { -1057.0, 203.8 },
    { -1979.5, 176.8 }, { -1695.7, -1755.1 }, { 1647.1, 1745.2 }, { -881.8, 884.3 }, { -2659.5, 4158.6 },
    { -1421.1, 2522.9 }, { -3634.5, 750.9 }, { -3560.0, 834.5 }, { -6529.6, -200.6 }, { -713.9, 1145.2 },
    { -6229.5, -761.2 }, { -4099.9, -2380.0 }, { -3255.6, -2954.5 }, { -647.3, 1913.6 }, { -1275.9, 6350.8 },
    { -1302.8, 985.6 }, { -1567.8, -75.6 }, { -5319.5, 1114.4 }, { -1672.0, -2190.2 }, { -6393.8, -6403.9 },
    { -1081.7, -897.5 }, { 159.2, 4040.7 }, { 939.3, 2909.1 }, { -8378.7, 2287.3 }, { -2151.5, -5219.0 },
}
-- z: height; turn: the mod puts a pump there, turned like this; heli: helicopters in the whole radius, not only next to the pump;
-- off: police, hospitals and the like, only with the menu's switch;
-- factor: what fuel costs there
local MARINAS = { -- x, y, radius, name
    -- pumps of the map
    { -6255.1, -6551.9, 50, "Goose Key Marina", z = 1.9 },
    { -1887.3, -5484.2, 50, "Key Lento Marina", z = 3.0 },
    { -5139.2, -3399.9, 25, "Mariana Marina", z = 1.8 },
    { -5151.6, -3382.8, 25, "Mariana Marina", z = 1.8 },
    { -5173.2, -3353.0, 25, "Mariana Marina", z = 1.8 },
    { -5181.6, -3341.4, 25, "Mariana Marina", z = 1.8 },
    { -6560.5, -466.5, 25, "Flying Whale Seaplane Adventures", z = 2.4 },
    { -6546.1, -496.9, 50, "Flying Whale Seaplane Adventures", z = 2.4 },
    { -4173.6, 930.3, 50, "Buckskin Marina", z = 3.4 },
    { -7549.0, 1909.8, 50, "Coast Guard, Port Gellhorn", z = 2.7, off = true },
    { 1267.3, 46.7, 150, "Ocean Beach Marina", z = 2.2 },
    { 1274.2, 11.9, 50, "Ocean Beach Marina", z = 2.2 },
    { 1287.6, -11.1, 50, "Ocean Beach Marina", z = 2.2 },
    { 1322.6, -111.6, 50, "Ocean Beach Marina", z = 2.2 },
    { 1326.7, -21.2, 50, "Ocean Beach Marina", z = 2.7 },
    { 1319.1, 1.3, 50, "Ocean Beach Marina", z = 2.7 },
    { 1349.0, -86.0, 50, "Ocean Beach Marina", z = 2.7 },
    { 1356.1, -105.5, 50, "Ocean Beach Marina", z = 2.7 },
    { 1363.0, -124.0, 50, "Ocean Beach Marina", z = 2.7 },
    { 1370.3, -121.9, 50, "Ocean Beach Marina", z = 2.7 },
    { 1369.4, -141.9, 50, "Ocean Beach Marina", z = 2.8 },
    { 1375.7, -158.8, 50, "Ocean Beach Marina", z = 2.7 },
    { 1394.4, -151.1, 50, "Ocean Beach Marina", z = 2.7 },
    { 1396.1, -214.4, 50, "Ocean Beach Marina", z = 2.7 },
    { 1402.9, -227.2, 50, "Ocean Beach Marina", z = 2.7 },
    { 1388.3, -276.6, 50, "Ocean Beach Marina", z = 2.7 },
    { 1382.4, -263.4, 50, "Ocean Beach Marina", z = 2.7 },
    { 1372.5, -246.8, 50, "Ocean Beach Marina", z = 2.6 },
    { 1540.6, -1678.5, 150, "Dalton Island Club Marina", z = 2.9 },
    { 1576.4, -1712.6, 150, "Dalton Island Club Marina", z = 2.9 },
    { -773.7, -1901.4, 50, "Peacock Bay Marina 2", z = 2.4 },
    { -770.4, -2041.4, 50, "Peacock Bay Marina 2", z = 2.4 },
    { -746.6, -2019.5, 50, "Peacock Bay Marina 2", z = 2.4 },
    { -725.4, -1980.3, 50, "Peacock Bay Marina 2", z = 2.4 },
    { -838.0, -2166.0, 50, "Peacock Bay Marina", z = 2.5 },
    { -811.2, -2213.9, 50, "Peacock Bay Marina", z = 2.5 },
    { -816.4, -2310.1, 50, "Peacock Bay Marina", z = 2.5 },
    { -818.5, -2416.0, 50, "Peacock Bay Marina", z = 2.5 },
    { -870.2, -2447.7, 50, "Peacock Bay Marina", z = 2.3 },
    { -869.9, -2472.0, 50, "Peacock Bay Marina", z = 2.3 },
    { -1069.0, -2279.2, 50, "Peacock Bay Marina", z = 2.4 },
    { -943.3, -2455.3, 50, "Peacock Bay Marina", z = 2.4 },
    { -941.2, -2487.0, 50, "Peacock Bay Marina", z = 2.5 },
    { -1133.8, -2316.3, 50, "Peacock Bay Marina", z = 2.5 },
    { -150.2, 906.6, 50, "Bayside Marina", z = 2.4 },
    { -183.1, 936.7, 50, "Bayside Marina", z = 2.7 },
    { -165.9, 988.1, 50, "Bayside Marina", z = 2.4 },
    -- pumps of the mod
    { -6244.88, -6600.20, 25, "Southwind Helipad", z = 1.87, turn = 4.727, heli = true },
    { -2537.76, -5767.30, 25, "Brian's Boat Works & Marina", z = 0.98, turn = 4.792 },
    { -2515.66, -5736.23, 25, "Brian's Boat Works & Marina", z = 0.98, turn = 4.776 },
    { -7480.48, 1898.20, 50, "Coast Guard, Port Gellhorn", z = 1.80, turn = 0.943, off = true },
    { -2551.75, 4401.34, 150, "Candy Fish Cruises Ambrosia", z = 21.05, turn = 1.933 },
    { -1521.63, 4511.02, 50, "Jimmy Figg's Seaplane Base", z = 20.81, turn = 2.360 },
    { -1617.59, 4338.12, 150, "Jimmy Figg's Seaplane Base", z = 21.05, turn = 4.049 },
    { 367.79, 3737.83, 150, "Duna Marine", z = 0.94, turn = 0.279 },
    { 403.51, 3672.58, 150, "Duna Marine", z = 0.96, turn = 0.276 },
    { 1144.38, 3245.36, 150, "Vice City Sunset Seaplanes", z = 2.50, turn = 3.958, heli = true },
    { 984.57, 1836.36, 150, "Vice Beach Marina North", z = 1.44, turn = 2.689 },
    { 984.08, 1738.20, 150, "Vice Beach Marina South", z = 1.40, turn = 4.276 },
    { 940.13, 1776.43, 150, "Vice Beach Marina South", z = 1.41, turn = 1.171 },
    { 883.79, 1709.49, 150, "Vice Beach Marina South", z = 1.46, turn = 2.738 },
    { 953.59, 1677.23, 150, "Vice Beach Marina South", z = 1.46, turn = 2.702 },
    { 1018.54, 1660.68, 150, "Vice Beach Marina South", z = 1.46, turn = 4.325 },
    { 1680.91, 1898.02, 150, "Washington Beach Marina", z = 1.08, turn = 2.043 },
    { 1342.21, 88.31, 150, "Ocean Beach Marina", z = 1.28, turn = 0.332 },
    { 1552.46, -1510.32, 50, "Dalton Island Helipad", z = 1.07, turn = 5.247, heli = true },
    { 1598.57, -1311.99, 150, "Dalton Island Club Marina 2", z = 1.63, turn = 3.055 },
    { 1610.38, -1240.46, 150, "Dalton Island Club Marina 2", z = 1.63, turn = 3.045 },
    { 1599.79, -1167.50, 150, "Dalton Island Club Marina 2", z = 1.63, turn = 6.183 },
    { 380.65, -1924.89, 50, "Gloriana Key Marina", z = 1.06, turn = 0.254 },
    { -929.63, -2078.39, 50, "Peacock Bay Marina 2", z = 1.46, turn = 3.704 },
    { -786.51, -2254.15, 50, "Peacock Bay Marina", z = 1.54, turn = 5.260 },
    { -850.63, -2249.62, 50, "Peacock Bay Marina", z = 1.53, turn = 5.240 },
    { -869.45, -2327.39, 50, "Peacock Bay Marina", z = 1.54, turn = 5.274 },
    { -914.58, -2256.76, 50, "Peacock Bay Marina", z = 1.54, turn = 2.090 },
    { -936.39, -2338.69, 50, "Peacock Bay Marina", z = 1.40, turn = 2.109 },
    { -1000.69, -2356.16, 50, "Peacock Bay Marina", z = 1.50, turn = 5.240 },
    { -1043.66, -2419.37, 50, "Peacock Bay Marina", z = 1.55, turn = 0.521 },
    { -1080.84, -2372.31, 50, "Peacock Bay Marina", z = 1.53, turn = 5.285 },
    { -168.98, 148.65, 50, "Shoreline Marina", z = 2.02, turn = 1.119 },
    { -133.37, 106.55, 50, "Shoreline Marina", z = 2.02, turn = 2.676 },
    { -72.49, 75.73, 50, "Shoreline Marina", z = 2.02, turn = 2.688 },
    { -157.88, 204.55, 50, "Shoreline Marina", z = 2.02, turn = 1.107 },
    { -86.37, 182.20, 50, "Shoreline Marina", z = 2.02, turn = 2.678 },
    { -84.02, 273.33, 50, "Shoreline Marina", z = 1.98, turn = 1.103 },
    { -21.69, 258.75, 50, "Shoreline Marina", z = 2.02, turn = 2.688 },
    { -202.48, 880.92, 50, "Bayside Marina", z = 1.49, turn = 3.310 },
    { -220.17, 992.95, 50, "Bayside Marina", z = 1.47, turn = 0.182 },
}
local HELIPADS = {
    { -4511.6, -6795.1, 25, "Maroon Key Helipad", z = 3.0 },
    { -2037.6, -5149.6, 25, "Key Lento Fire Station Helipad", z = 4.6, off = true },
    { -1971.7, -3554.2, 25, "T.H. Powerstation Helipad", z = 4.4, off = true },
    { -3986.1, -2473.8, 25, "Mariana Sheriff Helipad", z = 26.2, off = true },
    { -6524.3, -489.5, 25, "Flying Whale Seaplane Adventures Helipad", z = 2.7 },
    { -4994.0, 1670.7, 25, "Leonida State Prison Helipad", z = 27.1, off = true },
    { -7632.6, 1927.9, 25, "Coast Guard Helipad, Port Gellhorn", z = 3.5, off = true },
    { -8505.4, 2022.1, 25, "Helipad Kelly County #2", z = 6.4 },
    { -8616.2, 2272.7, 25, "Helipad Kelly County #1", z = 6.0 },
    { -2824.5, 8004.8, 25, "Moreau Pass State Park Ranger Station Helipad", z = 8.6, off = true },
    { -1863.9, 7263.3, 25, "Helipad Lummox County", z = 33.8 },
    { -2944.6, 4452.5, 25, "Ambrosia Medical Center Helipad", z = 24.1, off = true },
    { 1622.0, 2513.4, 25, "Helipad Washington Beach #3", z = 206.0 },
    { 1710.3, 2255.5, 25, "Helipad Washington Beach #2", z = 81.5 },
    { 1862.1, 1947.6, 25, "Helipad Washington Beach #1", z = 119.1 },
    { 1037.0, 2116.4, 25, "Penmarch Isle Hospital Helipad", z = 49.6, off = true },
    { 1984.3, 1395.7, 25, "Crystal Beach Club Helipad", z = 57.2 },
    { 1503.3, 383.3, 25, "Vice Beach Police Station Helipad", z = 22.4, off = true },
    { 1096.8, -43.7, 25, "Coast Guard Base Helipad", z = 17.3, off = true },
    { 1980.1, -326.9, 25, "Helipad Washington Beach #4", z = 147.9 },
    { 1957.4, -1227.8, 25, "Helipad Dalton Island #1", z = 11.0 },
    { -1134.9, -2047.2, 25, "Peacock Bay Condominiums Helipad South", z = 95.3 },
    { -1158.3, -1974.4, 25, "Peacock Bay Condominiums Helipad North", z = 94.4 },
    { -1353.6, -2025.1, 25, "SW 5th Ave Towers Helipad North", z = 97.3 },
    { -1354.2, -2091.9, 25, "SW 5th Ave Towers Helipad Mid", z = 96.5 },
    { -1357.7, -2171.9, 25, "SW 5th Ave Towers Helipad South", z = 96.5 },
    { -842.7, -1538.2, 25, "The Borough Condominium Helipad", z = 128.3 },
    { -1110.7, -1457.8, 25, "Lombank Helipad", z = 95.4 },
    { -1191.8, -1409.5, 25, "Eternity Apartments Helipad", z = 180.4 },
    { -1115.2, -1202.9, 25, "Helipad Tequesta #5", z = 94.2 },
    { -768.9, -1242.8, 25, "Helipad Tequesta #4", z = 96.7 },
    { -797.8, -1120.7, 25, "Sahara Tower Helipad", z = 160.7 },
    { -752.4, -989.3, 25, "Helipad Tequesta #2", z = 163.2 },
    { -626.5, -927.8, 25, "Helipad Tequesta #3", z = 146.7 },
    { -871.8, -832.9, 25, "Helipad Tequesta #1", z = 107.3 },
    { -617.2, -784.9, 25, "Helipad Vice-Dale County #3", z = 132.8 },
    { -507.5, -794.9, 25, "Helipad Vice-Dale County #4", z = 165.8 },
    { -479.8, -851.3, 25, "Helipad Vice-Dale County #5", z = 186.7 },
    { -398.9, -511.4, 25, "Helipad Vice-Dale County #2", z = 153.0 },
    { -572.7, -558.2, 25, "Helipad Vice-Dale County #1", z = 196.7 },
    { -4.7, -955.5, 25, "Port Vice City Helipad", z = 205.0 },
    { 46.4, -1075.9, 25, "Helipad Gloriana Key", z = 159.2 },
    { 188.6, -246.3, 25, "Port Vice City Cruise Ship Helipad", z = 18.3, factor = 2.5 },
    { -801.8, -430.0, 25, "Heath Tower Helipad", z = 161.2 },
    { -469.7, -236.5, 25, "Helipad Vice City #1", z = 147.2 },
    { -470.8, -300.7, 25, "Megamundo Tower Helipad", z = 111.5 },
    { -475.4, -164.2, 25, "BuckMe Tower Helipad", z = 93.6 },
    { -745.2, -162.3, 25, "Helipad Little Cuba #3", z = 58.6 },
    { -885.0, -133.7, 25, "Helipad Little Cuba #2", z = 101.9 },
    { -911.6, 61.5, 25, "Helipad Little Cuba #1", z = 158.8 },
    { -511.6, 563.2, 25, "Helipad Downtown #1", z = 184.7 },
    { -902.3, 295.4, 25, "Helipad Downtown #2", z = 50.3 },
    { -744.2, 284.5, 25, "Helipad Downtown #3", z = 57.4 },
    { -787.3, 769.4, 25, "Vice-Dale Police Department Helipad", z = 25.4, off = true },
    { -696.8, 764.2, 25, "J.C. Anglin United States Courthouse Helipad", z = 55.9, off = true },
    { -1031.4, 973.3, 25, "Rockridge Hospital Helipad", z = 25.0, off = true },
    { -1391.6, 1049.4, 25, "Fleeca Field Stadium Helipad", z = 22.4, off = true },
    { -2210.0, -772.1, 50, "VCIA Helipads", z = 34.6 },
}

local now = 0
local last_vehicle = nil
local place = nil -- where the player is, from find_place
local place_timer = 0
local fill = nil -- { v, how, cost, start }
local owed = nil -- { amount, tries, wait }
local let_go = false -- the key has to be let go before the next filling
local bad_can = nil -- a can the game does not let run empty
local new_can = false -- a bought can still has to be filled
local can_fill = nil -- { step, wait, price }: the game is being asked to fill the can
local can_waiting = nil
local still, still_v = 0, nil -- how long the vehicle has been standing
local buy_held = 0
local buy_done = false
local box = nil -- what the box shows: { title, line, share }
local message, message_till = nil, 0
local failed = {}

local TEXTS = {
    ["en"] = {
        fuel = "FUEL",
        refueling = "REFUELING",
        pouring = "POURING GAS",
        can = "GAS CAN",
        hold = "Hold %s: %s",
        refuel = "refuel ($%d)",
        pour = "pour in the gas can (%.1f l)",
        buy = "buy a gas can ($%d)",
        refill = "refill the gas can ($%d)",
        can_left = "Gas can: %.1f l",
        tank = "Tank at %d %%",
        left = ", %.1f l left in the can",
        paid = " - paid $%d",
        bought = "Gas can bought",
        refilled = "Gas can refilled",
        no_money = "Not enough money",
        have_can = "You already have a gas can, take it in your hand",
        not_empty = "The game does not let the gas can run empty",
        no_fill = "The game did not fill the gas can, nothing paid for it",
        no_give = "The game did not hand out a gas can",
        no_arrive = "The gas can did not arrive, nothing paid",
        way = "Waypoint: %s, %d m",
        gas = "Gas station",
        dpad_right = "D-pad right",
        dpad_left = "D-pad left",
        dpad_up = "D-pad up",
        dpad_down = "D-pad down",
        press = "Press the new key: %s",
        taken = "%s is already in use",
        desc = "Refuel boats, planes, helicopters and use gas cans.",
        way_marina = "Waypoint: marina",
        way_air = "Waypoint: airfield",
        way_gas = "Waypoint: gas station",
        way_desc = "Marks the nearest one. Select again for the next one.",
        prices = "Prices: %s",
        p_normal = "normal",
        p_double = "double",
        p_free = "free",
        p_half = "half",
        prices_desc = "For fuel and gas cans. Select to change.",
        key_fuel = "Refuel key: %s",
        key_can = "Gas can key: %s",
        key_way = "Waypoint key: %s",
        key_desc = "Select, then press the new key. Esc cancels. Other keys than E and H may also do something in the game.",
        pad_fuel = "Refuel on controller: %s",
        pad_can = "Gas can on controller: %s",
        pad_desc = "Select for the next button. Only D-pad left and right are blocked in the game while refueling.",
        off = "off",
        on = "on",
        authority = "Refuel at police, hospitals etc.: %s",
        authority_desc = "Police, hospitals, coast guard, fire, power and ranger stations, prison, courthouse, stadium. Off: no refueling at their helipads and pumps.",
        icons = "Map icons: %s",
        i_auto = "matching the vehicle",
        i_all = "all",
        icons_desc = "Matching: marinas in a boat or seaplane, airfields in a plane, helipads in a helicopter. Otherwise none.",
        icon_marina = "Icons for marinas: %s",
        icon_air = "Icons for airfields: %s",
        icon_heli = "Icons for helipads: %s",
        icon_desc = "Hides or shows this kind on the map.",
        info_marina = "Fuel for boats and seaplanes, gas cans",
        info_air = "Fuel for planes and helicopters, gas cans",
        info_heli = "Fuel for helicopters",
        info_price = "price x%s",
        reset = "Reset keys and prices",
        reset_desc = "Everything as it was at first, except the language.",
    },
    ["de"] = {
        fuel = "TANK",
        refueling = "TANKEN",
        pouring = "KANISTER",
        can = "BENZINKANISTER",
        hold = "%s halten: %s",
        refuel = "tanken ($%d)",
        pour = "Kanister einfüllen (%.1f l)",
        buy = "Benzinkanister kaufen ($%d)",
        refill = "Kanister auffüllen ($%d)",
        can_left = "Kanister: %.1f l",
        tank = "Tank bei %d %%",
        left = ", noch %.1f l im Kanister",
        paid = " - $%d bezahlt",
        bought = "Benzinkanister gekauft",
        refilled = "Kanister aufgefüllt",
        no_money = "Nicht genug Geld",
        have_can = "Du hast schon einen Kanister, nimm ihn in die Hand",
        not_empty = "Das Spiel lässt den Kanister nicht leer werden",
        no_fill = "Das Spiel hat den Kanister nicht aufgefüllt, nichts bezahlt",
        no_give = "Das Spiel hat keinen Kanister herausgegeben",
        no_arrive = "Der Kanister ist nicht angekommen, nichts bezahlt",
        way = "Wegpunkt: %s, %d m",
        gas = "Tankstelle",
        dpad_right = "Steuerkreuz rechts",
        dpad_left = "Steuerkreuz links",
        dpad_up = "Steuerkreuz oben",
        dpad_down = "Steuerkreuz unten",
        press = "Neue Taste drücken: %s",
        taken = "%s ist schon belegt",
        desc = "Boote, Flugzeuge und Hubschrauber tanken, Benzinkanister benutzen.",
        way_marina = "Wegpunkt: Marina",
        way_air = "Wegpunkt: Flugplatz",
        way_gas = "Wegpunkt: Tankstelle",
        way_desc = "Markiert den nächstgelegenen Ort. Noch einmal auswählen für den nächsten.",
        prices = "Preise: %s",
        p_normal = "normal",
        p_double = "doppelt",
        p_free = "kostenlos",
        p_half = "halb",
        prices_desc = "Für Sprit und Kanister. Auswählen zum Ändern.",
        key_fuel = "Taste zum Tanken: %s",
        key_can = "Taste für Kanister: %s",
        key_way = "Taste für Wegpunkt: %s",
        key_desc = "Auswählen, dann die neue Taste drücken. Esc bricht ab. Andere Tasten als E und H lösen im Spiel evtl. noch etwas aus.",
        pad_fuel = "Tanken am Controller: %s",
        pad_can = "Kanister am Controller: %s",
        pad_desc = "Auswählen für die nächste Taste. Nur Steuerkreuz links und rechts sind beim Tanken im Spiel gesperrt.",
        off = "aus",
        on = "an",
        authority = "Tanken bei Behörden: %s",
        authority_desc = "Polizei, Krankenhäuser, Küstenwache, Feuerwehr, Kraftwerk, Ranger, Gefängnis, Gericht, Stadion. Aus: An ihren Landeplätzen und Zapfsäulen kann nicht getankt werden.",
        icons = "Kartensymbole: %s",
        i_auto = "passend zum Fahrzeug",
        i_all = "alle",
        icons_desc = "Passend: Marinas im Boot oder Wasserflugzeug, Flugplätze im Flugzeug, Landeplätze im Hubschrauber. Sonst keine.",
        icon_marina = "Symbole für Marinas: %s",
        icon_air = "Symbole für Flugplätze: %s",
        icon_heli = "Symbole für Landeplätze: %s",
        icon_desc = "Blendet diese Art auf der Karte ein oder aus.",
        info_marina = "Sprit für Boote und Wasserflugzeuge, Kanister",
        info_air = "Sprit für Flugzeuge und Hubschrauber, Kanister",
        info_heli = "Sprit für Hubschrauber",
        info_price = "Preis x%s",
        reset = "Tasten und Preise zurücksetzen",
        reset_desc = "Alles wie am Anfang, nur die Sprache bleibt.",
        k_DELETE = "Entf",
        k_SPACE = "Leertaste",
        k_PAGEUP = "Bild auf",
        k_PAGEDOWN = "Bild ab",
        k_HOME = "Pos1",
        k_END = "Ende",
        k_INSERT = "Einfg",
    },
    ["fr"] = {
        fuel = "CARBURANT",
        refueling = "PLEIN EN COURS",
        pouring = "VERSEMENT",
        can = "BIDON D'ESSENCE",
        hold = "Maintenir %s : %s",
        refuel = "faire le plein ($%d)",
        pour = "vider le bidon dans le réservoir (%.1f l)",
        buy = "acheter un bidon d'essence ($%d)",
        refill = "remplir le bidon ($%d)",
        can_left = "Bidon : %.1f l",
        tank = "Réservoir à %d %%",
        left = ", encore %.1f l dans le bidon",
        paid = " - $%d payés",
        bought = "Bidon d'essence acheté",
        refilled = "Bidon rempli",
        no_money = "Pas assez d'argent",
        have_can = "Vous avez déjà un bidon, prenez-le en main",
        not_empty = "Le jeu ne laisse pas le bidon se vider",
        no_fill = "Le jeu n'a pas rempli le bidon, rien n'a été payé",
        no_give = "Le jeu n'a pas donné de bidon",
        no_arrive = "Le bidon n'est pas arrivé, rien n'a été payé",
        way = "Repère : %s, %d m",
        gas = "Station-service",
        dpad_right = "Croix droite",
        dpad_left = "Croix gauche",
        dpad_up = "Croix haut",
        dpad_down = "Croix bas",
        press = "Appuyez sur la nouvelle touche : %s",
        taken = "%s est déjà utilisée",
        desc = "Faire le plein des bateaux, avions et hélicoptères, utiliser des bidons.",
        way_marina = "Repère : marina",
        way_air = "Repère : aérodrome",
        way_gas = "Repère : station-service",
        way_desc = "Marque le lieu le plus proche. Sélectionnez encore pour le suivant.",
        prices = "Prix : %s",
        p_normal = "normaux",
        p_double = "doublés",
        p_free = "gratuit",
        p_half = "moitié",
        prices_desc = "Pour le carburant et les bidons. Sélectionnez pour changer.",
        key_fuel = "Touche pour le plein : %s",
        key_can = "Touche pour le bidon : %s",
        key_way = "Touche pour le repère : %s",
        key_desc = "Sélectionnez, puis appuyez sur la nouvelle touche. Échap annule. Hors E et H, une touche peut aussi agir dans le jeu.",
        pad_fuel = "Plein à la manette : %s",
        pad_can = "Bidon à la manette : %s",
        pad_desc = "Sélectionnez pour le bouton suivant. Seules les directions gauche et droite sont bloquées dans le jeu pendant le plein.",
        off = "désactivé",
        on = "activé",
        authority = "Plein chez les autorités : %s",
        authority_desc = "Police, hôpitaux, garde-côtes, pompiers, centrale, rangers, prison, tribunal, stade. Désactivé : pas de plein à leurs héliports et pompes.",
        icons = "Icônes sur la carte : %s",
        i_auto = "selon le véhicule",
        i_all = "toutes",
        icons_desc = "Selon le véhicule : marinas en bateau ou hydravion, aérodromes en avion, héliports en hélicoptère. Sinon aucune.",
        icon_marina = "Icônes des marinas : %s",
        icon_air = "Icônes des aérodromes : %s",
        icon_heli = "Icônes des héliports : %s",
        icon_desc = "Affiche ou masque ce type sur la carte.",
        info_marina = "Carburant pour bateaux et hydravions, bidons",
        info_air = "Carburant pour avions et hélicoptères, bidons",
        info_heli = "Carburant pour hélicoptères",
        info_price = "prix x%s",
        reset = "Réinitialiser touches et prix",
        reset_desc = "Tout comme au début, sauf la langue.",
    },
    ["es"] = {
        fuel = "COMBUSTIBLE",
        refueling = "REPOSTANDO",
        pouring = "VERTIENDO GASOLINA",
        can = "BIDÓN DE GASOLINA",
        hold = "Mantén %s: %s",
        refuel = "repostar ($%d)",
        pour = "echar el bidón (%.1f l)",
        buy = "comprar un bidón de gasolina ($%d)",
        refill = "rellenar el bidón ($%d)",
        can_left = "Bidón: %.1f l",
        tank = "Depósito al %d %%",
        left = ", quedan %.1f l en el bidón",
        paid = " - $%d pagados",
        bought = "Bidón de gasolina comprado",
        refilled = "Bidón rellenado",
        no_money = "No tienes suficiente dinero",
        have_can = "Ya tienes un bidón, llévalo en la mano",
        not_empty = "El juego no deja que el bidón se vacíe",
        no_fill = "El juego no ha rellenado el bidón, no se ha pagado nada",
        no_give = "El juego no ha entregado ningún bidón",
        no_arrive = "El bidón no ha llegado, no se ha pagado nada",
        way = "Destino: %s, %d m",
        gas = "Gasolinera",
        dpad_right = "Cruceta derecha",
        dpad_left = "Cruceta izquierda",
        dpad_up = "Cruceta arriba",
        dpad_down = "Cruceta abajo",
        press = "Pulsa la nueva tecla: %s",
        taken = "%s ya está en uso",
        desc = "Reposta barcos, aviones y helicópteros y usa bidones de gasolina.",
        way_marina = "Destino: puerto deportivo",
        way_air = "Destino: aeródromo",
        way_gas = "Destino: gasolinera",
        way_desc = "Marca el más cercano. Selecciona otra vez para el siguiente.",
        prices = "Precios: %s",
        p_normal = "normales",
        p_double = "dobles",
        p_free = "gratis",
        p_half = "mitad",
        prices_desc = "Para combustible y bidones. Selecciona para cambiar.",
        key_fuel = "Tecla para repostar: %s",
        key_can = "Tecla para el bidón: %s",
        key_way = "Tecla para el destino: %s",
        key_desc = "Selecciona y pulsa la nueva tecla. Esc cancela. Otras teclas que no sean E y H también pueden hacer algo en el juego.",
        pad_fuel = "Repostar con mando: %s",
        pad_can = "Bidón con mando: %s",
        pad_desc = "Selecciona para el siguiente botón. Al repostar solo se bloquean en el juego la cruceta izquierda y derecha.",
        off = "desactivado",
        on = "activado",
        authority = "Repostar en policía, hospitales, etc.: %s",
        authority_desc = "Policía, hospitales, guardacostas, bomberos, central eléctrica, guardas, prisión, juzgado y estadio. Desactivado: no se reposta en sus helipuertos y surtidores.",
        icons = "Iconos del mapa: %s",
        i_auto = "según el vehículo",
        i_all = "todos",
        icons_desc = "Según el vehículo: puertos en barco o hidroavión, aeródromos en avión, helipuertos en helicóptero. Si no, ninguno.",
        icon_marina = "Iconos de puertos: %s",
        icon_air = "Iconos de aeródromos: %s",
        icon_heli = "Iconos de helipuertos: %s",
        icon_desc = "Muestra u oculta este tipo en el mapa.",
        info_marina = "Combustible para barcos e hidroaviones, bidones",
        info_air = "Combustible para aviones y helicópteros, bidones",
        info_heli = "Combustible para helicópteros",
        info_price = "precio x%s",
        reset = "Restablecer teclas y precios",
        reset_desc = "Todo como al principio, excepto el idioma.",
    },
    ["it"] = {
        fuel = "CARBURANTE",
        refueling = "RIFORNIMENTO",
        pouring = "TRAVASO",
        can = "TANICA DI BENZINA",
        hold = "Tieni premuto %s: %s",
        refuel = "fai rifornimento ($%d)",
        pour = "versa la tanica (%.1f l)",
        buy = "compra una tanica di benzina ($%d)",
        refill = "riempi la tanica ($%d)",
        can_left = "Tanica: %.1f l",
        tank = "Serbatoio al %d %%",
        left = ", restano %.1f l nella tanica",
        paid = " - pagati $%d",
        bought = "Tanica di benzina comprata",
        refilled = "Tanica riempita",
        no_money = "Soldi insufficienti",
        have_can = "Hai già una tanica, prendila in mano",
        not_empty = "Il gioco non lascia svuotare la tanica",
        no_fill = "Il gioco non ha riempito la tanica, non hai pagato nulla",
        no_give = "Il gioco non ha consegnato nessuna tanica",
        no_arrive = "La tanica non è arrivata, non hai pagato nulla",
        way = "Destinazione: %s, %d m",
        gas = "Stazione di servizio",
        dpad_right = "Croce direzionale destra",
        dpad_left = "Croce direzionale sinistra",
        dpad_up = "Croce direzionale su",
        dpad_down = "Croce direzionale giù",
        press = "Premi il nuovo tasto: %s",
        taken = "%s è già in uso",
        desc = "Rifornisci barche, aerei ed elicotteri e usa le taniche di benzina.",
        way_marina = "Destinazione: porto turistico",
        way_air = "Destinazione: aeroporto",
        way_gas = "Destinazione: stazione di servizio",
        way_desc = "Segna il luogo più vicino. Seleziona di nuovo per il successivo.",
        prices = "Prezzi: %s",
        p_normal = "normali",
        p_double = "doppi",
        p_free = "gratis",
        p_half = "metà",
        prices_desc = "Per carburante e taniche. Seleziona per cambiare.",
        key_fuel = "Tasto rifornimento: %s",
        key_can = "Tasto tanica: %s",
        key_way = "Tasto destinazione: %s",
        key_desc = "Seleziona, poi premi il nuovo tasto. Esc annulla. I tasti diversi da E e H possono fare altro nel gioco.",
        pad_fuel = "Rifornimento col controller: %s",
        pad_can = "Tanica col controller: %s",
        pad_desc = "Seleziona per il pulsante successivo. Durante il rifornimento il gioco ignora solo croce sinistra e destra.",
        off = "disattivato",
        on = "attivato",
        authority = "Rifornimento presso le autorità: %s",
        authority_desc = "Polizia, ospedali, guardia costiera, pompieri, centrale, ranger, prigione, tribunale, stadio. Disattivato: niente rifornimento nei loro eliporti e pompe.",
        icons = "Icone sulla mappa: %s",
        i_auto = "in base al veicolo",
        i_all = "tutte",
        icons_desc = "In base al veicolo: porti in barca o idrovolante, aeroporti in aereo, eliporti in elicottero. Altrimenti nessuna.",
        icon_marina = "Icone dei porti: %s",
        icon_air = "Icone degli aeroporti: %s",
        icon_heli = "Icone degli eliporti: %s",
        icon_desc = "Mostra o nasconde questo tipo sulla mappa.",
        info_marina = "Carburante per barche e idrovolanti, taniche",
        info_air = "Carburante per aerei ed elicotteri, taniche",
        info_heli = "Carburante per elicotteri",
        info_price = "prezzo x%s",
        reset = "Ripristina tasti e prezzi",
        reset_desc = "Tutto come all'inizio, tranne la lingua.",
    },
    ["pt-BR"] = {
        fuel = "COMBUSTÍVEL",
        refueling = "ABASTECENDO",
        pouring = "DESPEJANDO GASOLINA",
        can = "GALÃO DE GASOLINA",
        hold = "Segure %s: %s",
        refuel = "abastecer ($%d)",
        pour = "despejar o galão (%.1f l)",
        buy = "comprar um galão de gasolina ($%d)",
        refill = "encher o galão ($%d)",
        can_left = "Galão: %.1f l",
        tank = "Tanque em %d %%",
        left = ", restam %.1f l no galão",
        paid = " - $%d pagos",
        bought = "Galão de gasolina comprado",
        refilled = "Galão enchido",
        no_money = "Dinheiro insuficiente",
        have_can = "Você já tem um galão, pegue-o na mão",
        not_empty = "O jogo não deixa o galão esvaziar",
        no_fill = "O jogo não encheu o galão, nada foi pago",
        no_give = "O jogo não entregou nenhum galão",
        no_arrive = "O galão não chegou, nada foi pago",
        way = "Destino: %s, %d m",
        gas = "Posto de gasolina",
        dpad_right = "Direcional direito",
        dpad_left = "Direcional esquerdo",
        dpad_up = "Direcional para cima",
        dpad_down = "Direcional para baixo",
        press = "Pressione a nova tecla: %s",
        taken = "%s já está em uso",
        desc = "Abasteça barcos, aviões e helicópteros e use galões de gasolina.",
        way_marina = "Destino: marina",
        way_air = "Destino: aeródromo",
        way_gas = "Destino: posto de gasolina",
        way_desc = "Marca o mais próximo. Selecione de novo para o seguinte.",
        prices = "Preços: %s",
        p_normal = "normais",
        p_double = "dobrados",
        p_free = "grátis",
        p_half = "metade",
        prices_desc = "Para combustível e galões. Selecione para mudar.",
        key_fuel = "Tecla para abastecer: %s",
        key_can = "Tecla do galão: %s",
        key_way = "Tecla do destino: %s",
        key_desc = "Selecione e pressione a nova tecla. Esc cancela. Teclas diferentes de E e H também podem fazer algo no jogo.",
        pad_fuel = "Abastecer no controle: %s",
        pad_can = "Galão no controle: %s",
        pad_desc = "Selecione para o próximo botão. Ao abastecer, só o direcional esquerdo e o direito ficam bloqueados no jogo.",
        off = "desativado",
        on = "ativado",
        authority = "Abastecer em polícia, hospitais etc.: %s",
        authority_desc = "Polícia, hospitais, guarda costeira, bombeiros, usina, guardas, prisão, tribunal e estádio. Desativado: não dá para abastecer nos helipontos e bombas deles.",
        icons = "Ícones no mapa: %s",
        i_auto = "conforme o veículo",
        i_all = "todos",
        icons_desc = "Conforme o veículo: marinas em barco ou hidroavião, aeródromos em avião, helipontos em helicóptero. Senão, nenhum.",
        icon_marina = "Ícones de marinas: %s",
        icon_air = "Ícones de aeródromos: %s",
        icon_heli = "Ícones de helipontos: %s",
        icon_desc = "Mostra ou oculta este tipo no mapa.",
        info_marina = "Combustível para barcos e hidroaviões, galões",
        info_air = "Combustível para aviões e helicópteros, galões",
        info_heli = "Combustível para helicópteros",
        info_price = "preço x%s",
        reset = "Redefinir teclas e preços",
        reset_desc = "Tudo como no início, exceto o idioma.",
    },
    ["pl"] = {
        fuel = "PALIWO",
        refueling = "TANKOWANIE",
        pouring = "PRZELEWANIE",
        can = "KANISTER Z BENZYNĄ",
        hold = "Przytrzymaj %s: %s",
        refuel = "zatankuj ($%d)",
        pour = "wlej z kanistra (%.1f l)",
        buy = "kup kanister z benzyną ($%d)",
        refill = "napełnij kanister ($%d)",
        can_left = "Kanister: %.1f l",
        tank = "Bak: %d %%",
        left = ", w kanistrze zostało %.1f l",
        paid = " - zapłacono $%d",
        bought = "Kupiono kanister z benzyną",
        refilled = "Napełniono kanister",
        no_money = "Za mało pieniędzy",
        have_can = "Masz już kanister, weź go do ręki",
        not_empty = "Gra nie pozwala opróżnić kanistra",
        no_fill = "Gra nie napełniła kanistra, nic nie zapłacono",
        no_give = "Gra nie wydała kanistra",
        no_arrive = "Kanister nie dotarł, nic nie zapłacono",
        way = "Cel: %s, %d m",
        gas = "Stacja paliw",
        dpad_right = "Krzyżak w prawo",
        dpad_left = "Krzyżak w lewo",
        dpad_up = "Krzyżak w górę",
        dpad_down = "Krzyżak w dół",
        press = "Naciśnij nowy klawisz: %s",
        taken = "%s jest już zajęty",
        desc = "Tankuj łodzie, samoloty i śmigłowce oraz używaj kanistrów.",
        way_marina = "Cel: marina",
        way_air = "Cel: lotnisko",
        way_gas = "Cel: stacja paliw",
        way_desc = "Oznacza najbliższe miejsce. Wybierz ponownie, aby wskazać następne.",
        prices = "Ceny: %s",
        p_normal = "normalne",
        p_double = "podwójne",
        p_free = "za darmo",
        p_half = "połowa",
        prices_desc = "Za paliwo i kanistry. Wybierz, aby zmienić.",
        key_fuel = "Klawisz tankowania: %s",
        key_can = "Klawisz kanistra: %s",
        key_way = "Klawisz celu: %s",
        key_desc = "Wybierz, a potem naciśnij nowy klawisz. Esc anuluje. Klawisze inne niż E i H mogą też działać w grze.",
        pad_fuel = "Tankowanie na padzie: %s",
        pad_can = "Kanister na padzie: %s",
        pad_desc = "Wybierz, aby zmienić przycisk. Podczas tankowania gra ignoruje tylko krzyżak w lewo i w prawo.",
        off = "wyłączone",
        on = "włączone",
        authority = "Tankowanie u służb: %s",
        authority_desc = "Policja, szpitale, straż przybrzeżna, straż pożarna, elektrownia, strażnicy, więzienie, sąd, stadion. Wyłączone: brak tankowania na ich lądowiskach i dystrybutorach.",
        icons = "Ikony na mapie: %s",
        i_auto = "zależnie od pojazdu",
        i_all = "wszystkie",
        icons_desc = "Zależnie od pojazdu: mariny w łodzi lub wodnosamolocie, lotniska w samolocie, lądowiska w śmigłowcu. Poza tym żadne.",
        icon_marina = "Ikony marin: %s",
        icon_air = "Ikony lotnisk: %s",
        icon_heli = "Ikony lądowisk: %s",
        icon_desc = "Pokazuje lub ukrywa ten rodzaj na mapie.",
        info_marina = "Paliwo do łodzi i wodnosamolotów, kanistry",
        info_air = "Paliwo do samolotów i śmigłowców, kanistry",
        info_heli = "Paliwo do śmigłowców",
        info_price = "cena x%s",
        reset = "Przywróć klawisze i ceny",
        reset_desc = "Wszystko jak na początku, oprócz języka.",
    },
    ["ru"] = {
        fuel = "ТОПЛИВО",
        refueling = "ЗАПРАВКА",
        pouring = "ЗАЛИВ ИЗ КАНИСТРЫ",
        can = "КАНИСТРА",
        hold = "Удерживайте %s: %s",
        refuel = "заправить ($%d)",
        pour = "залить из канистры (%.1f л)",
        buy = "купить канистру бензина ($%d)",
        refill = "наполнить канистру ($%d)",
        can_left = "Канистра: %.1f л",
        tank = "Бак: %d %%",
        left = ", в канистре осталось %.1f л",
        paid = " - оплачено $%d",
        bought = "Канистра куплена",
        refilled = "Канистра наполнена",
        no_money = "Недостаточно денег",
        have_can = "У вас уже есть канистра, возьмите её в руки",
        not_empty = "Игра не даёт канистре опустеть",
        no_fill = "Игра не наполнила канистру, деньги не списаны",
        no_give = "Игра не выдала канистру",
        no_arrive = "Канистра не появилась, деньги не списаны",
        way = "Метка: %s, %d м",
        gas = "Заправка",
        dpad_right = "Крестовина вправо",
        dpad_left = "Крестовина влево",
        dpad_up = "Крестовина вверх",
        dpad_down = "Крестовина вниз",
        press = "Нажмите новую клавишу: %s",
        taken = "%s уже используется",
        desc = "Заправка лодок, самолётов и вертолётов, канистры с бензином.",
        way_marina = "Метка: причал",
        way_air = "Метка: аэродром",
        way_gas = "Метка: заправка",
        way_desc = "Отмечает ближайшее место. Выберите ещё раз для следующего.",
        prices = "Цены: %s",
        p_normal = "обычные",
        p_double = "двойные",
        p_free = "бесплатно",
        p_half = "половина",
        prices_desc = "На топливо и канистры. Выберите, чтобы изменить.",
        key_fuel = "Клавиша заправки: %s",
        key_can = "Клавиша канистры: %s",
        key_way = "Клавиша метки: %s",
        key_desc = "Выберите и нажмите новую клавишу. Esc - отмена. Кроме E и H, клавиши могут работать и в игре.",
        pad_fuel = "Заправка на геймпаде: %s",
        pad_can = "Канистра на геймпаде: %s",
        pad_desc = "Выберите для следующей кнопки. Игра блокирует только крестовину влево и вправо.",
        off = "выкл",
        on = "вкл",
        authority = "Заправка у полиции, больниц и др.: %s",
        authority_desc = "Полиция, больницы, береговая охрана, пожарные, рейнджеры, тюрьма, суд, стадион. Выкл: на их площадках и колонках заправки нет.",
        icons = "Значки на карте: %s",
        i_auto = "по транспорту",
        i_all = "все",
        icons_desc = "По транспорту: причалы для лодок и гидропланов, аэродромы для самолётов, площадки для вертолётов.",
        icon_marina = "Значки причалов: %s",
        icon_air = "Значки аэродромов: %s",
        icon_heli = "Значки площадок: %s",
        icon_desc = "Показать или скрыть этот вид на карте.",
        info_marina = "Топливо для лодок и гидропланов, канистры",
        info_air = "Топливо для самолётов и вертолётов, канистры",
        info_heli = "Топливо для вертолётов",
        info_price = "цена x%s",
        reset = "Сбросить клавиши и цены",
        reset_desc = "Всё как в начале, кроме языка.",
    },
    ["tr"] = {
        fuel = "YAKIT",
        refueling = "YAKIT ALINIYOR",
        pouring = "BENZİN DÖKÜLÜYOR",
        can = "BENZİN BİDONU",
        hold = "%s basılı tut: %s",
        refuel = "yakıt al ($%d)",
        pour = "bidonu depoya boşalt (%.1f l)",
        buy = "benzin bidonu satın al ($%d)",
        refill = "bidonu doldur ($%d)",
        can_left = "Bidon: %.1f l",
        tank = "Depo: %% %d",
        left = ", bidonda %.1f l kaldı",
        paid = " - $%d ödendi",
        bought = "Benzin bidonu alındı",
        refilled = "Bidon dolduruldu",
        no_money = "Yeterli para yok",
        have_can = "Zaten bir bidonun var, eline al",
        not_empty = "Oyun bidonun boşalmasına izin vermiyor",
        no_fill = "Oyun bidonu doldurmadı, ödeme alınmadı",
        no_give = "Oyun bidon vermedi",
        no_arrive = "Bidon gelmedi, ödeme alınmadı",
        way = "Hedef: %s, %d m",
        gas = "Benzin istasyonu",
        dpad_right = "Yön tuşu sağ",
        dpad_left = "Yön tuşu sol",
        dpad_up = "Yön tuşu yukarı",
        dpad_down = "Yön tuşu aşağı",
        press = "Yeni tuşa bas: %s",
        taken = "%s zaten kullanılıyor",
        desc = "Tekne, uçak ve helikopterlere yakıt al, benzin bidonu kullan.",
        way_marina = "Hedef: marina",
        way_air = "Hedef: havaalanı",
        way_gas = "Hedef: benzin istasyonu",
        way_desc = "En yakın yeri işaretler. Sonraki için tekrar seç.",
        prices = "Fiyatlar: %s",
        p_normal = "normal",
        p_double = "iki kat",
        p_free = "ücretsiz",
        p_half = "yarı",
        prices_desc = "Yakıt ve bidonlar için. Değiştirmek için seç.",
        key_fuel = "Yakıt tuşu: %s",
        key_can = "Bidon tuşu: %s",
        key_way = "Hedef tuşu: %s",
        key_desc = "Seç, sonra yeni tuşa bas. Esc iptal eder. E ve H dışındaki tuşlar oyunda başka bir şey de yapabilir.",
        pad_fuel = "Kontrolcüde yakıt: %s",
        pad_can = "Kontrolcüde bidon: %s",
        pad_desc = "Sonraki düğme için seç. Yakıt alırken oyunda yalnızca yön tuşu sol ve sağ engellenir.",
        off = "kapalı",
        on = "açık",
        authority = "Resmi kurumlarda yakıt: %s",
        authority_desc = "Polis, hastaneler, sahil güvenlik, itfaiye, santral, korucular, hapishane, adliye, stadyum. Kapalı: pistlerinde ve pompalarında yakıt alınamaz.",
        icons = "Harita simgeleri: %s",
        i_auto = "araca göre",
        i_all = "hepsi",
        icons_desc = "Araca göre: teknede veya deniz uçağında marinalar, uçakta havaalanları, helikopterde pistler. Aksi halde hiçbiri.",
        icon_marina = "Marina simgeleri: %s",
        icon_air = "Havaalanı simgeleri: %s",
        icon_heli = "Helikopter pisti simgeleri: %s",
        icon_desc = "Bu türü haritada gösterir veya gizler.",
        info_marina = "Tekne ve deniz uçakları için yakıt, bidon",
        info_air = "Uçak ve helikopterler için yakıt, bidon",
        info_heli = "Helikopterler için yakıt",
        info_price = "fiyat x%s",
        reset = "Tuşları ve fiyatları sıfırla",
        reset_desc = "Dil dışında her şey ilk haline döner.",
    },
    ["zh-CN"] = {
        desc = "为船只、飞机和直升机加油，并可使用汽油桶。",
        way_marina = "路线点：码头",
        way_air = "路线点：机场",
        way_gas = "路线点：加油站",
        way_desc = "标记最近的地点。再次选择可切换到下一个。",
        prices = "价格：%s",
        p_normal = "正常",
        p_double = "双倍",
        p_free = "免费",
        p_half = "半价",
        prices_desc = "适用于燃油和汽油桶。选择即可更改。",
        key_fuel = "加油按键：%s",
        key_can = "汽油桶按键：%s",
        key_way = "路线点按键：%s",
        key_desc = "选择后按下新按键，Esc 取消。E 和 H 以外的按键在游戏中可能另有作用。",
        pad_fuel = "手柄加油：%s",
        pad_can = "手柄汽油桶：%s",
        pad_desc = "选择可切换到下一个按键。加油时游戏只屏蔽方向键左和右。",
        off = "关闭",
        on = "开启",
        authority = "在警局、医院等处加油：%s",
        authority_desc = "警局、医院、海岸警卫队、消防局、发电站、护林站、监狱、法院和体育场。关闭时无法在其停机坪和油泵加油。",
        icons = "地图图标：%s",
        i_auto = "按载具显示",
        i_all = "全部",
        icons_desc = "按载具显示：乘船或水上飞机时显示码头，乘飞机时显示机场，乘直升机时显示停机坪，其他情况不显示。",
        icon_marina = "码头图标：%s",
        icon_air = "机场图标：%s",
        icon_heli = "停机坪图标：%s",
        icon_desc = "在地图上显示或隐藏此类图标。",
        info_marina = "船只和水上飞机燃油、汽油桶",
        info_air = "飞机和直升机燃油、汽油桶",
        info_heli = "直升机燃油",
        info_price = "价格 x%s",
        reset = "重置按键和价格",
        reset_desc = "恢复初始设置，语言除外。",
    },
    ["zh-TW"] = {
        desc = "為船隻、飛機和直升機加油，並可使用汽油桶。",
        way_marina = "路線點：碼頭",
        way_air = "路線點：機場",
        way_gas = "路線點：加油站",
        way_desc = "標記最近的地點。再次選擇可切換到下一個。",
        prices = "價格：%s",
        p_normal = "正常",
        p_double = "雙倍",
        p_free = "免費",
        p_half = "半價",
        prices_desc = "適用於燃油和汽油桶。選擇即可變更。",
        key_fuel = "加油按鍵：%s",
        key_can = "汽油桶按鍵：%s",
        key_way = "路線點按鍵：%s",
        key_desc = "選擇後按下新按鍵，Esc 取消。E 和 H 以外的按鍵在遊戲中可能另有作用。",
        pad_fuel = "手把加油：%s",
        pad_can = "手把汽油桶：%s",
        pad_desc = "選擇可切換到下一個按鍵。加油時遊戲只會封鎖方向鍵左和右。",
        off = "關閉",
        on = "開啟",
        authority = "在警局、醫院等處加油：%s",
        authority_desc = "警局、醫院、海岸防衛隊、消防局、發電廠、護林站、監獄、法院和體育場。關閉時無法在其停機坪和油泵加油。",
        icons = "地圖圖示：%s",
        i_auto = "依載具顯示",
        i_all = "全部",
        icons_desc = "依載具顯示：乘船或水上飛機時顯示碼頭，乘飛機時顯示機場，乘直升機時顯示停機坪，其他情況不顯示。",
        icon_marina = "碼頭圖示：%s",
        icon_air = "機場圖示：%s",
        icon_heli = "停機坪圖示：%s",
        icon_desc = "在地圖上顯示或隱藏此類圖示。",
        info_marina = "船隻和水上飛機燃油、汽油桶",
        info_air = "飛機和直升機燃油、汽油桶",
        info_heli = "直升機燃油",
        info_price = "價格 x%s",
        reset = "重設按鍵和價格",
        reset_desc = "恢復初始設定，語言除外。",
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
-- The panel's font has 122 letters: no Cyrillic, no Chinese (English there), and not every accent (plain letters there).
local PANEL_ENGLISH = { ["ru"] = true, ["zh-CN"] = true, ["zh-TW"] = true }
local PLAIN = { ["Ã"] = "A", ["Í"] = "I", ["Ó"] = "O", ["Ö"] = "Oe", ["Ü"] = "Ue", ["á"] = "a", ["ã"] = "a", ["ê"] = "e", ["í"] = "i", ["ó"] = "o", ["ù"] = "u", ["ú"] = "u", ["Ą"] = "A", ["ą"] = "a", ["ć"] = "c", ["ę"] = "e", ["ğ"] = "g", ["İ"] = "I", ["ı"] = "i", ["ł"] = "l", ["ś"] = "s", ["ş"] = "s", ["ź"] = "z", ["ż"] = "z" }

local PRICE_FACTORS = { normal = 1, double = 2, free = 0, half = 0.5 }
local PRICE_ORDER = { "normal", "double", "free", "half" }
local PAD_ORDER = { "DPAD_RIGHT", "DPAD_LEFT", "DPAD_UP", "DPAD_DOWN", "LB", "RB", "LS", "RS", "X", "Y", "OFF" }
local PAD_LABELS = { LB = "LB / L1", RB = "RB / R1", LS = "LS / L3", RS = "RS / R3", X = "X", Y = "Y" }
-- Keys that can be chosen. Enter, Backspace, Esc and the arrows work the menu.
local KEYS = { "SPACE", "TAB", "PAGEUP", "PAGEDOWN", "END", "HOME", "INSERT", "DELETE", "LSHIFT", "RSHIFT", "LCTRL", "RCTRL", "LALT",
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

local DEFAULTS = { price = "normal", key_fuel = "E", key_can = "H", key_way = "DELETE", pad_fuel = "DPAD_RIGHT",
    pad_can = "DPAD_LEFT", language = "auto", authority = "off", icons = "auto", icon_marina = "on", icon_air = "on", icon_heli = "on" }
local ICON_ORDER = { "auto", "all", "off" }
local ON_OFF = { "on", "off" }
local settings = {}
for k, v in pairs(DEFAULTS) do
    settings[k] = v
end

local function one_of(list, value)
    for _, v in ipairs(list) do
        if v == value then
            return true
        end
    end
    return false
end

local function save_settings()
    local parts = {}
    for k in pairs(DEFAULTS) do
        parts[#parts + 1] = k .. "=" .. settings[k] .. ";"
    end
    table.sort(parts)
    pcall(vise.storage.set, "settings", table.concat(parts))
end

local function load_settings()
    local ok, text = pcall(vise.storage.get, "settings")
    if not ok or type(text) ~= "string" then
        return
    end
    for k, v in string.gmatch(text, "([%a_]+)=([^;]*);") do
        local list = k == "price" and PRICE_ORDER or (k == "authority" or string.sub(k, 1, 5) == "icon_") and ON_OFF or k == "icons" and ICON_ORDER or k == "language" and LANGUAGES or string.sub(k, 1, 4) == "key_" and KEYS
            or string.sub(k, 1, 4) == "pad_" and PAD_ORDER
        if DEFAULTS[k] and list and one_of(list, v) then
            settings[k] = v
        end
    end
end

local T = TEXTS["en"] -- the menu
local S = TEXTS["en"] -- the panel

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
    T = TEXTS[code]
    S = {}
    for k, v in pairs(PANEL_ENGLISH[code] and TEXTS["en"] or T) do
        S[k] = string.gsub(v, "[\194-\244][\128-\191]*", PLAIN)
    end
    return code
end

local function price(amount)
    return amount * PRICE_FACTORS[settings.price] * (place and place.factor or 1)
end

local function open(p)
    return not p.off or settings.authority == "on"
end

local function pad_label(button, texts)
    return button == "OFF" and texts.off or PAD_LABELS[button] or texts[string.lower(button)]
end

local function key_label(key, texts)
    return texts["k_" .. key] or key
end

local function log(text)
    vise.log("running_on_fumes: " .. text)
end

-- A native that fails is not called again.
local function N(name, sig, ...)
    if failed[name] then
        return nil
    end
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if not ok then
        failed[name] = true
        log(name .. " failed: " .. string.sub(tostring(a), 1, 160))
        return nil
    end
    return a, b, c
end

-- Everything the mod says goes in its own panel: the game's hint box locks the controls while it shows, and the game's
-- button prompts stay on A / Space whatever control they are given.
local function say(text)
    message, message_till = text, now + 4
    log(text)
end

local capture = nil -- { id, till, ready }: the menu is waiting for a new key
-- The weapon wheel is open: the mod shows nothing, blocks nothing and takes no key, the D-pad picks things in there.
local function wheel_open()
    local s = settings
    return (vise.input.is_down("TAB") == true and s.key_fuel ~= "TAB" and s.key_can ~= "TAB")
        or (vise.input.pad_is_down("LB") == true and s.pad_fuel ~= "LB" and s.pad_can ~= "LB")
end

local function held(what)
    if capture or wheel_open() then
        return false
    end
    local button = settings["pad_" .. what]
    return vise.input.is_down(settings["key_" .. what]) == true or (button ~= "OFF" and vise.input.pad_is_down(button) == true)
end

local function valid(e)
    return e ~= nil and vise.native.handle_valid(e) and N("ENTITY::DOES_ENTITY_EXIST", "h->b", e) == true
end

local function position(e)
    return N("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
end

local function distance(ax, ay, bx, by)
    return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end

-- Capacity and level of the tank, or nil for a vehicle without one
local function tank(v)
    local cap, level = buffer.create(16), buffer.create(16)
    N("VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL", "h,buf,buf->", v, cap, level)
    local c, l = buffer.readf32(cap, 0), buffer.readf32(level, 0)
    if c > 0 and c < 100000 and l >= 0 and l <= c * 1.01 then
        return c, l
    end
    return nil
end

local model_kinds = {} -- by model: the game is asked once for each
local function vehicle_kind(v)
    local model = N("ENTITY::GET_ENTITY_MODEL", "h->u64", v)
    if model == nil then
        return "car"
    end
    local key = tostring(model)
    local kind = model_kinds[key]
    if not kind then
        kind = N("VEHICLE::IS_THIS_MODEL_A_BOAT", "u64->b", model) == true and "boat"
            or N("VEHICLE::IS_THIS_MODEL_A_HELI", "u64->b", model) == true and "heli"
            or N("VEHICLE::IS_THIS_MODEL_A_PLANE", "u64->b", model) == true and "plane" or "car"
        model_kinds[key] = kind
    end
    return kind
end

local function find_prop(x, y, z, radius, hash)
    for _, mission in ipairs({ false, true }) do
        local h = N("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", x, y, z, radius, hash, 0, mission)
        if h ~= nil and valid(h) then
            return h
        end
    end
    return nil
end

-- How far the nearest pump is, or nil when there is none within 35 m
local function pump_gap(x, y, z)
    local best = nil
    for _, mission in ipairs({ false, true }) do
        local h = N("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", x, y, z, 35, PUMP, 0, mission)
        if h ~= nil and valid(h) then
            local px, py, pz = position(h)
            local gap = px and math.sqrt((px - x) ^ 2 + (py - y) ^ 2 + (pz - z) ^ 2)
            best = gap and math.min(gap, best or gap) or best
        end
    end
    return best
end

-- Gas stations the player came across; kept for the next time
local learned = {}

local function load_learned()
    local ok, text = pcall(vise.storage.get, "places")
    if ok and type(text) == "string" then
        for kind, x, y in string.gmatch(text, "(%a+):(%-?%d+):(%-?%d+);") do
            if kind == "gas" then
                learned[#learned + 1] = { tonumber(x), tonumber(y), kind }
            end
        end
    end
end

local function learn_at(kind, label, px, py, gap)
    if #learned >= 200 then
        return
    end
    for _, p in ipairs(learned) do
        if p[3] == kind and distance(px, py, p[1], p[2]) < gap then
            return
        end
    end
    learned[#learned + 1] = { math.floor(px + 0.5), math.floor(py + 0.5), kind }
    log(string.format("FOUND %s at %.1f %.1f", label, px, py))
    local parts = {}
    for _, p in ipairs(learned) do
        parts[#parts + 1] = string.format("%s:%d:%d;", p[3], p[1], p[2])
    end
    pcall(vise.storage.set, "places", table.concat(parts))
end

-- A standing car whose tank goes up little by little, not through this mod: the player is at a pump of the game.
local watched = { rise = 0, wait = 0 }
local function watch_car(dt)
    local w, v = watched, last_vehicle
    if fill or not valid(v) or v ~= w.v or vehicle_kind(v) ~= "car" then
        w.v, w.level, w.rise = not fill and v or nil, nil, 0
        return
    end
    w.wait = w.wait - dt
    if w.wait > 0 then
        return
    end
    w.wait = 0.2
    if (N("ENTITY::GET_ENTITY_SPEED", "h->f32", v) or 9) >= 1 then
        w.level, w.rise = nil, 0
        return
    end
    local c, l = tank(v)
    if not c then
        return
    end
    local up = w.level and l / c - w.level or 0
    w.level = l / c
    w.rise = up > 0.0005 and up < 0.15 and w.rise + 1 or 0
    if w.rise == 4 then
        local x, y = position(v)
        for _, g in ipairs(GAS_STATIONS) do
            if not x or distance(x, y, g[1], g[2]) < 45 then
                return
            end
        end
        learn_at("gas", "gas station", x, y, 45)
    end
end

-- What the place offers: marina, airfield and gas hold the reason, or nil; heli: helicopters too; pump: near enough for a can
local function find_place(x, y, z)
    local closed = false -- at a marina that is switched off a pump does not count either
    for _, m in ipairs(MARINAS) do
        closed = closed or (not open(m) and distance(x, y, m[1], m[2]) < m[3] + 40)
    end
    local gap = not closed and pump_gap(x, y, z) or nil
    local p = { marina = gap and "pump" or nil, name = nil }
    p.pump = gap ~= nil and gap < 12
    p.heli = gap ~= nil and gap < 25
    p.name = p.marina and "marina"
    local nearest = 9999
    for _, m in ipairs(MARINAS) do
        local away = open(m) and distance(x, y, m[1], m[2]) or 9999
        if away < m[3] then
            p.marina = p.marina or "list"
            if away < nearest then
                p.name, nearest, p.away = m[4], away, away
            end
            p.pump = p.pump or away < 12
            p.heli = p.heli or m.heli or away < 25
        end
    end
    for _, a in ipairs(AIRFIELDS) do
        local away = distance(x, y, a[1], a[2])
        if away < a[3] and math.abs(y - a[2]) < (a.north or a[3]) then
            -- several points of one airfield overlap: the nearest counts
            if away < (p.field_m or 9999) then
                p.field, p.field_m, p.factor = a[4], away, a.factor
            end
            p.airfield, p.away = "list", math.min(away, p.away or away)
        end
    end
    p.name = p.name or p.field
    for _, h in ipairs(HELIPADS) do
        -- many are on a roof: not for somebody in the street below
        if not p.airfield and open(h) and distance(x, y, h[1], h[2]) < h[3] and math.abs(z - h.z) < 15 then
            p.airfield, p.name, p.factor = "helipad", p.name or h[4], h.factor
            p.away = p.away or distance(x, y, h[1], h[2])
        end
    end
    for _, g in ipairs(GAS_STATIONS) do
        local away = distance(x, y, g[1], g[2])
        if away < 45 then
            p.gas, p.gas_m, p.name = "list", math.min(away, p.gas_m or away), p.name or "gas station"
        end
    end
    for _, g in ipairs(learned) do
        local away = g[3] == "gas" and distance(x, y, g[1], g[2]) or 999
        if away < 45 then
            p.gas, p.gas_m, p.name = p.gas or "learned", math.min(away, p.gas_m or away), p.name or "gas station"
        end
    end
    return p.name and p or nil
end

-- Waypoint key: nearest marina, airfield, gas station, then the second nearest of each... From the menu: only one kind.
-- After a while it starts with the nearest again.
local way, way_at = 0, 0
local kind_way, kind_at = { 0, 0, 0 }, { 0, 0, 0 }
local function next_waypoint(x, y, only)
    local lists = { {}, {}, {} }
    local function add(n, px, py, name)
        table.insert(lists[n], { distance(x, y, px, py), px, py, name })
    end
    local function add_nearest(n, list) -- only the nearest point of each name
        local near = {}
        for _, p in ipairs(list) do
            local old = near[p[4]]
            if open(p) and (not old or distance(x, y, p[1], p[2]) < distance(x, y, old[1], old[2])) then
                near[p[4]] = p
            end
        end
        for _, p in pairs(near) do add(n, p[1], p[2], p[4]) end
    end
    add_nearest(1, MARINAS)
    add_nearest(2, AIRFIELDS)
    for _, g in ipairs(GAS_STATIONS) do add(3, g[1], g[2], S.gas) end
    if not (valid(last_vehicle) and vehicle_kind(last_vehicle) == "plane") then -- a helipad is no use to it
        add_nearest(2, HELIPADS)
    end
    for _, p in ipairs(learned) do
        add(3, p[1], p[2], S.gas)
    end
    local kind, nth
    if only then
        if now - kind_at[only] > 60 then
            kind_way[only] = 0
        end
        kind, nth = only, kind_way[only]
        kind_way[only], kind_at[only] = nth + 1, now
    else
        if now - way_at > 60 then
            way = 0
        end
        kind, nth = way % 3 + 1, math.floor(way / 3)
        way, way_at = (way + 1) % 30, now
    end
    local list = lists[kind]
    table.sort(list, function(a, b) return a[1] < b[1] end)
    local to = list[nth % #list + 1]
    N("HUD::_SET_NEW_WAYPOINT_AT_COORD", "f32,f32,f32,i32->", to[2], to[3], 0, 0)
    say(string.format(S.way, to[4], math.floor(to[1])))
end

-- The gas can in the player's hand: its id, or nil
local function in_hand(ped)
    local hash = buffer.create(16)
    N("WEAPON::GET_CURRENT_PED_WEAPON", "h,buf,i32,b->b", ped, hash, 0, false)
    return buffer.readu32(hash, 0)
end

local function has_can(ped)
    return N("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", ped, FUELCAN, 0, false) == true
end

-- The can in the hand with the content the game gives it as its ammo: { id, guid, ammo, max, litres }, or nil
local function can_in_hand(ped)
    if not CAN_NAMES[in_hand(ped)] then
        return nil
    end
    local guid = buffer.create(16)
    if N("WEAPON::_GET_CURRENT_PED_WEAPON_GUID", "h,buf->b", ped, guid) ~= true then
        return nil
    end
    local out, most = buffer.create(16), buffer.create(16)
    local loaded = N("WEAPON::GET_AMMO_IN_CLIP_BY_INVENTORY_UID", "h,buf,buf->b", ped, out, guid) == true
        and buffer.readu32(out, 0) or 0
    local max_loaded = N("WEAPON::GET_MAX_AMMO_IN_CLIP", "h,u32->i32", ped, FUELCAN) or 0
    local spare = N("WEAPON::_GET_AMMO_COUNT_FOR_PED_WEAPON_GUID", "h,buf->i32", ped, guid) or 0
    local max_spare = N("WEAPON::GET_MAX_AMMO", "h,buf,u32->b", ped, most, FUELCAN) == true and buffer.readu32(most, 0) or 0
    local can = {
        guid = guid,
        id = string.format("%08X%08X%08X%08X", buffer.readu32(guid, 0), buffer.readu32(guid, 4), buffer.readu32(guid, 8),
            buffer.readu32(guid, 12)),
        numbers = string.format("loaded %d of %d, spare %d of %d", loaded, max_loaded, spare, max_spare),
    }
    -- The game shows the stock as the content. A can without a kind of ammo has none, only what is loaded.
    can.kind = N("WEAPON::_GET_CURRENT_AMMO_TYPE_FROM_GUID", "h,buf->u32", ped, guid) or 0
    can.max_loaded = max_loaded
    can.ammo, can.max = spare, max_spare
    if can.kind == 0 or max_spare < 10 then
        can.ammo, can.max = loaded, math.max(max_loaded, max_spare)
    end
    if can.max <= 0 or can.max > 10000000 then
        return can -- content unknown
    end
    can.ammo = math.max(0, math.min(can.ammo, can.max))
    can.litres = can.ammo / can.max * CAN_L
    return can
end

-- Measured in the game: the stock goes up with any reason, but down only with a reason for removing. At 0 the character
-- puts the can on the ground, so 1 of 1000 stays in. A can put down like that has no kind of ammo and never takes any
-- again; a new can comes filled with what is in stock.
local REMOVE_REASON = 0x3B8F078A
local function gas_kind(ped)
    local kind = N("WEAPON::GET_PED_AMMO_TYPE_FROM_WEAPON", "h,u32->u32", ped, FUELCAN) or 0
    return kind ~= 0 and kind or 0x7E2CAA45
end

local function fill_stock(ped, most)
    N("WEAPON::SET_PED_AMMO_BY_TYPE", "h,u32,i32,u32->", ped, gas_kind(ped), most or 1000, 0)
end

local function set_can(ped, can, litres, only_down)
    local ammo = math.max(1, math.floor(litres / CAN_L * can.max + 0.5))
    local kind = gas_kind(ped)
    local stock = N("WEAPON::GET_PED_AMMO_BY_TYPE", "h,u32->i32", ped, kind) or 0
    if ammo > stock and only_down then
        return
    end
    if ammo > stock then
        N("WEAPON::SET_PED_AMMO_BY_TYPE", "h,u32,i32,u32->", ped, kind, ammo, 0)
    end
    if can.max_loaded > 0 then
        N("WEAPON::SET_AMMO_IN_CLIP", "h,buf,i32->b", ped, can.guid, ammo)
    end
    if ammo < stock then
        N("WEAPON::SET_PED_AMMO_BY_TYPE", "h,u32,i32,u32->", ped, kind, ammo, REMOVE_REASON)
    end
end

-- ---- money: cash first, then BuckMe ----

local function money()
    return N("VISE::_ADD_CASH", "u32,i64->i64", WALLET, 0) or -1, N("VISE::_ADD_CASH", "u32,i64->i64", BANK, 0) or -1
end

local function afford()
    local cash, bank = money()
    return math.max(cash, bank, 0)
end

local function charge(amount)
    if amount > 0 then
        owed = { amount = amount + (owed and owed.amount or 0), tries = 0, wait = 0 }
    end
end

local function collect(dt)
    if not owed then
        return
    end
    owed.wait = owed.wait - dt
    if owed.wait > 0 then
        return
    end
    owed.wait = 0.5
    owed.tries = owed.tries + 1
    local cash = N("VISE::_ADD_CASH", "u32,i64->i64", WALLET, 0) or -1
    if cash >= owed.amount then
        local after = N("VISE::_ADD_CASH", "u32,i64->i64", WALLET, -owed.amount)
        if after ~= nil and after >= 0 then
            log(string.format("paid $%d in cash, %d left", owed.amount, after))
            owed = nil
            return
        end
    elseif cash >= 0 then
        local took = N("VISE::_BANK_DEBIT", "i64->i64", owed.amount)
        if took == owed.amount then
            log(string.format("paid $%d by BuckMe", took))
            owed = nil
            return
        end
    end
    if owed.tries > 12 then
        log(string.format("could not collect $%d", owed.amount))
        owed = nil
    end
end

-- ---- filling ----

local function stop_fill(why)
    local f = fill
    fill = nil
    let_go = true
    local cost = math.ceil(f.cost)
    local c, l = tank(f.v)
    charge(cost)
    local text = string.format(S.tank, c and math.floor(l / c * 100 + 0.5) or 0)
    if f.can then
        set_can(f.ped, f.ref, f.litres, true)
        text = text .. string.format(S.left, f.litres)
    elseif cost > 0 then
        text = text .. string.format(S.paid, cost)
    end
    say(why or text)
    if c then
        log(string.format("tank now %.2f of %.2f", l, c))
    end
end

local function start_fill(v, how, price, can, ped)
    local c, l = tank(v)
    fill = { v = v, how = how, price = price, can = can and can.id, litres = can and can.litres, cost = 0, limit = afford(),
        level = l / c, dry = l / c < 0.005, began = now, next_write = 0, ped = ped, ref = can }
    log(string.format("filling (%s) from %.2f of %.2f%s", how, l, c, can and ", can: " .. can.numbers or ""))
end

local function go_on(dt, ped, can)
    local f = fill
    local c = tank(f.v)
    if not c or (f.can and not (can and can.id == f.can and can.litres)) then
        stop_fill()
        return
    end
    local step = f.can and dt * CAN_L / CAN_S / c or dt / FILL_S
    step = math.min(step, 1 - f.level)
    if f.can then
        if now - f.began > 1 and can.litres > f.litres + 2 then
            bad_can = f.can
            log("the can keeps its content: " .. can.numbers)
            stop_fill(S.not_empty)
            return
        end
        step = math.min(step, f.litres / c)
        f.litres = math.max(0, f.litres - step * c)
        f.ped, f.ref = ped, can
        if now >= f.next_write then
            f.next_write = now + 0.1
            set_can(ped, can, f.litres, true)
        end
    else
        if f.price > 0 then
            step = math.min(step, math.max(0, f.limit - f.cost) / f.price)
        end
        f.cost = f.cost + step * f.price
    end
    f.level = f.level + step
    N("VEHICLE::_SET_PETROL_LEVEL_FRACTION", "h,f32->", f.v, math.min(f.level, 1))
    if step <= 0.0000001 or f.level >= 0.9999 then
        if f.dry then
            N("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", f.v, true, true, false)
        end
        stop_fill()
    end
end

-- ---- a gas can ----

local function refill_price(can)
    return math.ceil(price((1 - can.litres / CAN_L) * CAN_REFILL))
end

-- Trades a can that takes nothing any more for a new, full one.
local function swap_can(ped, can, f)
    if not f.phase then
        fill_stock(ped, can.max)
        log("trading the can for a new one: " .. can.numbers)
        N("WEAPON::_REMOVE_WEAPON_FROM_PED_BY_GUID", "h,buf,u32->i32", ped, can.guid, REMOVE_REASON)
        f.phase, f.till = "gone", now + 4
    elseif f.phase == "gone" then
        if not has_can(ped) then
            N("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", ped, FUELCAN, 1, 0)
            f.phase, f.till, f.again = "new", now + 8, now + 3
        end
    elseif has_can(ped) then
        can_fill = nil
        charge(f.price)
        log("traded, now: " .. (can and can.numbers or "not in the hand"))
        say(S.refilled .. (f.price > 0 and string.format(S.paid, f.price) or ""))
        return
    elseif f.again and now > f.again then
        f.again = nil
        N("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", ped, FUELCAN, 1, 1)
    end
    if now > f.till then
        can_fill = nil
        log("trading the can failed: " .. f.phase)
        say(S.no_fill)
    end
end

-- Asks the game to fill the can in the hand and looks whether it did; paid only then.
local function fill_can(ped, can, dt)
    if new_can then
        if can and can.litres then
            new_can = false
            log("new can: " .. can.numbers)
            can_fill = { step = 0, wait = 0, price = 0 }
        elseif not has_can(ped) then
            new_can = false
        end
    end
    local f = can_fill
    if not f then
        return
    end
    if f.phase then
        swap_can(ped, can, f)
        return
    end
    if not (can and can.litres) then
        can_fill = nil
        return
    end
    if can.litres < CAN_L * 0.98 and can.kind == 0 then
        swap_can(ped, can, f)
        return
    end
    if can.litres >= CAN_L * 0.98 then
        can_fill = nil
        charge(f.price)
        log(string.format("can full after try %d: %s", f.step, can.numbers))
        if f.price > 0 then
            say(S.refilled .. string.format(S.paid, f.price))
        end
        return
    end
    f.wait = f.wait - dt
    if f.wait > 0 then
        return
    end
    f.step, f.wait = f.step + 1, 0.8
    if f.step <= 3 then
        set_can(ped, can, CAN_L)
    else
        can_fill = nil
        log("the can stays empty: " .. can.numbers)
        say(S.no_fill)
    end
end

local function give_can(ped, can)
    if can then
        can_fill = { step = 0, wait = 0, price = refill_price(can) }
        return
    end
    if has_can(ped) then
        say(S.have_can)
        return
    end
    fill_stock(ped)
    -- Fit 0 takes the can only if there is room for it. The default would delete what it replaces.
    local ok = N("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", ped, FUELCAN, 1, 0)
    log(string.format("gas can asked for, result %s, in hand %08X", tostring(ok), in_hand(ped)))
    if ok == 1 then
        can_waiting = { till = now + 7, again = now + 3, before = in_hand(ped), price = math.ceil(price(CAN_NEW)) }
    else
        say(S.no_give)
    end
end

local can_check = nil -- looks at the hand a moment after the can came
local function check_can(ped)
    if can_check and now > can_check.at then
        local hash = in_hand(ped)
        log(string.format("after buying: in hand %08X, before %08X", hash, can_check.before))
        if hash ~= 0 and hash ~= can_check.before and hash ~= 0xA2719263 then
            CAN_NAMES[hash] = true
        end
        can_check = nil
    end
    local w = can_waiting
    if not w then
        return
    end
    if has_can(ped) then
        can_waiting = nil
        can_check = { at = now + 2, before = w.before }
        charge(w.price)
        new_can = true
        say(S.bought .. (w.price > 0 and string.format(S.paid, w.price) or ""))
    elseif w.again and now > w.again then
        -- no room: fit 1 puts what the player holds on the ground
        w.again = nil
        log("gas can asked for again with a swap, result "
            .. tostring(N("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", ped, FUELCAN, 1, 1)))
    elseif now > w.till then
        can_waiting = nil
        say(S.no_arrive)
    end
end

-- ---- the mod's own pumps ----

-- A pump is there while the player is near. The game makes it some time after it was asked for and tells no handle, so it
-- is looked for at its place.
local PUMP_NEAR, PUMP_FAR = 150, 200

local function delete_pump(m)
    if m.h and valid(m.h) then
        N("OBJECT::DELETE_OBJECT", "buf->", buffer.fromstring(m.h))
    end
    m.h, m.wait, m.tries = nil, nil, 0
end

local function step_pumps(dt, x, y)
    for _, m in ipairs(MARINAS) do
        local away = m.turn and (open(m) and distance(x, y, m[1], m[2]) or 9999)
        if away and m.h and not valid(m.h) then
            m.h, m.wait = nil, nil
        end
        if away and away > PUMP_FAR then
            if m.h or m.wait then
                m.h = m.h or find_prop(m[1], m[2], m.z, 1, PUMP)
                delete_pump(m)
            end
            m.tries = 0
        elseif away and not m.h and (m.wait or away < PUMP_NEAR) then
            m.h = find_prop(m[1], m[2], m.z, 1, PUMP)
            if m.h then
                m.wait, m.tries = nil, 0
                N("ENTITY::SET_ENTITY_HEADING", "h,f32->", m.h, m.turn)
                N("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", m.h, true)
            elseif m.wait then
                m.wait = m.wait + dt
                if m.wait > 20 then
                    m.wait = nil
                    log(string.format("the pump at %.1f %.1f did not come", m[1], m[2]))
                end
            elseif (m.tries or 0) < 3 then
                m.tries = (m.tries or 0) + 1
                if N("VISE::_CREATE_OBJECT", "u64,v3,b->i32", PUMP, m[1], m[2], m.z, false) == 1 then
                    m.wait = 0
                end
            end
        end
    end
end

-- What E, H and the D-pad do in the game itself. It is off while the mod shows what they do here (and until the key is let
-- go), so that filling opens no character wheel, hits no car and turns no helicopter.
local KEY_ACTIONS = {
    0x7DCA9C75, -- talk
    0xB73BCA77, 0xF19BE385, -- context, context secondary
    0xF1301666, -- vehicle headlight
    vise.joaat("INPUT_VEH_FLY_YAW_LEFT"), vise.joaat("INPUT_VEH_FLY_YAW_RIGHT"),
}
local FIST_ACTIONS = {
    0xB2F377E8, -- melee attack
    vise.joaat("INPUT_MELEE_ATTACK_LIGHT"), vise.joaat("INPUT_MELEE_ATTACK_HEAVY"), vise.joaat("INPUT_MELEE_GRAPPLE"),
}
local PAD_ACTIONS = { -- only with a controller: with the keyboard this took the weapon wheel away
    0x972F8D1E, 0xAC4BD4F1, -- character wheel, wheel menu
    0xE8342FF2, 0x580C4473, -- info, HUD special
    -- measured: what answers to D-pad right (on foot, in a vehicle), names unknown; moving in menus is left alone
    0x9E9C0EE4, 0x73846677, 0xEED15F18, 0x08BD758C, 0x28725E5D, 0x20190AB4, 0x6D1319BE, 0xC1989F95, 0x52BE9169, 0x35FE20E3,
    0x51B5B887, 0xF72F6DE8, 0x50BA1A77, 0x3E7CF9A4, 0xB985AA5E, 0x41E80497, 0x24E94299, 0xE3238029, 0xC870B7ED, 0x23B3BDBA,
    -- and to D-pad left
    0x827E9EE8, 0x80F28E95, 0x9EDC8D65, 0x877F1027, 0xE0D75B00, 0xC97792B7, 0x540B2C5C, 0x7851FB31, 0x1C69712E, 0xF2B5002A,
    0x3C99CA5C, 0xC7083798, 0x7D7CF35A, 0x9046260A, 0x73AE2036,
}

local function quiet(actions)
    for _, action in ipairs(actions) do
        N("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, action, false)
    end
end

local function pad_used()
    for _, what in ipairs({ "pad_fuel", "pad_can" }) do
        if settings[what] ~= "OFF" and vise.input.pad_is_down(settings[what]) == true then
            return true
        end
    end
    return UIKit.input.device() == "pad"
end

-- On foot E is also the key to punch: the mod takes it only from somebody who stands still and is left alone.
local foot = { on = false, still = 0, danger_till = 0, look = 0 }
local function watch_foot(dt, ped, x, y, z, inside, near)
    foot.on = not inside
    if inside then
        foot.still, foot.health, foot.danger_till = 0, nil, 0
        return
    end
    foot.still = (N("ENTITY::GET_ENTITY_SPEED", "h->f32", ped) or 0) < 1 and foot.still + dt or 0
    local why = nil
    local health = N("ENTITY::GET_ENTITY_HEALTH", "h->i32", ped)
    if health and foot.health and health < foot.health then
        why, foot.next_till = "hurt", now + 8
    end
    foot.health = health
    foot.look = foot.look - dt
    if not why and near and foot.look <= 0 then
        foot.look = 0.25
        if N("PED::IS_PED_IN_MELEE_COMBAT", "h->b", ped) == true then
            why, foot.next_till = "melee", now + 2
        elseif (N("PED::COUNT_PEDS_IN_COMBAT_WITH_TARGET_WITHIN_RADIUS", "h,v3,f32,i32->i32", ped, x, y, z, 12.0, 0) or 0) > 0 then
            why, foot.next_till = "attacker", now + 4
        end
    end
    if why then
        if now >= foot.danger_till then
            log("a fight (" .. why .. "): keys are left alone")
        end
        foot.danger_till = math.max(foot.danger_till, foot.next_till)
    end
end

local function in_danger()
    return foot.on and now < foot.danger_till
end

local function standing()
    return not foot.on or foot.still > 0.3
end

local function quiet_keys(ped)
    if wheel_open() or (not capture and (in_danger() or (not fill and not standing()))) then
        return
    end
    local fuel, buy = held("fuel"), held("can")
    if not buy then
        buy_held, buy_done = 0, false
    end
    local using = fill or (fuel and (box or let_go)) or (buy and (box or buy_held > 0))
    -- with the police around the player keeps the fists until a key is really held
    if using or (box and not box.trunk and (N("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped) or 0) == 0) then
        quiet(KEY_ACTIONS)
        -- the fists only when E is what the mod waits for, not for a gas can on H and not for somebody with a controller
        local on_e = settings.key_fuel == "E" and (fill or let_go or box and box.fuel) or settings.key_can == "E"
        if foot.on and (capture or on_e) and (not pad_used() or vise.input.is_down("E") == true) then
            quiet(FIST_ACTIONS)
        end
        if pad_used() then
            quiet(PAD_ACTIONS)
        end
    end
end

-- Planes and helicopters are filled on the ground or on the water, not while they hover.
local function landed(v, kind)
    if kind ~= "heli" and kind ~= "plane" then
        return true
    end
    return (N("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND", "h,b->f32", v, false) or 0) < 4
        or N("ENTITY::IS_ENTITY_IN_WATER", "h->b", v) == true
end

local function hold_line(what, text)
    local button = settings["pad_" .. what]
    local name = UIKit.input.device() == "pad" and button ~= "OFF" and pad_label(button, S) or key_label(settings["key_" .. what], S)
    return string.format(S.hold, name, text)
end

-- ---- icons on the map ----

-- blip_style_store: fades like the game's gas stations when the map zooms out.
-- With blip_style_store_gas_station the map hides the icons, with blip_style_safehouse they never fade.
local PARENT_STYLE = 0xFF09764C
local icon_styles = nil -- style of each kind, or false: the game or VISE does not take them
local icon_tries, icon_retry = 0, 0
local icon_wanted, icon_live = {}, {} -- by key: { x, y, z, kind, text }, the live ones with their blip id
local icon_state, icon_timer, icon_check = nil, 0, nil
local icons_left = false -- more icons wait for the next frame
local seaplanes = {} -- models that were seen on the water

local function make_icon_styles()
    icon_tries, icon_retry = icon_tries + 1, now + 5
    local map = GameUI.map
    local styles, why = {}, nil
    for kind, file in pairs({ marina = "marina", air = "airfield", heli = "helipad" }) do
        local sprite, err = map.sprite(kind, { image = "running_on_fumes/" .. file .. ".png", frame = "none" })
        why = why or err
        if sprite then
            styles[kind], err = map.style(kind, { parent = PARENT_STYLE, sprite = sprite })
            why = why or err
        end
    end
    if styles.marina and styles.air and styles.heli then
        icon_styles = styles
        log("map icons ready")
    elseif icon_tries >= 4 then
        icon_styles = false
        log("no map icons: " .. tostring(why))
    end
end

-- One icon for the points of one name that are close together
local function icon_points(list)
    local groups = {}
    for _, p in ipairs(list) do
        if open(p) then
            local group = nil
            for _, g in ipairs(groups) do
                if g[1][4] == p[4] and distance(p[1], p[2], g[1][1], g[1][2]) < 300 then
                    group = g
                    break
                end
            end
            if not group then
                group = {}
                groups[#groups + 1] = group
            end
            group[#group + 1] = p
        end
    end
    local points = {}
    for _, g in ipairs(groups) do
        local mx, my = 0, 0
        for _, p in ipairs(g) do
            mx, my = mx + p[1] / #g, my + p[2] / #g
        end
        table.sort(g, function(a, b) return distance(a[1], a[2], mx, my) < distance(b[1], b[2], mx, my) end)
        points[#points + 1] = g[1]
    end
    return points
end

-- What the player travels with, or used last and still has nearby
local function icon_view(x, y)
    if settings.icons ~= "auto" then
        return settings.icons
    end
    local v = last_vehicle
    if not valid(v) then
        return "none"
    end
    local vx, vy = position(v)
    if not vx or distance(x, y, vx, vy) > 100 then
        return "none"
    end
    local kind = vehicle_kind(v)
    if kind == "plane" then
        local model = tostring(N("ENTITY::GET_ENTITY_MODEL", "h->u64", v))
        seaplanes[model] = seaplanes[model] or N("ENTITY::IS_ENTITY_IN_WATER", "h->b", v) == true
        return seaplanes[model] and "sea" or "plane"
    end
    return kind == "car" and "none" or kind
end

local function plan_icons(view)
    icon_wanted = {}
    local code = settings.language == "auto" and game_language() or settings.language
    -- the game has the letters of these only when it runs in that language itself
    local texts = PANEL_ENGLISH[code] and code ~= game_language() and TEXTS["en"] or T
    local function add(p, kind, z)
        if settings["icon_" .. kind] == "on" then
            local text = "~case_upper~" .. p[4] .. "~case_end~~n~" .. texts["info_" .. kind]
            if p.factor then
                text = text .. ", " .. string.format(texts.info_price, tostring(p.factor))
            end
            icon_wanted[string.format("%s %.0f %.0f %s", kind, p[1], p[2], text)] = { x = p[1], y = p[2], z = z, kind = kind, text = text }
        end
    end
    for _, p in ipairs(icon_points(MARINAS)) do
        if view == "all" or view == "boat" or view == "sea" then
            add(p, "marina", p.z)
        elseif view == "heli" and p.heli then
            add(p, "heli", p.z)
        end
    end
    for _, p in ipairs(AIRFIELDS) do -- every point: hangars and heliports of one airfield are different places
        if p.pad then
            if view == "all" or view == "heli" then
                add(p, "heli", 5)
            end
        elseif view == "all" or view == "plane" or (view == "sea" and p.sea) then
            add(p, "air", 5)
        end
    end
    for _, p in ipairs(icon_points(HELIPADS)) do
        if view == "all" or view == "heli" then
            add(p, "heli", p.z)
        end
    end
end

local function icon_gone(key, icon)
    local ok, bx, by, bz = pcall(vise.native.call, "MAP::GET_BLIP_COORDS", "i32->v3", icon.id)
    if not ok or distance(bx, by, icon.x, icon.y) <= 5 then
        return false
    end
    if bx == 0 and by == 0 and bz == 0 then -- otherwise the id belongs to another blip now
        GameUI.remove_blip(icon.id)
    end
    icon_live[key] = nil
    return true
end

-- The game drops blips when a save is loaded: one is looked at now and then, and when it is gone, all of them.
local function check_icon()
    local key, icon = next(icon_live, icon_check ~= nil and icon_live[icon_check] and icon_check or nil)
    icon_check = key
    if key and icon_gone(key, icon) then
        icon_check = nil
        for other, it in pairs(icon_live) do
            icon_gone(other, it)
        end
    end
end

local function step_icons(dt, x, y)
    if icon_styles == false then
        return
    elseif not icon_styles then
        if now >= icon_retry then
            make_icon_styles()
        end
        return
    end
    icon_timer = icon_timer - dt
    if icon_timer <= 0 then
        icon_timer = 0.5
        check_icon()
        local view = icon_view(x, y)
        local s = settings
        local state = table.concat({ view, s.icon_marina, s.icon_air, s.icon_heli, s.authority, s.language }, " ")
        if state ~= icon_state then
            icon_state = state
            plan_icons(view)
        end
    end
    local left = 4 -- a few at a time
    for key, icon in pairs(icon_live) do
        if not icon_wanted[key] and left > 0 then
            left = left - 1
            GameUI.remove_blip(icon.id)
            icon_live[key] = nil
        end
    end
    for key, icon in pairs(icon_wanted) do
        if left <= 0 then
            break
        end
        if not icon_live[key] then
            left = left - 1
            local id, err = GameUI.map.blip({ x = icon.x, y = icon.y, z = icon.z }, { style = icon_styles[icon.kind], text = icon.text })
            if id then
                icon.id = id
                icon_live[key] = icon
            else
                icon_wanted[key] = nil
                log("no icon for " .. icon.text .. ": " .. tostring(err))
                break
            end
        end
    end
    icons_left = left <= 0
end

-- ---- the menu ----

local bridge = MenuBridge.new()
local page = nil
local want_way = nil -- a waypoint asked for in the menu
local way_wait = false -- the waypoint key was just chosen and is still down

local function row_label(id)
    if id == "price" then
        return string.format(T.prices, T["p_" .. settings.price])
    elseif id == "authority" then
        return string.format(T.authority, T[settings.authority])
    elseif id == "icons" then
        return string.format(T.icons, settings.icons == "off" and T.off or T["i_" .. settings.icons])
    elseif string.sub(id, 1, 5) == "icon_" then
        return string.format(T[id], T[settings[id]])
    elseif id == "language" then
        -- starts with the English word, so that it is found again after a wrong pick
        local auto = settings.language == "auto"
        return "Language: " .. (auto and "Auto (" .. LANGUAGE_NAMES[game_language()] .. ")" or LANGUAGE_NAMES[settings.language])
    elseif string.sub(id, 1, 4) == "key_" then
        return string.format(T[id], key_label(settings[id], T))
    elseif string.sub(id, 1, 4) == "pad_" then
        return string.format(T[id], pad_label(settings[id], T))
    end
    return T[id]
end

local ROWS = { -- id, description
    { "way_marina", "way_desc" }, { "way_air", "way_desc" }, { "way_gas", "way_desc" }, { "price", "prices_desc" },
    { "authority", "authority_desc" }, { "icons", "icons_desc" }, { "icon_marina", "icon_desc" }, { "icon_air", "icon_desc" },
    { "icon_heli", "icon_desc" },
    { "key_fuel", "key_desc" }, { "key_can", "key_desc" }, { "key_way", "key_desc" }, { "pad_fuel", "pad_desc" },
    { "pad_can", "pad_desc" }, { "reset", "reset_desc" }, { "language", nil },
}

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

local function next_of(list, value)
    for i, v in ipairs(list) do
        if v == value then
            return list[i % #list + 1]
        end
    end
    return list[1]
end

local function pick(id)
    if id == "way_marina" or id == "way_air" or id == "way_gas" then
        want_way = id == "way_marina" and 1 or id == "way_air" and 2 or 3
        return
    end
    if string.sub(id, 1, 4) == "key_" then
        capture = { id = id, till = now + 10, ready = false }
        return
    end
    if id == "price" then
        settings.price = next_of(PRICE_ORDER, settings.price)
    elseif id == "authority" then
        settings.authority = next_of(ON_OFF, settings.authority)
        place_timer = 0
    elseif id == "icons" then
        settings.icons = next_of(ICON_ORDER, settings.icons)
    elseif string.sub(id, 1, 5) == "icon_" then
        settings[id] = next_of(ON_OFF, settings[id])
    elseif id == "language" then
        settings.language = next_of(LANGUAGES, settings.language)
        apply_language()
    elseif id == "reset" then
        for k, v in pairs(DEFAULTS) do
            if k ~= "language" then
                settings[k] = v
            end
        end
    else
        local other = id == "pad_fuel" and "pad_can" or "pad_fuel"
        repeat
            settings[id] = next_of(PAD_ORDER, settings[id])
        until settings[id] == "OFF" or settings[id] ~= settings[other]
    end
    save_settings()
    refresh_menu()
end

local function build_menu()
    load_settings()
    log("language " .. apply_language())
    page = bridge:add_menu("running_on_fumes", "Running on Fumes", T.desc)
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
    if vise.input.is_down("ESCAPE") == true or now > capture.till then
        capture = nil
    elseif not capture.ready then
        capture.ready = down == nil and vise.input.is_down("ENTER") ~= true
    elseif down then
        local id = capture.id
        capture = nil
        let_go, buy_done, way_wait = true, true, true -- the key does nothing until it is let go
        for _, other in ipairs({ "key_fuel", "key_can", "key_way" }) do
            if other ~= id and settings[other] == down then
                say(string.format(S.taken, key_label(down, S)))
                return
            end
        end
        settings[id] = down
        save_settings()
        refresh_menu()
        say(string.format(S[id] or TEXTS["en"][id], key_label(down, S)))
    end
end

-- The nearest vehicle within 4 m, looked up four times a second. Not GET_CLOSEST_VEHICLE: that one can crash inside the
-- game when it is asked over and over.
local near_v, near_next, near_told = nil, 0, false
local function nearest_vehicle(x, y, z)
    if now < near_next then
        return valid(near_v) and near_v or nil
    end
    near_next, near_v = now + 0.25, nil
    if failed["ITEMSETS::DESTROY_ITEMSET"] then
        return nil -- sets would pile up
    end
    local set = N("ITEMSETS::CREATE_ITEMSET", "b->i32", true)
    if not set or set == 0 or set == -1 then
        return nil
    end
    N("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,i32,i32->i32", x, y, z, 4.0, set, 2) -- 2 = vehicles
    local best = 4.0
    for i = 0, math.min(N("ITEMSETS::GET_ITEMSET_SIZE", "i32->i32", set) or 0, 64) - 1 do
        local item = N("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i, set)
        local v = item and N("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", "i32->h", item)
        if valid(v) then
            local vx, vy, vz = position(v)
            local far = vx and math.sqrt((vx - x) ^ 2 + (vy - y) ^ 2 + (vz - z) ^ 2)
            if far and far <= best then
                near_v, best = v, far
            end
        end
    end
    N("ITEMSETS::DESTROY_ITEMSET", "i32->", set)
    if near_v and not near_told then
        near_told = true
        log(string.format("vehicle search works, nearest %.1f m away", best))
    end
    return near_v
end

-- Where the player was at the last update, for the chores between two updates; car: sitting in one, no place matters
local pump_timer = 0
local at = { x = nil, y = nil, z = nil, car = false }

-- The two larger jobs, never both in one frame and not in a frame with an update
local function chores()
    if at.car then
        place, place_timer = nil, 0
    elseif at.x and place_timer <= 0 then
        place_timer = 1
        place = find_place(at.x, at.y, at.z)
        return
    end
    if at.x and pump_timer <= 0 then
        step_pumps(0.5 - pump_timer, at.x, at.y)
        pump_timer = 0.5
    end
end

-- At the open trunk of a car E belongs to the game: it opens the storage there. Pouring still works from the side, and from
-- behind while the trunk is shut.
local TRUNK, TRUNK_REACH = 5, 2.2 -- door, metres around the middle of the rear end
local rears = {} -- by model: how far the rear end is behind the middle
local function at_open_trunk(v, x, y)
    if (N("VEHICLE::GET_VEHICLE_DOOR_ANGLE_RATIO", "h,i32->f32", v, TRUNK) or 0) <= 0.1 then
        return false
    end
    local model = N("ENTITY::GET_ENTITY_MODEL", "h->u64", v)
    local key = tostring(model)
    if model and not rears[key] then
        local lo, hi = buffer.create(16), buffer.create(16)
        N("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", model, lo, hi)
        rears[key] = math.max(1, math.min(8, -buffer.readf32(lo, 4)))
    end
    local bx, by = N("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", v, 0, -(rears[key] or 2.3), 0)
    return bx ~= nil and distance(x, y, bx, by) < TRUNK_REACH
end

local way_pressed = false
local ask_again = false -- the game did not tell the balance, the next frame asks again
local function update(dt)
    box, ask_again = nil, false
    at.x = nil
    local ped = N("PLAYER::PLAYER_PED_ID", "->h")
    if not valid(ped) then
        fill = nil
        return
    end
    local x, y, z = position(ped)
    if not x then
        return
    end
    at.x, at.y, at.z = x, y, z
    step_icons(dt, x, y)
    if capture then
        if fill then
            stop_fill()
            message = nil
        end
        capture_key()
        if capture then
            message = nil
            box = { title = S.fuel, line = string.format(S.press, string.format(S[capture.id] or TEXTS["en"][capture.id], "...")) }
        end
        return
    end
    local v = N("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    local inside = valid(v)
    if inside then
        last_vehicle = v
    end
    -- in a car there is nothing to offer, only the game's own pumps are watched
    local in_car = inside and vehicle_kind(v) == "car"
    at.car = in_car
    if in_car then
        place = nil
    end
    local target = inside and not in_car and v or nil
    if not inside and valid(last_vehicle) then
        local vx, vy = position(last_vehicle)
        if vx and distance(x, y, vx, vy) < (vehicle_kind(last_vehicle) == "car" and 4 or 9) then
            target = last_vehicle
        end
    end
    local can = not inside and can_in_hand(ped) or nil
    if can and not target then
        target = nearest_vehicle(x, y, z)
    end

    if want_way then
        next_waypoint(x, y, want_way)
        want_way = nil
    elseif way_wait then
        way_wait = vise.input.is_down(settings.key_way) == true
    elseif way_pressed then
        next_waypoint(x, y)
    end
    way_pressed = false
    watch_car(dt)
    watch_foot(dt, ped, x, y, z, inside, place ~= nil or target ~= nil)
    check_can(ped)
    fill_can(ped, can, dt)

    local want = held("fuel")
    if not want then
        let_go = false
    end
    if fill then
        if not want or in_danger() or fill.v ~= target or (N("ENTITY::GET_ENTITY_SPEED", "h->f32", fill.v) or 0) > 3 then
            stop_fill()
        else
            go_on(dt, ped, can)
        end
        if fill then
            box = { title = fill.can and S.pouring or S.refueling, share = fill.level,
                line = fill.can and string.format(S.can_left, fill.litres) or string.format("$%d", math.ceil(fill.cost)) }
        end
        return
    end

    if in_danger() then
        buy_held = 0
        return
    end
    want = want and standing()
    local lines = {}
    local share = nil
    local trunk = can and target and vehicle_kind(target) == "car" and at_open_trunk(target, x, y) or false
    if target and not trunk then
        local c, l = tank(target)
        local kind = vehicle_kind(target)
        local at_pump = place and ((kind == "boat" and place.marina)
            or ((kind == "heli" or kind == "plane") and place.airfield) or (kind == "heli" and place.heli)
            or (kind == "plane" and place.marina and N("ENTITY::IS_ENTITY_IN_WATER", "h->b", target) == true))
        still = target == still_v and (N("ENTITY::GET_ENTITY_SPEED", "h->f32", target) or 99) < 1.5 and still + dt or 0
        still_v = target
        local slow = still > STILL_S
        if c and slow and l / c < 0.98 and landed(target, kind) then
            if can and can.litres and can.litres > 0.05 and can.id ~= bad_can and not can_fill then
                local text = string.format(S.pour, can.litres)
                share = l / c
                lines[#lines + 1] = hold_line("fuel", text)
                if want and not let_go then
                    start_fill(target, "can", 0, can, ped)
                    return
                end
            elseif at_pump then
                local text = string.format(S.refuel, math.ceil(price((1 - l / c) * PRICE[kind])))
                share = l / c
                lines[#lines + 1] = hold_line("fuel", text)
                if want and not let_go then
                    if price(1) > 0 and afford() < 1 then
                        -- -1: the game did not tell the balance this time, so it is asked again
                        local cash, bank = money()
                        if cash >= 0 and bank >= 0 then
                            let_go = true
                            say(S.no_money)
                        else
                            ask_again = true
                        end
                    else
                        start_fill(target, string.format("%s, %.0f m from the middle", place.name, place.away or -1), price(PRICE[kind]), nil)
                    end
                    return
                end
            end
        end
    end
    if not inside and place and ((place.gas_m and place.gas_m < BUY_M) or place.pump or target)
        and (N("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped) or 0) == 0 and not can_waiting and not can_fill and not new_can
        and (not can or (can.litres and can.litres < CAN_L * 0.98)) then
        local cost = can and refill_price(can) or math.ceil(price(CAN_NEW))
        local text = string.format(can and S.refill or S.buy, cost)
        lines[#lines + 1] = hold_line("can", text)
        if held("can") and standing() then
            buy_held = buy_held + dt
            if buy_held >= HOLD_BUY_S and not buy_done then
                buy_done = true
                log(string.format("can wanted %.0f m from the middle of the gas station", place.gas_m or -1))
                if cost > 0 and afford() < cost then
                    say(S.no_money)
                else
                    give_can(ped, can)
                end
            end
        end
    end
    if #lines > 0 then
        box = { title = share and S.fuel or S.can, share = share, fuel = share ~= nil, trunk = trunk, line = table.concat(lines, "\n") }
    end
end

-- The game's look: the kit's panel, with a meter while the tank fills
local panel = UIKit.panel({ title = "Fuel", anchor = "bottom", width = 520 })
panel:hide()
local panel_on, panel_line = false, nil -- what the panel shows now
local function draw_panel()
    local show = not fill and message and now < message_till and { title = S.fuel, line = message } or box
    if not show or wheel_open() then
        if panel_on then
            panel:hide()
            panel_on, panel_line = false, nil
        end
        return
    end
    if show.line ~= panel_line then
        panel_line = show.line
        local lines = {}
        for line in string.gmatch(show.line, "[^\n]+") do
            lines[#lines + 1] = line
        end
        -- as wide as the longest line, the kit would cut it
        local look, draw = UIKit.look.hud, UIKit.draw
        local wide = 520
        for _, line in ipairs(lines) do
            wide = math.max(wide, draw.measure(line, draw.cap_size(look.line_cap, "plain"), "plain") + look.pad * 2 + 8)
        end
        panel.width = math.min(wide, 1500)
        panel.lines = lines
    end
    panel.title = show.title
    panel.value = show.share and string.format("%d %%", math.floor(show.share * 100 + 0.5)) or nil
    panel.meter = show.share and { math.min(show.share, 1) } or nil
    if not panel_on then
        panel:show()
        panel_on = true
    end
end

-- The mod rests while there is nothing to do: it looks around four times a second, ten times while a hint shows, and works
-- every frame only while a key is held or something is being filled, bought or put on the map.
local REST_S, HINT_S = 0.25, 0.1
local since_update, since_kit, since_shown = REST_S, 0, 0
local function pause_length()
    if fill or capture or can_fill or can_waiting or new_can or let_go or icons_left or want_way or way_pressed or ask_again then
        return 0
    elseif box then
        return (held("fuel") or held("can")) and 0 or HINT_S
    end
    return REST_S
end

-- Asking for a click in the menu is the dearest call of all (measured: 0.15 ms), so it is rare until somebody uses the menu.
local poll_timer, poll_fast, gui_timer = 0, 0, 0
vise.on_tick(function(dt)
    dt = dt or 0
    now = now + dt
    if vise.native.available() then
        if not page then
            build_menu()
        end
        poll_timer = poll_timer - dt
        if poll_timer <= 0 then
            if bridge:poll() then
                poll_fast = now + 20
            end
            poll_timer = now < poll_fast and 0.1 or 0.5
        end
        if not capture and not way_wait and vise.input.just_pressed(settings.key_way) then
            way_pressed = true
        end
        since_update = since_update + dt
        place_timer, pump_timer = place_timer - dt, pump_timer - dt
        if since_update >= pause_length() then
            update(math.min(since_update, 0.3))
            since_update = 0
            if icons_left or now >= gui_timer then -- it only has to finish taking icons off the map
                gui_timer = now + 1
                GameUI.update()
            end
            if place_timer < -0.2 or pump_timer < -0.5 then -- no frame without an update: not put off for ever
                chores()
            end
        else
            chores()
        end
        if box or fill or let_go or buy_done or buy_held > 0 then
            local ped = N("PLAYER::PLAYER_PED_ID", "->h")
            if valid(ped) then
                quiet_keys(ped)
            end
        end
        collect(dt)
    end
    draw_panel()
    -- the kit draws frame by frame; with nothing to show it needs no more than a look now and then
    since_kit = since_kit + dt
    since_shown = panel_on and 0 or since_shown + dt
    if since_shown < 0.5 or since_kit >= 0.25 then
        UIKit.tick(since_kit)
        since_kit = 0
    end
end)

vise.on_unload(function()
    GameUI.close_all()
    for _, m in ipairs(MARINAS) do
        delete_pump(m)
    end
end)

load_learned()
log("1.0.3 loaded")
