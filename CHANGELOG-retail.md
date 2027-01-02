# Arc Auras

## 3.6.1

Castbars that show more, and ring bars.

### New Features

- **Your interrupt** - Enemy castbars show when it's ready.
- **Important casts** - Color them, make them glow or show only those.
- **Enemy castbars** - Caster's name, who it casts at, raid marker.
- **Castbars** - Glow while casting, colors by time left.
- **Castbar text** - Time spent, and a width for long names.
- **Rings** - Charge bars and resource bars can be rings.
- **Match a group's width** - By its icons, not its frame.
- **Textures** - Only part of a picture can drain.
- **Custom text** - Can have a shadow.
- **Stacks and charges** - Up to six triggers on one icon, each with its own look.
- **Stacks and charges** - Hide the swipe and timer at a count.
- **Keep bright** - Charge and stack looks can keep texts at 0%.

### Improvements

- **Add a trigger** - Every trigger in one wide view.
- **Time left** - Own colors for the time text, and colors can blend.
- **Resource text** - Shows what a cast costs or adds.
- **Ready text** - Can have its own place.
- **Charge count** - Own color while the spell can't be used.
- **Castbars** - Fill direction, your latency, and a can't-interrupt border color.
- **Arc UI import** - Brings all of these over.
- **Patch 12.2** - Cooldown Manager and soul fragments bars keep filling.

### Bug Fixes

- **Castbars** - Hidden casts no longer flash when they end.
- **Custom text** - Always shows on aura icons that hide while missing.
- **Custom text 2 and 3** - Keep their own font while the aura is up.
- **Stacks** - A hidden look hides everything again beside a dimmed one.
- **Can't use it** - Its look stays on when you're also out of range.
- **Resource bars** - Switching to points leaves no old pieces behind.
- **Aura Bar Groups** - Segmented bars keep their segments with Close gaps on.
- **Aura groups** - One row stays one row when sorted by time left.
- **Ammo and trinkets** - Possible fix for pictures lost after a loading screen.
- **Export** - The first Export after a reload selects its text, ready to copy.
- **Aura icons with totems** - Show the picture of the totem that is out.

## 3.6.0

Spell lists you drag, easier triggers and fading bars.

### New Features

- **Spell and aura lists** - Named tiles you drag into order.
- **Paste and copy IDs** - Add many spells at once, or copy them all.
- **Triggers** - Tick several conditions at once when adding one.
- **Aura time and stacks** - Can have their own look on spell icons.
- **Resource bars** - Can fade when full, or when empty for rage.
- **Health thresholds** - Each can have its own gradient end color.
- **Move or copy to** - Copy an icon into its own group.

### Improvements

- **Keep bright** - Each trigger has its own.
- **+ And...** - Also in the trigger list, under the open trigger.
- **Triggers** - Can join just an aura and a condition.

### Bug Fixes

- **Icons with several spells** - Moving or removing one keeps the others' settings.
- **Aura icons** - A name you typed stays when the first aura changes.
- **+ And...** - Its button and menu stay inside the window.
- **Resource bars** - A "while missing" color matches a faded bar's opacity.

## 3.5.9

Charge bar options, copying and fixes.

### New Features

- **Charge bars** - A border and a color for each charge.
- **Charge bars** - Cooldown text can sit on the refilling charge.
- **Move or copy to** - Copy one item to another layout, same spot.
- **Charge spells** - Option to show the GCD while recharging.
- **Effects** - A glow can hide the glows of the triggers under it.

### Improvements

- **Cast bars** - Move the can't-interrupt color above or below your triggers.
- **Options** - Tabs and buttons stay in view while you scroll.
- **Options** - Delete is always at the top.
- **Options** - Long lists have a scroll bar.
- **Search** - An x clears the text.
- **Charge bars** - Charges can touch or share one border line.
- **Aura glows** - Seconds left no longer needs the aura's length.
- **Proc glow** - Can show only while ready, or only on cooldown.
- **Procs** - Can show the icon in full color.
- **Charge spells** - Ignore a spell's lock from the Tracking tab.
- **Group Buff** - Raid buffs keep counting in combat with Show in combat on.

### Bug Fixes

- **Charge bars** - The refill always shows on the right charge.
- **Bar preview** - Charge bars show their cooldown text.
- **Cooldown icons** - A charge given back by a proc shows at once.
- **Aura glows** - Seconds left is right on extended dots.
- **Aura stacks and time** - Font is a list again.
- **Aura on a spell icon** - Remove icon now takes the icon off.
- **GCD while recharging** - Shows when a proc gives your charge right back.
- **Zenith** - Stays on its recharge when you press Zenith Stomp.
- **Import from Arc UI** - Charge bars keep their borders, colors and text spot.

## 3.5.8

Stack bar upgrades, rings and fixes.

### New Features

- **Stack bars** - Up to 5 colors, or one for each stack.
- **Stack bars** - Fold in half: the second half fills over the first.
- **Rings** - Stack, Custom and totem bars can be a ring.
- **Buff and debuff bars** - One bar can watch several units.

### Improvements

- **Rings** - Tick marks, Time left colors and round glows.
- **Stack bars** - One border around a segmented bar.
- **Stack bars** - Segments can overlap.
- **Bar effects** - Stacks can color the number and glow.
- **Bar effects** - Time left and While can glow.
- **Tracking tab** - Aura icons list the auras their spell IDs match.

### Bug Fixes

- **Cast bars** - Trigger colors and glows hide with casts you can't interrupt.
- **Stack bars** - Long segmented bars no longer cover their ticks and number.
- **Custom stack bars** - Color steps above 5 stacks save.
- **Import from Arc UI** - Stack bars keep their colors, border, fold and units.
- **Import from Arc UI** - Debuff bars count only your own stacks.
- **Import from Arc UI** - Time text colors come along.

## 3.5.7

Pingable icons, resource bar triggers and fixes.

### New Features

- **Cooldown icons** - Can be pinged, even with Click-through on.
- **Resource bars** - Each state is its own trigger, with its effects on tabs.

### Improvements

- **Patch 12.2** - Ready for its bar and icon changes.

### Bug Fixes

- **Cooldown icons** - No more ready flash at high haste.
- **Buff icons** - Doom Winds no longer shows Earth Elemental's time.
- **Doom Winds on 12.2** - Proc chance updated to the latest PTR data.
- **Doom Winds on 12.2** - Shows 0% in red while Doom Winds is up.
- **Items** - Passive trinkets are no longer dimmed.
- **Bar Groups** - Keep their bars when moved or copied.
- **Pack updates** - Only remove what their own pack dropped.
- **Pack updates** - Bar Groups arrive and undo with their bars.
- **Pack updates** - Both ticks can be turned back on.
- **Aura groups** - Focus, party and friendly target icons show in Dynamic groups.
- **Aura groups** - Debuff type icons show with Order: Time left.
- **Effects** - Only its glows works.
- **Effects** - Triggers with + And... keep their place and can be moved.
- **Effects** - Triggers with + And... keep their glow settings.
- **Effects** - Any of works on every cooldown icon.
- **Effects** - An aura trigger finds any aura by name or ID.
- **Cooldown icons** - An aura's stack count can show at 1 stack.
- **Aura time** - Stays when Duration text is off.
- **Bar colors** - A typed number saves when you click away.
- **Bar triggers** - No longer show up on bars without them.
- **Bar triggers** - Glows stay listed after a reload.
- **Edit together** - Click-through is there when editing several icons.
- **Options** - Buttons and words no longer overlap in small windows.

## 3.5.6

Watch your party, sounds by file path and fixes.

### New Features

- **Aura icons** - Watch anyone in your party or raid.
- **Group Buff** - Pick which classes count.
- **Group Buff** - Click to announce who is missing it.
- **Sounds** - Type a file path in any sound list.

### Improvements

- **Edit on screen** - Drag the small editor anywhere.
- **Plus and minus** - Hold to keep changing, faster as you hold.
- **Chinese** - Better wording.
- **Items** - Ready says when Show is While equipped.
- **Edit on screen** - Arrows for X and Y in the small editor.
- **Arc Procs** - Proc chance can use the Maelstrom you hold.
- **Bars** - Each state can set its own gradient end color.
- **Gear Value** - Less work on item tooltips.
- **Performance** - Less work while nothing is on cooldown.

### Bug Fixes

- **Load Conditions** - Class picks work below level 10.
- **Shadow priests** - Voidform counts as Shadowform.
- **Languages** - Raid shows right in Korean, Russian and Chinese.
- **Effects** - In stock says when Show hides the icon.
- **Effects** - Removing a stock trigger also undoes its Show setting.
- **Move to** - Shows whole layout and group names.
- **Bars** - The gradient keeps the bar's texture.
- **Doom Winds** - 12.2 proc chance updated.
- **Glows** - Button glow is solid; lower Intensity for the old look.

