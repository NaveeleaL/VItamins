# Merge Da Bags

![Merge Da Bags](Thumbnail.png)

**[Download 1.1.0](../../../releases/tag/merge-da-bags-v1.1.0)**

Merge Da Bags puts the loot of your stash bags together, so you don't have to drive around with four half-empty ones.

Press **Page Down** and the mod moves the loot you already have into as few bags as possible. Whatever doesn't fit stays where it is, and a bag that ends up empty disappears, so you get the space back.

With a controller, stand at the open trunk of your own car and press **D-pad right**.

## How it works

- Works for bags in the trunk of your own car and for bags your character is carrying. Only bags in the same place are merged, so nothing jumps from your back into the trunk.
- Also works for bags in trailers, for example from my mod [Hitch Your Stash](../Hitch%20Your%20Stash/README.md). Stand within 12 m of the trailer and carry no more than one bag, otherwise emptied bags stay in it until next time. VISE version only.
- Bags are filled as far as possible, even if that means mixing different kinds of loot.
- The mod asks the game how much space each kind of loot takes and stops before a bag gets too full. If the game itself has put too much into a bag, the mod leaves it that way.
- After merging it counts everything again. If the amount of loot has changed, you get a warning on screen.
- No loot is created and nothing is sold. It only moves what you already have.

## Controller

- D-pad right only does something at the open trunk of your own car, or at the back of a trailer if you use [Hitch Your Stash](../Hitch%20Your%20Stash/README.md). Everywhere else it still does what the game wants it to do. For bags you carry around without a car nearby, use the menu.
- A prompt shows you the button, or Page Down if you play with the keyboard. If you use [Pop the Trunk](../Pop%20the%20Trunk/README.md), it moves below its line.
- You can pick another button in the menu. Off also hides the prompt.
- ViceHook version: only at your own cars, and the prompt is a line of text in the corner.

## Space per item (without other mods)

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
- Controller: D-pad right, left or down, RB, LS, RS or off
- Write bag contents to the log: lists all your bags with their loot in vise.log or ViceHook.log
- Language: English, German, French, Spanish, Italian, Portuguese (BR), Polish, Russian, Turkish, Chinese (simplified and traditional), or Auto to follow the game

![Menu](Menu.png)

![Message after merging](merged_message.png)

![Message after writing the log](log_message.png)

## Good to know

- Save your game before you use it for the first time.
- Bags in cars that don't belong to you are not found.
- Mods that make your bags bigger, like Stash Bag Capacity or Increased Stash Bag Size: they change the loot sizes in the game, so Merge Da Bags should adapt to them by itself. I haven't tested them together yet, so tell me if something doesn't fit.
- Loot the game gives no size for is left alone and its name is shown on screen. If you find some, [open an issue](../../../issues/new?template=new_loot.yml) with a screenshot of the capacity bar, and I'll add it.
- Tested in story mode with Lucia, using the VISE version. Jason should work the same way, but I haven't tried it yet.
- Apart from trailers, the ViceHook version does the same, but I haven't been able to test it in the game myself. Feedback is welcome.

## Installation

Install **one** of the two versions, the one for the mod loader you use.

**VISE:** Copy everything from the `VISE` folder into your VISE scripts folder, so you end up with `scripts/merge_da_bags.luau` and the folder `scripts/merge_da_bags` with one picture in it. `menu_bridge.luau` and `ui_kit.luau` have to be in `scripts/lib`. They come with VISE.

**ViceHook (0.16.0 or newer):** Copy the `scripts` folder from `ViceHook/` into your mods folder, so you end up with `scripts/merge-da-bags/main.lua`.

## Requirements

- GTA VI 1.0.2.1
- VISE 0.7.1 or ViceHook 0.16.0 (or newer). Both versions are in the zip, install only one.
- The controller and the prompt are tested with VISE 0.9.7. If your VISE is too old for them, the rest still works.

## Credits

Maxello1's Stash Bag addon and [Kerosene](https://github.com/ACDevkit/Kerosene) by ACDevkit (MIT) for the layout of the inventory and most of the item names. [Stash Bag Capacity](https://github.com/gw1337x/pengvin-stash-bag) by gw1337x (MIT) showed me where the game looks up the loot sizes. [Smart Trunk](https://github.com/jnsdias/smart-trunk) by jnsdias (MIT), which builds on Merge Da Bags, gave me the idea to show a prompt at the trunk. The ViceHook version also uses its check whether you stand behind your car.
