# Hitch Your Stash

![Hitch Your Stash](Thumbnail.png)

**[Download 1.0.0](../../../releases/tag/hitch-your-stash-v1.0.0)**

The trunk of your car is full, but you're towing a perfectly good trailer? Hitch Your Stash lets you put your stash bags in there, the same way you do it with the trunk of a car. The game itself doesn't let you use most trailers for that.

## How to use it

- Stand at the back of a trailer and look at it. The flap has to be open, just like a trunk.
- **E** opens the storage. With one bag on you and an empty trailer, the bag goes straight in.
- **W/S** or the arrow keys choose, **E** or **Space** confirms, **Backspace** closes the list.
- **F** raises and lowers the ramp of the quad trailer. The box and livestock trailers use the game's own prompt for their doors, the small trailer and the food trailer have nothing to open.
- The list shows what each bag is worth, or how many items are in it if there's something inside I don't have a price for yet.

## Which trailers

- Quad trailer: 8 bags
- Small trailer: 8 bags
- Box trailer: 12 bags
- Food trailer: 20 bags
- Livestock trailer: 20 bags

## Menu

- You'll find it in the VISE menu under Extensions. Pick a trailer, press Enter, type how many bags it should hold and press Enter again: 1 to 100, and from 101 on it's unlimited. Use the number keys above the letters, X clears them. The number pad moves around in the menu. You can also go back to the numbers above.
- Unlimited means 250 bags, that's as many as the plugin can make room for.
- If you set a lower number than there are bags inside, nothing gets lost. You can still take them all out, you just can't add more.
- Languages: English, German, French, Spanish, Italian, Portuguese (BR), Polish, Russian, Turkish, Chinese (simplified and traditional), or Auto to follow the game. In Russian and Chinese the text on screen stays English, because its font doesn't have those letters.

## Good to know

- **Take your bags out before you load a save.** The game forgets what's inside a trailer you don't own. It does the same with bags in the trunk of a car you found on the street, even without mods. The mod reminds you once, the first time you put a bag in.
- Story mode only. Save your game before you use it for the first time.
- You can sell the bags right out of the trailer. The fence I tried it with bought all of them, from the car and from the trailer, without me unloading anything.
- The mod only moves bags, it never creates or deletes any.
- As long as there are bags in a trailer, the mod keeps the game from removing it while you play.
- At the small trailer and the food trailer bags go in without an animation. At the others your character stands a bit to the left, not in the middle like at a car.
- Keyboard only for now, there are no controller buttons yet.
- I tested it with trailers I found on the street, not yet with ones you can buy.
- There is only a VISE version, no ViceHook version.

## Why there's a plugin

- The game gives a trailer room for 4 bags. The small plugin `hitch-your-stash.asi` raises that for a few seconds while a bag is being moved, then the game's own list is back.
- It only works with GTA VI 1.0.2.1. On any other version it does nothing.
- Without the plugin the mod still works, but with 4 bags per trailer at most.
- Its source code is in the folder [Plugin source](Plugin%20source).

## Other mods

- My mod Merge Da Bags also works for bags in a trailer, from version 1.0.5 on.
- I haven't tested it with mods that change the size of trunks, like Realistic Trunks. If the plugin finds a changed list, it leaves it alone, and then more than 4 bags may not work.
- If something doesn't work together, please [open an issue](../../../issues/new/choose) and tell me which mod it is.

## Installation

1. Copy the folders `scripts` and `plugins` from the `VISE` folder into your VISE folder. You should end up with `scripts/hitch_your_stash.luau` and `plugins/hitch-your-stash.asi`.
2. Check that `ui_kit.luau` and `menu_bridge.luau` are in `scripts/lib`. They come with VISE.
3. If the game is running, restart it. The plugin is only loaded when the game starts.

Carry a stash bag to the back of an open trailer, look at it and press E.

To uninstall, take your bags out of the trailers first. Then close the game and delete both files.

## Requirements

- GTA VI 1.0.2.1
- VISE 0.9.7 (the version I tested it with)

## Credits

- VISE by letilav0 (MIT).
- Realistic Trunks by Tokochev23 (MIT): the additional bag places and where the game keeps the list of them.
- Maxello1's Stash Bag addon and Kerosene by ACDevkit (MIT): how the inventory is laid out.
- vise-trailer by bagelshootingvertigo: showed which game functions hand out a bag, and some of the prices. No code was taken from it.