## 3.5.5

Edit on screen rework, a clearer sidebar and fixes.

### New Features

- **Edit on screen** - Click anything to edit it right beside it.
- **Groups** - Turn an Icon Group into an Aura Group.
- **Custom Icons** - Deck mode: track procs dealt from a deck.
- **Arc Procs** - Void Shield for Discipline priests.

### Improvements

- **Sidebar** - Eye and lock stay in their own columns.
- **Sidebar** - Not loaded items sit below the rest and say why.
- **Sidebar** - Not loaded here lines open with a click.
- **Sidebar** - Never too narrow for its names.
- **Resource bars** - Item marks can always show, grey until ready.
- **Resource bars** - Move item and cost icons with X and Y.

### Bug Fixes

- **Lock** - Locked layouts take dragged icons into their groups.

## 3.5.4

Absorb shields as a number, pandemic glows and fixes.

### New Features

- **Text** - Show absorb shields as a number.
- **Glows** - Glow in the pandemic window, right on extended DoTs.
- **Resource bars** - Item marks can show the item's icon.
- **Conditions** - Show or fade things while you move.

### Bug Fixes

- **Aura icons** - No leftover timer numbers after closing the window.
- **Keybinds** - Items and trinkets in a macro show their key.
- **Masque** - The swipe covers the whole icon on Blizzard Modern.
- **Settings** - Buttons no longer cut off in a small window.

## 3.5.3

Quicker modules and reminder enchants.

### New Features

- **Modules** - Open a module's window right from the sidebar.
- **Reminders** - Pick which weapon enchants to watch.

### Improvements

- **Modules** - Commands show on the minimap button.

### Bug Fixes

- **Weapon enchants** - Missing names the enchants you listed.

## 3.5.2

Smart Gear module, aura icon switch and fixes.

### New Features

- **Smart Gear** - New module that swaps your gear by your rules.
- **Smart Gear Group** - Swaps any gear slot by your rules.
- **Smart Gear Group** - A tab per gear slot.
- **Smart Gear Group** - On Screen: Nothing, for swaps only.
- **Smart Gear Group** - One trinket can sit in both slots' lists.
- **Smart Gear Icon** - An icon for any gear slot.
- **Effects** - Switch off the aura's icon on cooldown icons.

### Improvements

- **Reports** - /arcauras why takes a spell or item ID.
- **Tracking tab** - Long spell lists fill rows across.
- **Bar skins** - Long skin menus scroll.

### Bug Fixes

- **Masque** - Skinned icons keep even gaps and borders.
- **Menus** - Scrolling a list no longer closes it.
- **Effects** - Trigger glows stay under aura stacks.
- **Dynamic groups** - Time left order keeps your icon text.
- **Charge text** - Shows the count on spells that replace another.

## 3.5.1

Rune bar fixes and an Equal parts switch.

### New Features

- **Equal parts** - Pick equal parts or the bar's exact length.

### Bug Fixes

- **Rune bars** - The background shows behind recharging runes.
- **Rune and essence bars** - Recharging slots line up with the tick marks.
- **Resource bars** - Same size before and after opening the options.

## 3.5.0

Debuff types, party auras and a Speech page.

### New Features

- **Aura icons** - Track any Poison, Disease, Magic or Curse on your party.
- **Aura groups** - Show every aura on you and your party.
- **Settings** - Voice and speech rate now live in Settings.

### Improvements

- **Gear Value** - Counts set bonuses and your own set pieces.
- **Sound** - The sound channel shows before a sound is picked.

### Bug Fixes

- **Pack updates** - Update my copy can switch settings off.
- **Soul shard bars** - Affliction and Demonology fill whole shards only.

## 3.4.9

Resource bars that follow your stance.

### New Features

- **Resource bars** - Color the bar by stance, form or any condition.

## 3.4.8

Bar fixes.

### Bug Fixes

- **Stack bars** - The border meets the fill again.
- **Bar preview** - Ticks and borders draw evenly.

## 3.4.7

Mana bar marks, a report command and fixes.

### New Features

- **Mana bars** - Potion and rune marks that show while ready.
- **Reports** - /arcauras why <icon> shows what happened to an icon.

### Bug Fixes

- **Stack bars** - Every segment is the same width.
- **Item counts** - No longer freeze after spending items in combat.
- **Raids** - No more hitches when players join or leave.
- **Count text** - Casts left, like Void Volley, now count down.

## 3.4.6.a

Doom Winds for 12.2 updated.

### Bug Fixes

- **Doom Winds on 12.2** - Proc chance updated to the latest PTR data.

## 3.4.6

Your own sounds, Doom Winds for 12.2 and fixes.

### New Features

- **My sounds** - Add your own sound files from any sound list.
- **Doom Winds on 12.2** - Follows the new procs on the 12.2 client (experimental).
- **Group assistant** - New Group assistant and Leader / assistant load rules.
- **Arc Procs** - Make icons, bars or both.

### Improvements

- **/aa** - Opens Arc Auras.

### Bug Fixes

- **Doom Winds** - Partial Maelstrom Weapon spends now count.
- **Stack bars** - No longer flash full when the buff comes back.
- **Aura Groups** - Always-shown texts show in packed groups, and one-row groups stay one row.
- **Aura sounds** - Play for every unit the icon watches.
- **Pick an aura** - Opens in front of the settings window.

## 3.4.5.a

A possible fix for item counts.

### Bug Fixes

- **Item counts** - A possible fix for item icons whose count could fall behind your bags.

## 3.4.5

Trinket rules that can ask for a class, talents, a place and more, and trinket buttons for your action bars.

### New Features

- **And lines on trinkets** - Add up to four And lines to a trinket's rule, such as only in a dungeon, only for a class or talents, or only while mounted.
- **Trinket buttons for your bars** - Put a button on your action bar that uses whatever trinket is in slot 1 or slot 2.

### Improvements

- **Any time for use trinkets** - A use trinket can now go on any time, not only when it is ready.

## 3.4.4.a

Patterned bar borders that meet the bar, proc glows that go out on time and sounds for icons in Aura Groups.

### Bug Fixes

- **Patterned bar borders** - The border's line now meets the bar with no empty space, for every built-in border at any thickness.
- **Proc glow** - A proc glow now goes out when the proc ends, such as Lightning Bolt with Tempest.
- **Aura sounds in Aura Groups** - Icons inside an Aura Group that packs its icons play their sounds again.

## 3.4.4

Trinkets that go on by place, a faster settings search that finds everything and new group pictures in the Add window.

### New Features

- **Trinket places** - A trinket can go on only in a raid, dungeon, battleground, arena or boss fight, or only in the dungeons, raids and places you pick.
- **Trinket copies** - Copy a trinket's card to give the same trinket other rules and another spot in its slot's list.
- **Swapping tab on slot icons** - A Smart Trinket Group's slot and bag trinket icons have a Swapping tab with their slot's list.

### Improvements

- **Settings search** - Typing no longer drops your frame rate, and it finds every option, even for things you have not made yet.
- **Add window** - Group cards show what each group holds, such as rows of bars for Bar Groups and trinkets for the Smart Trinket Group.
- **Smart Trinket names** - Trinket Group is now Smart Trinket Group, and Smart Trinket is now Smart Trinket Icon.
- **Defaults page** - Shows the looks only some items have, such as rune recharge, the swing bar's off-hand and texture fills.

## 3.4.3

Smart Trinket, trinket sequences, Banded stack bars and group pets on aura icons.

### New Features

- **Smart Trinket** - One icon for a trinket slot that swaps in the next trinket of its list while yours cools down.
- **Trinket sequences** - Each Trinket Group slot is a list, and each trinket says when it goes on and how long it stays.
- **Trinket Display tab** - Pick how each slot's list shows on screen, with a badge on trinkets waiting in your bags.
- **Trinket swapping key** - A key of your choice turns swapping on and off.
- **Banded bar** - A new aura stack bar style that colours sections of one bar, such as stacks 1 to 3 yellow.
- **Group pets** - Aura icons can watch your group's pets, so a Prayer of Mending on a pet still shows.

### Improvements

- **Trinket Group** - Slots can swap on their own or only on clicks, be removed, and show what each trinket is doing.
- **Trinket Group** - New groups start empty, and trinkets swap while the options window is open.
- **Autocast glow** - Autocast on aura icons such as Well Fed now matches the other icons.

### Bug Fixes

- **Segmented stack bars** - Segments now draw like custom bars, with see-through gaps and nothing floating while empty.
- **Trinket swapping** - A trinket put on while cooling down stays on, and using one starts its swap right away.
- **Ready glow** - Passive trinkets no longer glow as ready.

