# BiomeBadge

A small **World of Warcraft: Forever** addon that tells you which **biomes** your current zone counts as, and your target's **creature type**. Use it to see when your biome items and slayer items (bonuses against Undead, Beasts and so on) are active.

![BiomeBadge under the minimap in Zul'Farrak](media/badge-closeup.jpg)

## What it shows

- **Biomes:** the zone's area types, as the game files define them: Forest, Mountain, Snow, Desert, Swamp, Wasteland, Haunted, Cavern, Volcanic and City. Each of them has at least one item whose bonus depends on it. A zone can be several biomes at once, and a subzone also counts as its parent zone (Everlook is Forest, Mountain, Snow and City).
- **Target type:** your hostile target's creature type, but only for the types that items have bonuses against: Beast, Demon, Dragonkin, Elemental, Humanoid, Mechanical and Undead. Inside instances the game hides this value from addons, so it is shown as plain text.

The badge is hidden until you want it:

- **Minimap button:** left-click shows or hides the biomes, right-click opens the options, drag to move it around the minimap.
- **Addons menu** (next to the minimap): same clicks.
- **Options** (Options → AddOns → BiomeBadge, or `/biome`): show the badge, target type, lock, minimap button, scale, reset, and a live readout of the zone, biomes, target and matched area IDs.

![In Zul'Farrak](media/zulfarrak.jpg)

## How it works

WoW: Forever restricts some item effects to an area group in the game files (`SpellCastingRequirements.RequiredAreasID`), and each group lists its areas in `AreaGroupMember`. BiomeBadge ships that list, keyed by area ID, and matches your zone and subzone names against it in your client's language through `C_Map.GetAreaInfo`, so non-English clients work too.

Forever's own enemy groups (Naga, Troll, Furbolg and others) are not shown: the game files don't say which creatures belong to them.

## Install

Copy the `BiomeBadge` folder into `World of Warcraft\_forever_\Interface\AddOns\` and restart the game. Game version 1.60.1 (Interface 16001).

## Credits

The area data comes from the WoW: Forever 1.60.1 game files, as extracted by [wowsims/forever](https://github.com/wowsims/forever) (MIT License, Copyright (c) 2022 wowsims team).

## License

MIT, see [LICENSE](LICENSE).
