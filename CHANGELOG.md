# nugsMeter changelog

## 0.5.0

- **A new settings window.** Redrawn from scratch, with pages down the left and a live
  preview of your meter on the right.
- The preview is a real meter window with a sample fight in it, so every change shows
  before you close the settings.
- Settings that differ from their default show a small arrow when you point at them.
  Click it to go back.
- The right-click menus match the new look.

## 0.4.0

- **Point at a player to see what they did.** Hovering a name shows their total, their top
  spells and the enemies they damaged most, without clicking. On the Deaths view it shows
  the last hits they took, and on Enemy Damage Taken it shows who hit that enemy.
- Your own spells update live. Targets, and other players' spells, fill in as soon as the
  fight ends, because the game keeps names from addons during it.
- Choose how many spells and targets to list in the Behaviour tab, or turn it off.
- **Top targets in the click window too,** under the full spell list, on the damage views.
- **Compare players.** A large window, on the right-click menu or `/nmeter compare`, with
  everyone's damage and every target. Look at your own numbers, or put two players of the
  same class and spec side by side. Click a target to see who damaged it and with which
  abilities. The game gives one total per target, so abilities show only for fights where
  it was the only target a player hit. It opens between fights and closes on a pull.
- A pet's abilities now carry its name.
- The full list on Damage Taken and Enemy Damage Taken now says who each hit was from.

## 0.3.0

- **Logging in starts fresh.** The Current view no longer carries on with the last
  fight from before you logged out, counting the time you were offline. It waits for
  your next fight instead. Your recorded fights are kept.
- **Reset button on the title bar,** beside the menu button. It asks before it clears
  anything. Untick it in the Bars tab if you would rather not have it.
- **Fixes.** Changing a window's size with the scale slider keeps it where it is. A window
  that was hidden shows current numbers when it comes back. Long titles are cut off
  instead of running into the timer. The death recap follows the fight you pick. More
  than six windows can all be reached in the settings. The menu no longer eats your key
  presses when first opened in combat, and drawing the bars is lighter.
- Typing a number into a slider's box works with its unit still there, like "30 px".

## 0.2.0

- **Works on WoW Forever.** Forever has the same combat data as retail, so every
  view, the spell breakdown and the death recap work there too.
- The background picture folder is `World of Warcraft\_forever_\Interface\nugsMeter\`
  on Forever. The tooltip names the right folder for the game you are in.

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