## 3.4.2.a

See-through pip backgrounds, and the essence recharge countdown is back.

### Bug Fixes

- **Pip background** - Lowering a pip's background opacity now shows what is behind the bar instead of turning the border colour, on square, circle and diamond pips.
- **Essence recharge text** - On retail, the Evoker essence recharge text counts down again, in and out of combat, on pips and bars, and picks up haste gained mid-fight from the next point.

## 3.4.2

Load Conditions you can see and edit in bulk, a reworked Trinket Group, segmented stack bars, and bar fixes.

### New Features

- **Load Conditions** - Classes and specs are now icons you click, a class's talent tree opens right in the tab, and a group or icon shows which classes its layout already leaves out and offers to add one.
- **Edit many at once** - A layout's Load Conditions tab lists everything inside it, so you can copy, turn on or clear their rules together, and it flags anything that can never load.
- **Trinket Group** - Its slots and bag trinkets are now icons you style like any other, Swapping shows what each slot wears and what goes on next, and a trinket can go on while you are mounted, swimming or resting.
- **Segmented stack bars** - An aura stack bar can show one segment per stack with a gap between them, and Arc UI's segmented bars import that way.
- **Glow at a stack count** - A bar's glow can light from a stack count you pick.
- **The whole raid** - An aura icon's units can now include your whole raid, such as your Prayer of Mending on everyone.

### Improvements

- **Switched-off items** - Anything set to never load is marked Off in the sidebar and its editor, with a button to turn it back on.
- **Arc UI import** - Profiles you were not using come in as their own switched-off layout instead of mixed into your character's.
- **Trinket Group layout** - Stack the slots down, move or drag the bag row, add a trinket by its item ID, and hide passive trinkets in the slots, the bags or both.
- **Text size** - A new Scale text with icon size switch under Text lets an icon's texts keep the exact size you set.
- **Longer time-left glows** - Glow and show times now go up to an hour, so a 30-minute food buff can warn at 10 minutes.
- **Button order** - Import, Add and other buttons that make something now sit at the right, with Remove, Delete and Undo on the left.

### Bug Fixes

- **Bar texture** - The Bar texture option is back under Appearance > Fill on every bar.
- **Anchor lists** - A bar anchored through a list skips a bar hidden by its load conditions, so switching forms leaves no gap.
- **Autocast glow** - Autocast on aura icons stays on the icon's edge, like on weapon enchant icons.
- **Editing aura icons** - Changing an aura icon's unit or type over and over no longer builds up extra frames.

## 3.4.1

Triggers on any spell or aura, a rebuilt Tracking tab for cooldown icons, a new Modules page, a cleaner Load Conditions tab, and prepared for patch 12.2.

### New Features

- **Spell and aura triggers** - An item's Effects tab can now glow, grey out, tint, fade or play a sound when another spell is ready or on cooldown, or when any aura is up or missing, and bars get them too.
- **While** - A While trigger changes an item's look while a condition holds, such as in combat or mounted; your Fade when rules moved into it and look the same.
- **Custom Code** - Load Conditions can run your own Lua to decide when an item shows, and imported code arrives switched off.
- **Aura parts** - An aura on a cooldown icon shows its time, stacks, swipe and glow as separate effects, so it can show just the buff's stacks over the cooldown.
- **Modules page** - The sidebar switches between your layouts and your modules, and every module sits on one page split into Enabled and Disabled.
- **Pin a module** - A pinned module stays one click away in the sidebar and in the game's addon menu.

### Improvements

- **Patch 12.2** - Charge looks, charge bars, the Vengeance soul fragments bar, the incoming mana glow, the Cooldown Manager Bar and anything pinned to a Cooldown Manager icon are ready for patch 12.2's new rules.
- **Tracking tab** - A cooldown icon's spells and its aura are now two short lists, each with one field to add by name or ID.
- **An aura's own unit** - Each aura on a cooldown icon can have its own type, unit and caster, so one icon can show your buff or a debuff on your target.
- **Charges and stacks apart** - Adding an aura to a charge spell gives the charge count its own spot, clear of the aura's stacks.
- **Load Conditions tab** - It now reads as one sentence on top and lists only the rules in use; add more from its menus.
- **Module icons** - Every module wears its own icon, and modules that also come as their own addon wear that addon's logo.
- **Modules as their own addon** - When Kick Assist or Arc Pings runs as its own addon, its module says so and opens that addon's options.
- **Green add buttons** - Add, New and Create buttons are green across the options window, and the Add window's Create sits at the bottom right.

## 3.4.0

An Aura Bar Group that packs your aura bars, layouts in the order you choose, and bar fixes.

### New Features

- **Aura Bar Group** - Add > Group > Aura Bar Group lines up your aura bars and closes the gaps as auras come and go.

### Improvements

- **Layout order** - Drag a layout up or down the sidebar to put it where you want, and it stays there on every character.
- **Weapon enchant glow** - A weapon enchant icon's glow can wait until little time is left on the enchant.

### Bug Fixes

- **Cooldowns on patch 12.1.7** - Cooldown icons, cooldown bars, spell texts and pictures, reminders and bar glows show Ready, On cooldown and Recharging again, with their swipes, charge counts and grey-out, and the Lua errors are gone.
- **Totems** - Totem icons show your totem while it is out and clear when it ends, with no Lua error when a totem drops.
- **Kick Assist** - The interrupt alert plays again while your interrupt is ready.
- **Button glow** - The Button glow style no longer throws a stream of Lua errors in combat on patch 12.1.7.
- **Cooldown bars** - The GCD tracker bar shows in combat again, and a charge spell's bar shows it on cooldown as soon as its last charge is spent.
- **Glows trigger** - A bar's Glows trigger now has Remove trigger, which takes all its glows off in one go.
- **Bar Effects tab** - The titles in a trigger's card no longer sit on top of its options, and the card stretches across the tab when it holds a glow.
- **Bar Groups** - Dragging a bar onto a Bar Group in the sidebar now puts it in, and dragging it onto its layout takes it out.
- **Bar borders** - A patterned border style on a bar now shows round the bar instead of covering its fill.
- **Autocast glow** - An autocast glow on a Missing look no longer shows dark squares round its sparkles.

## 3.3.9

A Trinket Group, trigger copying, charge counts that change color, and bars you can drag into Bar Groups.

### New Features

- **Trinket Group** - A new group shows your two trinket slots and the bag trinkets you pick: click one to wear it, or let it swap in on its own when the worn one is on cooldown.
- **Copy a trigger** - Copy to... on a trigger gives its effects to the icons you tick, and Undo puts them back.
- **Color by charges** - A charge spell's count can now change color with the charges you have.

### Improvements

- **Drag bars into Bar Groups** - With the options open, drag a bar onto a Bar Group to put it in, within it to move it, or away to free it.
- **Aura length** - Seconds thresholds now ask for the aura's full length and fill it in from the spell's tooltip.

### Bug Fixes

- **Aura timers** - An aura icon's time left now uses the same font as a spell icon's.

## 3.3.8

Combined triggers, glows and sounds for every trigger, and proc glows that keep up with a spell that turns into another.

### New Features

- **Combined triggers** - A spell's trigger on Effects can wait for several things at once, such as Ice Barrier ready and its shield down.
- **Saber sounds** - Three new sounds: Saber Ignite, Swing and Clash.

### Improvements

- **Effects for every trigger** - Triggers such as Out of stock or Can't use it can now glow and play a sound, and Aura missing can change the border and art.

### Bug Fixes

- **Proc glows** - A spell that turns into another with its proc, such as Heart Strike into Vampiric Strike, now glows right away.
- **Sounds and textures** - Sounds, textures, texts and wheels are no longer called bars in the panel and in import messages.

## 3.3.7

Bar Groups that close their gaps, level and zone load rules, and a move mode that shows every item.

### New Features

- **Bar Groups** - Add > Group > Bar Group puts your bars in a line that closes the gaps as they come and go: cooldown, timer, totem and swing bars, in combat too. Grow down, up, left or right, lying or standing bars, with the same Dynamic options as icon groups.
- **Level and Zone load rules** - Load Conditions can now limit an item to a range of levels, and to zones you list or away from them. Add current zone picks where you stand.

### Improvements

- **Move layouts** - Right-clicking the minimap button now shows every icon and bar in its spot inside a box that wraps the whole layout, even ones that are hidden right now.

## 3.3.6

Count text for reagents and items, time left colors on stack bars, and a new look for the bar Effects tab.

### New Features

- **Count text** - A spell icon can show a count: how many casts its reagents allow, or any item by its ID. Text > Stacks > Count text.
- **Time left on stack bars** - An aura stack bar can also color by time left: a time step it is under wins over the stack colors, so low stacks or a running-out buff both show.

