# nugsMeter

A clean, simple damage meter. It reads **the game's own combat data**, the same source as Blizzard's built-in meter, so it is accurate, light and
live during the fight. Everything about how it looks is yours to set, with a preview
that changes as you go.

Open the settings with **/nmeter**.

## What it shows

- **Eleven views:** damage, DPS, healing, HPS, absorbs, interrupts, dispels, damage
  taken, avoidable damage taken, deaths, and damage done to enemies.
- **Any fight:** the current one, each past fight, or the whole session. Click the fight
  name in the title bar, or roll the mouse wheel over it.
- **Live in combat:** names, amounts, per-second numbers, bars and spec icons all update
  mid-fight.
- **Your own row is always visible,** even when you rank lower than the window has room
  for.

## Point at a player

Hover over a name to see their total, their top spells and **the enemies they damaged
most**. On the Deaths view it shows the last hits they took, and on Enemy Damage Taken it
shows who hit that enemy.

Your own spells update live. Targets, and other players' spells, fill in the moment
combat ends. Pick how many spells and targets to list in the settings, or turn it off.

Click a player to keep the details open: their full spell list, which scrolls, with their
top targets under it.

## Compare players

Right-click a window (or type **/nmeter compare**) and choose **Compare players** for a
large window with everyone's damage, every ability and every target. Look at your own
numbers, or put two players of the same class and spec side by side.

Click a target to narrow it all down to that enemy: who damaged it, how much, and with
which abilities. The game gives one total per target, not one per ability, so abilities can
only be shown for fights where that enemy was the only one a player hit.

It opens between fights and closes when a pull starts.

## Windows that snap together

Make as many windows as you like, each with its own view. Drag one against another's
edge and it attaches, taking the same width when stacked or the same height side by
side. Drag the top window to move the whole group, or drag any other window to pull it
off. One scale applies to the whole group.

## Make it look the way you want

- **Three starting styles:** Clean, Compact and Classic. Then change anything.
- **Bars:** height, spacing, texture (every texture shown as a preview), class colour
  or one colour, opacity, spec or class icons.
- **Text:** separate fonts and sizes for the bars and the title bar, every font shown
  in itself. Outline and shadow.
- **Numbers:** shorten from thousands (1.2K), from millions (1.2M), or never, with or
  without thousands separators.
- **Window:** background colour, your own background picture, and a border of any size
  and colour.
- **Any window can have its own look,** or share the common one.
- Works with LibSharedMedia textures and fonts when another addon provides them.

## Stays out of the way

- **Hides while flying, in a vehicle or in a pet battle,** each on by default.
- **Show it only in a group or an instance,** if you prefer.
- Windows lock and the settings window closes when a fight starts.
- Hides Blizzard's own meter window by default. Untick that to bring it back.

## Commands

```
/nmeter              open the settings   (also /nugsmeter)
/nmeter lock         lock the windows   (/nmeter unlock to move them)
/nmeter new          add a window
/nmeter compare      compare players, between fights
/nmeter toggle       show or hide the meter
/nmeter reset        clear the recorded fights
```

## Notes

- **Retail and WoW Forever.**
- **Percentages appear when a fight ends.** While a fight runs, the game lets addons
  display the numbers but not do arithmetic on them, so no addon can work out a live
  percentage. Only Blizzard's own meter can.
- **Background picture:** put a `.tga` or `.blp` file in
  `World of Warcraft\_retail_\Interface\nugsMeter\` (on Forever,
  `World of Warcraft\_forever_\Interface\nugsMeter\`) and type its name in the settings.
  It lives outside the addon folder, so updates never delete it.
- Part of the nugs family. **nugsSuite** is recommended but never required.
