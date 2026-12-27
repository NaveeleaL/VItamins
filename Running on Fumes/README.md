# Running on Fumes

![Running on Fumes](Thumbnail.png)

**[Download 1.0.3](../../../releases/tag/running-on-fumes-v1.0.3)**

In GTA VI you can fill up your car, but not your boat, plane or helicopter. Running on Fumes adds that: 23 marinas, 12 airfields and 44 helipads all over Leonida where you can refuel, plus gas cans you can buy, refill and pour into any vehicle.

## How to use it

- **Hold E** (D-pad right) to refuel. Sit in the vehicle or stand next to it, and let go whenever you've had enough. You only pay for what went in.
- On foot you have to stand still for that. While you're moving or in a fight, E stays your punch key.
- **Hold H** (D-pad left) on foot to buy or refill a gas can.
- **Delete** sets a waypoint to the nearest marina, airfield and gas station. Press it again for the next one.

![Refueling a yacht next to the pumps of a marina](Screenshot_Marina.png)

## Where you can refuel

- Boats and seaplanes: at marinas. The game already has fuel pumps at some of them, the mod adds the missing ones.
- Planes: at airfields.
- Helicopters: at airfields, on helipads and right next to the pumps of a marina.
- Cars and motorcycles: at the gas stations, just like before. The mod doesn't change that.
- Another 14 helipads and the pump at the Coast Guard in Port Gellhorn belong to police, hospitals, coast guard and so on. They are switched off at first, because in a normal playthrough you can't really use them, at some you get shot at right away. You can turn them on in the menu.

## Finding the right spot

- Marinas: I haven't tried every single berth, so some might be too far away. If refueling doesn't work where you are, look out for the fuel pumps and stop next to them.
- Airports and airfields: it's mostly the hangars where you can refuel.
- I left out some docks on purpose, not every one of them needs a gas station. If an important dock, airfield or helipad is missing, please [open an issue](../../../issues/new/choose) and describe where it is, ideally with a screenshot of the place and one of the map.

## Prices

- A full tank costs $90 for a boat, $160 for a helicopter and $220 for a plane. If the tank is half full, you pay half.
- A gas can costs $40, refilling an empty one $15.
- Some places charge more: the private Belville Landing Strip takes three times as much, the cruise ship helipad two and a half times.
- Prices can be set to normal, double, half or free.

## Gas cans

- Available at gas stations. At marinas and airfields you have to stand next to a pump or your boat or aircraft.
- A can holds 20 liters. The game's own percentage goes down while you pour.
- The can always keeps 1 %, because the game makes you drop an empty one.
- At the open trunk of a car you can't pour, because E opens the game's storage there. Pour from the side, or from behind with the trunk closed.

![Refuel or buy a gas can on board](Screenshot_Gas_Can.png)

## Map icons

- Marinas, airfields and helipads have their own icons on the map, with name and info when you hover over them.
- By default you only see what fits your vehicle: marinas in a boat or seaplane, airfields in a plane, helipads in a helicopter.
- You can also show all of them, hide them all, or switch each kind on and off.

## Menu

- You'll find it in the VISE menu under Extensions: waypoints, prices, keys, controller buttons, refueling at police and hospitals, map icons and language.
- Languages: English, German, French, Spanish, Italian, Portuguese (BR), Polish, Russian, Turkish, Chinese (simplified and traditional), or Auto to follow the game. In Russian and Chinese the box on screen stays English, because its font doesn't have those letters.

## Good to know

- Story mode only. Save your game before you use it for the first time.
- Updating from an older version: close the game and replace `running_on_fumes.luau`. Your settings are kept.
- A seaplane counts as a normal plane on the map until it has touched the water once.
- If you filter the map by gas stations, you only see the ones from the game.
- You can't buy gas cans while you're wanted.
- There is only a VISE version. The mod uses VISE's own menus and map icons, so there's no ViceHook version.

## Other mods

- My mod [Pop the Trunk](../Pop%20the%20Trunk/README.md) stores several gas cans in the trunk of your own cars. It goes together with Running on Fumes from version 1.0.3 on.
- Apart from that I haven't tested Running on Fumes together with other mods. The helipads of the police and other authorities are included with mods in mind that let you play as a cop, for example, but I haven't tried that either.
- If something doesn't work together, please [open an issue](../../../issues/new/choose) too and tell me which mod it is.

## Installation

Copy everything from the `VISE` folder into your VISE scripts folder, so you end up with `scripts/running_on_fumes.luau` and the folder `scripts/running_on_fumes` with the three map icons. `ui_kit.luau`, `menu_bridge.luau` and `game_ui.luau` have to be in `scripts/lib`. They come with VISE.

## Requirements

- GTA VI 1.0.2.1
- VISE 0.9.7 (the version I tested it with)

## Credits

VISE by letilav0 (MIT), whose place catalog the gas stations come from. It is based on [gta6-runtime-hashes](https://github.com/shyncf-source/gta6-runtime-hashes) by shyncf-source. All marinas, airfields and helipads were measured in the game by hand.