### Improvements

- **Bar Effects tab** - Works like the icon Effects tab: each trigger in the list shows a small picture of how it paints the bar, its effects sit on tabs with + Add effect, and on an aura stack bar arrows pick whether Time left or Stacks wins.
- **Red remove buttons** - Remove trigger and the other remove buttons on both Effects tabs are red, so they stand apart.
- **Gain in percent** - Find upgrades and item tooltips can show a gain as a percent of the piece you wear; no simulator needed. Turn it on for tooltips under Gear value in tooltips.
- **Fonts** - Fonts from media addons and the options window's own font load more reliably on the first login after starting the game.

### Bug Fixes

- **Bar editor** - A thin blue strip no longer stays on other tabs after picking a trigger on Effects.
- **Find upgrades** - Lists every upgrade on the auction house: gear read early in a big search, or valued on a scale ticked afterwards, was left out. A single slot also searches in a second or two.
- **Minimap button** - Minimap addons now list, place and fade the Arc Auras button like the others, and it stays on a square minimap after a reload.
- **Minimap button drag** - The minimap button drags again without an error.

## 3.3.5

More triggers for the aura on a cooldown icon, its cooldown text over the aura, swipe and border effects, gear goals and upgrades from the auction house.

### New Features

- **Aura missing on cooldown icons** - A spell, item or trinket icon with an aura on it can fade, tint, glow or play a sound while that aura is missing, so a spell can glow while your target lacks your debuff.
- **Aura sounds on cooldown icons** - The aura on a cooldown icon can play a sound when it appears, gains a stack or drops.
- **Swipe and Border effects** - Effects > + Add effect can change an aura's swipe and its border color while the aura is up, on aura icons and cooldown icons.
- **Four glows** - The aura on a cooldown icon has four glows, as an aura icon does.
- **Cooldown text over the aura** - A cooldown icon with an aura on it can show its cooldown's number at a spot of its own, over the aura too, so the aura's time and the cooldown show at once.
- **Charges at their own spot** - A charge spell with an aura on it can show its charges apart from the aura's stack count.
- **Gear goals** - Each Gear Value scale can carry goals (critical strike, haste, mastery, versatility): set what your gear should give, see how close your worn gear is, and the stat stops counting once you reach it. Goals travel with the scale's export, and tooltips can show them.
- **Effects and set bonuses** - A Gear Value scale can count an item's special effect or a set bonus: add the item or the set, then type its value or let it be read.
- **Find upgrades** - With Gear Value on, the auction house gets a Find Upgrades tab: pick your scales and slots, and it lists only the gear that beats what you wear, best first, by points, DPS or DPS %.

### Improvements

- **Gear Value page** - Pick at the top which scales your tooltips show; below it, a scale editor with Weights, Goals and Extras tabs beside the preview.
- **Gear Value import** - Paste one or more weights strings at once; a scale with the same name is updated in place, goals included.

## 3.3.4

Pick which aura an icon shows when several are up, and a trigger for each aura.

### New Features

- **When several are up** - An icon that lists several auras can pick which one shows while more than one is up: the first one up, the newest, by time left, or in list order, where the first aura listed always wins.
- **A trigger for each aura** - In list order, Effects > + Add a trigger also offers a trigger for each listed aura, each with its own glow.

## 3.3.3

A count of your totems out, aura tooltips, rounding per group, more ring thicknesses and Arc UI import fixes.

### New Features

- **Totems out** - A totem icon or totem bar set to Which one: Any shows how many of its totems are out. Icons can change their look at a count, and bars can color by it under Effects > Stacks.

### Improvements

- **Aura tooltips** - Aura icons and Aura Groups show the aura's own tooltip on hover, Close gaps included. It follows your Show tooltip setting.
- **Show tooltip** - Now on an icon's Tracking tab and a group's Appearance > Icons, so one group or icon can show tooltips, hide them, or show them only while the options window is open.
- **Round timer numbers per group** - A group can round its icons' timers up or down (Appearance > Icons > Timers). An icon can still pick its own.
- **Ring thickness** - Rings come in seven thicknesses, from Extra thin to Thick.
- **Only on-use trinkets** - A passive trinket now dims while the options window is open, so you can see the option take effect.

### Bug Fixes

- **Arc UI import** - Buffs watched on you and your target import as buffs, and custom tick values carry over on every bar.
- **Defaults page** - A font set there now reaches icons brought in from Arc UI, and Change them too now also changes icons and bars that hold their own value for that row, such as a keybind size.
- **Texture timers** - A texture's countdown follows a new rounding right away.
- **Fonts** - A font from another addon now shows on every icon and bar, even when it loads late.
- **Missing glows** - A glow shown while the aura is missing now has its own Strata and Level, so it can sit above other frames.
- **Aura over a spell** - A spell icon that shows an aura no longer blinks out for a moment when it comes off cooldown or the aura procs.

## 3.3.2

Gear Value module, simpler totem tracking and a fix for the While freeze on bars.

### New Features

- **Gear Value** - A new module: gear tooltips show what an item is worth to stat weights you set, against what you wear. Set your own weights or paste a weights string from a simulator, and pick which scales show for each spec. Turn it on in Modules > Gear Value.

### Improvements

- **Follow the newest** - Totem icons, totem bars and aura icons that show their totem can move to the newest one when you cast again, as the Cooldown Manager does. It replaces Cooldown Manager sync, and icons set to it follow the newest.
- **Totem options on aura icons** - An aura icon set to show its totem first now has Which one, Counted by, Several from one cast and Wait for its slot.
- **Skip these items** - A trinket icon can skip trinkets by item ID: while one of them is worn in its slot, the icon hides.
- **Bar Effects tab** - A tidier While page and trigger list, and the state table on power bars sits in its own box.

### Bug Fixes

- **Totem tracking** - A summon keeps its timer when you cast another spell, and totem bars follow a summon whose time is extended, such as Dreadstalkers with Summon Demonic Tyrant.
- **Effects: While** - Opening While on a bar, or ticking one of its conditions, no longer freezes the game.
- **Effects: While** - Remove trigger now removes a bar's While rules.

### Removed

- **Show from the cast** - Totem icons and bars now light when their totem lands.

## 3.3.1

Search finds more of the panel, and Show while equipped on the Tracking tab.

### Improvements

- **Search** - Finds options by the choices they show, such as While equipped, and names the effect they sit on.
- **Show while equipped** - Trinket and item icons now also have Show (While equipped, While in stock) on their Tracking tab.

### Bug Fixes

- **Bar fonts** - A bar text's font no longer falls back to the game's font on the first character you log in after starting the game.
- **Totem bars** - The countdown now shows in combat.

## 3.3.0

A new Add New window, and bars get the Effects tab.

### New Features

- **Add New window** - Every kind is now a button with a picture, sorted into Icons, Bars, Groups, Text and Textures, Wheels and Sounds. Your class's ready-made icons and bars sit on a line at the top, and Spell and Aura show them as you fill in the form. Pick another class's with Ready-mades for in the title bar.
- **Classic view** - Prefer the old window? Classic view in its title bar brings back the tabs and dropdowns, and it stays that way until you pick New view.
- **Effects tab on bars** - Every bar now has the Effects tab icons have, in place of Conditions. Colors by stacks, time left, health, points and distance, glows, fades and hides are triggers in one list, each with its own steps. Your saved colors carry over.
- **Colors by stacks on Custom Bars** - A Custom Bar in stack mode can now change color at a stack count.
- **Fill color while** - A While trigger can now change a bar's fill color while its condition holds, on every bar except aura bars.

### Improvements

- **Blizzard's Bar** - Its settings are now under Appearance > Size & Frame.
- **Remove trigger** - Removing a trigger that holds rows of colors asks first.

## 3.2.9

Show the icon at a stack count, and fixes for Effects and totem timers.

### Improvements

- **Show the icon** - On a spell icon whose aura shows only its glows, a Stacks at a count trigger can now show the icon at that count. Find it in the trigger's Look.

### Bug Fixes

- **+ Add effect** - Stacks and Charges at a count triggers can add a Look after a Glow, and + Add effect always adds to the trigger on screen.
- **Totem timers** - A spell that summons nothing, like Ruination, no longer takes the timer of a summon cast right after it, like Call Dreadstalkers.

## 3.2.8

Aura groups for your party and raid that you can click to dispel, and automatic combat logging.

### New Features

- **Party and raid auras** - An All auras on a unit group can now watch Any party member, Party 1 to 4 or Any raid member, with the same debuff type filters you use on yourself.
- **Click the icons** - On those groups, the new Members tab lets a click target that player or cast your dispel on them. Pick what Left click and Right click do.
- **On each party frame** - The Members tab can also place each player's auras on their own party or raid frame, on the side you choose.
- **Auto Combat Log** - Logs combat in the dungeons and raids you pick, and asks first if you want it to. Turn it on in Modules > Auto Combat Log.

