# nugsMeter changelog

## 0.1.4

- Window border: choose its size (0 to 8 pixels, 0 for none) and colour. The
  title bar and bars sit inside it, so a thick border never covers them. Your old
  border on/off choice carries over.
- The title bar has its own font and size, separate from the bar text. It starts
  in whatever font you were already using.
- Background picture: put a .tga or .blp file in World of Warcraft\_retail_\Interface\nugsMeter\
  and type its name in the Bars tab. It has its own opacity slider, sits over the
  background colour, and the box says if the game could not open the file. The
  folder is outside the addon, so updates never delete your picture.

## 0.1.3

- The bar texture list shows each texture as a filled bar beside its name, and the
  font list draws each font in itself (a font that will not load says so).
- Long lists (a LibSharedMedia pack) scroll with the mouse wheel and open on your
  current choice.

## 0.1.2

- Colour boxes in the settings now have a light frame, so a black or see-through
  colour still reads as something to click. Hovering one highlights it and says so.
- Numbers: choose when big numbers shorten (from thousands, from millions, or never)
  and whether full numbers get thousands separators (1,234,567). A line under the
  settings shows what your choice looks like. Shortening now reads 1.2K / 56K / 1.2M.

## 0.1.1

- Fixed the settings window failing to open fully ("Font not set"), which also
  caused a flood of errors afterwards.
- Fixed the colour picker's OK and Cancel buttons doing nothing.
- The colour picker can no longer end up behind the settings window.

## 0.1.0

First version.

- **Meter windows** on the game's own combat data: damage, DPS, healing, HPS,
  absorbs, interrupts, dispels, damage taken, avoidable damage, deaths and enemy
  damage taken. Click the view name for the list, click the fight name (or roll the
  mouse wheel over the title bar) to step through Current, past fights and Overall.
- **Live in combat.** Names, amounts, per-second numbers, bars and spec icons all
  update mid-fight. Percentages appear the moment the fight ends; the game does not
  let any addon work them out while it runs.
- **Your own row stays visible** when you rank lower than the window has room for.
- **Windows snap together.** Drag one against another's edge and it attaches, taking
  the same width (stacked) or height (side by side). Drag the top window to move the
  group, drag any other to pull it off. One scale for the whole group.
- **Spell breakdown.** Click a player to see their spells. Your own update live; other
  players' fill in as soon as combat ends. On the Deaths view it shows the death
  recap instead.
- **Settings window with a live preview** (`/nmeter`): Windows, Bars, Text and
  Behaviour tabs, three starting styles (Clean, Compact, Classic), and any window can
  have its own look.
- **Hide while flying, in a vehicle or in a pet battle**, each on by default.
- **Show only in a group or an instance**, if you prefer.
- Hides Blizzard's own meter window by default (its data keeps flowing; untick it in
  Behaviour to bring it back).
- Windows lock themselves and the settings window closes when a fight starts.
