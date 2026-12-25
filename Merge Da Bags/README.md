# Merge Da Bags

![Merge Da Bags](Thumbnail.png)

**[Download 1.0.4](../../../releases/tag/merge-da-bags-v1.0.4)**

Merge Da Bags puts the loot of your stash bags together, so you don't have to drive around with four half-empty ones.

Press **Page Down** and the mod moves the loot you already have into as few bags as possible. Whatever doesn't fit stays where it is, and a bag that ends up empty disappears, so you get the space back.

## How it works

- Works for bags in the trunk of your own car and for bags your character is carrying. Only bags in the same place are merged, so nothing jumps from your back into the trunk.
- Bags are filled as far as possible, even if that means mixing different kinds of loot.
- The mod knows how much space each kind takes and stops before a bag gets too full. If the game itself has put too much into a bag, the mod leaves it that way.
- After merging it counts everything again. If the amount of loot has changed, you get a warning on screen.
- No loot is created and nothing is sold. It only moves what you already have.

## Space per item (read off the capacity bar in the game)

- Pills, Weed, Crystal, Ecstasy: 8 %, 12 per bag
- Cocaine: 12.5 %, 8 per bag
- Half Brick Cocaine: 6.25 %, 16 per bag
- Purple Dank: 5 %, 20 per bag
- Marked Bills: 5 %, 20 per bag. There are four kinds of this size, worth $180 to $1,800 each
- Marked Bills #2 (the most valuable kind, $3,600 each): 10 %, 10 per bag
- Jewelry, Precious Jewelry, Imitation Jewelry: 1.9 %, 52 per bag
- Jewelry #2 (a more valuable kind, about $1,050 each): 3 %, 33 per bag

## Menu

In VISE you'll find it under Extensions, in ViceHook under Lua mods:
- Merge bags (same as Page Down)
- Write bag contents to the log: lists all your bags with their loot in vise.log or ViceHook.log
- Language: English, German, French, Spanish, Italian, Portuguese (BR), Polish, Russian, Turkish, Chinese (simplified and traditional), or Auto to follow the game

![Menu](Menu.png)

![Message after merging](merged_message.png)

![Message after writing the log](log_message.png)

## Good to know

- Save your game before you use it for the first time.
- Bags in cars that don't belong to you are not found.
- I haven't come across every kind of loot yet. A few rarer drugs are counted with a cautious 12.5 %, so a bag may stay a bit emptier than it could be. Loot the mod can't judge at all is left alone and its name is shown on screen. If you find some, [open an issue](../../../issues/new?template=new_loot.yml) with a screenshot of the capacity bar, and I'll add it.
- Tested in story mode with Lucia, using the VISE version. Jason should work the same way, but I haven't tried it yet.
- The ViceHook version does exactly the same, but I haven't been able to test it in the game myself. Feedback is welcome.

## Installation

Install **one** of the two versions, the one for the mod loader you use.

**VISE:** Copy `VISE/merge_da_bags.luau` into your VISE scripts folder. `scripts/lib/menu_bridge.luau` has to be there too. It comes with VISE.

**ViceHook (0.16.0 or newer):** Copy the `scripts` folder from `ViceHook/` into your mods folder, so you end up with `scripts/merge-da-bags/main.lua`.

## Requirements

- GTA VI 1.0.2.1
- VISE 0.7.1 or ViceHook 0.16.0 (or newer). Both versions are in the zip, install only one.

## Credits

Maxello1's Stash Bag addon and [Kerosene](https://github.com/ACDevkit/Kerosene) by ACDevkit (MIT) for the layout of the inventory and most of the item names.