### Improvements

- **Delete buttons** - Delete buttons in the panel are now red.

### Bug Fixes

- **Expressway font** - Bar texts and the panel now show Expressway when another addon has already loaded it, instead of falling back to the default font.

## 3.2.7

Tighter countdown text, charge spells that grey out on time, and a fix for the trinket Empty slot effect.

### Improvements

- **Space before units** - Countdowns now read 3m instead of 3 m, like the game's own cooldown numbers. Settings > Timers > Space before units sets how many spaces go between the number and its unit, for every icon, bar and text, and each icon can pick its own under Text > Duration.

### Bug Fixes

- **Last charge** - A spell with charges now greys out as soon as its last charge is spent, instead of a second or two later (Lava Burst, Healing Stream Totem and others).
- **Skip short locks** - Now off by default, since it only suits spells with a short lock after each cast. Shimmer players can turn it on in the icon's Tracking tab.
- **Empty slot effect** - Show on a trinket's Empty slot effect now works the right way round: pick Always or While equipped. An item's Out of stock effect gets the same choices as its Tracking tab.

## 3.2.6

Stack counts on cooldown icons and an order for effects.

### New Features

- **Stacks on cooldown icons** - A spell, item or trinket icon that also tracks an aura can now show, hide, dim or glow at a stack count of that aura: Icon > Effects > + Add > Stacks at a count.
- **Several stack counts** - An icon can hold up to three Stacks at a count effects, each with its own range and look, for example a glow at 5 stacks and a dim below 3.
- **Effects order** - On spell, item and trinket icons the Effects list now has arrows: the higher effect wins while both hold, for opacity and grey out.
- **Only its glows** - A spell icon tracking an aura can keep its own look and cooldown while the aura is up and show only the aura's glows: Tracking > On this icon > While the aura is up, show.

### Improvements

- **Stacks effect** - When Stacks at a count cannot work on an icon, it now shows in red in + Add with the reason, instead of being missing.

## 3.2.5

Trinket icons show an empty trinket slot instead of a question mark, and can dim while nothing is equipped.

### Improvements

- **Empty trinket slot** - A trinket icon with no trinket equipped now shows the empty trinket slot instead of a question mark.
- **Empty slot effect** - A trinket icon can change its opacity, grey out or take a tint while nothing is equipped: Icon > Effects > + Add > Empty slot.

## 3.2.4

Your own art for empty totem slots, smoother aura swipes and the Expressway font fixed.

### New Features

- **Empty slot art** - A totem slot icon can show any icon of your own while its slot is empty: Icon > Look > Art > Empty slot art > Custom.

### Bug Fixes

- **Aura swipe** - The swipe on aura icons now has a smooth edge, like spell cooldowns.
- **Expressway font** - Bar texts and the panel now show Expressway when it is picked, instead of falling back to the default font.

## 3.2.3

An update for WoW Forever only; nothing changes on retail.

## 3.2.2

An update for WoW Forever only; nothing changes on retail.

## 3.2.1

Your castbar can give each spell its own look.

### New Features

- **Per Spell castbar looks** - Your castbar can give any of your spells its own color, texture and ticks (Castbar > Per Spell).

### Improvements

- **Arc UI import** - Spell overrides on your Arc UI castbar come over as Per Spell looks.

## 3.2.0

A login freeze with Arc UI fixed, and out-of-range looks that work on their own.

### Bug Fixes

- **Freeze at login with Arc UI** - A totem icon set to Cooldown Manager sync no longer freezes the game when Arc UI also shows that Cooldown Manager icon.
- **Out of range** - The out-of-range shadow, grey-out, opacity, glow and own looks now show without the out-of-range tint switched on.

## 3.1.9

A Call Dreadstalkers fix.

### Bug Fixes

- **Call Dreadstalkers** - When the Dreadstalkers leave, the totem icon no longer switches over to the Charhound's last seconds.

## 3.1.8

Pick which summon a totem icon follows, and a Call Dreadstalkers fix.

### Improvements

- **Several from one cast** - When one cast summons more than one, totem tracking can follow the first or the last summoned, or sync with the Cooldown Manager's icon and hide it.

### Bug Fixes

- **Call Dreadstalkers** - The totem icon always follows the Dreadstalkers, never the Charhound summoned with them.

## 3.1.7

Clearer option names, percent signs, a Reincarnation template for Shamans, and an Export selection fix.

### Improvements

- **Shorter option names** - Rows inside a text's box no longer repeat its name (Font, not Duration text font).
- **Percent boxes** - Sliders that set a percent show the % sign.
- **Clearer sizes** - An icon's Width and Height say what 0 does: the group's size, or 36 for an icon outside a group.
- **Reincarnation template** - Shamans get a Reincarnation square in Add > Spell Cooldown that tracks the ID its cooldown really runs on, so the icon shows it right after you come back.

### Bug Fixes

- **Export selection** - Opens the Export tab with the string ready, whatever tab you had open.
- **Defaults page** - The line about icons that keep their own value no longer gets cut off.

## 3.1.6

Pick what you import from the Cooldown Manager, and fixes for totem icons and glows.

### New Features

- **Pick what you import from the Cooldown Manager** - From Cooldown Manager now opens a window where you tick the spells and buffs you want, and choose Aura or Totem only for each Tracked Buff.

### Improvements

- **Smooth window dragging** - Text and borders no longer jitter while you drag or resize a window. Thanks Laxx for the assist!

### Bug Fixes

- **Totem icons** - Call Dreadstalkers shows the Dreadstalkers again, not the Charhound, and Summon Demonic Tyrant extends it.
- **Glows** - Unticking a glow no longer locks its options; you can tick it back on.

## 3.1.5

Stealth and dead-target looks, an active border, and performance and bug fixes.

### New Features

- **Own looks: Stealthed and Target is dead** - A look can wait on being stealthed, or on your target being dead (a finisher greyed on a corpse).
- **Active border** - The border takes its own color while the aura is up, a skin's border too.

### Improvements

- **Performance** - Arc Auras does less work in the background.

### Bug Fixes

- **Bug fixes** - General fixes, including issues around cutscenes.

## 3.1.4

Ring bars, the aura picker for bars, and an Add window that always fits.

### New Features

- **Ring bars** - Aura and cooldown bars can be a ring that drains around, with its own thickness, start and border.
- **Aura picker for bars** - Aura bars get the same Cooldown Manager squares as aura icons when you make them.

### Improvements

- **Aura picker** - Folds after you pick an aura; click its title to open it again.
- **Aura bars with several IDs** - The Tracking tab shows and edits every ID the bar tracks.

### Bug Fixes

- **Add window** - The form no longer runs out of the window under a long aura list.
- **Texture rings** - A texture shown as a ring now goes all the way around.
- **Big setups** - Importing several characters from Arc UI, or keeping layouts for many characters, no longer slows the game to a crawl: each character only builds what it can load.
- **Graphics memory** - Icons, glows and bars that are not on screen no longer hold on to graphics memory.

## 3.1.3

Arc Pings and Kick Assist modules, Custom Icons in one place, items that show while equipped, and charge spell fixes.

### New Features

