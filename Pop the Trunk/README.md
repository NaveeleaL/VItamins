# Pop the Trunk

![Pop the Trunk](Thumbnail.png)

**[Download 1.0.0](../../../releases/tag/pop-the-trunk-v1.0.0)**

In GTA VI you can only keep one gas can in your trunk. Pop the Trunk lets you store several: put them in, take them out one by one, and each one keeps exactly the gas that was in it. It's only for gas cans, your weapons stay in the game's own loadout.

## How to use it

- Stand at the open trunk of one of your own cars and look at it. **GAS CANS** shows up right below the game's own STORAGE, with the number of cans inside.
- **G** (D-pad down) with a gas can in your hand puts it in. Without one it takes a can out.
- If there is more than one can inside, a list shows how much gas is in each. **W/S** or the arrow keys choose, **E** or **Space** confirms, **Backspace** closes the list. On the controller it's the D-pad, **A** and **B**.
- There is one storage for all your cars, like the game does it with your weapons. Put a can into one car and take it out of another.

![GAS CANS below the game's own STORAGE](Screenshot_Trunk.png)

![The list with a full and a used gas can](Screenshot_List.png)

## Menu

- You'll find it in the VISE menu under Extensions.
- Number of cans: 1, 2, 4, 6, 8, 10, 15 or 20. It starts with 4. If you set a lower number than there are cans inside, nothing gets lost. You can still take them all out, you just can't add more.
- Key: pick your own. E, F and W, A, S, D don't work, because the game or the list needs them.
- Controller button: D-pad, RB, LS, RS, X, Y or off. Only D-pad down and up are blocked for the game while you're at the trunk. The others may do something in the game as well.
- Languages: English, German, French, Spanish, Italian, Portuguese (BR), Polish, Russian, Turkish, Chinese (simplified and traditional), or Auto to follow the game. In Russian and Chinese the text on screen stays English, because its font doesn't have those letters.

## Good to know

- **The storage is not part of your save game.** If you load an older save, the cans in the trunk stay as they were last.
- It only works with your own cars, not with cars from the street. Cars the game gives you for a mission might count as your own, I haven't tried that.
- You can still only carry one gas can at a time.
- The storage is hidden while you're wanted or in a fight.
- Story mode only. Save your game before you use it for the first time.
- There is only a VISE version, no ViceHook version.

## Other mods

- It works on its own, you don't need any of my other mods.
- If you also use my mod Running on Fumes, take version 1.0.3 or newer. Before that, E at the back of the car did two things at once: it poured gas and opened the game's STORAGE. Now you pour from the side, or from behind with the trunk closed.
- I haven't tested it with other mods that change the trunk. If something doesn't work together, please [open an issue](../../../issues/new/choose) and tell me which mod it is.

## Installation

1. Copy everything from the VISE folder into your VISE scripts folder. You should end up with `scripts/pop_the_trunk.luau` and the folder `scripts/pop_the_trunk` with one picture in it.
2. Check that `ui_kit.luau` and `menu_bridge.luau` are in `scripts/lib`. They come with VISE.

Take a gas can to the open trunk of one of your own cars and press G.

To uninstall, take your gas cans out first. Then close the game and delete `pop_the_trunk.luau` and the pop_the_trunk folder.

## Requirements

- GTA VI 1.0.2.1
- VISE 0.9.7 (the version I tested it with)

## Credits

VISE by letilav0 (MIT).