- **Arc Pings and Kick Assist** - Now modules on the Modules page, off until you switch them on; the Arc UI import brings their setup.
- **Show while equipped** - Item icons for trinkets and other gear can show only while worn (Arc UI's Hide when unequipped imports as this).
- **Import groups only** - The Arc UI import can bring your layouts and groups in empty.
- **Flip a draining texture** - A texture shown as a fill can be flipped and still drain.

### Improvements

- **Custom Icons** - Everything now lives in Tracking: Rules, Timer and active, Icon, and On the icon. The Triggers tab is gone.
- **Buff groups from Arc UI** - Arc UI buff groups that close their gaps import as Aura Groups.

### Bug Fixes

- **Short charge locks** - Spells like Shimmer no longer grey out after each cast and show their recharge timer.
- **Proc charges** - Crash Lightning and Stormstrike show ready, with the action bar's charge count, when a proc gives a charge.
- **Ignore spell overrides** - The icon keeps its own picture (Blink with Shimmer talented).
- **Custom Icons** - Effects names the active state after Active while.
- **Flip on a draining texture** - The Flip rows now show while a texture is set to drain.

## 3.1.2

A 0 at no stacks, Clear anchors, solid cooldown bars, and trinket icons that keep their picture in raids.

### New Features

- **Show 0 at no stacks** - Aura icons (Text > Stacks > Show count at 0 stacks) and aura bars (turn off Stack hides at zero) can show a 0 in the stack count's place while the aura is missing.
- **Clear anchors** - Edit on screen has a Clear anchors button: every item in the layout lets go of its anchor and stays where it is. Undo brings them back.
- **Solid cooldown bars** - A cooldown bar's fill can be solid while on cooldown and empty when ready, with no draining.
- **Cast bar icon between casts** - A cast bar can fill its icon box with the bar's background between casts, so an always-shown bar reads as one block.

### Improvements

- **Anchor list** - The anchor list leaves out groups, bars and icons of layouts that don't load on this character.

### Bug Fixes

- **Trinket and item icons while their buff is up** - They show the buff's picture with its timer, so a question mark no longer appears after a loading screen or in a raid. A custom Active icon still shows instead.
- **Bar glows while an aura is missing** - A bar's "While the aura is missing" glow now shows at the bar's opacity, and still goes away while the aura is up after the bar was hidden and shown again.

## 3.1.1

A new Effects tab, looks at a stack or charge count, Arc Procs on New Layout and empowered casts.

### New Features

- **Effects tab** - The Conditions tab on icons is now Effects: your triggers in a list down the left, each with a small preview of how the icon looks then, and the picked trigger's effects beside it. + Add a trigger brings in another.
- **Stacks and charges at a count** - An aura icon can hide, fade, grey, tint or glow at a stack count, and a charge spell at a charge count, for example at 5 or more stacks or at 1 charge or fewer.
- **Arc Procs on New Layout** - New Layout has an Arc Procs card: tick the procs your class can use and get a layout with them ready to go.
- **Empowered casts** - The player cast bar shows empowered casts like Fire Breath and Soar, with a divider at each stage and optional stage colors.

### Improvements

- **Performance** - Aura icons and layout changes use less CPU.

### Bug Fixes

- **Masque skins on Missing-only icons** - A Masque skin's border now hides with the icon while the aura is up.
- **Glows on round Masque skins** - A glow now sits around a round skin's border instead of over the icon.
- **Crafting on the cast bar** - The player cast bar shows crafting casts.
- **Spoken alerts** - The Channel setting shows only for sound files, since spoken words always play at WoW's text to speech volume.
- **Cooldown numbers under an aura** - An icon showing its aura (a trinket's on-use buff, for example) no longer shows its own cooldown number next to the aura's timer when that number sits outside the icon.

## 3.1.0

Steadier aura stack bars, and item pictures that come in after a login.

### Bug Fixes

- **Aura stack bars in and out of combat** - A stack bar no longer blinks empty for a moment when you enter or leave combat or get stunned.
- **Ammo and item pictures after login** - Ammo, trinket and item icons show their item's picture after a login or loading screen, without opening the options panel.

## 3.0.9

Your attacks as triggers, totem and duration timers on the icon, and general performance optimization.

### New Features

- **Your attacks as triggers** - Custom Icons, Custom Bars and the Sound item can now react to your attacks on your target: dodged, parried, blocked, missed, a hit or a crit, listed under Your target.

### Improvements

- **Performance** - General performance optimization.

### Bug Fixes

- **Totem and duration timers on icons** - A spell icon showing its totem or a set duration now runs that time on the icon itself, with no spell cooldown showing through it.
- **Totem time after combat** - A totem's time stays on its icon when combat ends while the totem is still up.
- **Trinket pictures** - Trinket icons no longer show a question mark after a loading screen or a hearthstone.
- **Minimap button** - The minimap button follows the edge of a square minimap.
- **Aura opacity on spell icons** - A spell icon showing an aura no longer applies its opacity twice.

## 3.0.8

Bars that anchor to one icon in a group.

### New Features

- **Anchor to one icon in a group** - Pick Frame now offers the icon under your cursor as well as its group: Shift-click takes the icon, and the bar stays on that icon wherever it moves.

### Improvements

- **Pick Frame button** - The little crosshair on each anchor row is now a plain Pick Frame button.

## 3.0.7

Cooldown icons that turn into their aura, a Gain Preview for resource bars, and Never load.

### New Features

- **Cooldown icons turn into their aura** - A spell, item or trinket icon set to show an aura now becomes that aura while it is up: the aura's picture and timer, with nothing of the cooldown underneath. Charges, keybind and your texts stay on top. Set its opacity while the aura is up to 0 to keep the cooldown and show just a glow.
- **Gain Preview** - A resource bar can show what a cast will add while you cast it, like Maelstrom from Lightning Bolt; it learns each spell from your first cast.
- **Never load** - Load Conditions starts with a Never load switch: keep an icon, bar, group or layout without loading it anywhere, until you untick it.

### Bug Fixes

- **Buffs on icons that load once learned** - An aura icon set to load once learned now always shows when its buff is up, so set and trinket buffs no longer go missing for a whole fight.
- **Group lock** - Lock in place on a group now holds only the group itself; you can still rearrange, add and remove its icons by dragging.
- **Group icon row** - A group with many icons wraps its icon row onto more lines, so the + button never disappears.
- **Cost Preview** - Pressing another key mid-cast no longer hides the cost.

## 3.0.6

Totems and guardians: one icon each when several are out, and ones that land late.

### New Features

- **Which one** - A totem or guardian icon or bar following a spell can show the First, Second, Third or Fourth when several are out at once, counted by the totem slots in use or by the order they came out.
- **Show from the cast** - A totem or guardian icon or bar can light the moment you cast, timed from the cast, before it lands.

### Improvements

- **Translations** - A few tooltips and messages that stayed in English now show in your language.

### Bug Fixes

- **Guardians that land late** - A guardian that appears a moment after your cast now lights its icon. Out of combat it needs nothing; in combat, set Wait for its slot on the Tracking tab.
- **Charges on icons showing an aura** - A spell icon that shows an aura on it keeps its charge count on top, over its glows, and its Stack text strata can be set there too.

## 3.0.5

Move texts by hand, pin any text, and Arc Proc texts.

### New Features

- **Drag on screen** - Move any icon or bar text by dragging it while the options are open; its X and Y follow. The switch sits right under each text's Y.
- **Arc Proc text** - Add New > Text > Arc Proc text shows an Arc Proc's deck, procs or proc chance anywhere on screen.

### Improvements

- **Text pins** - The duration text on icons and on cooldown, timer and enchant bars can be pinned to a frame, an action button or a Cooldown Manager icon, like the other texts.
- **Arc Proc icons** - No tooltip while the icon is click-through or its art is hidden; Tracking has a Tooltip on hover switch.

### Bug Fixes

- **Duration text on a charge spell** - The recharge countdown starts the moment you cast instead of after the global cooldown.

## 3.0.4

Text strata, smoother imports, and fixes from player reports.

### New Features

- **Text strata** - Every text on icons and bars has its own strata setting, so a duration, charge count or custom text can draw over or under other frames.
- **Home** - Hide a layout from Home with its x; a line under My Layouts brings them back.

### Improvements

- **Big imports** - Importing a big layout shows a loading screen and no longer freezes the game.
- **Pasting import strings** - Pasting a big import string no longer freezes the game.
- **Item icons** - An item you can't use right now, like a Healthstone already used this fight, takes the Can't use it look, as the game's own buttons do.
- **Shorter tooltips** - Every tooltip in the options says what it does in a line or two.

### Bug Fixes

- **Potions and Healthstones** - One used in combat shows its cooldown right away instead of looking ready until the fight ends.
- **Aura icon glow strata** - An aura icon's glow set to its own strata now draws there, in Dynamic groups too, so it can show above icons that cover its own.
- **Imported names** - Icons named after their spell show in your language, and names your game cannot draw get a readable name instead of boxes.
- **Arc UI import** - Vertical bars come in standing up, as Arc UI drew them.

## 3.0.3

Arc Auras in your language, all the way through.

### Improvements

- **Translations everywhere** - Popups, tooltips, notices and option descriptions show in your language too (German, Russian, Korean and Chinese), not just the main labels.
- **AddOns list** - Arc Auras describes itself in your language in the game's AddOns list.
- **Trinket buffs** - A trinket icon's buff follows the trinket you are wearing, also after a swap, the way the Cooldown Manager shows it.

### Bug Fixes

- **Arc UI import** - Cooldown Manager icons styled in Arc UI only come over to the specs whose Cooldown Manager lists them.

## 3.0.2

Totem bars, more languages, and a smoother Arc UI import.

### New Features

- **Totem bars** - A new bar for the time left on one of your totems or guardians, picked by the spell that puts it down or by its slot.
- **More languages** - German, Russian and Chinese (Simplified and Traditional). Spanish, French, Italian and Portuguese can be translated by players on CurseForge.

### Improvements

- **Arc UI import** - Nothing comes pre-ticked: you pick what to bring over.
- **Imported bars** - Bars load on every character of their class by their own spec and talent settings, with a tick to keep them on one character.
- **Imported icons** - Cooldown Manager icons show their totem first, icons Arc UI hid behind a bar stay hidden, and totem bars come over as totem bars.
- **Delete buttons** - Every Delete button says what it deletes.
- **Pixel glows** - Aura icons and bars draw the same pixel glow as cooldown icons with the same settings.

### Bug Fixes

- **Resource bar states** - Power states like "at or above 90" color the bar, its text, its points and its glows during fights, dungeons and raids too.
- **Stagger** - The stagger percent and stagger states follow your stagger, not the Stagger stat.
- **Arc UI import** - A one-row group no longer wraps to two rows, and the GCD swipe matches Arc UI.

## 3.0.1

Import from Arc UI (work in progress), bar skins, and shaped glows.

### New Features

- **Import from Arc UI (work in progress)** - Bring your Arc UI icons, groups and bars over (Import / Export > Arc UI).
- **ArcUI ProcTracker moves in** - With ArcUI ProcTracker installed, Arc Auras asks at login which of its trackers to bring over, in the same places with the same looks.
- **Bar skins** - Save a bar's look as a skin and use it on any bar, switching by class, spec or talent.
- **Glows on shaped icons** - Glows take the shape of circle, diamond and hexagon icons.

### Improvements

- **Sliders** - Smoother dragging, with - and + steppers.
- **Faster options panel** - No more stutter on clicks.
- **Glow speed** - Ants and Proc glows have a Speed setting too.
- **Tidier sidebar** - Each layout lists + Add New first, then its groups, with bars and free icons in folds of their own.

### Bug Fixes

- **Icons stay in place** - Icons in a group no longer move on their own after a login or spec change.
- **Glow fixes** - Glows on missing icons no longer get cut off, and button glows on masked icons run at the right speed.
- **Stack bar colors** - No more flash on the first stack or a new color after a reload.
- **Proc Tracker import** - "Draw Behind Border" glows keep their backing.
- **ArcUI ProcTracker move** - Trackers switched off in ArcUI ProcTracker show in the move window too, so you can bring them over for your other specs.

## 3.0.0

Cooldown Manager Bars, potion and healthstone templates, and texts you can pin to your own icons.

### New Features

- **Cooldown Manager Bar** - A new bar that copies one of the Cooldown Manager's Tracked Bars, timer and all, in your own look. Handy for timers no aura can track, like Crusading Strikes' swing timer.
- **Potion and healthstone templates** - Item icons offer Combat Potion, Health Potion and Healthstone templates. Each follows the one you last used, as the Cooldown Manager does.
- **Pin a text to your own icons** - A text can sit on any Arc Auras icon or bar, aura icons included. Pick it on screen.

### Improvements

- **Combat potion duration** - A combat potion icon shows how long your potion's buff has left, also when copied from the Cooldown Manager.
- **Masque** - Every group shows up in Masque, also ones in the Cooldown Manager look, and Masque Skins is on when Masque is installed.

### Bug Fixes

- **Buffs copied as debuffs** - Copying your Cooldown Manager no longer turns some buffs, like Crash Lightning, into debuff icons.
- **Debuffs in Dynamic aura groups** - A debuff copied from the Cooldown Manager, like Flame Shock, now shows in a Dynamic aura group.
- **Dynamic aura groups after logging in** - Icons that load for a spec or talent no longer stay empty when you log in inside a dungeon or in combat.

## 2.9.0.a

Own looks for any state, and a fade setting for button glows.

### New Features

- **Own looks** - Give any state its own look while something is true, like Missing with no target or Ready in combat (Conditions > By State).
- **Button glow fade out** - Set how long a button glow fades when it stops. By default it stops at once.

### Improvements

- **Adding an own look** - A green + right after a state's name adds one, instead of an extra row under every state.

### Bug Fixes

- **Button glow on hidden icons** - A hidden icon no longer leaves its button glow fading behind.

## 2.8.0

Arc Auras in Korean, Custom Icons that show an aura and a cooldown, and No charges.

### New Features

- **Korean** - Arc Auras now shows in Korean on a Korean client. It is a first translation that Korean players can improve, and Settings has Use English for anyone who prefers English.
- **Custom Icons show an aura and a cooldown** - A Custom Icon can show a debuff's duration and a spell's cooldown, with By State looks for Aura up, Timer running, On cooldown and Ready, each with its own glow and sound.
- **Trap templates** - A trap icon, a trap slot, and a Hunter Traps group that shows only the traps you have out.

### Improvements

- **No charges** - A charge spell's last state is now called No charges (it was Depleted).
- **Other languages** - Spell, item, class and power names show in your game's language, the options search finds accented and Cyrillic letters, and buttons fit longer words.
- **Option labels** - A long label now wraps instead of being cut off.

### Bug Fixes

- **Bar fonts on Korean and Chinese clients** - Fonts without Korean or Chinese letters are no longer offered there, and a saved one shows in the game's font.
- **Spell list on non-English clients** - Passive spells no longer slip into the spell picker.

## 2.7.0

Edit your layouts right on your screen, make a whole layout bigger with one slider, and a new texture picker.

### New Features

- **Edit on screen** - Drag, size and anchor every element of a layout right on your screen, with snap guides, several picked at once, and Undo and Redo (a layout's Overview, or the button on the window's title bar).
- **Layout scale** - One slider makes everything in a layout bigger or smaller, the gaps between them included.
- **Layout Overview** - A layout opens on Overview: its size, where it sits, and a map of everything in it. Icon, group and bar looks share one Looks tab.
- **Pin a layout** - Keep a layout at the middle, an edge or a corner of your screen when your resolution or UI scale changes.
- **Center a layout** - Center puts the middle of what you see on the middle of your screen, or drop the cross on screen to pick your own center.
- **Layout strata** - Put a whole layout on one frame strata, or move each element up or down from its own.
- **Bar texture picker** - A texture window with a live preview, favorites, your recent picks, and textures sorted by the addon that adds them.
- **Aura picker** - Adding an aura icon lists your Cooldown Manager's buffs and debuffs to pick from, plus a Bloodlust / Heroism icon.
- **More Custom Icon templates** - Algeth'ar Puzzle Box and Light's Potential, each a timer from its use.
- **Aura icons on several units** - On unit has a new Several units choice: tick each unit to watch, and the first one that has the aura shows on top.
- **States for one power** - On a bar that follows your form, a By State row can be for Energy, Mana or any one power.
- **Keep the swipe bright** - Dim an icon on cooldown and keep its swipe clear (Conditions > By State).
- **End a set duration by casting again** - On this icon > A set duration > When cast again has a new choice, End it: a cast while the timer runs ends it, so the cast works as a toggle.

### Improvements

- **Resource bar color** - Color by Power color or Fill color, and the texture swatch shows the power's color.
- **Position** - X and Y can count from the middle of your screen.
- **Sidebar** - Edit stays on every layout row; +, the eye and the lock show when you hover the row (Settings keeps them shown).
- **Group frames while editing** - Show the border and background, the border only, or nothing (Settings).
- **Anchors** - Offsets now reach 2000, so you can anchor far away without anything moving.
- **Proc Tracker import moved into Import / Export** - It is now a tab there: tick the parts to bring, see which are already in Arc Auras, and import again after deleting a layout.

### Bug Fixes

- **Dispel-type borders** - A hidden aura icon no longer leaves its dispel-type border on screen.
- **Resource bar color** - A Fill color now shows on resource bars when you pick it.

## 2.6.0

Copy your Cooldown Manager into a layout, icon shapes and Masque skins, frames that move with a group, and an options window that opens without a freeze.

### New Features

- **From Cooldown Manager** - New Layout copies the game's Cooldown Manager into a layout: its bars, spells, auras, totems and items, in its own look or ours.
- **Cooldown Manager look** - Any icon or group can wear the Cooldown Manager's icon look.
- **Icon shapes** - Wide, Tall, Column and Cropped sizes with the picture cropped to fit, and icons cut to a rounded square, circle, diamond or hexagon.
- **Masque skins** - Skin your icons with any Masque skin (Modules > Masque Skins).
- **Frames that move with a group** - Pin up to four game frames, like your player frame, beside a group and they move with it (Position > Anchor).
- **Anchor list** - An icon or group can list up to four frames to anchor to and sits on the first one shown.
- **Several spells on one icon** - One cooldown icon for spells that replace each other: it shows the one you cast or know.
- **Custom Bars show stacks** - As pips, icons or a segmented bar, with an Arcane Blast template for Mages.
- **Glow while suggested** - A spell icon glows while the game's Assisted Highlight suggests it next.
- **Items you can't use yet** - An item icon can take its own look while the game says you can't use it (Conditions > By State).
- **Spoken alerts** - Icon alerts can say words you type, with or without a sound.
- **Glow styles** - A pandemic border with the Cooldown Manager's art, and two styles that match the action bar's queued and toggled-on looks.
- **Skyriding** - A condition to show or fade anything while skyriding.
- **Shield equipped** - A condition that loads or shows anything only with a shield on.
- **Fold the options window** - Fold it to its title bar and keep editing with the Edit buttons on screen.

### Improvements

- **Totems and guardians** - An icon can show its totem or guardian first, then its aura, as the Cooldown Manager does.
- **Dynamic aura groups** - Totems line up in a row above the group.
- **When states overlap** - Pick which state a proc lifts and which one keeps texts bright, and show usability colors on a cooling spell (Conditions > By State).
- **Glows** - The game's own glow color, a dark line behind pixel glows, Glow size on button and proc glows, and bigger offsets.
- **Duration and stack texts** - Left and right anchors, Show under, more color bands, bands in percent, and shadow color and offset.
- **Keybinds** - An upper-case short style, your own replacements, an outline, and keybinds on items, trinkets and totems.
- **Borders** - Class color, grey with the icon, the game's debuff border art, an out-of-range shadow and a thickness for group borders.
- **Swipe** - Thicker edges, and insets for the aura swipe.
- **On this icon** - Items and trinkets can show an aura, a totem or a set duration over their cooldown.
- **Textures** - Follow a Custom trigger's stacks, and the dim copy hides with the picture unless you keep it.
- **Custom timers** - Up to two hours, keep running through a reload, several spells per rule, each stack on its own clock, a count at 0, and new triggers like "You cast any spell but these".
- **Stack bars** - A mark between each stack.
- **Fade when** - Can wait until all of its conditions hold.
- **Cooldown Manager switch** - Turn the game's Cooldown Manager off in Settings, or copy it and turn it off in one click.
- **New Layout** - The import cards show each addon's icon, and long titles wrap.
- **Options window** - Opens without a freeze, loads the rest without frame drops, and scales down to 20%.

### Bug Fixes

- **Totem time** - Shows on icons whose totem is a guardian or carries another name than its spell.
- **Dynamic groups** - A bigger icon in a one-row or one-column group no longer overlaps its neighbours or shifts when the options open.

## 2.5.0

A Defaults page, resource bar states, a texture update and icons that wait for the end of a cooldown or aura.

### New Features

- **Defaults page** - Every kind of item's defaults in one place (sidebar > Defaults).
- **Resource bar states** - Color the bar, mark costs and glow by spell, aura or power under Conditions > By State.
- **Opacity near the end** - Hide or fade a cooldown until its last seconds, or an aura until its pandemic window.
- **Textures** - Stack pictures, ring fills, time left looks and texts, animations, tiling and a full art search.
- **Item level on tooltips** - Modules > Tooltip IDs.

### Improvements

- **Arc Procs** - Special Auras are now Arc Procs everywhere.
- **Import / Export** - Two clear tabs: what you share, and what an import holds and where it goes.
- **Recharging** - Its own look on charge spells, with its own preview loop.
- **Weapon enchants** - A No weapon state and an option to load only with a weapon in hand.
- **Resource bars** - Fold in half on any power, and druid form conditions.
- **Pet autocast** - Counts as toggled on.
- **Options window** - A loading bar, draggable scroll bars and clearer tabs.

### Bug Fixes

- **Centred groups** - No longer shift by a pixel.
- **Aura icons** - Max stacks color, dispel borders and target swaps fixed.
- **Comparison tooltips** - The IDs show every time.
- **Save as Default** - No longer copies an icon's own picture onto its whole kind.

## 2.4.0

Themes, glows on every bar and talents for any class and spec.

### New Features

- **Themes** - Settings > Theme: Classic, Midnight Ink, Dusk or Graphite, with an optional Soft light. Dusk is the new default.
- **Bar glows** - Every bar can glow while any aura is up or missing, or by any spell's cooldown. Find them under the bar's Conditions tab (was Show & Hide).
- **Talents for any class** - Each class under Class and Spec has a Talents button that opens its trees, with a tab per spec, whatever you play. Picks count only on their own class and spec.

### Improvements

- **Options look** - Folder tabs, boxed sections and a cleaner font.
- **Talent swaps** - Icons, bars and glows follow a spell a talent replaces, with its art, tooltip and keybind.
- **Talent window** - Matches your panel scale.
- **Combat** - The options window waits until combat ends to open, and closes when a fight starts.

### Bug Fixes

- **Unloaded items** - No longer show on screen while editing after a group's eye is clicked twice; class Views show only what they list.
- **Own settings** - Text, picture and reminder items and range bars now follow their Ignore Override.

## 2.3.0

Stance icons, a lock for layouts and groups, a sidebar View and pack updates you can undo.

### New Features

- **Stance icon** - Add > Icon > Stance shows the stance, form or aura you are in, or one stance that lights up while you are in it.
- **Lock in place** - A padlock beside a layout's or group's eye keeps it from being dragged on screen. It shows on hover and stays while locked, and Position has the same switch.
- **Sidebar View** - List everything, only what loads on this character, a section per class, or one class, with class marks.
- **Pack updates** - Undo the last update, keep your own version of any item, and pack items you deleted stay deleted.
- **Pack info** - A pack can carry its name, version, link and notes. You see them before you import, with any sounds, fonts or textures you don't have.
- **Order by time left** - Aura groups with Close gaps on can put the aura closest to running out first, in one shared look.
- **Conditions in aura groups** - Aura icons in a group with Close gaps off get their own Load When, Never Load When and Fade When.
- **New conditions** - Pet has no target, Auto Shot or Shoot, Melee attack is on and Not attacking.
- **Spell queue tick** - Your castbar can mark when you can queue your next spell.
- **Color each tick** - Each number in a custom tick list can have its own color.

### Improvements

- **Clearer group options** - Dynamic is now Close gaps, with plainer names for its other options.
- **Thin ticks** - Tick marks and dividers can be 1 pixel thick.
- **Home page** - Click a section's heading to fold it.
- **Performance** - Less CPU while your mana or energy refills.
- **Texts over glows** - Duration and stack texts always sit over the glows on aura group buttons.

### Bug Fixes

- **Duration text** - Turning it off on aura icons now sticks without a /reload.
- **Resource bar looks** - A look per form, spec or talent no longer forgets a switch you turned off when you log in.
- **Buffs and debuffs** - Aura groups showing both now add their debuffs reliably, and switching back to Buffs or to nameplates removes them at once.
- **Load When** - No longer promises silence on aura icons: the game still plays their sounds.

## 2.2.0

The first retail release of Arc Auras. Feedback is welcome on Discord.

### New Features

- **Arc Auras on retail** - Icons, icon groups and bars for your cooldowns, auras and resources, set up from one panel.
- **Import from ArcUI ProcTracker** - Bring your trackers over, switched-off ones too, with the same looks, sounds and counts. Each one you import is switched off in ArcUI ProcTracker, so nothing shows twice. Arc Auras offers it when it finds ProcTracker set up.
- **Special Auras** - Doom Winds, Tempest, Storm Unleashed, Elemental Tempest, Deeply Rooted Elements, Soulburst, Nature's Guardian and Power Infusion, as icons or deck bars. Talent decks load only with their talent.
- **Pin any text** - Stack counts, custom texts, keybinds and bar texts can sit on an action button, a Cooldown Manager icon or any named frame.
- **Cooldown ID pins** - Pin to one exact Cooldown Manager icon, even when two icons share a spell.
- **Resource bars** - Rune and Essence recharge countdowns, bar-style slots, charged combo points, fold in half, and an option to hide Blizzard's class bar.
- **A look per form, spec or talent** - A resource bar can keep its own colors, texts and ticks for each druid form, each spec, or with and without a talent.
- **Sound item** - A sound or spoken line with nothing on screen, on the same triggers as Custom Icons, a condition, or an aura gained, stacking or fading.
- **Conditions** - Load, fade or play a sound by combat, aggro, mounted, group, instance, raid encounter and more.
- **Charge spells** - Their states read Ready, Recharging and Depleted.
- **Totem slots** - An empty slot shows the totem icon.

### Bug Fixes

- **Glows over borders** - The glow on an aura icon draws over its border instead of hiding behind it.

### Known Issues

- **Waiting for patch 12.1.5** - Debuff-colored borders, stack colors on aura bars and debuff type looks are hidden until then.
- **Sound item aura rules** - Until patch 12.1.5, Quiet for does not limit them, so they play every time.
- **/arcauras** - With ArcUI installed, /arcauras opens ArcUI. Use /arcui2 instead.
