-- What's New window. On Forever it opens by itself once per base version;
-- retail ArcUI shows its own, and on retail this window and Home read the
-- retail notes. State lives in Store.UI(), so marking a version seen doesn't
-- dirty the store into a full rebuild.

local ADDON, NS = ...
local AT = NS.AT
local COL = AT.COL

local CL = {}
NS.Changelog = CL

-- @whatsnew-begin (generated from CHANGELOG.md by tools\whatsnew_sync.lua)
CL.versions = {
    {
        version = "3.5.9",
        intro = "Charge bar options, copying and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Charge bars",
                    desc = "A border and a color for each charge." },
                { title = "Charge bars",
                    desc = "Cooldown text can sit on the refilling charge." },
                { title = "Move or copy to",
                    desc = "Copy one item to another layout, same spot." },
                { title = "Charge spells",
                    desc = "Option to show the GCD while recharging." },
                { title = "Effects",
                    desc = "A glow can hide the glows of the triggers under it." },
            } },
            { header = "Improvements", items = {
                { title = "Cast bars",
                    desc = "Move the can't-interrupt color above or below your triggers." },
                { title = "Options",
                    desc = "Tabs and buttons stay in view while you scroll." },
                { title = "Options",
                    desc = "Delete is always at the top." },
                { title = "Options",
                    desc = "Long lists have a scroll bar." },
                { title = "Search",
                    desc = "An x clears the text." },
                { title = "Charge bars",
                    desc = "Charges can touch or share one border line." },
                { title = "Aura glows",
                    desc = "Seconds left no longer needs the aura's length." },
                { title = "Proc glow",
                    desc = "Can show only while ready, or only on cooldown." },
                { title = "Procs",
                    desc = "Can show the icon in full color." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Charge bars",
                    desc = "The refill always shows on the right charge." },
                { title = "Bar preview",
                    desc = "Charge bars show their cooldown text." },
                { title = "Cooldown icons",
                    desc = "A charge given back by a proc shows at once." },
                { title = "Aura glows",
                    desc = "Seconds left is right on extended dots." },
                { title = "Aura stacks and time",
                    desc = "Font is a list again." },
            } },
        },
    },
    {
        version = "3.5.8",
        intro = "Stack bar upgrades, rings and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Stack bars",
                    desc = "Up to 5 colors, or one for each stack." },
                { title = "Stack bars",
                    desc = "Fold in half: the second half fills over the first." },
                { title = "Rings",
                    desc = "Stack, Custom and totem bars can be a ring." },
                { title = "Buff and debuff bars",
                    desc = "One bar can watch several units." },
            } },
            { header = "Improvements", items = {
                { title = "Rings",
                    desc = "Tick marks, Time left colors and round glows." },
                { title = "Stack bars",
                    desc = "One border around a segmented bar." },
                { title = "Stack bars",
                    desc = "Segments can overlap." },
                { title = "Bar effects",
                    desc = "Stacks can color the number and glow." },
                { title = "Bar effects",
                    desc = "Time left and While can glow." },
                { title = "Tracking tab",
                    desc = "Aura icons list the auras their spell IDs match." },
                { title = "Item Finds",
                    desc = "61 new epics with their stats." },
                { title = "Item Finds",
                    desc = "New drop places for 223 items." },
                { title = "Item Finds",
                    desc = "Raid and PvP epics show their raised stats." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Cast bars",
                    desc = "Trigger colors and glows hide with casts you can't interrupt." },
                { title = "Stack bars",
                    desc = "Long segmented bars no longer cover their ticks and number." },
                { title = "Custom stack bars",
                    desc = "Color steps above 5 stacks save." },
                { title = "Item Finds",
                    desc = "Robes show their armor." },
                { title = "Item Finds",
                    desc = "Caster weapons show their real damage and spell power." },
            } },
        },
    },
    {
        version = "3.5.7",
        intro = "Pingable icons, resource bar triggers and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Cooldown icons",
                    desc = "Can be pinged, even with Click-through on." },
                { title = "Resource bars",
                    desc = "Each state is its own trigger, with its effects on tabs." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Items",
                    desc = "Passive trinkets are no longer dimmed." },
                { title = "Bar Groups",
                    desc = "Keep their bars when moved or copied." },
                { title = "Pack updates",
                    desc = "Only remove what their own pack dropped." },
                { title = "Pack updates",
                    desc = "Bar Groups arrive and undo with their bars." },
                { title = "Pack updates",
                    desc = "Both ticks can be turned back on." },
                { title = "Aura groups",
                    desc = "Focus, party and friendly target icons show in Dynamic groups." },
                { title = "Aura groups",
                    desc = "Debuff type icons show with Order: Time left." },
                { title = "Effects",
                    desc = "Only its glows works." },
                { title = "Effects",
                    desc = "Triggers with + And... keep their place and can be moved." },
                { title = "Effects",
                    desc = "Triggers with + And... keep their glow settings." },
                { title = "Effects",
                    desc = "Any of works on every cooldown icon." },
                { title = "Effects",
                    desc = "An aura trigger finds any aura by name or ID." },
                { title = "Cooldown icons",
                    desc = "An aura's stack count can show at 1 stack." },
                { title = "Aura time",
                    desc = "Stays when Duration text is off." },
                { title = "Bar colors",
                    desc = "A typed number saves when you click away." },
                { title = "Bar triggers",
                    desc = "No longer show up on bars without them." },
                { title = "Bar triggers",
                    desc = "Glows stay listed after a reload." },
                { title = "Edit together",
                    desc = "Click-through is there when editing several icons." },
                { title = "Auto rank",
                    desc = "Works right after you turn it on." },
                { title = "Options",
                    desc = "Buttons and words no longer overlap in small windows." },
                { title = "Doom Winds on 12.2",
                    desc = "Proc chance updated to the latest PTR data (retail only)." },
            } },
        },
    },
    {
        version = "3.5.6",
        intro = "Watch your party, sounds by file path and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Aura icons",
                    desc = "Watch anyone in your party or raid." },
                { title = "Group Buff",
                    desc = "Pick which classes count." },
                { title = "Group Buff",
                    desc = "Click to announce who is missing it." },
                { title = "Sounds",
                    desc = "Type a file path in any sound list." },
            } },
            { header = "Improvements", items = {
                { title = "Edit on screen",
                    desc = "Drag the small editor anywhere." },
                { title = "Plus and minus",
                    desc = "Hold to keep changing, faster as you hold." },
                { title = "Chinese",
                    desc = "Better wording." },
                { title = "Ammo",
                    desc = "In stock can grey out or tint the icon." },
                { title = "Items",
                    desc = "Ready says when Show is While equipped." },
                { title = "Edit on screen",
                    desc = "Arrows for X and Y in the small editor." },
                { title = "Bars",
                    desc = "Each state can set its own gradient end color." },
                { title = "Gear Value",
                    desc = "Less work on item tooltips." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Languages",
                    desc = "Raid shows right in Korean, Russian and Chinese." },
                { title = "Effects",
                    desc = "In stock says when Show hides the icon." },
                { title = "Effects",
                    desc = "Removing a stock trigger also undoes its Show setting." },
                { title = "Move to",
                    desc = "Shows whole layout and group names." },
                { title = "Bars",
                    desc = "The gradient keeps the bar's texture." },
                { title = "Glows",
                    desc = "Button glow is solid; lower Intensity for the old look." },
            } },
        },
    },
    {
        version = "3.5.5",
        intro = "Edit on screen rework, a clearer sidebar and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Edit on screen",
                    desc = "Click anything to edit it right beside it." },
                { title = "Groups",
                    desc = "Turn an Icon Group into an Aura Group." },
                { title = "Custom Icons",
                    desc = "Deck mode: track procs dealt from a deck." },
            } },
            { header = "Improvements", items = {
                { title = "Sidebar",
                    desc = "Eye and lock stay in their own columns." },
                { title = "Sidebar",
                    desc = "Not loaded items sit below the rest and say why." },
                { title = "Sidebar",
                    desc = "Not loaded here lines open with a click." },
                { title = "Sidebar",
                    desc = "Never too narrow for its names." },
                { title = "Resource bars",
                    desc = "Item marks can always show, grey until ready." },
                { title = "Resource bars",
                    desc = "Move item and cost icons with X and Y." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Lock",
                    desc = "Locked layouts take dragged icons into their groups." },
            } },
        },
    },
    {
        version = "3.5.4",
        intro = "Absorb shields as a number, biome gear swaps and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Text",
                    desc = "Show absorb shields as a number." },
                { title = "Smart Gear",
                    desc = "Swap by biome: pick them, or use the item's own." },
                { title = "Resource bars",
                    desc = "Item marks can show the item's icon." },
                { title = "Conditions",
                    desc = "Moving, and target within 8 or 10 yards." },
            } },
            { header = "Improvements", items = {
                { title = "Consume Planner",
                    desc = "Lists ask for fewer elixirs, they last an hour." },
                { title = "Consume Planner",
                    desc = "Cerebral Cortex Compound is off the Elemental lists." },
                { title = "Consume Planner",
                    desc = "Newer auction prices." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Aura icons",
                    desc = "No leftover timer numbers after closing the window." },
                { title = "Keybinds",
                    desc = "Items and trinkets in a macro show their key." },
                { title = "Masque",
                    desc = "The swipe covers the whole icon on Blizzard Modern." },
                { title = "Settings",
                    desc = "Buttons no longer cut off in a small window." },
                { title = "Consume Planner",
                    desc = "The Defensive tag is no longer cut off." },
                { title = "Consume Planner",
                    desc = "Counts and long to-dos no longer overlap." },
            } },
        },
    },
    {
        version = "3.5.3",
        intro = "Blizzard Look for the Consume Planner and quicker modules.",
        sections = {
            { header = "New Features", items = {
                { title = "Modules",
                    desc = "Open a module's window right from the sidebar." },
                { title = "Consume Planner",
                    desc = "Blizzard Look: windows like the game's own." },
                { title = "Consume Planner",
                    desc = "Use buttons on your raid night items." },
                { title = "Consume Planner",
                    desc = "Pick which list updates to take." },
                { title = "Consume Planner",
                    desc = "Hide the ready-made lists." },
                { title = "Reminders",
                    desc = "Pick which weapon enchants to watch." },
            } },
            { header = "Improvements", items = {
                { title = "Modules",
                    desc = "Commands show beside Open and on the minimap button." },
                { title = "Consume Planner",
                    desc = "Oils count by charges." },
                { title = "Item Finds",
                    desc = "New raids' loot with the boss that drops it." },
                { title = "Item Finds",
                    desc = "63 new items, Taldramir among them." },
                { title = "Item Finds",
                    desc = "New drop places for 60 items." },
                { title = "Item Finds",
                    desc = "Recipes show their current materials." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Consume Planner",
                    desc = "Pasted lists import again." },
                { title = "Consume Planner",
                    desc = "Deleted ready-made lists stay gone." },
                { title = "Consume Planner",
                    desc = "Combat potions stay bright once packed." },
                { title = "Consume Planner",
                    desc = "Food counts as lost on death." },
                { title = "Weapon enchants",
                    desc = "Missing names the enchants you listed." },
                { title = "Weapon enchants",
                    desc = "Fishing poles no longer count as missing an imbue." },
                { title = "Item Finds",
                    desc = "New bows show their real stats." },
                { title = "Item Finds",
                    desc = "Potions and trinkets show their current effects." },
                { title = "Item Finds",
                    desc = "Logging in mid-fight keeps sharing on." },
            } },
        },
    },
    {
        version = "3.5.2",
        intro = "Smart Gear module, aura icon switch and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Smart Gear",
                    desc = "New module that swaps your gear by your rules." },
                { title = "Smart Gear Group",
                    desc = "Swaps any gear slot by your rules." },
                { title = "Smart Gear Group",
                    desc = "A tab per gear slot." },
                { title = "Smart Gear Group",
                    desc = "On Screen: Nothing, for swaps only." },
                { title = "Smart Gear Group",
                    desc = "One trinket can sit in both slots' lists." },
                { title = "Smart Gear Icon",
                    desc = "An icon for any gear slot." },
                { title = "Effects",
                    desc = "Switch off the aura's icon on cooldown icons." },
            } },
            { header = "Improvements", items = {
                { title = "Reports",
                    desc = "/arcauras why takes a spell or item ID." },
                { title = "Tracking tab",
                    desc = "Long spell lists fill rows across." },
                { title = "Bar skins",
                    desc = "Long skin menus scroll." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Masque",
                    desc = "Skinned icons keep even gaps and borders." },
                { title = "Menus",
                    desc = "Scrolling a list no longer closes it." },
                { title = "Effects",
                    desc = "Trigger glows stay under aura stacks." },
                { title = "Dynamic groups",
                    desc = "Time left order keeps your icon text." },
                { title = "Charge text",
                    desc = "Shows the count on spells that replace another." },
            } },
        },
    },
    {
        version = "3.5.1",
        intro = "An Equal parts switch for bars.",
        sections = {
            { header = "New Features", items = {
                { title = "Equal parts",
                    desc = "Pick equal parts or the bar's exact length." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Resource bars",
                    desc = "Same size before and after opening the options." },
            } },
        },
    },
    {
        version = "3.5.0",
        intro = "Debuff types, party auras and a Speech page.",
        sections = {
            { header = "New Features", items = {
                { title = "Aura icons",
                    desc = "Track any Poison, Disease, Magic or Curse on your party." },
                { title = "Aura groups",
                    desc = "Show every aura on you and your party." },
                { title = "Settings",
                    desc = "Voice and speech rate now live in Settings." },
            } },
            { header = "Improvements", items = {
                { title = "Gear Value",
                    desc = "Counts set bonuses and your own set pieces." },
                { title = "Sound",
                    desc = "The sound channel shows before a sound is picked." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Pack updates",
                    desc = "Update my copy can switch settings off." },
            } },
        },
    },
    {
        version = "3.4.9",
        intro = "Resource bars that follow your stance.",
        sections = {
            { header = "New Features", items = {
                { title = "Resource bars",
                    desc = "Color the bar by stance, form or any condition." },
            } },
        },
    },
    {
        version = "3.4.8",
        intro = "Bar fixes and a Shaman pack update.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Shaman pack",
                    desc = "The Maelstrom Weapon bar fills again." },
                { title = "Stack bars",
                    desc = "The border meets the fill again." },
                { title = "Bar preview",
                    desc = "Ticks and borders draw evenly." },
            } },
        },
    },
    {
        version = "3.4.7",
        intro = "Mana bar marks, a report command and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Mana bars",
                    desc = "Potion and rune marks that show while ready." },
                { title = "Reports",
                    desc = "/arcauras why <icon> shows what happened to an icon." },
            } },
            { header = "Improvements", items = {
                { title = "Consume Planner",
                    desc = "New Elemental lists, updated items, click to use on." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Stack bars",
                    desc = "Every segment is the same width." },
                { title = "Item counts",
                    desc = "No longer freeze after spending items in combat." },
                { title = "Raids",
                    desc = "No more hitches when players join or leave." },
                { title = "Count text",
                    desc = "Casts left, like Void Volley, now count down." },
            } },
        },
    },
    {
        version = "3.4.6.a",
        intro = "A retail fix; nothing changes on WoW Forever.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Doom Winds on 12.2",
                    desc = "Proc chance updated to the latest PTR data (retail only)." },
            } },
        },
    },
    {
        version = "3.4.6",
        intro = "Your own sounds, assistant load rules and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "My sounds",
                    desc = "Add your own sound files from any sound list." },
                { title = "Group assistant",
                    desc = "New Group assistant and Leader / assistant load rules, and Group leader on Forever." },
            } },
            { header = "Improvements", items = {
                { title = "/aa",
                    desc = "Opens Arc Auras." },
                { title = "Trinket places",
                    desc = "Lists Forever's own raids and dungeons." },
                { title = "Item Finds",
                    desc = "Raid drops show which boss dropped them." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Stack bars",
                    desc = "No longer flash full when the buff comes back." },
                { title = "Aura Groups",
                    desc = "Always-shown texts show in packed groups, and one-row groups stay one row." },
                { title = "Aura sounds",
                    desc = "Play for every unit the icon watches." },
                { title = "Pick an aura",
                    desc = "Opens in front of the settings window." },
                { title = "Item Finds",
                    desc = "Dungeon names and Chinese, Korean and Russian text are fixed." },
            } },
        },
    },
    {
        version = "3.4.5.a",
        intro = "A possible fix for item counts.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Item counts",
                    desc = "A possible fix for item icons whose count could fall behind your bags, such as Soul Shards." },
            } },
        },
    },
    {
        version = "3.4.5",
        intro = "Consume Planner for your raid consumables, and trinket rules that can ask for a class, talents, a place and more.",
        sections = {
            { header = "New Features", items = {
                { title = "Consume Planner",
                    desc = "A new module that plans your raid consumables: bag and bank counts, what to carry and a small checklist on screen. It starts you on a ready-made list for your class and talents, which you can change any time." },
                { title = "And lines on trinkets",
                    desc = "Add up to four And lines to a trinket's rule, such as only in a dungeon, only for a class or talents, or only while mounted." },
                { title = "Trinket buttons for your bars",
                    desc = "Put a button on your action bar that uses whatever trinket is in slot 1 or slot 2." },
            } },
            { header = "Improvements", items = {
                { title = "Any time for use trinkets",
                    desc = "A use trinket can now go on any time, not only when it is ready." },
            } },
        },
    },
    {
        version = "3.4.4.a",
        intro = "Patterned bar borders that meet the bar, proc glows that go out on time and sounds for icons in Aura Groups.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Patterned bar borders",
                    desc = "The border's line now meets the bar with no empty space, for every built-in border at any thickness." },
                { title = "Proc glow",
                    desc = "A proc glow now goes out when the proc ends, such as Lightning Bolt with Tempest." },
                { title = "Aura sounds in Aura Groups",
                    desc = "Icons inside an Aura Group that packs its icons play their sounds again." },
            } },
        },
    },
    {
        version = "3.4.4",
        intro = "Trinkets that go on by place, a faster settings search that finds everything, new group pictures in the Add window and a cleaner autocast glow.",
        sections = {
            { header = "New Features", items = {
                { title = "Trinket places",
                    desc = "A trinket can go on only in a raid, dungeon, battleground, arena or boss fight, or only in the dungeons, raids and places you pick." },
                { title = "Trinket copies",
                    desc = "Copy a trinket's card to give the same trinket other rules and another spot in its slot's list." },
                { title = "Swapping tab on slot icons",
                    desc = "A Smart Trinket Group's slot and bag trinket icons have a Swapping tab with their slot's list." },
            } },
            { header = "Improvements", items = {
                { title = "Settings search",
                    desc = "Typing no longer drops your frame rate, and it finds every option, even for things you have not made yet." },
                { title = "Add window",
                    desc = "Group cards show what each group holds, such as rows of bars for Bar Groups and trinkets for the Smart Trinket Group." },
                { title = "Smart Trinket names",
                    desc = "Trinket Group is now Smart Trinket Group, and Smart Trinket is now Smart Trinket Icon." },
                { title = "Defaults page",
                    desc = "Shows the looks only some items have, such as rune recharge, the swing bar's off-hand and texture fills." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Autocast glow",
                    desc = "Autocast on aura icons such as Well Fed is now the same size and brightness as on the other icons." },
            } },
        },
    },
    {
        version = "3.4.3",
        intro = "Smart Trinket, trinket sequences, Banded stack bars and group pets on aura icons.",
        sections = {
            { header = "New Features", items = {
                { title = "Smart Trinket",
                    desc = "One icon for a trinket slot that swaps in the next trinket of its list while yours cools down." },
                { title = "Trinket sequences",
                    desc = "Each Trinket Group slot is a list, and each trinket says when it goes on and how long it stays." },
                { title = "Trinket Display tab",
                    desc = "Pick how each slot's list shows on screen, with a badge on trinkets waiting in your bags." },
                { title = "Trinket swapping key",
                    desc = "A key of your choice turns swapping on and off." },
                { title = "Banded bar",
                    desc = "A new aura stack bar style that colours sections of one bar, such as stacks 1 to 3 yellow." },
                { title = "Group pets",
                    desc = "Aura icons can watch your group's pets, so a Prayer of Mending on a pet still shows." },
            } },
            { header = "Improvements", items = {
                { title = "Trinket Group",
                    desc = "Slots can swap on their own or only on clicks, be removed, and show what each trinket is doing." },
                { title = "Trinket Group",
                    desc = "New groups start empty, and trinkets swap while the options window is open." },
                { title = "Autocast glow",
                    desc = "Autocast on aura icons such as Well Fed now matches the other icons." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Segmented stack bars",
                    desc = "Segments now draw like custom bars, with see-through gaps and nothing floating while empty." },
                { title = "Trinket swapping",
                    desc = "A trinket put on while cooling down stays on, and using one starts its swap right away." },
                { title = "Ready glow",
                    desc = "Passive trinkets no longer glow as ready." },
            } },
        },
    },
    {
        version = "3.4.2.a",
        intro = "See-through pip backgrounds, and the essence recharge countdown is back.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Pip background",
                    desc = "Lowering a pip's background opacity now shows what is behind the bar instead of turning the border colour, on square, circle and diamond pips." },
                { title = "Essence recharge text",
                    desc = "On retail, the Evoker essence recharge text counts down again, in and out of combat, on pips and bars, and picks up haste gained mid-fight from the next point." },
            } },
        },
    },
    {
        version = "3.4.2",
        intro = "Load Conditions you can see and edit in bulk, a reworked Trinket Group, segmented stack bars, and bar fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Load Conditions",
                    desc = "Classes and specs are now icons you click, a class's talent tree opens right in the tab, and a group or icon shows which classes its layout already leaves out and offers to add one." },
                { title = "Edit many at once",
                    desc = "A layout's Load Conditions tab lists everything inside it, so you can copy, turn on or clear their rules together, and it flags anything that can never load." },
                { title = "Trinket Group",
                    desc = "Its slots and bag trinkets are now icons you style like any other, Swapping shows what each slot wears and what goes on next, and a trinket can go on while you are mounted, swimming or resting." },
                { title = "Segmented stack bars",
                    desc = "An aura stack bar can show one segment per stack with a gap between them, and Arc UI's segmented bars import that way." },
                { title = "Glow at a stack count",
                    desc = "A bar's glow can light from a stack count you pick." },
                { title = "The whole raid",
                    desc = "An aura icon's units can now include your whole raid, such as your Prayer of Mending on everyone." },
            } },
            { header = "Improvements", items = {
                { title = "Switched-off items",
                    desc = "Anything set to never load is marked Off in the sidebar and its editor, with a button to turn it back on." },
                { title = "Arc UI import",
                    desc = "Profiles you were not using come in as their own switched-off layout instead of mixed into your character's." },
                { title = "Trinket Group layout",
                    desc = "Stack the slots down, move or drag the bag row, add a trinket by its item ID, and hide passive trinkets in the slots, the bags or both." },
                { title = "Text size",
                    desc = "A new Scale text with icon size switch under Text lets an icon's texts keep the exact size you set." },
                { title = "Longer time-left glows",
                    desc = "Glow and show times now go up to an hour, so a 30-minute food buff can warn at 10 minutes." },
                { title = "Button order",
                    desc = "Import, Add and other buttons that make something now sit at the right, with Remove, Delete and Undo on the left." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Bar texture",
                    desc = "The Bar texture option is back under Appearance > Fill on every bar." },
                { title = "Anchor lists",
                    desc = "A bar anchored through a list skips a bar hidden by its load conditions, so switching forms leaves no gap." },
                { title = "Autocast glow",
                    desc = "Autocast on aura icons stays on the icon's edge, like on weapon enchant icons." },
                { title = "Editing aura icons",
                    desc = "Changing an aura icon's unit or type over and over no longer builds up extra frames." },
            } },
        },
    },
    {
        version = "3.4.1",
        intro = "Triggers on any spell or aura, a rebuilt Tracking tab for cooldown icons, a new Modules page, and a cleaner Load Conditions tab.",
        sections = {
            { header = "New Features", items = {
                { title = "Spell and aura triggers",
                    desc = "An item's Effects tab can now glow, grey out, tint, fade or play a sound when another spell is ready or on cooldown, or when any aura is up or missing, and bars get them too." },
                { title = "While",
                    desc = "A While trigger changes an item's look while a condition holds, such as in combat or mounted; your Fade when rules moved into it and look the same." },
                { title = "Custom Code",
                    desc = "Load Conditions can run your own Lua to decide when an item shows, and imported code arrives switched off." },
                { title = "Aura parts",
                    desc = "An aura on a cooldown icon shows its time, stacks, swipe and glow as separate effects, so it can show just the buff's stacks over the cooldown." },
                { title = "Modules page",
                    desc = "The sidebar switches between your layouts and your modules, and every module sits on one page split into Enabled and Disabled." },
                { title = "Pin a module",
                    desc = "A pinned module stays one click away in the sidebar and in the game's addon menu." },
            } },
            { header = "Improvements", items = {
                { title = "Tracking tab",
                    desc = "A cooldown icon's spells and its aura are now two short lists, each with one field to add by name or ID." },
                { title = "An aura's own unit",
                    desc = "Each aura on a cooldown icon can have its own type, unit and caster, so one icon can show your buff or a debuff on your target." },
                { title = "Charges and stacks apart",
                    desc = "Adding an aura to a charge spell gives the charge count its own spot, clear of the aura's stacks." },
                { title = "Load Conditions tab",
                    desc = "It now reads as one sentence on top and lists only the rules in use; add more from its menus." },
                { title = "Module icons",
                    desc = "Every module wears its own icon, and modules that also come as their own addon wear that addon's logo." },
                { title = "Modules as their own addon",
                    desc = "When Arc Pings, Arc LFG Filter or Forever Item Finder runs as its own addon, its module says so and opens that addon's options." },
                { title = "Green add buttons",
                    desc = "Add, New and Create buttons are green across the options window, and the Add window's Create sits at the bottom right." },
                { title = "Gear Value",
                    desc = "Weapon speed now has its own weight, so a main-hand weapon's speed counts toward its value." },
            } },
        },
    },
    {
        version = "3.4.0",
        intro = "An Aura Bar Group that packs your aura bars, layouts in the order you choose, and bar fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Aura Bar Group",
                    desc = "Add > Group > Aura Bar Group lines up your aura bars and closes the gaps as auras come and go." },
            } },
            { header = "Improvements", items = {
                { title = "Layout order",
                    desc = "Drag a layout up or down the sidebar to put it where you want, and it stays there on every character." },
                { title = "Weapon enchant glow",
                    desc = "A weapon enchant icon's glow can wait until little time is left on the enchant." },
                { title = "Item Finds",
                    desc = "Behind-the-scenes improvements and Forever's latest item data." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Glows trigger",
                    desc = "A bar's Glows trigger now has Remove trigger, which takes all its glows off in one go." },
                { title = "Bar Effects tab",
                    desc = "The titles in a trigger's card no longer sit on top of its options, and the card stretches across the tab when it holds a glow." },
                { title = "Bar Groups",
                    desc = "Dragging a bar onto a Bar Group in the sidebar now puts it in, and dragging it onto its layout takes it out." },
                { title = "Bar borders",
                    desc = "A patterned border style on a bar now shows round the bar instead of covering its fill." },
                { title = "Autocast glow",
                    desc = "An autocast glow on a Missing look no longer shows dark squares round its sparkles." },
            } },
        },
    },
    {
        version = "3.3.9",
        intro = "A Trinket Group, trigger copying, charge counts that change color, and bars you can drag into Bar Groups.",
        sections = {
            { header = "New Features", items = {
                { title = "Trinket Group",
                    desc = "A new group shows your two trinket slots and the bag trinkets you pick: click one to wear it, or let it swap in on its own when the worn one is on cooldown." },
                { title = "Copy a trigger",
                    desc = "Copy to... on a trigger gives its effects to the icons you tick, and Undo puts them back." },
                { title = "Color by charges",
                    desc = "A charge spell's count can now change color with the charges you have." },
            } },
            { header = "Improvements", items = {
                { title = "Drag bars into Bar Groups",
                    desc = "With the options open, drag a bar onto a Bar Group to put it in, within it to move it, or away to free it." },
                { title = "Aura length",
                    desc = "Seconds thresholds now ask for the aura's full length and fill it in from the spell's tooltip." },
                { title = "Item Finds",
                    desc = "Behind-the-scenes improvements and Forever's latest item data." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Aura timers",
                    desc = "An aura icon's time left now uses the same font as a spell icon's." },
                { title = "Item Finds chat",
                    desc = "The item sharing channel's lines no longer show in chat windows." },
            } },
        },
    },
    {
        version = "3.3.8",
        intro = "Combined triggers, glows and sounds for every trigger, and proc glows that keep up with a spell that turns into another.",
        sections = {
            { header = "New Features", items = {
                { title = "Combined triggers",
                    desc = "A spell's trigger on Effects can wait for several things at once, such as Ice Barrier ready and its shield down." },
                { title = "Saber sounds",
                    desc = "Three new sounds: Saber Ignite, Swing and Clash." },
            } },
            { header = "Improvements", items = {
                { title = "Effects for every trigger",
                    desc = "Triggers such as Out of stock or Can't use it can now glow and play a sound, and Aura missing can change the border and art." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Proc glows",
                    desc = "A spell that turns into another with its proc, such as Heart Strike into Vampiric Strike, now glows right away." },
                { title = "Sounds and textures",
                    desc = "Sounds, textures, texts and wheels are no longer called bars in the panel and in import messages." },
            } },
        },
    },
    {
        version = "3.3.7",
        intro = "Bar Groups that close their gaps, level and zone load rules, a move mode that shows every item, and the latest Item Finds.",
        sections = {
            { header = "New Features", items = {
                { title = "Bar Groups",
                    desc = "Add > Group > Bar Group puts your bars in a line that closes the gaps as they come and go: cooldown, timer, totem and swing bars, in combat too. Grow down, up, left or right, lying or standing bars, with the same Dynamic options as icon groups." },
                { title = "Level and Zone load rules",
                    desc = "Load Conditions can now limit an item to a range of levels, and to zones you list or away from them. Add current zone picks where you stand." },
            } },
            { header = "Improvements", items = {
                { title = "Move layouts",
                    desc = "Right-clicking the minimap button now shows every icon and bar in its spot inside a box that wraps the whole layout, even ones that are hidden right now." },
                { title = "Item Finds",
                    desc = "Behind-the-scenes improvements and Forever's latest item data." },
            } },
        },
    },
    {
        version = "3.3.6",
        intro = "Count text for reagents and items, time left colors on stack bars, a new look for the bar Effects tab, and a gear list for your next upgrades.",
        sections = {
            { header = "New Features", items = {
                { title = "Count text",
                    desc = "A spell icon can show a count: your ammo, how many casts its reagents allow, such as Rebirth's seeds, or any item by its ID. Text > Stacks > Count text." },
                { title = "Time left on stack bars",
                    desc = "An aura stack bar can also color by time left: a time step it is under wins over the stack colors, so low stacks or a running-out buff both show." },
                { title = "Gear list",
                    desc = "With Gear Value on, /arcauras gear lists every piece outside raids that beats your gear on a scale, by where it comes from: dungeons boss by boss, quests, crafted and vendors. My List shows each slot with the best piece you can get and where. Inside a dungeon an optional tracker shows what you still want there, boss by boss, and reminds you to roll Need when it drops." },
            } },
            { header = "Improvements", items = {
                { title = "Bar Effects tab",
                    desc = "Works like the icon Effects tab: each trigger in the list shows a small picture of how it paints the bar, its effects sit on tabs with + Add effect, and on an aura stack bar arrows pick whether Time left or Stacks wins." },
                { title = "Red remove buttons",
                    desc = "Remove trigger and the other remove buttons on both Effects tabs are red, so they stand apart." },
                { title = "Gain in percent",
                    desc = "Find upgrades and item tooltips can show a gain as a percent of the piece you wear; no simulator needed. Turn it on for tooltips under Gear value in tooltips." },
                { title = "Fonts",
                    desc = "Fonts from media addons and the options window's own font load more reliably on the first login after starting the game." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Bar editor",
                    desc = "A thin blue strip no longer stays on other tabs after picking a trigger on Effects." },
                { title = "Gear Value import",
                    desc = "Weights strings from simulators keep every stat they weigh: spell hit, crit, haste, school damage and penetration were left out, and anything still unread is named." },
                { title = "Find upgrades",
                    desc = "Lists every upgrade on the auction house: gear read early in a big search, or valued on a scale ticked afterwards, was left out. A single slot also searches in a second or two." },
                { title = "Minimap button",
                    desc = "Minimap addons now list, place and fade the Arc Auras button like the others, and it stays on a square minimap after a reload." },
                { title = "Minimap button drag",
                    desc = "The minimap button drags again without an error." },
            } },
        },
    },
    {
        version = "3.3.5",
        intro = "More triggers for the aura on a cooldown icon, its cooldown text over the aura, swipe and border effects, gear goals and upgrades from the auction house.",
        sections = {
            { header = "New Features", items = {
                { title = "Aura missing on cooldown icons",
                    desc = "A spell, item or trinket icon with an aura on it can fade, tint, glow or play a sound while that aura is missing, so a spell can glow while your target lacks your debuff." },
                { title = "Aura sounds on cooldown icons",
                    desc = "The aura on a cooldown icon can play a sound when it appears, gains a stack or drops." },
                { title = "Swipe and Border effects",
                    desc = "Effects > + Add effect can change an aura's swipe and its border color while the aura is up, on aura icons and cooldown icons." },
                { title = "Four glows",
                    desc = "The aura on a cooldown icon has four glows, as an aura icon does." },
                { title = "Cooldown text over the aura",
                    desc = "A cooldown icon with an aura on it can show its cooldown's number at a spot of its own, over the aura too, so the aura's time and the cooldown show at once." },
                { title = "Charges at their own spot",
                    desc = "A charge spell with an aura on it can show its charges apart from the aura's stack count." },
                { title = "Gear goals",
                    desc = "Each Gear Value scale can carry goals (regen, hit, crit and more): set what your gear should give, see how close your worn gear is, and the stat stops counting once you reach it. Goals travel with the scale's export, and tooltips can show them." },
                { title = "Effects and set bonuses",
                    desc = "A Gear Value scale can count an item's special effect or a set bonus: add the item or the set, then type its value or let it be read." },
                { title = "Find upgrades",
                    desc = "With Gear Value on, the auction house gets a Find Upgrades tab: pick your scales and slots, and it lists only the gear that beats what you wear, best first, by points, DPS or DPS %." },
            } },
            { header = "Improvements", items = {
                { title = "Gear Value page",
                    desc = "Pick at the top which scales your tooltips show; below it, a scale editor with Weights, Goals and Extras tabs beside the preview." },
                { title = "Gear Value import",
                    desc = "Paste one or more weights strings at once; a scale with the same name is updated in place, goals included." },
            } },
        },
    },
    {
        version = "3.3.4",
        intro = "Pick which aura an icon shows when several are up, a trigger for each aura, and smooth mana bars.",
        sections = {
            { header = "New Features", items = {
                { title = "When several are up",
                    desc = "An icon that lists several auras can pick which one shows while more than one is up: the first one up, the newest, by time left, or in list order, where the first aura listed always wins." },
                { title = "A trigger for each aura",
                    desc = "In list order, Effects > + Add a trigger also offers a trigger for each listed aura, each with its own glow." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Mana bars",
                    desc = "Mana regeneration fills the bar and its text smoothly instead of in steps." },
            } },
        },
    },
    {
        version = "3.3.3",
        intro = "A count of your totems out, aura tooltips, rounding per group and more ring thicknesses.",
        sections = {
            { header = "New Features", items = {
                { title = "Totems out",
                    desc = "A totem icon or totem bar set to Which one: Any shows how many of its totems are out, such as 2 hawks. Icons can change their look at a count, and bars can color by it under Effects > Stacks." },
            } },
            { header = "Improvements", items = {
                { title = "Aura tooltips",
                    desc = "Aura icons and Aura Groups show the aura's own tooltip on hover, Close gaps included. It follows your Show tooltip setting." },
                { title = "Show tooltip",
                    desc = "Now on an icon's Tracking tab and a group's Appearance > Icons, so one group or icon can show tooltips, hide them, or show them only while the options window is open." },
                { title = "Round timer numbers per group",
                    desc = "A group can round its icons' timers up or down (Appearance > Icons > Timers). An icon can still pick its own." },
                { title = "Ring thickness",
                    desc = "Rings come in seven thicknesses, from Extra thin to Thick." },
                { title = "Only on-use trinkets",
                    desc = "A passive trinket now dims while the options window is open, so you can see the option take effect." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Defaults page",
                    desc = "Change them too now also changes icons and bars that hold their own value for that row, such as a keybind size." },
                { title = "Texture timers",
                    desc = "A texture's countdown follows a new rounding right away." },
                { title = "Fonts",
                    desc = "A font from another addon now shows on every icon and bar, even when it loads late." },
                { title = "Missing glows",
                    desc = "A glow shown while the aura is missing now has its own Strata and Level, so it can sit above other frames." },
                { title = "Aura over a spell",
                    desc = "A spell icon that shows an aura no longer blinks out for a moment when it comes off cooldown or the aura procs." },
            } },
        },
    },
    {
        version = "3.3.2",
        intro = "Gear Value and Action Bar Restore modules, simpler totem tracking, a fix for the While freeze on bars, and the latest Item Finds.",
        sections = {
            { header = "New Features", items = {
                { title = "Gear Value",
                    desc = "A new module: gear tooltips show what an item is worth to stat weights you set, against what you wear. Copy a default, set your own weights or paste a weights string from a simulator, and pick which scales show for each talent group. Turn it on in Modules > Gear Value." },
                { title = "Action Bar Restore",
                    desc = "A new module that saves each spec's action bars, and named profiles of your bars, which bars are on and your Edit Mode layout that any character can load. Mounts, pets and flyouts come back too. When the game loads saved buttons empty after a login or spec swap, it offers to put them back." },
            } },
            { header = "Improvements", items = {
                { title = "Follow the newest",
                    desc = "Totem icons, totem bars and aura icons that show their totem can move to the newest one when you cast again, as the Cooldown Manager does. It replaces Cooldown Manager sync, and icons set to it follow the newest." },
                { title = "Totem options on aura icons",
                    desc = "An aura icon set to show its totem first now has Which one, Counted by, Several from one cast and Wait for its slot." },
                { title = "Skip these items",
                    desc = "A trinket icon can skip trinkets by item ID: while one of them is worn in its slot, the icon hides." },
                { title = "Bar Effects tab",
                    desc = "A tidier While page and trigger list, and the state table on power bars sits in its own box." },
                { title = "Item Finds: compare and prices",
                    desc = "Compare an item with your gear (Shift over it, or the Compare button on its page), and auction add-ons now add their prices to the finder's item tooltips." },
                { title = "Item Finds: item data",
                    desc = "Updated with Forever's latest data: 17 hidden items now have names, 117 more old items show what Forever changed, including Upper Blackrock Spire, Scholomance, Stratholme and Dire Maul gear, and drop places for about 1,900 more items." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Totem tracking",
                    desc = "A summon keeps its timer when you cast another spell, so another icon can no longer take it." },
                { title = "Summon Hawk",
                    desc = "Hawk icons and bars now light in combat without setting a wait." },
                { title = "Effects: While",
                    desc = "Opening While on a bar, or ticking one of its conditions, no longer freezes the game." },
                { title = "Effects: While",
                    desc = "Remove trigger now removes a bar's While rules." },
            } },
            { header = "Removed", items = {
                { title = "Show from the cast",
                    desc = "Totem icons and bars now light when their totem lands." },
            } },
        },
    },
    {
        version = "3.3.1",
        intro = "Search finds more of the panel, Show while equipped on the Tracking tab, and the latest Item Finds data.",
        sections = {
            { header = "Improvements", items = {
                { title = "Search",
                    desc = "Finds options by the choices they show, such as While equipped, and names the effect they sit on." },
                { title = "Show while equipped",
                    desc = "Trinket and item icons now also have Show (While equipped, While in stock) on their Tracking tab." },
                { title = "Item Finds: item data",
                    desc = "Updated with Forever's latest data: 70 hidden items now have names, 300 more old items show what Forever changed, 27 newly found items including mounts, companions and cosmetic sets, and new drop places found by players. 67 mounts now show that Forever made them Bind on Pickup, and 66 quest rewards name the quest that gives them." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Bar fonts",
                    desc = "A bar text's font no longer falls back to the game's font on the first character you log in after starting the game." },
                { title = "Totem bars",
                    desc = "The countdown now shows in combat, such as on Summon Hawk bars." },
            } },
        },
    },
    {
        version = "3.3.0",
        intro = "A new Add New window, and bars get the Effects tab.",
        sections = {
            { header = "New Features", items = {
                { title = "Add New window",
                    desc = "Every kind is now a button with a picture, sorted into Icons, Bars, Groups, Text and Textures, Wheels and Sounds. Your class's ready-made icons and bars sit on a line at the top, and Spell and Aura show them as you fill in the form: type Arcane Blast and it offers its ready-made. Pick another class's with Ready-mades for in the title bar." },
                { title = "Classic view",
                    desc = "Prefer the old window? Classic view in its title bar brings back the tabs and dropdowns, and it stays that way until you pick New view." },
                { title = "Effects tab on bars",
                    desc = "Every bar now has the Effects tab icons have, in place of Conditions. Colors by stacks, time left, health, points and distance, glows, fades and hides are triggers in one list, each with its own steps. Your saved colors carry over." },
                { title = "Colors by stacks on Custom Bars",
                    desc = "A Custom Bar in stack mode can now change color at a stack count, such as the Arcane Blast bar at 3 stacks." },
                { title = "Fill color while",
                    desc = "A While trigger can now change a bar's fill color while its condition holds, on every bar except aura bars." },
            } },
            { header = "Improvements", items = {
                { title = "Blizzard's Bar",
                    desc = "Its settings are now under Appearance > Size & Frame." },
                { title = "Remove trigger",
                    desc = "Removing a trigger that holds rows of colors asks first." },
            } },
            { header = "Bug Fixes", items = {
                { title = "LFG Filter tab",
                    desc = "The filter's tab on the Looking For Group window now shows the whole eye, and a lit tab gets its ring like the tabs above it." },
            } },
        },
    },
    {
        version = "3.2.9",
        intro = "Show the icon at a stack count, Quest Lookup tells you when a quest is done, and fixes for Effects and totem timers.",
        sections = {
            { header = "Improvements", items = {
                { title = "Show the icon",
                    desc = "On a spell icon whose aura shows only its glows, a Stacks at a count trigger can now show the icon at that count. Find it in the trigger's Look." },
                { title = "Quest Lookup",
                    desc = "A quest you have finished now says Ready to turn in." },
            } },
            { header = "Bug Fixes", items = {
                { title = "+ Add effect",
                    desc = "Stacks and Charges at a count triggers can add a Look after a Glow, and + Add effect always adds to the trigger on screen." },
                { title = "Totem timers",
                    desc = "A spell that summons nothing no longer takes the timer of a totem or summon cast right after it." },
            } },
        },
    },
    {
        version = "3.2.8",
        intro = "Aura groups for your party and raid that you can click to dispel, three new modules, and the latest Item Finds data.",
        sections = {
            { header = "New Features", items = {
                { title = "Party and raid auras",
                    desc = "An All auras on a unit group can now watch Any party member, Party 1 to 4 or Any raid member, with the same debuff type filters you use on yourself." },
                { title = "Click the icons",
                    desc = "On those groups, the new Members tab lets a click target that player or cast your dispel on them. Pick what Left click and Right click do." },
                { title = "On each party frame",
                    desc = "The Members tab can also place each player's auras on their own party or raid frame, on the side you choose." },
                { title = "LFG Filter",
                    desc = "Filter the Looking For Group list by role, class and level, find groups with a spot for you, and whisper the players you invite. On by default: the button is beside Refresh in the Looking For Group window, and the settings are on Modules > LFG Filter." },
                { title = "Auto Combat Log",
                    desc = "Logs combat in the dungeons and raids you pick, and asks first if you want it to. Turn it on in Modules > Auto Combat Log." },
                { title = "Quest Lookup",
                    desc = "Hold a key on your target to see which of your quests want it. Turn it on in Modules > Quest Lookup." },
            } },
            { header = "Improvements", items = {
                { title = "Delete buttons",
                    desc = "Delete buttons in the panel are now red." },
                { title = "Arcane Blast template",
                    desc = "The Arcane Blast Custom Bar now runs 18 seconds from your first cast, and there is an Icon version in the Add window too." },
                { title = "Imbue damage on tooltips",
                    desc = "Frostbrand Weapon now shows its damage, and the numbers count Stormstrike if you know it." },
                { title = "Item Finds: minimap nodes",
                    desc = "In the full finder, the minimap pin of a marked vein, herb or chest hides its icon when you are close, so you can see whether the node is up. Change the distance or turn it off under Settings, Favorites on the Map, Nodes." },
                { title = "Item Finds: item data",
                    desc = "Updated with Forever's latest data: 23 more new items, 66 hidden items now have names, over 200 old items show what Forever changed (Scholomance, Stratholme, Dire Maul and Blackrock Depths gear among them), and new drop places found by players." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Expressway font",
                    desc = "Bar texts and the panel now show Expressway when another addon has already loaded it, instead of falling back to the default font." },
            } },
        },
    },
    {
        version = "3.2.7",
        intro = "Tighter countdown text, charge spells that grey out on time, and a fix for the trinket Empty slot effect.",
        sections = {
            { header = "Improvements", items = {
                { title = "Space before units",
                    desc = "Countdowns now read 3m instead of 3 m, like the game's own cooldown numbers. Settings > Timers > Space before units sets how many spaces go between the number and its unit, for every icon, bar and text, and each icon can pick its own under Text > Duration." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Last charge",
                    desc = "A spell with charges now greys out as soon as its last charge is spent, instead of a second or two later (Lava Burst, Healing Stream Totem and others)." },
                { title = "Skip short locks",
                    desc = "Now off by default, since it only suits spells with a short lock after each cast. Shimmer players can turn it on in the icon's Tracking tab." },
                { title = "Empty slot effect",
                    desc = "Show on a trinket's Empty slot effect now works the right way round: pick Always or While equipped. An item's Out of stock effect gets the same choices as its Tracking tab." },
            } },
        },
    },
    {
        version = "3.2.6",
        intro = "Stack counts on cooldown icons, an order for effects, and fresh Item Finds data for the latest Forever build.",
        sections = {
            { header = "New Features", items = {
                { title = "Stacks on cooldown icons",
                    desc = "A spell, item or trinket icon that also tracks an aura can now show, hide, dim or glow at a stack count of that aura: Icon > Effects > + Add > Stacks at a count." },
                { title = "Several stack counts",
                    desc = "An icon can hold up to three Stacks at a count effects, each with its own range and look, for example a glow at 5 stacks and a dim below 3." },
                { title = "Effects order",
                    desc = "On spell, item and trinket icons the Effects list now has arrows: the higher effect wins while both hold, for opacity and grey out." },
                { title = "Only its glows",
                    desc = "A spell icon tracking an aura can keep its own look and cooldown while the aura is up and show only the aura's glows: Tracking > On this icon > While the aura is up, show." },
            } },
            { header = "Improvements", items = {
                { title = "Stacks effect",
                    desc = "When Stacks at a count cannot work on an icon, it now shows in red in + Add with the reason, instead of being missing." },
                { title = "Item Finds: item data",
                    desc = "Updated with Forever's latest hotfixes: over 150 old items show what Forever changed (Zul'Farrak, Sunken Temple, Maraudon and Blackrock Depths gear), 95 hidden items now have names, and new drop places found by players." },
            } },
        },
    },
    {
        version = "3.2.5",
        intro = "Trinket icons show an empty trinket slot instead of a question mark, and can dim while nothing is equipped.",
        sections = {
            { header = "Improvements", items = {
                { title = "Empty trinket slot",
                    desc = "A trinket icon with no trinket equipped now shows the empty trinket slot instead of a question mark." },
                { title = "Empty slot effect",
                    desc = "A trinket icon can change its opacity, grey out or take a tint while nothing is equipped: Icon > Effects > + Add > Empty slot." },
            } },
        },
    },
    {
        version = "3.2.4",
        intro = "Empty totem slots get proper art, totem buffs follow every rank, and smoother aura swipes.",
        sections = {
            { header = "New Features", items = {
                { title = "Empty totem slot art",
                    desc = "An empty totem slot icon now shows a totem icon instead of a question mark. Icon > Look > Art > Empty slot art also offers the totem bar's element squares, the Call spells' icons, or any icon of your own." },
            } },
            { header = "Improvements", items = {
                { title = "Totem buffs by rank",
                    desc = "An aura icon on any rank of a totem's buff, or on the totem itself, now tracks every rank of that buff, so you no longer add each rank by hand." },
                { title = "Totem Durations group",
                    desc = "Empty slots now stay on screen with their empty slot art." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Aura swipe",
                    desc = "The swipe on aura icons now has a smooth edge, like spell cooldowns." },
                { title = "Expressway font",
                    desc = "Bar texts and the panel now show Expressway when it is picked, instead of falling back to the default font." },
            } },
        },
    },
    {
        version = "3.2.3",
        intro = "A Totem Durations group for Shamans, and fresh Item Finds data for the latest Forever build.",
        sections = {
            { header = "New Features", items = {
                { title = "Totem Durations group",
                    desc = "A new Shaman group template under Add > Group: one icon per element shows any totem you drop with its time left, and greys out with a glow while you are out of range of its buff." },
            } },
            { header = "Improvements", items = {
                { title = "Item Finds: item data",
                    desc = "78 hidden items now have names, 25 old items show what the latest Forever update changed, and new drop places found by players." },
            } },
        },
    },
    {
        version = "3.2.2",
        intro = "Item Finds records quest rewards on its own, shows what changed on item tooltips, and pins dungeon finds on the map.",
        sections = {
            { header = "New Features", items = {
                { title = "Item Finds: quest rewards",
                    desc = "Rewards in your quest log are recorded without hovering them, and quest rewards shared by other players now name their quest." },
                { title = "Item Finds: item changes on tooltips",
                    desc = "With the full finder, hold Alt over an item to see what changed from Classic right on its tooltip; Settings can switch it to Ctrl, Shift, always or off." },
            } },
            { header = "Improvements", items = {
                { title = "Item Finds: dungeon finds",
                    desc = "Items found inside a dungeon now show the dungeon's entrance on the map, including finds shared by other players." },
                { title = "Item Finds: how to get",
                    desc = "With the full finder, items without drop info yet say what the player who found them saw, like the mob that dropped it or the dungeon it came from." },
                { title = "Item Finds: item data",
                    desc = "19 hidden items now have names, 12 old items show what Forever changed, and new drop places found by players." },
            } },
        },
    },
    {
        version = "3.2.1",
        intro = "Your castbar can give each spell its own look, and Item Finds shares with more players.",
        sections = {
            { header = "New Features", items = {
                { title = "Per Spell castbar looks",
                    desc = "Your castbar can give any of your spells its own color, texture and ticks (Castbar > Per Spell)." },
            } },
            { header = "Improvements", items = {
                { title = "Item Finds: sharing",
                    desc = "Finds are shared with more players on your realm." },
                { title = "Item Finds: quest rewards",
                    desc = "Rewards you hover in your quest log are saved as quest rewards." },
                { title = "Item Finds: item data",
                    desc = "The latest hotfixes, and new drop places found by players." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Item Finds: display",
                    desc = "Fixed some display issues." },
                { title = "Item Finds: sharing",
                    desc = "Finds from players who catch you up when you log in are no longer ignored." },
            } },
        },
    },
    {
        version = "3.2.0",
        intro = "Item Finds sharing fixed, dungeon entrances on the map, Call of the Elements totems on the right icons, and out-of-range looks that work on their own.",
        sections = {
            { header = "Improvements", items = {
                { title = "Item Finds: dungeon entrances",
                    desc = "Items found inside a dungeon now show the dungeon's entrance on the map." },
                { title = "Item Finds: item data",
                    desc = "Updated to the current WoW Forever build: one newly found item, eleven items that are now released, test copies and placeholder items gone, and fresher drop places." },
                { title = "Item Finds: who drops it",
                    desc = "Items with no known drop place yet name the creatures that drop them." },
                { title = "Item Finds: seen items",
                    desc = "An item someone has seen but not looted says \"Seen in game, no drop place yet\" instead of \"Not found in game yet\"." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Item Finds: sharing",
                    desc = "Sharing finds with other players works now." },
                { title = "Call of the Elements",
                    desc = "Each totem icon follows its own totem when one cast drops several, in and out of combat, and no longer takes over another totem's timer once its own runs out." },
                { title = "General on /1",
                    desc = "The Item Finds channel no longer takes slot 1, so General is back on /1." },
                { title = "Out of range",
                    desc = "The out-of-range shadow, grey-out, opacity, glow and own looks now show without the out-of-range tint switched on." },
            } },
        },
    },
    {
        version = "3.1.9",
        intro = "Steadier totem tracking.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Totem tracking",
                    desc = "A totem whose cast the game reports a moment late still lands on the right icon." },
            } },
        },
    },
    {
        version = "3.1.8",
        intro = "Pick which summon a totem icon follows.",
        sections = {
            { header = "Improvements", items = {
                { title = "Several from one cast",
                    desc = "When one cast summons more than one, totem tracking can follow the first or the last summoned, or sync with the Cooldown Manager's icon and hide it." },
            } },
        },
    },
    {
        version = "3.1.7",
        intro = "Clearer option names, percent signs, and an Export selection fix.",
        sections = {
            { header = "Improvements", items = {
                { title = "Shorter option names",
                    desc = "Rows inside a text's box no longer repeat its name (Font, not Duration text font)." },
                { title = "Percent boxes",
                    desc = "Sliders that set a percent show the % sign." },
                { title = "Clearer sizes",
                    desc = "An icon's Width and Height say what 0 does: the group's size, or 36 for an icon outside a group." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Export selection",
                    desc = "Opens the Export tab with the string ready, whatever tab you had open." },
                { title = "Defaults page",
                    desc = "The line about icons that keep their own value no longer gets cut off." },
            } },
        },
    },
    {
        version = "3.1.6",
        intro = "Pick what you import from the Cooldown Manager, item tooltips in Item Finds, and fixes for totem icons and glows.",
        sections = {
            { header = "New Features", items = {
                { title = "Pick what you import from the Cooldown Manager",
                    desc = "From Cooldown Manager now opens a window where you tick the spells and buffs you want, and choose Aura or Totem only for each Tracked Buff." },
                { title = "Item Finds: item tooltips",
                    desc = "On WoW Forever, hover an item to see whether it is new or changed, and how to get it. Alt+click an item to open it in the item finder, and see how many items each zone and dungeon holds on the map." },
            } },
            { header = "Improvements", items = {
                { title = "Smooth window dragging",
                    desc = "Text and borders no longer jitter while you drag or resize a window. Thanks Laxx for the assist!" },
            } },
            { header = "Bug Fixes", items = {
                { title = "Totem icons",
                    desc = "Call Dreadstalkers shows the Dreadstalkers again, not the Charhound, and Summon Demonic Tyrant extends it." },
                { title = "Glows",
                    desc = "Unticking a glow no longer locks its options; you can tick it back on." },
            } },
        },
    },
    {
        version = "3.1.5",
        intro = "Item finds with the full Item Finder, stealth and dead-target looks, an active border, and performance and bug fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Item Finds",
                    desc = "On WoW Forever, Arc Auras now shares the new items you find with other players, without your name, and you can see everyone's finds on the finder website. Switch it off on the Modules page." },
                { title = "Full Item Finder",
                    desc = "Pick it on the Item Finds page to get the item finder's own window inside Arc Auras: search every Forever item, see where it drops on your map, star favorites and get pop-ups for new finds." },
                { title = "Own looks: Stealthed and Target is dead",
                    desc = "A look can wait on being stealthed, or on your target being dead (a finisher greyed on a corpse)." },
                { title = "Active border",
                    desc = "The border takes its own color while the aura is up, a skin's border too." },
            } },
            { header = "Improvements", items = {
                { title = "Performance",
                    desc = "Arc Auras does less work in the background." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Bug fixes",
                    desc = "General fixes, including issues around cutscenes." },
            } },
        },
    },
    {
        version = "3.1.4",
        intro = "Ring bars, the aura picker for bars, and an Add window that always fits.",
        sections = {
            { header = "New Features", items = {
                { title = "Ring bars",
                    desc = "Aura and cooldown bars can be a ring that drains around, with its own thickness, start and border." },
                { title = "Aura picker for bars",
                    desc = "Aura bars get the same Cooldown Manager squares as aura icons when you make them." },
            } },
            { header = "Improvements", items = {
                { title = "Aura picker",
                    desc = "Folds after you pick an aura; click its title to open it again." },
                { title = "Aura bars with several IDs",
                    desc = "The Tracking tab shows and edits every ID the bar tracks." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Add window",
                    desc = "The form no longer runs out of the window under a long aura list." },
                { title = "Texture rings",
                    desc = "A texture shown as a ring now goes all the way around." },
                { title = "Big setups",
                    desc = "Keeping layouts for many characters no longer slows the game to a crawl: each character only builds what it can load." },
                { title = "Graphics memory",
                    desc = "Icons, glows and bars that are not on screen no longer hold on to graphics memory." },
            } },
        },
    },
    {
        version = "3.1.3",
        intro = "The Arc Pings module, Custom Icons in one place, and items that show while equipped.",
        sections = {
            { header = "New Features", items = {
                { title = "Arc Pings",
                    desc = "Now a module on the Modules page, off until you switch it on." },
                { title = "Show while equipped",
                    desc = "Item icons for trinkets and other gear can show only while worn." },
                { title = "Flip a draining texture",
                    desc = "A texture shown as a fill can be flipped and still drain." },
            } },
            { header = "Improvements", items = {
                { title = "Custom Icons",
                    desc = "Everything now lives in Tracking: Rules, Timer and active, Icon, and On the icon. The Triggers tab is gone." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Custom Icons",
                    desc = "Effects names the active state after Active while." },
                { title = "Flip on a draining texture",
                    desc = "The Flip rows now show while a texture is set to drain." },
            } },
        },
    },
    {
        version = "3.1.2",
        intro = "A 0 at no stacks, Clear anchors, solid cooldown bars, and trinket icons that keep their picture in raids.",
        sections = {
            { header = "New Features", items = {
                { title = "Show 0 at no stacks",
                    desc = "Aura icons (Text > Stacks > Show count at 0 stacks) and aura bars (turn off Stack hides at zero) can show a 0 in the stack count's place while the aura is missing." },
                { title = "Clear anchors",
                    desc = "Edit on screen has a Clear anchors button: every item in the layout lets go of its anchor and stays where it is. Undo brings them back." },
                { title = "Solid cooldown bars",
                    desc = "A cooldown bar's fill can be solid while on cooldown and empty when ready, with no draining." },
                { title = "Cast bar icon between casts",
                    desc = "A cast bar can fill its icon box with the bar's background between casts, so an always-shown bar reads as one block." },
            } },
            { header = "Improvements", items = {
                { title = "Anchor list",
                    desc = "The anchor list leaves out groups, bars and icons of layouts that don't load on this character." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Trinket and item icons while their buff is up",
                    desc = "They show the buff's picture with its timer, so a question mark no longer appears after a loading screen or in a raid. A custom Active icon still shows instead." },
                { title = "Bar glows while an aura is missing",
                    desc = "A bar's \"While the aura is missing\" glow now shows at the bar's opacity, and still goes away while the aura is up after the bar was hidden and shown again." },
            } },
        },
    },
    {
        version = "3.1.1",
        intro = "A new Effects tab, looks at a stack or charge count, and lighter aura icons.",
        sections = {
            { header = "New Features", items = {
                { title = "Effects tab",
                    desc = "The Conditions tab on icons is now Effects: your triggers in a list down the left, each with a small preview of how the icon looks then, and the picked trigger's effects beside it. + Add a trigger brings in another." },
                { title = "Stacks and charges at a count",
                    desc = "An aura icon can hide, fade, grey, tint or glow at a stack count, and a charge spell at a charge count, for example at 5 or more stacks or at 1 charge or fewer." },
            } },
            { header = "Improvements", items = {
                { title = "Performance",
                    desc = "Aura icons and layout changes use less CPU." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Masque skins on Missing-only icons",
                    desc = "A Masque skin's border now hides with the icon while the aura is up." },
                { title = "Glows on round Masque skins",
                    desc = "A glow now sits around a round skin's border instead of over the icon." },
                { title = "Crafting on the cast bar",
                    desc = "The player cast bar shows crafting casts." },
                { title = "Spoken alerts",
                    desc = "The Channel setting shows only for sound files, since spoken words always play at WoW's text to speech volume." },
                { title = "Cooldown numbers under an aura",
                    desc = "An icon showing its aura (a trinket's on-use buff, for example) no longer shows its own cooldown number next to the aura's timer when that number sits outside the icon." },
            } },
        },
    },
    {
        version = "3.1.0",
        intro = "Steadier aura stack bars, and item pictures that come in after a login.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Aura stack bars in and out of combat",
                    desc = "A stack bar no longer blinks empty for a moment when you enter or leave combat or get stunned." },
                { title = "Ammo and item pictures after login",
                    desc = "Ammo, trinket and item icons show their item's picture after a login or loading screen, without opening the options panel." },
            } },
        },
    },
    {
        version = "3.0.9",
        intro = "Your attacks as triggers, totem and duration timers on the icon, and general performance optimization.",
        sections = {
            { header = "New Features", items = {
                { title = "Your attacks as triggers",
                    desc = "Custom Icons, Custom Bars and the Sound item can now react to your attacks on your target: dodged, parried, blocked, missed, a hit or a crit, listed under Your target." },
            } },
            { header = "Improvements", items = {
                { title = "Auto Shot windup on by default",
                    desc = "Ranged swing bars now show Auto Shot's windup unless you turn it off in the bar's Tracking tab." },
                { title = "Performance",
                    desc = "General performance optimization." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Totem and duration timers on icons",
                    desc = "A spell icon showing its totem or a set duration now runs that time on the icon itself, with no spell cooldown showing through it." },
                { title = "Totem time after combat",
                    desc = "A totem's time stays on its icon when combat ends while the totem is still up." },
                { title = "Trinket pictures",
                    desc = "Trinket icons no longer show a question mark after a loading screen or a hearthstone." },
                { title = "Minimap button",
                    desc = "The minimap button follows the edge of a square minimap." },
                { title = "Aura opacity on spell icons",
                    desc = "A spell icon showing an aura no longer applies its opacity twice." },
            } },
        },
    },
    {
        version = "3.0.8",
        intro = "An Auto Shot windup for ranged swing bars, and bars that anchor to one icon in a group.",
        sections = {
            { header = "New Features", items = {
                { title = "Auto Shot windup",
                    desc = "A ranged swing bar can show Auto Shot's windup: the last half second fills only while you stand still, the bar waits in red while you move, and a melee swing starts it over. Turn it on in the bar's Tracking tab and pick its colors under Appearance > Swing." },
                { title = "Anchor to one icon in a group",
                    desc = "Pick Frame now offers the icon under your cursor as well as its group: Shift-click takes the icon, and the bar stays on that icon wherever it moves." },
            } },
            { header = "Improvements", items = {
                { title = "Pick Frame button",
                    desc = "The little crosshair on each anchor row is now a plain Pick Frame button." },
            } },
        },
    },
    {
        version = "3.0.7",
        intro = "Cooldown icons that turn into their aura, a Gain Preview for resource bars, and Never load.",
        sections = {
            { header = "New Features", items = {
                { title = "Cooldown icons turn into their aura",
                    desc = "A spell, item or trinket icon set to show an aura now becomes that aura while it is up: the aura's picture and timer, with nothing of the cooldown underneath. Charges, keybind and your texts stay on top. Set its opacity while the aura is up to 0 to keep the cooldown and show just a glow." },
                { title = "Gain Preview",
                    desc = "A resource bar can show what a cast will add while you cast it; it learns each spell from your first cast." },
                { title = "Never load",
                    desc = "Load Conditions starts with a Never load switch: keep an icon, bar, group or layout without loading it anywhere, until you untick it." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Buffs on icons that load once learned",
                    desc = "An aura icon set to load once learned now always shows when its buff is up, so set and trinket buffs no longer go missing for a whole fight." },
                { title = "Group lock",
                    desc = "Lock in place on a group now holds only the group itself; you can still rearrange, add and remove its icons by dragging." },
                { title = "Group icon row",
                    desc = "A group with many icons wraps its icon row onto more lines, so the + button never disappears." },
                { title = "Cost Preview",
                    desc = "Pressing another key mid-cast no longer hides the cost." },
            } },
        },
    },
    {
        version = "3.0.6",
        intro = "Two hawks out at once, one icon each, and ready-made Summon Hawk icons.",
        sections = {
            { header = "New Features", items = {
                { title = "Which one",
                    desc = "A totem or guardian icon or bar following a spell can show the First, Second, Third or Fourth when several are out at once, counted by the totem slots in use or by the order they came out." },
                { title = "Show from the cast",
                    desc = "A totem or guardian icon or bar can light the moment you cast, timed from the cast, before it lands." },
            } },
            { header = "Improvements", items = {
                { title = "Summon Hawk templates",
                    desc = "Add > Icon > Totem / Guardian has Summon Hawk First and Second ready-made: click one, then Create." },
                { title = "Translations",
                    desc = "A few tooltips and messages that stayed in English now show in your language." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Guardians that land late",
                    desc = "A guardian that appears a moment after your cast, like Summon Hawk, now lights its icon. Out of combat it needs nothing; in combat, set Wait for its slot on the Tracking tab (1.5 s for the hawk)." },
            } },
        },
    },
    {
        version = "3.0.5",
        intro = "Move texts by hand and pin any text.",
        sections = {
            { header = "New Features", items = {
                { title = "Drag on screen",
                    desc = "Move any icon or bar text by dragging it while the options are open; its X and Y follow. The switch sits right under each text's Y." },
            } },
            { header = "Improvements", items = {
                { title = "Text pins",
                    desc = "The duration text on icons and on cooldown, timer and enchant bars, the ammo text and the five-second countdown can be pinned to a frame, an action button or a Cooldown Manager icon, like the other texts." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Duration text on a charge spell",
                    desc = "The recharge countdown starts the moment you cast instead of after the global cooldown." },
            } },
        },
    },
    {
        version = "3.0.4",
        intro = "Text strata, smoother imports, and fixes from player reports.",
        sections = {
            { header = "New Features", items = {
                { title = "Text strata",
                    desc = "Every text on icons and bars has its own strata setting, so a duration, charge count or custom text can draw over or under other frames." },
                { title = "Home",
                    desc = "Hide a layout from Home with its x; a line under My Layouts brings them back." },
            } },
            { header = "Improvements", items = {
                { title = "Big imports",
                    desc = "Importing a big layout shows a loading screen and no longer freezes the game." },
                { title = "Pasting import strings",
                    desc = "Pasting a big import string no longer freezes the game." },
                { title = "Item icons",
                    desc = "An item you can't use right now, like a Healthstone already used this fight, takes the Can't use it look, as the game's own buttons do." },
                { title = "Shorter tooltips",
                    desc = "Every tooltip in the options says what it does in a line or two." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Potions and Healthstones",
                    desc = "One used in combat shows its cooldown right away instead of looking ready until the fight ends." },
                { title = "Aura icon glow strata",
                    desc = "An aura icon's glow set to its own strata now draws there, in Dynamic groups too, so it can show above icons that cover its own." },
                { title = "Imported names",
                    desc = "Icons named after their spell show in your language, and names your game cannot draw get a readable name instead of boxes." },
            } },
        },
    },
    {
        version = "3.0.3",
        intro = "Arc Auras in your language, all the way through.",
        sections = {
            { header = "Improvements", items = {
                { title = "Translations everywhere",
                    desc = "Popups, tooltips, notices and option descriptions show in your language too (German, Russian, Korean and Chinese), not just the main labels." },
                { title = "AddOns list",
                    desc = "Arc Auras describes itself in your language in the game's AddOns list." },
                { title = "Trinket buffs",
                    desc = "A trinket icon's buff follows the trinket you are wearing, also after a swap, the way the Cooldown Manager shows it." },
            } },
        },
    },
    {
        version = "3.0.2",
        intro = "Totem bars and more languages.",
        sections = {
            { header = "New Features", items = {
                { title = "Totem bars",
                    desc = "A new bar for the time left on one of your totems or guardians, picked by the spell that puts it down or by its slot." },
                { title = "More languages",
                    desc = "German, Russian and Chinese (Simplified and Traditional). Spanish, French, Italian and Portuguese can be translated by players on CurseForge." },
            } },
            { header = "Improvements", items = {
                { title = "Delete buttons",
                    desc = "Every Delete button says what it deletes." },
                { title = "Pixel glows",
                    desc = "Aura icons and bars draw the same pixel glow as cooldown icons with the same settings." },
            } },
        },
    },
    {
        version = "3.0.1",
        intro = "Bar skins and shaped glows.",
        sections = {
            { header = "New Features", items = {
                { title = "Bar skins",
                    desc = "Save a bar's look as a skin and use it on any bar, switching by class or talent." },
                { title = "Glows on shaped icons",
                    desc = "Glows take the shape of circle, diamond and hexagon icons." },
            } },
            { header = "Improvements", items = {
                { title = "Sliders",
                    desc = "Smoother dragging, with - and + steppers." },
                { title = "Faster options panel",
                    desc = "No more stutter on clicks." },
                { title = "Glow speed",
                    desc = "Ants and Proc glows have a Speed setting too." },
                { title = "Tidier sidebar",
                    desc = "Each layout lists + Add New first, then its groups, with bars and free icons in folds of their own." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Icons stay in place",
                    desc = "Icons in a group no longer move on their own after a login or spec change." },
                { title = "Button glow speed",
                    desc = "Button glows on masked icons run at the right speed." },
                { title = "Stack bar colors",
                    desc = "No more flash on the first stack or a new color after a reload." },
            } },
        },
    },
    {
        version = "3.0.0",
        intro = "Texts you can pin to your own icons, Masque on by default, and Dynamic aura group fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Pin a text to your own icons",
                    desc = "A text can sit on any Arc Auras icon or bar, aura icons included. Pick it on screen." },
            } },
            { header = "Improvements", items = {
                { title = "Masque",
                    desc = "Every group shows up in Masque, also ones in the Cooldown Manager look, and Masque Skins is on when Masque is installed." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Buffs copied as debuffs",
                    desc = "Copying your Cooldown Manager no longer turns some buffs into debuff icons." },
                { title = "Debuffs in Dynamic aura groups",
                    desc = "A debuff copied from the Cooldown Manager now shows in a Dynamic aura group." },
                { title = "Dynamic aura groups after logging in",
                    desc = "Icons that load for a spec or talent no longer stay empty when you log in inside a dungeon or in combat." },
            } },
        },
    },
    {
        version = "2.9.0.a",
        intro = "Own looks for any state, and a fade setting for button glows.",
        sections = {
            { header = "New Features", items = {
                { title = "Own looks",
                    desc = "Give any state its own look while something is true, like Missing with no target or Ready in combat (Conditions > By State)." },
                { title = "Button glow fade out",
                    desc = "Set how long a button glow fades when it stops. By default it stops at once." },
            } },
            { header = "Improvements", items = {
                { title = "Adding an own look",
                    desc = "A green + right after a state's name adds one, instead of an extra row under every state." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Button glow on hidden icons",
                    desc = "A hidden icon no longer leaves its button glow fading behind." },
            } },
        },
    },
    {
        version = "2.8.0",
        intro = "Arc Auras in Korean, Custom Icons that show an aura and a cooldown, and No charges.",
        sections = {
            { header = "New Features", items = {
                { title = "Korean",
                    desc = "Arc Auras now shows in Korean on a Korean client. It is a first translation that Korean players can improve, and Settings has Use English for anyone who prefers English." },
                { title = "Custom Icons show an aura and a cooldown",
                    desc = "A Custom Icon can show a debuff's duration and a spell's cooldown, with By State looks for Aura up, Timer running, On cooldown and Ready, each with its own glow and sound." },
                { title = "Trap templates",
                    desc = "A trap icon, a trap slot, and a Hunter Traps group that shows only the traps you have out." },
            } },
            { header = "Improvements", items = {
                { title = "No charges",
                    desc = "A charge spell's last state is now called No charges (it was Depleted)." },
                { title = "Other languages",
                    desc = "Spell, item, class and power names show in your game's language, the options search finds accented and Cyrillic letters, and buttons fit longer words." },
                { title = "Option labels",
                    desc = "A long label now wraps instead of being cut off." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Bar fonts on Korean and Chinese clients",
                    desc = "Fonts without Korean or Chinese letters are no longer offered there, and a saved one shows in the game's font." },
                { title = "Spell list on non-English clients",
                    desc = "Passive spells no longer slip into the spell picker." },
            } },
        },
    },
    {
        version = "2.7.0",
        intro = "Edit your layouts right on your screen, make a whole layout bigger with one slider, and a new texture picker.",
        sections = {
            { header = "New Features", items = {
                { title = "Edit on screen",
                    desc = "Drag, size and anchor every element of a layout right on your screen, with snap guides, several picked at once, and Undo and Redo (a layout's Overview, or the button on the window's title bar)." },
                { title = "Layout scale",
                    desc = "One slider makes everything in a layout bigger or smaller, the gaps between them included." },
                { title = "Layout Overview",
                    desc = "A layout opens on Overview: its size, where it sits, and a map of everything in it. Icon, group and bar looks share one Looks tab." },
                { title = "Pin a layout",
                    desc = "Keep a layout at the middle, an edge or a corner of your screen when your resolution or UI scale changes." },
                { title = "Center a layout",
                    desc = "Center puts the middle of what you see on the middle of your screen, or drop the cross on screen to pick your own center." },
                { title = "Layout strata",
                    desc = "Put a whole layout on one frame strata, or move each element up or down from its own." },
                { title = "Bar texture picker",
                    desc = "A texture window with a live preview, favorites, your recent picks, and textures sorted by the addon that adds them." },
                { title = "Aura picker",
                    desc = "Adding an aura icon lists your Cooldown Manager's buffs and debuffs to pick from, plus a Bloodlust / Heroism icon." },
                { title = "Aura icons on several units",
                    desc = "On unit has a new Several units choice: tick each unit to watch, and the first one that has the aura shows on top." },
                { title = "States for one power",
                    desc = "On a bar that follows your form, a By State row can be for Energy, Mana or any one power." },
                { title = "Keep the swipe bright",
                    desc = "Dim an icon on cooldown and keep its swipe clear (Conditions > By State)." },
                { title = "End a set duration by casting again",
                    desc = "On this icon > A set duration > When cast again has a new choice, End it: a cast while the timer runs ends it, so the cast works as a toggle." },
            } },
            { header = "Improvements", items = {
                { title = "Resource bar color",
                    desc = "Color by Power color or Fill color, and the texture swatch shows the power's color." },
                { title = "Position",
                    desc = "X and Y can count from the middle of your screen." },
                { title = "Sidebar",
                    desc = "Edit stays on every layout row; +, the eye and the lock show when you hover the row (Settings keeps them shown)." },
                { title = "Group frames while editing",
                    desc = "Show the border and background, the border only, or nothing (Settings)." },
                { title = "Anchors",
                    desc = "Offsets now reach 2000, so you can anchor far away without anything moving." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Dispel-type borders",
                    desc = "A hidden aura icon no longer leaves its dispel-type border on screen." },
                { title = "Resource bar color",
                    desc = "A Fill color now shows on resource bars when you pick it." },
            } },
        },
    },
    {
        version = "2.6.0",
        intro = "Copy your Cooldown Manager into a layout, icon shapes and Masque skins, frames that move with a group, and an options window that opens without a freeze.",
        sections = {
            { header = "New Features", items = {
                { title = "From Cooldown Manager",
                    desc = "New Layout copies the game's Cooldown Manager into a layout: its bars, spells, auras, totems and items, in its own look or ours." },
                { title = "Cooldown Manager look",
                    desc = "Any icon or group can wear the Cooldown Manager's icon look." },
                { title = "Icon shapes",
                    desc = "Wide, Tall, Column and Cropped sizes with the picture cropped to fit, and icons cut to a rounded square, circle, diamond or hexagon." },
                { title = "Masque skins",
                    desc = "Skin your icons with any Masque skin (Modules > Masque Skins)." },
                { title = "Frames that move with a group",
                    desc = "Pin up to four game frames, like your player frame, beside a group and they move with it (Position > Anchor)." },
                { title = "Anchor list",
                    desc = "An icon or group can list up to four frames to anchor to and sits on the first one shown." },
                { title = "Several spells on one icon",
                    desc = "One cooldown icon for spells like Bloodthirst and Mortal Strike: it shows the one you cast or know." },
                { title = "Custom Bars show stacks",
                    desc = "As pips, icons or a segmented bar, with an Arcane Blast template for Mages." },
                { title = "Queued abilities",
                    desc = "Heroic Strike and other next-swing abilities get a Queued state with the action bar's checkmark, a short-of-rage tint and their cost on the rage bar." },
                { title = "Items you can't use yet",
                    desc = "An item icon can take its own look while the game says you can't use it (Conditions > By State)." },
                { title = "Spoken alerts",
                    desc = "Icon alerts can say words you type, with or without a sound." },
                { title = "Glow styles",
                    desc = "A pandemic border with the Cooldown Manager's art, and two styles that match the action bar's queued and toggled-on looks." },
                { title = "Shield equipped",
                    desc = "A condition that loads or shows anything only with a shield on." },
                { title = "Fold the options window",
                    desc = "Fold it to its title bar and keep editing with the Edit buttons on screen." },
            } },
            { header = "Improvements", items = {
                { title = "Totems and guardians",
                    desc = "An icon can show its totem or guardian first, then its aura, as the Cooldown Manager does." },
                { title = "Dynamic aura groups",
                    desc = "Totems line up in a row above the group." },
                { title = "When states overlap",
                    desc = "Pick which state a proc lifts and which one keeps texts bright, and show usability colors on a cooling spell (Conditions > By State)." },
                { title = "Glows",
                    desc = "The game's own glow color, a dark line behind pixel glows, Glow size on button and proc glows, and bigger offsets." },
                { title = "Duration and stack texts",
                    desc = "Left and right anchors, Show under, more color bands, bands in percent, and shadow color and offset." },
                { title = "Keybinds",
                    desc = "An upper-case short style, your own replacements, an outline, and keybinds on items, trinkets and totems." },
                { title = "Borders",
                    desc = "Class color, grey with the icon, the game's debuff border art, an out-of-range shadow and a thickness for group borders." },
                { title = "Swipe",
                    desc = "Thicker edges, and insets for the aura swipe." },
                { title = "On this icon",
                    desc = "Items and trinkets can show an aura, a totem or a set duration over their cooldown." },
                { title = "Textures",
                    desc = "Follow a Custom trigger's stacks, and the dim copy hides with the picture unless you keep it." },
                { title = "Custom timers",
                    desc = "Up to two hours, keep running through a reload, several spells per rule, each stack on its own clock, a count at 0, and new triggers like \"You cast any spell but these\"." },
                { title = "Stack bars",
                    desc = "A mark between each stack." },
                { title = "Fade when",
                    desc = "Can wait until all of its conditions hold." },
                { title = "Cooldown Manager switch",
                    desc = "Turn the game's Cooldown Manager off in Settings, or copy it and turn it off in one click." },
                { title = "New Layout",
                    desc = "The import cards show each addon's icon, and long titles wrap." },
                { title = "Options window",
                    desc = "Opens without a freeze, loads the rest without frame drops, and scales down to 20%." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Totem time",
                    desc = "Shows on icons whose totem is a guardian or carries another name than its spell." },
                { title = "Dynamic groups",
                    desc = "A bigger icon in a one-row or one-column group no longer overlaps its neighbours or shifts when the options open." },
            } },
        },
    },
    {
        version = "2.5.0",
        intro = "A Defaults page, resource bar states, a texture update and icons that wait for the end of a cooldown or aura.",
        sections = {
            { header = "New Features", items = {
                { title = "Defaults page",
                    desc = "Every kind of item's defaults in one place (sidebar > Defaults)." },
                { title = "Resource bar states",
                    desc = "Color the bar, mark costs and glow by spell, aura or power under Conditions > By State." },
                { title = "Opacity near the end",
                    desc = "Hide or fade a cooldown until its last seconds, or an aura until its pandemic window." },
                { title = "Textures",
                    desc = "Stack pictures, ring fills, time left looks and texts, animations, tiling and a full art search." },
                { title = "Item level on tooltips",
                    desc = "Modules > Tooltip IDs." },
            } },
            { header = "Improvements", items = {
                { title = "Import / Export",
                    desc = "Two clear tabs: what you share, and what an import holds and where it goes." },
                { title = "Recharging",
                    desc = "Its own look on charge spells, with its own preview loop." },
                { title = "Weapon enchants",
                    desc = "A No weapon state and an option to load only with a weapon in hand." },
                { title = "Resource bars",
                    desc = "Fold in half on any power, and druid form conditions." },
                { title = "Pet autocast",
                    desc = "Counts as toggled on." },
                { title = "Options window",
                    desc = "A loading bar, draggable scroll bars and clearer tabs." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Centred groups",
                    desc = "No longer shift by a pixel." },
                { title = "Comparison tooltips",
                    desc = "The IDs show every time." },
                { title = "Save as Default",
                    desc = "No longer copies an icon's own picture onto its whole kind." },
            } },
        },
    },
    {
        version = "2.4.0",
        intro = "Themes, glows on every bar, talents for any class and Emity's refreshed layouts.",
        sections = {
            { header = "New Features", items = {
                { title = "Themes",
                    desc = "Settings > Theme: Classic, Midnight Ink, Dusk or Graphite, with an optional Soft light. Dusk is the new default." },
                { title = "Bar glows",
                    desc = "Every bar can glow while any aura is up or missing, or by any spell's cooldown. Find them under the bar's Conditions tab (was Show & Hide)." },
                { title = "Talents for any class",
                    desc = "Each class under Classes has a Talents button that opens its trees, whatever class you play. Picks count only on their own class." },
                { title = "Never load with a talent",
                    desc = "Click a talent twice to exclude it: the item stays off while you have it." },
            } },
            { header = "Improvements", items = {
                { title = "Options look",
                    desc = "Folder tabs, boxed sections and a cleaner font." },
                { title = "Emity's layouts",
                    desc = "All nine refreshed with Missing Buffs, items and defensive groups, gradient bars and new pictures." },
                { title = "Ranks and talents",
                    desc = "Icons, bars, glows and wheels follow a new rank or a spell a talent replaces." },
                { title = "Talent window",
                    desc = "Matches your panel scale." },
                { title = "Combat",
                    desc = "The options window waits until combat ends to open, and closes when a fight starts." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Charge range",
                    desc = "Out of range shows again with Auto Rank after Vanguard." },
                { title = "Unloaded items",
                    desc = "No longer show on screen while editing after a group's eye is clicked twice; class Views show only what they list." },
                { title = "Own settings",
                    desc = "Text, picture and reminder items and range bars now follow their Auto Rank and Ignore Override." },
            } },
        },
    },
    {
        version = "2.3.0",
        intro = "Stance icons, a lock for layouts and groups, a sidebar View and pack updates you can undo.",
        sections = {
            { header = "New Features", items = {
                { title = "Stance icon",
                    desc = "Add > Icon > Stance shows the stance, form or aura you are in, or one stance that lights up while you are in it." },
                { title = "Lock in place",
                    desc = "A padlock beside a layout's or group's eye keeps it from being dragged on screen. It shows on hover and stays while locked, and Position has the same switch." },
                { title = "Sidebar View",
                    desc = "List everything, only what loads on this character, a section per class, or one class, with class marks." },
                { title = "Pack updates",
                    desc = "Undo the last update, keep your own version of any item, and pack items you deleted stay deleted." },
                { title = "Pack info",
                    desc = "A pack can carry its name, version, link and notes. You see them before you import, with any sounds, fonts or textures you don't have." },
                { title = "Order by time left",
                    desc = "Aura groups with Close gaps on can put the aura closest to running out first, in one shared look." },
                { title = "Full look per type",
                    desc = "Each debuff type can have its own size, swipe, texts and glows, in the order you pick." },
                { title = "Conditions in aura groups",
                    desc = "Aura icons in a group with Close gaps off get their own Load When, Never Load When and Fade When." },
                { title = "New conditions",
                    desc = "Pet has no target, Auto Shot or Shoot, Melee attack is on, Not attacking, and Moving, shooting." },
                { title = "Castbar",
                    desc = "Multi-Shot and similar casts show from the moment you press them, and a Spell queue tick marks when you can queue your next spell." },
                { title = "Color each tick",
                    desc = "Each number in a custom tick list can have its own color." },
            } },
            { header = "Improvements", items = {
                { title = "Clearer group options",
                    desc = "Dynamic is now Close gaps, with plainer names for its other options." },
                { title = "Swing ticks",
                    desc = "A swing bar's ticks, like the GCD and twist ticks, now sit in Appearance > Ticks with the custom ticks." },
                { title = "Thin ticks",
                    desc = "Tick marks and dividers can be 1 pixel thick." },
                { title = "Home page",
                    desc = "Click a section's heading to fold it." },
                { title = "Performance",
                    desc = "Less CPU while your mana or energy refills." },
                { title = "Texts over glows",
                    desc = "Duration and stack texts always sit over the glows on aura group buttons." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Duration text",
                    desc = "Turning it off on aura icons now sticks without a /reload." },
                { title = "Resource bar looks",
                    desc = "A look per form or talent no longer forgets a switch you turned off when you log in." },
                { title = "Buffs and debuffs",
                    desc = "Aura groups showing both now add their debuffs reliably." },
                { title = "Missing Buffs",
                    desc = "No longer offers Omen of Clarity, which is passive here." },
                { title = "Load When",
                    desc = "No longer promises silence on aura icons: the game still plays their sounds." },
            } },
        },
    },
    {
        version = "2.2.0",
        intro = "Texts you can pin anywhere, a Sound item, a tidier Home page and pixel-perfect spacing.",
        sections = {
            { header = "New Features", items = {
                { title = "Pin any text",
                    desc = "Stack counts, custom texts, keybinds and bar texts can sit on an action button or any named frame." },
                { title = "Sound item",
                    desc = "A sound or spoken line with nothing on screen, on the same triggers as Custom Icons, a condition, or an aura gained, stacking or fading." },
                { title = "A look per form or talent",
                    desc = "A resource bar can keep its own colors, texts and ticks for each druid form, or with and without a talent." },
                { title = "New conditions",
                    desc = "You have aggro, High threat and Raid encounter, for Load When, Fade When and Sound items." },
                { title = "Shaman layout",
                    desc = "Emity's Shaman layout joins the Layout Spotlight, and Emity's other layouts have an update." },
            } },
            { header = "Improvements", items = {
                { title = "Home page",
                    desc = "Updates show one at a time beside your layouts, with Update all, and the Layout Spotlight follows your layouts." },
                { title = "A font per text",
                    desc = "Custom texts 2 and 3 can each use their own font." },
                { title = "Talents on the tree",
                    desc = "A Custom Icon rule's talent and a bar's talent look are picked on the same talent tree as Load Conditions." },
                { title = "Custom Icon preview",
                    desc = "Shows the Active and Not active looks and a timer loop." },
                { title = "Quicker options",
                    desc = "Only the first open shows the loading bar." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Pixel-perfect spacing",
                    desc = "Every gap between icons, groups and bars is the same whole number of pixels at any UI scale, and nothing shifts when you log in, change your resolution or UI scale, or open and close the options." },
                { title = "Centered aura rows",
                    desc = "Icons in Dynamic aura groups sit exactly in the middle of their row, with no gap where an aura is missing." },
                { title = "Texts over glows",
                    desc = "Custom texts, keybinds, stack counts and durations draw above the icon's glows." },
                { title = "Hidden icons stay hidden",
                    desc = "A state at 0% opacity now hides the icon's glows too." },
                { title = "Sound pick",
                    desc = "The sound list under a state no longer runs past the window." },
                { title = "Glows over borders",
                    desc = "The glow on an aura icon draws over its border instead of hiding behind it." },
            } },
        },
    },
    {
        version = "2.1.0",
        intro = "A Home page, the Conditions tab, more layout packs and a Missing Buffs group.",
        sections = {
            { header = "New Features", items = {
                { title = "Home page",
                    desc = "The options open on a front page with your layouts, updates and the Spotlight packs." },
                { title = "Conditions tab",
                    desc = "Set each state's look, glow and sound in one place." },
                { title = "More layout packs",
                    desc = "Emity's Hunter, Mage, Priest, Rogue, Warlock and Warrior layouts." },
                { title = "Missing Buffs",
                    desc = "A group that shows only the buffs you're missing." },
                { title = "Debuff colors",
                    desc = "Give each debuff type its own border, color or glow." },
                { title = "New states",
                    desc = "Out of range and Toggled on (Shoot, Auto Shot, Attack) get their own look, and Ready can grey out." },
                { title = "Red flash glow",
                    desc = "Any glow can use the action bar's red flash." },
                { title = "Totem and cast timers",
                    desc = "Spell icons can show their totem's time, or a timer after you cast." },
                { title = "Low time warning",
                    desc = "Aura icons can show only when they're about to run out." },
                { title = "New conditions",
                    desc = "Pet is dead, Pet on Passive, Gear needs repair and Ready check." },
            } },
            { header = "Improvements", items = {
                { title = "Faster options",
                    desc = "The options window opens much faster." },
                { title = "Pack updates",
                    desc = "Home tells you when a layout pack you use gets an update." },
                { title = "Aura groups",
                    desc = "Icons can show while their aura is missing, and groups can add rows." },
                { title = "Expressway and gradient bars",
                    desc = "Now built in." },
                { title = "Item icons",
                    desc = "Can show only when you're out of the item." },
                { title = "Group buffs",
                    desc = "Remind you when nobody in your group has your buff." },
                { title = "Next swing",
                    desc = "Pick your abilities from a list, and which rank counts." },
                { title = "Sharing",
                    desc = "A string made for the other game warns you before it imports." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Pinned frames",
                    desc = "Items pinned to the Pet Frame and similar frames stay in place." },
                { title = "Next-swing markers",
                    desc = "Lower ranks of an ability now show." },
            } },
        },
    },
    {
        version = "2.0.0",
        intro = "Dynamic aura groups pack by row, Spotlight Layouts, and bars that pin to your action bars.",
        sections = {
            { header = "New Features", items = {
                { title = "Dynamic aura groups pack by row",
                    desc = "Each row packs and lines up on its own, in the order you placed the icons, with buffs and debuffs mixed." },
                { title = "Pack direction",
                    desc = "Dynamic aura groups can pack each column instead, aligned Up, Center or Down." },
                { title = "Spotlight Layouts",
                    desc = "Ready-made layouts shared by players on the New Layout page, starting with Emity's Druid and Paladin." },
                { title = "Pin to your action bars",
                    desc = "A bar or a text can sit on the action bar button that holds a spell, or on its Cooldown Manager icon, and follows the spell when your bars change." },
                { title = "Layout changes reach what is inside",
                    desc = "Change a layout's classes, specs, talents or look and it offers to update the items inside. It always asks first." },
            } },
            { header = "Improvements", items = {
                { title = "Follow your rank",
                    desc = "Icons, bars and texts follow the rank of a spell you know, so they keep working when you train a new rank." },
                { title = "Texts",
                    desc = "A text starts with what it is: your own words, a countdown, a count, or info like health or power. Your texts carry over as they are." },
                { title = "Show while editing",
                    desc = "Clicking the eye on a layout or a group shows or hides everything inside it." },
                { title = "Unloaded mark",
                    desc = "Items that don't load on this character show a small eye while you edit. Settings can turn it off." },
                { title = "Wheels",
                    desc = "The tracking you are on has a check on the wheel." },
                { title = "Cooldown Manager card",
                    desc = "A clearer picture and its full name on the New Layout page." },
            } },
        },
    },
    {
        version = "1.10.0",
        intro = "Wheels, ready-made item icons, name texts and dispel type filters.",
        sections = {
            { header = "New Features", items = {
                { title = "Wheels",
                    desc = "A ring of your spells and items on a key: hold it, point, let go to cast. Start one from hunter Aspects or Trackings, or shaman imbues." },
                { title = "Ready-made item icons",
                    desc = "Healthstones, potions, bandages, food, drink and mana gems, one click each in the Add window." },
                { title = "Name text",
                    desc = "A text can show a name: yours, your target's, focus, pet or a party member's." },
                { title = "Dispel types",
                    desc = "Aura groups that show every aura on a unit can show only Magic, Curse, Disease or Poison." },
                { title = "Enchant templates",
                    desc = "Start an enchant icon or bar from a shaman imbue or totem, every rank filled in." },
            } },
            { header = "Improvements", items = {
                { title = "Item icons",
                    desc = "Follow several items and show the first one you carry and can use." },
                { title = "Party texts",
                    desc = "Health texts can follow party members 1 to 4." },
                { title = "Adding texts",
                    desc = "The Add window shows a text's own choices." },
                { title = "Dynamic aura groups",
                    desc = "A \"!\" explains why Aura Missing icons are off." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Health texts",
                    desc = "Hide with no target instead of showing 0." },
                { title = "Racial cooldowns",
                    desc = "Your race's cooldowns, like Will of the Forsaken, now show in the Add window's spell list." },
            } },
        },
    },
    {
        version = "1.9.0",
        intro = "Cooldown Manager layouts, totem bar icons, mana regen sparks and a picture picker for textures.",
        sections = {
            { header = "New Features", items = {
                { title = "From my Cooldown Manager",
                    desc = "Copy your Cooldown Manager into a layout in one click." },
                { title = "Totem bar icons",
                    desc = "Show your totem bar's pick and drop it with a click or a key." },
                { title = "Totem out of range",
                    desc = "Grey out, tint or glow a totem icon while its buff is not on you." },
                { title = "Shaman in my group",
                    desc = "A new Show When rule." },
                { title = "Five-second rule and mana ticks",
                    desc = "Sparks on mana bars for both." },
                { title = "Picture picker",
                    desc = "Pick a texture's picture from thumbnails, with a search." },
                { title = "Copy and duplicate",
                    desc = "Copy, duplicate or delete several items at once." },
                { title = "Imbue damage",
                    desc = "Optional tooltip line: what an imbue or weapon stone adds to your weapon." },
            } },
            { header = "Improvements", items = {
                { title = "You, then your target",
                    desc = "Aura icons can show your buff, then your target's." },
                { title = "Textures",
                    desc = "Crop, pulse and a tinted dim copy." },
                { title = "Weapon enchants",
                    desc = "Several enchant IDs per icon or bar, and enchant IDs in weapon tooltips." },
                { title = "Pick Frame",
                    desc = "Works on every anchor and can pick your Arc Auras items." },
                { title = "Color bands",
                    desc = "Start with one band. Add more as you need them." },
                { title = "Custom text",
                    desc = "One Show choice in each icon's own words." },
                { title = "Cost & Regen",
                    desc = "A new tab on resource bars." },
                { title = "Group load conditions",
                    desc = "Match the group fixes icons that leave out the group's classes." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Dynamic aura groups",
                    desc = "Icons sit one Spacing apart, as in the edit grid." },
                { title = "Match width",
                    desc = "Bars matched to a group span exactly its icons." },
                { title = "Anchored bars",
                    desc = "No more thin background line along a bar's edge." },
                { title = "Aura icon texts",
                    desc = "Stay bright when you lower the active opacity." },
                { title = "Ammo icons",
                    desc = "Custom text for in stock or out of stock now works." },
            } },
        },
    },
    {
        version = "1.8.0",
        intro = "Missing-only aura icons and glows, textures, group buff counts, texts for spells and auras, updates for shared setups and known spells.",
        sections = {
            { header = "New Features", items = {
                { title = "Missing-only aura icons",
                    desc = "Set an aura icon's Active opacity to 0% and it shows only while the aura is missing." },
                { title = "Missing glows",
                    desc = "Aura glows can show only while the aura is missing." },
                { title = "Aura reminders",
                    desc = "Reminder groups can remind you of a missing buff or debuff." },
                { title = "Group Buff icons",
                    desc = "Count who in your party or raid has a buff, show it while anyone lacks it, and hover to see who is missing." },
                { title = "Textures",
                    desc = "Show a picture with an aura or a cooldown, or let it fill and drain like a bar. Pick from 170 pictures or use your own." },
                { title = "Update shared setups",
                    desc = "Import a newer version of a string you already have and update your copy instead of adding a second one. Works with strings made with 1.8.0 or later." },
                { title = "Known spells",
                    desc = "Spell icons and cooldown bars can wait until you learn their spell, and anything can load only while you know a spell." },
            } },
            { header = "Improvements", items = {
                { title = "Texts for spells and auras",
                    desc = "A text can follow a spell or an aura: its cooldown, charges, time left or stacks, or your own words for its state." },
                { title = "Text editing",
                    desc = "Texts take their spell's or aura's name, have their own Appearance page, and show a sample while you edit." },
                { title = "Custom text",
                    desc = "Labels are now Custom text. On aura icons each one shows always, while the aura is up, or while it is missing." },
                { title = "Aura icon opacity",
                    desc = "Active and Missing opacity are fully separate, and a dimmed icon fades instead of turning dark." },
                { title = "Glow cards",
                    desc = "Glow when sits at the top of each card." },
                { title = "Option folds",
                    desc = "More options folds open and close freely, even when they hold a changed setting." },
                { title = "While editing",
                    desc = "Combat-only aura glows and faint aura icons stay visible while the options window is open." },
                { title = "Ammo icons",
                    desc = "The count has its own Count tab and the preview shows your real count. The Duration tab is gone." },
                { title = "Version check",
                    desc = "A string from a newer Arc Auras tells you to update." },
                { title = "First imports",
                    desc = "Strings made with 1.8.0 or later keep their name and place. Only a second copy gets (import)." },
            } },
            { header = "Bug Fixes", items = {
                { title = "New items",
                    desc = "Appear in the middle of the screen instead of further down each time." },
                { title = "Combo points",
                    desc = "The first point on a new target always shows." },
                { title = "Aura sounds",
                    desc = "No longer play twice after a reload." },
                { title = "Aura sounds in combat",
                    desc = "Changing one mid-fight no longer risks a blocked-action error." },
                { title = "Shared looks",
                    desc = "Items from a setup that uses Save as Default look the same for everyone who imports them." },
                { title = "Character-only items",
                    desc = "An item set to load only on its maker's character now loads for whoever imports it." },
            } },
        },
    },
    {
        version = "1.7.0",
        intro = "Aura groups for any aura or nameplate, text elements, clickable party bars, aura sounds, over-shields and less CPU.",
        sections = {
            { header = "New Features", items = {
                { title = "Every aura on a unit",
                    desc = "Aura groups can show every buff or debuff on a unit, no spell IDs needed." },
                { title = "Nameplate debuffs",
                    desc = "Aura groups can show your debuffs on enemy nameplates." },
                { title = "Text elements",
                    desc = "Put health, power, cooldowns, aura timers or your own words anywhere." },
                { title = "Clickable health bars",
                    desc = "Party health bars target on click and work with click casting." },
                { title = "Aura sounds",
                    desc = "Aura icons can play a sound when the aura appears, gains a stack or drops." },
                { title = "Over-shield",
                    desc = "Shields past full health now show inside the health bar." },
                { title = "Select several",
                    desc = "Ctrl or Shift click items to move, export or edit them together." },
                { title = "From your action bars",
                    desc = "Fill a group with icons from your action bars." },
                { title = "Cooldown glow",
                    desc = "Icons can glow while on cooldown." },
            } },
            { header = "Improvements", items = {
                { title = "Lighter on CPU",
                    desc = "Cooldown icons do much less work in combat." },
                { title = "Group + button",
                    desc = "Adds icons straight into that group." },
                { title = "Thinner bars",
                    desc = "Bars go down to 1 pixel." },
                { title = "Edit buttons",
                    desc = "Show them on icons only, bars only, or not at all." },
                { title = "Add texts",
                    desc = "Health and resource texts use a + Add button." },
                { title = "Text offsets",
                    desc = "Texts move up to 200 pixels, and offsets start at 0. Existing setups keep their look." },
                { title = "More sounds",
                    desc = "Eleven new alert sounds." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Aura bars",
                    desc = "Draw right away after a reload in combat." },
                { title = "Macro keybinds",
                    desc = "Spells on your bars through a macro show their keybind and press highlight." },
                { title = "Aura group growth",
                    desc = "Groups grow from the corner you picked." },
                { title = "Friendly units",
                    desc = "Aura bars treat immune friendly units as friendly." },
                { title = "Tooltip IDs",
                    desc = "The aura ID line hides in combat instead of showing <secret>." },
                { title = "Range checks",
                    desc = "Fixed an error checking range to your target in dungeons." },
                { title = "Outside texts",
                    desc = "Text above or below a bar lines up with its edge." },
                { title = "Stack colors",
                    desc = "The Keep each stack's own color switch now shows." },
            } },
        },
    },
    {
        version = "1.6.0",
        intro = "Reminder groups, pet and ammo warnings, frame picking and a clearer editor.",
        sections = {
            { header = "New Features", items = {
                { title = "Reminder groups",
                    desc = "Spells, items and weapon enchants pulse in the middle of your screen when they're ready, with sounds, text to speech and animations." },
                { title = "Reminder triggers",
                    desc = "A reminder can fire the moment a spell becomes usable, even while it's on cooldown, and stay on screen until you cast it." },
                { title = "Warning glow",
                    desc = "An icon can glow while your ammo runs low, your pet's health is low or your pet isn't happy." },
                { title = "Ammo count colors",
                    desc = "The ammo count changes color at up to three thresholds you set." },
                { title = "Pet and ammo conditions",
                    desc = "Load conditions for your pet's happiness and for low ammo." },
                { title = "Sound when usable",
                    desc = "A spell icon can play a sound the moment it can be cast." },
                { title = "Pick a frame",
                    desc = "Anchor any bar, group or icon to a UI frame by clicking it on screen or choosing a common one from a list. Bars and groups can also anchor to a free icon." },
                { title = "Missing text",
                    desc = "An aura icon's label can show only while the aura is missing." },
            } },
            { header = "Improvements", items = {
                { title = "A clearer editor",
                    desc = "Tabs by what you want to happen (Show & Hide, Glows, Sounds), a table of how an icon looks in each state, and fine-tuning that folds away until you need it." },
                { title = "Modules page",
                    desc = "Button Press Highlight, Tooltip IDs and Auto-rank now live on their own page." },
                { title = "New Layout",
                    desc = "Pick a starting point from template cards, an empty layout or an import." },
                { title = "Color opacity",
                    desc = "Color pickers set opacity too, where it applies." },
                { title = "Thresholds",
                    desc = "Add or remove thresholds with a button instead of a slider." },
                { title = "Health bars",
                    desc = "Can pulse at their last threshold, for example your pet under 20%." },
                { title = "Tooltip IDs",
                    desc = "Choose which IDs show, or show them only while holding Shift." },
                { title = "Sound lists",
                    desc = "Each sound says where it comes from: Arc Auras, the game or another addon." },
                { title = "Talent picker",
                    desc = "Hovering a talent shows its full description, and every icon is fully visible." },
                { title = "Edit buttons",
                    desc = "A bar's Edit button sits small inside its corner, and whatever you're editing reads Editing in yellow." },
                { title = "Groups",
                    desc = "Choose the background behind a group while you edit it. The Add window's Icon Group tab is now just Group." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Hide when ready",
                    desc = "Cooldown bars set to hide when ready now hide right after a reload." },
                { title = "Combo points",
                    desc = "The bar no longer misses a point until you gain the next one." },
                { title = "Tooltip IDs",
                    desc = "Spells with many Cooldown Manager entries no longer stretch the tooltip across the screen." },
                { title = "Shared sounds",
                    desc = "Sounds from your other addons now show in every sound list." },
                { title = "Talent picker",
                    desc = "The three trees fill the window evenly, and their backgrounds fill each panel." },
                { title = "Scrolling",
                    desc = "Making the window bigger no longer leaves a page scrolled down with no way back up." },
            } },
        },
    },
    {
        version = "1.5.0",
        intro = "Weapon enchants, totems by spell, a range bar, smarter swing bars, more aura glows and fewer tabs.",
        sections = {
            { header = "New Features", items = {
                { title = "Weapon enchants",
                    desc = "Icons and bars for imbues, poisons, oils and stones, with time left and charges." },
                { title = "Totems by spell",
                    desc = "Track a totem by its spell, at any rank and in any slot, in combat too. Totem icons can also show a pulse timer." },
                { title = "Range Bar",
                    desc = "Shows how far away your target is, using hunter, melee or caster presets or your own bands. Melee range works on every class." },
                { title = "Show by range",
                    desc = "Any icon, group or bar can show only while your target is in or out of range of a spell." },
                { title = "Next-swing abilities",
                    desc = "Swing bars show when Heroic Strike, Raptor Strike or Maul come off cooldown, and which one is queued." },
                { title = "Ability colors",
                    desc = "A swing bar can change color while an ability is queued or after you cast it." },
                { title = "More aura glows",
                    desc = "Up to four glows on one aura icon, each for its own buff or debuff, and optionally only in combat." },
                { title = "On-use trinkets only",
                    desc = "Trinket icons can hide passive trinkets." },
                { title = "Starter Layout",
                    desc = "One click makes a layout with Cooldowns, Utility and Buffs groups placed under your character." },
            } },
            { header = "Improvements", items = {
                { title = "Fewer tabs",
                    desc = "Options are grouped into fewer tabs, and Thresholds is now called Color Changes." },
                { title = "Swing bars",
                    desc = "A fill that closes in from both ends, up to three ticks, a spark and an off-hand label." },
                { title = "Out of range on swing bars",
                    desc = "Dim when out of range now works on WoW Forever, for every class." },
                { title = "Reverse swipe",
                    desc = "New totem and weapon enchant icons start with a reverse swipe." },
                { title = "Spell picker",
                    desc = "The Add window shows your spellbook as a grid of icons." },
                { title = "Sidebar",
                    desc = "Icon groups open to show their icons, and anything that doesn't load on this character folds away under NOT LOADED." },
                { title = "Editing on screen",
                    desc = "The eye button hides an item while the options are open, and group names no longer cover what sits above them." },
                { title = "Import and export",
                    desc = "Export only what loads on this character, or import groups without their icons." },
                { title = "Match size",
                    desc = "A bar anchored to another bar or group can now match its height as well as its width." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Background opacity",
                    desc = "100 now gives a fully solid bar background." },
                { title = "Long countdowns",
                    desc = "Timers like 25 m no longer slip under the icon border." },
                { title = "Resource bar text",
                    desc = "Percent and value text no longer causes an error in combat." },
                { title = "Eye buttons",
                    desc = "The eye buttons no longer go blank after a click." },
            } },
        },
    },
    {
        version = "1.4.0",
        intro = "Arc UI Forever is now Arc Auras. Your setup moves over by itself, and this update brings an off-hand track for swing bars, labels that follow your auras, and a smoother options window.",
        sections = {
            { header = "New Features", items = {
                { title = "Arc UI Forever is now Arc Auras",
                    desc = "Same addon, new name and its own page. Your setup moves over by itself the first time Arc Auras loads. Type /arcauras to open it; the old commands still work." },
                { title = "Off-hand on swing bars",
                    desc = "A main-hand swing bar can show your off-hand's swing too: a thin line, a thick line, half of the bar or a moving mark, in its own color." },
                { title = "Labels while an aura is up",
                    desc = "An aura icon's labels can show only while the aura is up, in combat too." },
                { title = "Play on screen for icons",
                    desc = "Watch the icon preview play on the real icon, right where it sits on your screen." },
                { title = "GCD and wand looks",
                    desc = "Choose how the global cooldown shows on spell icons: hidden, an edge, a swipe or both, in your own color. Priests, mages and warlocks get the same choice for their wand." },
            } },
            { header = "Improvements", items = {
                { title = "Minutes and seconds",
                    desc = "Longer timers read 1:30 instead of 90 on icons and bars. Pick when that starts, from under 2 minutes to under 1 hour, or turn it off." },
                { title = "Smoother first open",
                    desc = "The options window no longer freezes the game the first time you open it; a small loading bar shows while it gets ready." },
                { title = "True-to-size icon preview",
                    desc = "The icon preview now matches the real icon, borders and crop included." },
                { title = "Preview background",
                    desc = "Previews sit on a softer slate color by default, or any color you pick." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Wand shots",
                    desc = "Shooting your wand no longer makes cooldown icons and bars look like they are on a short cooldown." },
            } },
        },
    },
    {
        version = "1.3.0",
        intro = "Castbars, layout looks, anchors for free icons and your mouse, a button press highlight, and aura glows that hold steady in combat.",
        sections = {
            { header = "New Features", items = {
                { title = "Castbars",
                    desc = "Castbars for you, your target and your focus: the spell's name, icon and time, a spark, colors for interrupted and failed casts and for casts that can't be interrupted, your latency, and a tick mark for every tick of your channels. Your own castbar can hide Blizzard's. Works in combat." },
                { title = "Layout looks",
                    desc = "A layout can set the look of everything in it, from Icon Looks, Group Looks and Bar Looks on the layout. Its icons, groups and bars follow those settings and can still set their own, and Reset to layout makes them follow again." },
                { title = "Anchor free icons",
                    desc = "Icons that are not in a group get an Anchor tab: pin one to a group, a bar, a layout or a named frame, then drag it or use its offsets to place it." },
                { title = "Anchor to your mouse",
                    desc = "Groups, bars and free icons can follow your mouse cursor." },
                { title = "Button Press Highlight",
                    desc = "When you press an action button, cast through a macro or use a trinket, every icon of that ability lights up for a moment. Pick its look, color and how long it lasts in Settings." },
                { title = "Icon shadow, dispel borders and fonts",
                    desc = "Icons can wear the Cooldown Manager's soft shadow, aura icons can color their border by the aura's type (Magic, Curse, Disease or Poison), and every icon text can use any font, including fonts from other addons." },
                { title = "More glow styles",
                    desc = "Marching ants, the Cooldown Manager's flash and the proc glow without its opening burst join the glow styles, the Pixel glow gets a line length, and every glow can be moved with Move X and Y." },
                { title = "Play on screen",
                    desc = "The bar preview can play on the bar itself, in its real place and size." },
            } },
            { header = "Improvements", items = {
                { title = "Better aura glows",
                    desc = "Aura glows are handled better: they show right away and keep going smoothly for as long as the aura is up." },
                { title = "Layouts list scrolls",
                    desc = "The layouts sidebar scrolls when it fills up, so everything stays in reach." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Aura glows restarting",
                    desc = "Glows on buff and debuff icons restarted, sometimes several times, when combat started or ended. They now keep going." },
                { title = "Bar preview zoom",
                    desc = "Zooming the bar preview no longer moves the text on the bar." },
            } },
        },
    },
    {
        version = "1.2.0",
        intro = "A live preview for bars, bars on your target's nameplate, an aura shown on a cooldown icon, and a choice of when aura glows show.",
        sections = {
            { header = "New Features", items = {
                { title = "Live bar preview",
                    desc = "The bar editor shows the bar you are editing, drawn with your real settings, and can play it in a loop: filling, counting down, recharging and stacking up." },
                { title = "Zoom the bar preview",
                    desc = "Zoom in and out with the - and + buttons or the mouse wheel, click the percentage to fit the bar again, and drag a big bar to look around. Standing bars get a taller preview." },
                { title = "Bars on your target's nameplate",
                    desc = "Anchor a bar to your target's nameplate, for example your combo points. It follows your target and hides while your target has no nameplate. While this window is open, the bar's preview shows it on a stand-in nameplate so you can place it." },
                { title = "Icon type labels",
                    desc = "Every icon wears a colored label saying what it is, CD Icon, Aura Icon, Timer Icon, Item Icon, Trinket Icon, Totem Icon or Ammo Icon, in the sidebar, the layout view, the editor, import and export, and search." },
                { title = "An aura on a cooldown icon",
                    desc = "Switch on Show an aura on this icon on a spell icon's Tracking tab, and while the aura is up the icon shows the aura's time over its cooldown, like the Cooldown Manager does. It starts on the most likely aura for you, and the new Aura Active tab styles how it looks. Works in combat." },
                { title = "Glow timing",
                    desc = "Choose when an aura glow shows: the whole time the aura is up, only in the refresh (pandemic) window, or once little time is left, in percent or in seconds. For aura icons and the aura on a cooldown icon, in combat too." },
            } },
            { header = "Improvements", items = {
                { title = "Delete from the layout view",
                    desc = "Hover a tile to get an X in its corner that deletes it (it asks first), in place of the Edit and Delete buttons that covered the name. Click the tile to edit it." },
                { title = "Aura swipe colors",
                    desc = "The aura on a cooldown icon uses the Cooldown Manager's gold swipe by default. Change its color, direction and edge, and grey the icon while the aura is down. Aura icons can change their swipe's edge color and size too." },
                { title = "Timer rounding per bar and icon",
                    desc = "Round timer numbers can be set on each bar and icon, or left on the Settings choice." },
                { title = "New things appear in the middle",
                    desc = "New layouts, groups, icons and bars appear in the middle of your screen, one step lower when something already sits there." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Short cooldowns count down",
                    desc = "A two second cooldown like Throw showed no countdown numbers on its icon or bar. It does now, and so do short auras on aura icons. The global cooldown still shows no numbers." },
                { title = "Tabs on first open",
                    desc = "Some tabs in the options window could sit in the wrong place or be missing until you clicked one. They now all show right away." },
                { title = "Empty option boxes",
                    desc = "Bar options no longer show a stray box, such as Health text 3 or Pips, holding only the Copy to, Save as Default and Reset buttons. Those buttons now sit at the bottom, below everything they cover." },
            } },
        },
    },
    {
        version = "1.1.0",
        intro = "Standing bars, up to three texts on resource and health bars, aura search by name, and a choice of how timers round.",
        sections = {
            { header = "New Features", items = {
                { title = "Stand a bar up",
                    desc = "Set a bar to Vertical and tick Stand the bar up: it turns a quarter so it is tall and thin, with its icon, texture and gradient turning along. Horizontal lays it down again." },
                { title = "More than one text",
                    desc = "Resource and health bars can show up to three texts, each with its own format, size, color and place, so a bar can show the value and the percent together." },
                { title = "Custom name text",
                    desc = "Give any bar's name text your own wording, or leave it empty for the normal name." },
                { title = "Find auras by name",
                    desc = "Type part of a buff or debuff's name when you add an aura icon or aura bar, or in an aura bar's settings, and pick it from the list to fill in its spell IDs. Every rank comes along, and spells you know are marked." },
                { title = "Aura bars: on whom, cast by whom",
                    desc = "Aura bars can watch you, your target, focus, pet or a party member, and count the aura from anyone, only you, or anyone but you, the same choices aura icons have." },
                { title = "Swing bar thresholds and ticks",
                    desc = "Color a swing bar in the last part of the swing, in tenths of a second, and add tick marks measured in seconds of the swing." },
                { title = "Timer rounding",
                    desc = "Choose in Settings whether countdowns round up, like action bar cooldowns (the default), or down, like buff timers." },
                { title = "What's New in game",
                    desc = "After each update a window shows what changed, once. Turn it off or open it again in Settings, or type /arccl." },
            } },
            { header = "Improvements", items = {
                { title = "Icons keep their own size",
                    desc = "A bar's icon now has its own size, with Match the bar's size as an option." },
                { title = "Swing bars fill up",
                    desc = "Swing bars fill during the swing and sit empty between swings by default." },
                { title = "Taller and thinner bars",
                    desc = "Bar width and height both go from 4 to 600." },
                { title = "Text settings in one place",
                    desc = "What a resource bar's text shows is now on the Text tab with the rest of its text options; your choice carries over." },
                { title = "Search",
                    desc = "A group's Alignment is found even while Dynamic is off, and the result says to switch Dynamic on first." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Icon and bar timers agree",
                    desc = "An icon and a bar showing the same timer could read one second apart; every timer now rounds the same way." },
                { title = "Spell icon art",
                    desc = "Spell icons no longer take another ability's art from your action bars (a Raptor Strike icon could show Mongoose Bite). Toggles like aspects and Stealth show the active art of the rank you actually cast." },
                { title = "Ranged swing bar error",
                    desc = "Fixed an error at the end of a ranged swing in combat." },
                { title = "Vertical aura bars",
                    desc = "Aura bars now redraw their color layers correctly after switching between horizontal and vertical." },
            } },
        },
    },
    {
        version = "1.0.0",
        intro = "The first release of Arc UI for WoW Forever. Type /arcui in game to open it. On retail, Arc UI keeps updating as before.",
        sections = {
            { header = "New Features", items = {
                { title = "Layouts",
                    desc = "Movable blocks that hold your icon groups, free icons and bars. Drag them into place or type an exact position, and anchor anything to anything." },
                { title = "Icon groups",
                    desc = "Cooldown groups on a grid you shape yourself, with dynamic layouts that close the gaps as icons drop out, and aura groups that keep a fixed grid or show only the buffs and debuffs that are up." },
                { title = "Icons",
                    desc = "Track spells, auras, items, trinkets, totems and your ammo. Ready, cooldown, proc and usable states each get their own glow, tint and opacity, with swipes, duration and charge text, keybinds and up to three custom labels." },
                { title = "Aura icons",
                    desc = "One icon can watch several auras: buffs on you, your target, focus, pet or party, and debuffs on your target or focus, from anyone, only you or anyone but you. Style how it looks while the aura is up and while it is missing, and light it up with a glow, Blizzard's own proc glow included, when the aura appears. All of it works in combat." },
                { title = "Custom icon art",
                    desc = "Give any icon other art by icon, spell or item ID, and give aura icons their own art for when the aura is up and when it is missing." },
                { title = "Toggle spells follow your bars",
                    desc = "Stealth, aspects and other toggles show the same active art your action bar shows." },
                { title = "Spell ranks",
                    desc = "Icons and bars can follow whichever rank of a spell you know. Switch on auto-rank under QOL and your action bars move up to each new rank you learn, leaving the lower ranks you placed on purpose and your macros alone." },
                { title = "Aura bars",
                    desc = "Buff and debuff bars with duration fill, stack fill, countdown and stack text that keep working in combat, and that can hide completely while the aura is down." },
                { title = "Stack colors",
                    desc = "Recolor an aura stack bar at the stack counts you choose, with a max-stacks color on top." },
                { title = "Cooldown, swing and resource bars",
                    desc = "Charge-aware cooldown bars, swing timers and bars for every power type, colored by time left or by power, with your own textures, backgrounds and borders." },
                { title = "Combo points",
                    desc = "As a bar with a tick mark for every point, or as pips in square, circle or diamond cells with their own point colors." },
                { title = "Health bars",
                    desc = "For you, your target, focus, pet or party members, with incoming heals, absorb shields and heal absorbs drawn on the bar, each with its own toggle and color. Color the bar by class, reaction or a health gradient, and change its color below the health you choose." },
                { title = "Cost icons",
                    desc = "A spell's icon at its cost on your mana or energy bar, dimmed while you cannot afford it." },
                { title = "Sound alerts",
                    desc = "Play a sound when a spell is ready, starts its cooldown or gains a charge. Pick from a built-in pack or the game's own sounds and preview them first." },
                { title = "Load conditions and fades",
                    desc = "Show anything only for some classes, characters or talents, and fade it by combat, mounting and more." },
                { title = "Sharing",
                    desc = "Export a whole layout or just the pieces you tick, import strings from friends, and rename, duplicate or move anything between layouts." },
                { title = "Copy settings in one click",
                    desc = "Copy any block of settings to another group, a whole layout or everything of its kind, or save it as the default for new ones." },
                { title = "Your shared media",
                    desc = "Textures, fonts, borders and sounds from your other addons appear in every list beside the built-in ones." },
                { title = "An options panel built for this",
                    desc = "Tiles or cards for your layout contents, a sidebar you can resize, a Position tab everywhere, a live preview that plays each icon's states, and an eye on anything not loaded for this character so you can still see and place it while you edit." },
                { title = "Search everything",
                    desc = "One box finds your layouts, groups, icons and bars by name or by spell, item or icon ID, and any option by its name. Click a result to jump straight to it, highlighted." },
                { title = "IDs in tooltips",
                    desc = "Spell, aura, item and other tooltips anywhere in the game show the ID and the icon ID, plus the Cooldown Manager's cooldown ID when there is one. Turn it off in Settings, where you can also have your icons show their tooltips only while this window is open." },
            } },
        },
    },
}
CL.retailVersions = {
    {
        version = "3.5.9",
        intro = "Charge bar options, copying and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Charge bars",
                    desc = "A border and a color for each charge." },
                { title = "Charge bars",
                    desc = "Cooldown text can sit on the refilling charge." },
                { title = "Move or copy to",
                    desc = "Copy one item to another layout, same spot." },
                { title = "Charge spells",
                    desc = "Option to show the GCD while recharging." },
                { title = "Effects",
                    desc = "A glow can hide the glows of the triggers under it." },
            } },
            { header = "Improvements", items = {
                { title = "Cast bars",
                    desc = "Move the can't-interrupt color above or below your triggers." },
                { title = "Options",
                    desc = "Tabs and buttons stay in view while you scroll." },
                { title = "Options",
                    desc = "Delete is always at the top." },
                { title = "Options",
                    desc = "Long lists have a scroll bar." },
                { title = "Search",
                    desc = "An x clears the text." },
                { title = "Charge bars",
                    desc = "Charges can touch or share one border line." },
                { title = "Aura glows",
                    desc = "Seconds left no longer needs the aura's length." },
                { title = "Proc glow",
                    desc = "Can show only while ready, or only on cooldown." },
                { title = "Procs",
                    desc = "Can show the icon in full color." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Charge bars",
                    desc = "The refill always shows on the right charge." },
                { title = "Bar preview",
                    desc = "Charge bars show their cooldown text." },
                { title = "Cooldown icons",
                    desc = "A charge given back by a proc shows at once." },
                { title = "Aura glows",
                    desc = "Seconds left is right on extended dots." },
                { title = "Aura stacks and time",
                    desc = "Font is a list again." },
                { title = "Import from Arc UI",
                    desc = "Charge bars keep their borders, colors and text spot." },
            } },
        },
    },
    {
        version = "3.5.8",
        intro = "Stack bar upgrades, rings and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Stack bars",
                    desc = "Up to 5 colors, or one for each stack." },
                { title = "Stack bars",
                    desc = "Fold in half: the second half fills over the first." },
                { title = "Rings",
                    desc = "Stack, Custom and totem bars can be a ring." },
                { title = "Buff and debuff bars",
                    desc = "One bar can watch several units." },
            } },
            { header = "Improvements", items = {
                { title = "Rings",
                    desc = "Tick marks, Time left colors and round glows." },
                { title = "Stack bars",
                    desc = "One border around a segmented bar." },
                { title = "Stack bars",
                    desc = "Segments can overlap." },
                { title = "Bar effects",
                    desc = "Stacks can color the number and glow." },
                { title = "Bar effects",
                    desc = "Time left and While can glow." },
                { title = "Tracking tab",
                    desc = "Aura icons list the auras their spell IDs match." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Cast bars",
                    desc = "Trigger colors and glows hide with casts you can't interrupt." },
                { title = "Stack bars",
                    desc = "Long segmented bars no longer cover their ticks and number." },
                { title = "Custom stack bars",
                    desc = "Color steps above 5 stacks save." },
                { title = "Import from Arc UI",
                    desc = "Stack bars keep their colors, border, fold and units." },
                { title = "Import from Arc UI",
                    desc = "Debuff bars count only your own stacks." },
                { title = "Import from Arc UI",
                    desc = "Time text colors come along." },
            } },
        },
    },
    {
        version = "3.5.7",
        intro = "Pingable icons, resource bar triggers and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Cooldown icons",
                    desc = "Can be pinged, even with Click-through on." },
                { title = "Resource bars",
                    desc = "Each state is its own trigger, with its effects on tabs." },
            } },
            { header = "Improvements", items = {
                { title = "Patch 12.2",
                    desc = "Ready for its bar and icon changes." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Cooldown icons",
                    desc = "No more ready flash at high haste." },
                { title = "Buff icons",
                    desc = "Doom Winds no longer shows Earth Elemental's time." },
                { title = "Doom Winds on 12.2",
                    desc = "Proc chance updated to the latest PTR data." },
                { title = "Doom Winds on 12.2",
                    desc = "Shows 0% in red while Doom Winds is up." },
                { title = "Items",
                    desc = "Passive trinkets are no longer dimmed." },
                { title = "Bar Groups",
                    desc = "Keep their bars when moved or copied." },
                { title = "Pack updates",
                    desc = "Only remove what their own pack dropped." },
                { title = "Pack updates",
                    desc = "Bar Groups arrive and undo with their bars." },
                { title = "Pack updates",
                    desc = "Both ticks can be turned back on." },
                { title = "Aura groups",
                    desc = "Focus, party and friendly target icons show in Dynamic groups." },
                { title = "Aura groups",
                    desc = "Debuff type icons show with Order: Time left." },
                { title = "Effects",
                    desc = "Only its glows works." },
                { title = "Effects",
                    desc = "Triggers with + And... keep their place and can be moved." },
                { title = "Effects",
                    desc = "Triggers with + And... keep their glow settings." },
                { title = "Effects",
                    desc = "Any of works on every cooldown icon." },
                { title = "Effects",
                    desc = "An aura trigger finds any aura by name or ID." },
                { title = "Cooldown icons",
                    desc = "An aura's stack count can show at 1 stack." },
                { title = "Aura time",
                    desc = "Stays when Duration text is off." },
                { title = "Bar colors",
                    desc = "A typed number saves when you click away." },
                { title = "Bar triggers",
                    desc = "No longer show up on bars without them." },
                { title = "Bar triggers",
                    desc = "Glows stay listed after a reload." },
                { title = "Edit together",
                    desc = "Click-through is there when editing several icons." },
                { title = "Options",
                    desc = "Buttons and words no longer overlap in small windows." },
            } },
        },
    },
    {
        version = "3.5.6",
        intro = "Watch your party, sounds by file path and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Aura icons",
                    desc = "Watch anyone in your party or raid." },
                { title = "Group Buff",
                    desc = "Pick which classes count." },
                { title = "Group Buff",
                    desc = "Click to announce who is missing it." },
                { title = "Sounds",
                    desc = "Type a file path in any sound list." },
            } },
            { header = "Improvements", items = {
                { title = "Edit on screen",
                    desc = "Drag the small editor anywhere." },
                { title = "Plus and minus",
                    desc = "Hold to keep changing, faster as you hold." },
                { title = "Chinese",
                    desc = "Better wording." },
                { title = "Items",
                    desc = "Ready says when Show is While equipped." },
                { title = "Edit on screen",
                    desc = "Arrows for X and Y in the small editor." },
                { title = "Arc Procs",
                    desc = "Proc chance can use the Maelstrom you hold." },
                { title = "Bars",
                    desc = "Each state can set its own gradient end color." },
                { title = "Gear Value",
                    desc = "Less work on item tooltips." },
                { title = "Performance",
                    desc = "Less work while nothing is on cooldown." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Load Conditions",
                    desc = "Class picks work below level 10." },
                { title = "Shadow priests",
                    desc = "Voidform counts as Shadowform." },
                { title = "Languages",
                    desc = "Raid shows right in Korean, Russian and Chinese." },
                { title = "Effects",
                    desc = "In stock says when Show hides the icon." },
                { title = "Effects",
                    desc = "Removing a stock trigger also undoes its Show setting." },
                { title = "Move to",
                    desc = "Shows whole layout and group names." },
                { title = "Bars",
                    desc = "The gradient keeps the bar's texture." },
                { title = "Doom Winds",
                    desc = "12.2 proc chance updated." },
                { title = "Glows",
                    desc = "Button glow is solid; lower Intensity for the old look." },
            } },
        },
    },
    {
        version = "3.5.5",
        intro = "Edit on screen rework, a clearer sidebar and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Edit on screen",
                    desc = "Click anything to edit it right beside it." },
                { title = "Groups",
                    desc = "Turn an Icon Group into an Aura Group." },
                { title = "Custom Icons",
                    desc = "Deck mode: track procs dealt from a deck." },
                { title = "Arc Procs",
                    desc = "Void Shield for Discipline priests." },
            } },
            { header = "Improvements", items = {
                { title = "Sidebar",
                    desc = "Eye and lock stay in their own columns." },
                { title = "Sidebar",
                    desc = "Not loaded items sit below the rest and say why." },
                { title = "Sidebar",
                    desc = "Not loaded here lines open with a click." },
                { title = "Sidebar",
                    desc = "Never too narrow for its names." },
                { title = "Resource bars",
                    desc = "Item marks can always show, grey until ready." },
                { title = "Resource bars",
                    desc = "Move item and cost icons with X and Y." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Lock",
                    desc = "Locked layouts take dragged icons into their groups." },
            } },
        },
    },
    {
        version = "3.5.4",
        intro = "Absorb shields as a number, pandemic glows and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Text",
                    desc = "Show absorb shields as a number." },
                { title = "Glows",
                    desc = "Glow in the pandemic window, right on extended DoTs." },
                { title = "Resource bars",
                    desc = "Item marks can show the item's icon." },
                { title = "Conditions",
                    desc = "Show or fade things while you move." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Aura icons",
                    desc = "No leftover timer numbers after closing the window." },
                { title = "Keybinds",
                    desc = "Items and trinkets in a macro show their key." },
                { title = "Masque",
                    desc = "The swipe covers the whole icon on Blizzard Modern." },
                { title = "Settings",
                    desc = "Buttons no longer cut off in a small window." },
            } },
        },
    },
    {
        version = "3.5.3",
        intro = "Quicker modules and reminder enchants.",
        sections = {
            { header = "New Features", items = {
                { title = "Modules",
                    desc = "Open a module's window right from the sidebar." },
                { title = "Reminders",
                    desc = "Pick which weapon enchants to watch." },
            } },
            { header = "Improvements", items = {
                { title = "Modules",
                    desc = "Commands show on the minimap button." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Weapon enchants",
                    desc = "Missing names the enchants you listed." },
            } },
        },
    },
    {
        version = "3.5.2",
        intro = "Smart Gear module, aura icon switch and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Smart Gear",
                    desc = "New module that swaps your gear by your rules." },
                { title = "Smart Gear Group",
                    desc = "Swaps any gear slot by your rules." },
                { title = "Smart Gear Group",
                    desc = "A tab per gear slot." },
                { title = "Smart Gear Group",
                    desc = "On Screen: Nothing, for swaps only." },
                { title = "Smart Gear Group",
                    desc = "One trinket can sit in both slots' lists." },
                { title = "Smart Gear Icon",
                    desc = "An icon for any gear slot." },
                { title = "Effects",
                    desc = "Switch off the aura's icon on cooldown icons." },
            } },
            { header = "Improvements", items = {
                { title = "Reports",
                    desc = "/arcauras why takes a spell or item ID." },
                { title = "Tracking tab",
                    desc = "Long spell lists fill rows across." },
                { title = "Bar skins",
                    desc = "Long skin menus scroll." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Masque",
                    desc = "Skinned icons keep even gaps and borders." },
                { title = "Menus",
                    desc = "Scrolling a list no longer closes it." },
                { title = "Effects",
                    desc = "Trigger glows stay under aura stacks." },
                { title = "Dynamic groups",
                    desc = "Time left order keeps your icon text." },
                { title = "Charge text",
                    desc = "Shows the count on spells that replace another." },
            } },
        },
    },
    {
        version = "3.5.1",
        intro = "Rune bar fixes and an Equal parts switch.",
        sections = {
            { header = "New Features", items = {
                { title = "Equal parts",
                    desc = "Pick equal parts or the bar's exact length." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Rune bars",
                    desc = "The background shows behind recharging runes." },
                { title = "Rune and essence bars",
                    desc = "Recharging slots line up with the tick marks." },
                { title = "Resource bars",
                    desc = "Same size before and after opening the options." },
            } },
        },
    },
    {
        version = "3.5.0",
        intro = "Debuff types, party auras and a Speech page.",
        sections = {
            { header = "New Features", items = {
                { title = "Aura icons",
                    desc = "Track any Poison, Disease, Magic or Curse on your party." },
                { title = "Aura groups",
                    desc = "Show every aura on you and your party." },
                { title = "Settings",
                    desc = "Voice and speech rate now live in Settings." },
            } },
            { header = "Improvements", items = {
                { title = "Gear Value",
                    desc = "Counts set bonuses and your own set pieces." },
                { title = "Sound",
                    desc = "The sound channel shows before a sound is picked." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Pack updates",
                    desc = "Update my copy can switch settings off." },
                { title = "Soul shard bars",
                    desc = "Affliction and Demonology fill whole shards only." },
            } },
        },
    },
    {
        version = "3.4.9",
        intro = "Resource bars that follow your stance.",
        sections = {
            { header = "New Features", items = {
                { title = "Resource bars",
                    desc = "Color the bar by stance, form or any condition." },
            } },
        },
    },
    {
        version = "3.4.8",
        intro = "Bar fixes.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Stack bars",
                    desc = "The border meets the fill again." },
                { title = "Bar preview",
                    desc = "Ticks and borders draw evenly." },
            } },
        },
    },
    {
        version = "3.4.7",
        intro = "Mana bar marks, a report command and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Mana bars",
                    desc = "Potion and rune marks that show while ready." },
                { title = "Reports",
                    desc = "/arcauras why <icon> shows what happened to an icon." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Stack bars",
                    desc = "Every segment is the same width." },
                { title = "Item counts",
                    desc = "No longer freeze after spending items in combat." },
                { title = "Raids",
                    desc = "No more hitches when players join or leave." },
                { title = "Count text",
                    desc = "Casts left, like Void Volley, now count down." },
            } },
        },
    },
    {
        version = "3.4.6.a",
        intro = "Doom Winds for 12.2 updated.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Doom Winds on 12.2",
                    desc = "Proc chance updated to the latest PTR data." },
            } },
        },
    },
    {
        version = "3.4.6",
        intro = "Your own sounds, Doom Winds for 12.2 and fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "My sounds",
                    desc = "Add your own sound files from any sound list." },
                { title = "Doom Winds on 12.2",
                    desc = "Follows the new procs on the 12.2 client (experimental)." },
                { title = "Group assistant",
                    desc = "New Group assistant and Leader / assistant load rules." },
                { title = "Arc Procs",
                    desc = "Make icons, bars or both." },
            } },
            { header = "Improvements", items = {
                { title = "/aa",
                    desc = "Opens Arc Auras." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Doom Winds",
                    desc = "Partial Maelstrom Weapon spends now count." },
                { title = "Stack bars",
                    desc = "No longer flash full when the buff comes back." },
                { title = "Aura Groups",
                    desc = "Always-shown texts show in packed groups, and one-row groups stay one row." },
                { title = "Aura sounds",
                    desc = "Play for every unit the icon watches." },
                { title = "Pick an aura",
                    desc = "Opens in front of the settings window." },
            } },
        },
    },
    {
        version = "3.4.5.a",
        intro = "A possible fix for item counts.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Item counts",
                    desc = "A possible fix for item icons whose count could fall behind your bags." },
            } },
        },
    },
    {
        version = "3.4.5",
        intro = "Trinket rules that can ask for a class, talents, a place and more, and trinket buttons for your action bars.",
        sections = {
            { header = "New Features", items = {
                { title = "And lines on trinkets",
                    desc = "Add up to four And lines to a trinket's rule, such as only in a dungeon, only for a class or talents, or only while mounted." },
                { title = "Trinket buttons for your bars",
                    desc = "Put a button on your action bar that uses whatever trinket is in slot 1 or slot 2." },
            } },
            { header = "Improvements", items = {
                { title = "Any time for use trinkets",
                    desc = "A use trinket can now go on any time, not only when it is ready." },
            } },
        },
    },
    {
        version = "3.4.4.a",
        intro = "Patterned bar borders that meet the bar, proc glows that go out on time and sounds for icons in Aura Groups.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Patterned bar borders",
                    desc = "The border's line now meets the bar with no empty space, for every built-in border at any thickness." },
                { title = "Proc glow",
                    desc = "A proc glow now goes out when the proc ends, such as Lightning Bolt with Tempest." },
                { title = "Aura sounds in Aura Groups",
                    desc = "Icons inside an Aura Group that packs its icons play their sounds again." },
            } },
        },
    },
    {
        version = "3.4.4",
        intro = "Trinkets that go on by place, a faster settings search that finds everything and new group pictures in the Add window.",
        sections = {
            { header = "New Features", items = {
                { title = "Trinket places",
                    desc = "A trinket can go on only in a raid, dungeon, battleground, arena or boss fight, or only in the dungeons, raids and places you pick." },
                { title = "Trinket copies",
                    desc = "Copy a trinket's card to give the same trinket other rules and another spot in its slot's list." },
                { title = "Swapping tab on slot icons",
                    desc = "A Smart Trinket Group's slot and bag trinket icons have a Swapping tab with their slot's list." },
            } },
            { header = "Improvements", items = {
                { title = "Settings search",
                    desc = "Typing no longer drops your frame rate, and it finds every option, even for things you have not made yet." },
                { title = "Add window",
                    desc = "Group cards show what each group holds, such as rows of bars for Bar Groups and trinkets for the Smart Trinket Group." },
                { title = "Smart Trinket names",
                    desc = "Trinket Group is now Smart Trinket Group, and Smart Trinket is now Smart Trinket Icon." },
                { title = "Defaults page",
                    desc = "Shows the looks only some items have, such as rune recharge, the swing bar's off-hand and texture fills." },
            } },
        },
    },
    {
        version = "3.4.3",
        intro = "Smart Trinket, trinket sequences, Banded stack bars and group pets on aura icons.",
        sections = {
            { header = "New Features", items = {
                { title = "Smart Trinket",
                    desc = "One icon for a trinket slot that swaps in the next trinket of its list while yours cools down." },
                { title = "Trinket sequences",
                    desc = "Each Trinket Group slot is a list, and each trinket says when it goes on and how long it stays." },
                { title = "Trinket Display tab",
                    desc = "Pick how each slot's list shows on screen, with a badge on trinkets waiting in your bags." },
                { title = "Trinket swapping key",
                    desc = "A key of your choice turns swapping on and off." },
                { title = "Banded bar",
                    desc = "A new aura stack bar style that colours sections of one bar, such as stacks 1 to 3 yellow." },
                { title = "Group pets",
                    desc = "Aura icons can watch your group's pets, so a Prayer of Mending on a pet still shows." },
            } },
            { header = "Improvements", items = {
                { title = "Trinket Group",
                    desc = "Slots can swap on their own or only on clicks, be removed, and show what each trinket is doing." },
                { title = "Trinket Group",
                    desc = "New groups start empty, and trinkets swap while the options window is open." },
                { title = "Autocast glow",
                    desc = "Autocast on aura icons such as Well Fed now matches the other icons." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Segmented stack bars",
                    desc = "Segments now draw like custom bars, with see-through gaps and nothing floating while empty." },
                { title = "Trinket swapping",
                    desc = "A trinket put on while cooling down stays on, and using one starts its swap right away." },
                { title = "Ready glow",
                    desc = "Passive trinkets no longer glow as ready." },
            } },
        },
    },
    {
        version = "3.4.2.a",
        intro = "See-through pip backgrounds, and the essence recharge countdown is back.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Pip background",
                    desc = "Lowering a pip's background opacity now shows what is behind the bar instead of turning the border colour, on square, circle and diamond pips." },
                { title = "Essence recharge text",
                    desc = "On retail, the Evoker essence recharge text counts down again, in and out of combat, on pips and bars, and picks up haste gained mid-fight from the next point." },
            } },
        },
    },
    {
        version = "3.4.2",
        intro = "Load Conditions you can see and edit in bulk, a reworked Trinket Group, segmented stack bars, and bar fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Load Conditions",
                    desc = "Classes and specs are now icons you click, a class's talent tree opens right in the tab, and a group or icon shows which classes its layout already leaves out and offers to add one." },
                { title = "Edit many at once",
                    desc = "A layout's Load Conditions tab lists everything inside it, so you can copy, turn on or clear their rules together, and it flags anything that can never load." },
                { title = "Trinket Group",
                    desc = "Its slots and bag trinkets are now icons you style like any other, Swapping shows what each slot wears and what goes on next, and a trinket can go on while you are mounted, swimming or resting." },
                { title = "Segmented stack bars",
                    desc = "An aura stack bar can show one segment per stack with a gap between them, and Arc UI's segmented bars import that way." },
                { title = "Glow at a stack count",
                    desc = "A bar's glow can light from a stack count you pick." },
                { title = "The whole raid",
                    desc = "An aura icon's units can now include your whole raid, such as your Prayer of Mending on everyone." },
            } },
            { header = "Improvements", items = {
                { title = "Switched-off items",
                    desc = "Anything set to never load is marked Off in the sidebar and its editor, with a button to turn it back on." },
                { title = "Arc UI import",
                    desc = "Profiles you were not using come in as their own switched-off layout instead of mixed into your character's." },
                { title = "Trinket Group layout",
                    desc = "Stack the slots down, move or drag the bag row, add a trinket by its item ID, and hide passive trinkets in the slots, the bags or both." },
                { title = "Text size",
                    desc = "A new Scale text with icon size switch under Text lets an icon's texts keep the exact size you set." },
                { title = "Longer time-left glows",
                    desc = "Glow and show times now go up to an hour, so a 30-minute food buff can warn at 10 minutes." },
                { title = "Button order",
                    desc = "Import, Add and other buttons that make something now sit at the right, with Remove, Delete and Undo on the left." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Bar texture",
                    desc = "The Bar texture option is back under Appearance > Fill on every bar." },
                { title = "Anchor lists",
                    desc = "A bar anchored through a list skips a bar hidden by its load conditions, so switching forms leaves no gap." },
                { title = "Autocast glow",
                    desc = "Autocast on aura icons stays on the icon's edge, like on weapon enchant icons." },
                { title = "Editing aura icons",
                    desc = "Changing an aura icon's unit or type over and over no longer builds up extra frames." },
            } },
        },
    },
    {
        version = "3.4.1",
        intro = "Triggers on any spell or aura, a rebuilt Tracking tab for cooldown icons, a new Modules page, a cleaner Load Conditions tab, and prepared for patch 12.2.",
        sections = {
            { header = "New Features", items = {
                { title = "Spell and aura triggers",
                    desc = "An item's Effects tab can now glow, grey out, tint, fade or play a sound when another spell is ready or on cooldown, or when any aura is up or missing, and bars get them too." },
                { title = "While",
                    desc = "A While trigger changes an item's look while a condition holds, such as in combat or mounted; your Fade when rules moved into it and look the same." },
                { title = "Custom Code",
                    desc = "Load Conditions can run your own Lua to decide when an item shows, and imported code arrives switched off." },
                { title = "Aura parts",
                    desc = "An aura on a cooldown icon shows its time, stacks, swipe and glow as separate effects, so it can show just the buff's stacks over the cooldown." },
                { title = "Modules page",
                    desc = "The sidebar switches between your layouts and your modules, and every module sits on one page split into Enabled and Disabled." },
                { title = "Pin a module",
                    desc = "A pinned module stays one click away in the sidebar and in the game's addon menu." },
            } },
            { header = "Improvements", items = {
                { title = "Patch 12.2",
                    desc = "Charge looks, charge bars, the Vengeance soul fragments bar, the incoming mana glow, the Cooldown Manager Bar and anything pinned to a Cooldown Manager icon are ready for patch 12.2's new rules." },
                { title = "Tracking tab",
                    desc = "A cooldown icon's spells and its aura are now two short lists, each with one field to add by name or ID." },
                { title = "An aura's own unit",
                    desc = "Each aura on a cooldown icon can have its own type, unit and caster, so one icon can show your buff or a debuff on your target." },
                { title = "Charges and stacks apart",
                    desc = "Adding an aura to a charge spell gives the charge count its own spot, clear of the aura's stacks." },
                { title = "Load Conditions tab",
                    desc = "It now reads as one sentence on top and lists only the rules in use; add more from its menus." },
                { title = "Module icons",
                    desc = "Every module wears its own icon, and modules that also come as their own addon wear that addon's logo." },
                { title = "Modules as their own addon",
                    desc = "When Kick Assist or Arc Pings runs as its own addon, its module says so and opens that addon's options." },
                { title = "Green add buttons",
                    desc = "Add, New and Create buttons are green across the options window, and the Add window's Create sits at the bottom right." },
            } },
        },
    },
    {
        version = "3.4.0",
        intro = "An Aura Bar Group that packs your aura bars, layouts in the order you choose, and bar fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Aura Bar Group",
                    desc = "Add > Group > Aura Bar Group lines up your aura bars and closes the gaps as auras come and go." },
            } },
            { header = "Improvements", items = {
                { title = "Layout order",
                    desc = "Drag a layout up or down the sidebar to put it where you want, and it stays there on every character." },
                { title = "Weapon enchant glow",
                    desc = "A weapon enchant icon's glow can wait until little time is left on the enchant." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Cooldowns on patch 12.1.7",
                    desc = "Cooldown icons, cooldown bars, spell texts and pictures, reminders and bar glows show Ready, On cooldown and Recharging again, with their swipes, charge counts and grey-out, and the Lua errors are gone." },
                { title = "Totems",
                    desc = "Totem icons show your totem while it is out and clear when it ends, with no Lua error when a totem drops." },
                { title = "Kick Assist",
                    desc = "The interrupt alert plays again while your interrupt is ready." },
                { title = "Button glow",
                    desc = "The Button glow style no longer throws a stream of Lua errors in combat on patch 12.1.7." },
                { title = "Cooldown bars",
                    desc = "The GCD tracker bar shows in combat again, and a charge spell's bar shows it on cooldown as soon as its last charge is spent." },
                { title = "Glows trigger",
                    desc = "A bar's Glows trigger now has Remove trigger, which takes all its glows off in one go." },
                { title = "Bar Effects tab",
                    desc = "The titles in a trigger's card no longer sit on top of its options, and the card stretches across the tab when it holds a glow." },
                { title = "Bar Groups",
                    desc = "Dragging a bar onto a Bar Group in the sidebar now puts it in, and dragging it onto its layout takes it out." },
                { title = "Bar borders",
                    desc = "A patterned border style on a bar now shows round the bar instead of covering its fill." },
                { title = "Autocast glow",
                    desc = "An autocast glow on a Missing look no longer shows dark squares round its sparkles." },
            } },
        },
    },
    {
        version = "3.3.9",
        intro = "A Trinket Group, trigger copying, charge counts that change color, and bars you can drag into Bar Groups.",
        sections = {
            { header = "New Features", items = {
                { title = "Trinket Group",
                    desc = "A new group shows your two trinket slots and the bag trinkets you pick: click one to wear it, or let it swap in on its own when the worn one is on cooldown." },
                { title = "Copy a trigger",
                    desc = "Copy to... on a trigger gives its effects to the icons you tick, and Undo puts them back." },
                { title = "Color by charges",
                    desc = "A charge spell's count can now change color with the charges you have." },
            } },
            { header = "Improvements", items = {
                { title = "Drag bars into Bar Groups",
                    desc = "With the options open, drag a bar onto a Bar Group to put it in, within it to move it, or away to free it." },
                { title = "Aura length",
                    desc = "Seconds thresholds now ask for the aura's full length and fill it in from the spell's tooltip." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Aura timers",
                    desc = "An aura icon's time left now uses the same font as a spell icon's." },
            } },
        },
    },
    {
        version = "3.3.8",
        intro = "Combined triggers, glows and sounds for every trigger, and proc glows that keep up with a spell that turns into another.",
        sections = {
            { header = "New Features", items = {
                { title = "Combined triggers",
                    desc = "A spell's trigger on Effects can wait for several things at once, such as Ice Barrier ready and its shield down." },
                { title = "Saber sounds",
                    desc = "Three new sounds: Saber Ignite, Swing and Clash." },
            } },
            { header = "Improvements", items = {
                { title = "Effects for every trigger",
                    desc = "Triggers such as Out of stock or Can't use it can now glow and play a sound, and Aura missing can change the border and art." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Proc glows",
                    desc = "A spell that turns into another with its proc, such as Heart Strike into Vampiric Strike, now glows right away." },
                { title = "Sounds and textures",
                    desc = "Sounds, textures, texts and wheels are no longer called bars in the panel and in import messages." },
            } },
        },
    },
    {
        version = "3.3.7",
        intro = "Bar Groups that close their gaps, level and zone load rules, and a move mode that shows every item.",
        sections = {
            { header = "New Features", items = {
                { title = "Bar Groups",
                    desc = "Add > Group > Bar Group puts your bars in a line that closes the gaps as they come and go: cooldown, timer, totem and swing bars, in combat too. Grow down, up, left or right, lying or standing bars, with the same Dynamic options as icon groups." },
                { title = "Level and Zone load rules",
                    desc = "Load Conditions can now limit an item to a range of levels, and to zones you list or away from them. Add current zone picks where you stand." },
            } },
            { header = "Improvements", items = {
                { title = "Move layouts",
                    desc = "Right-clicking the minimap button now shows every icon and bar in its spot inside a box that wraps the whole layout, even ones that are hidden right now." },
            } },
        },
    },
    {
        version = "3.3.6",
        intro = "Count text for reagents and items, time left colors on stack bars, and a new look for the bar Effects tab.",
        sections = {
            { header = "New Features", items = {
                { title = "Count text",
                    desc = "A spell icon can show a count: how many casts its reagents allow, or any item by its ID. Text > Stacks > Count text." },
                { title = "Time left on stack bars",
                    desc = "An aura stack bar can also color by time left: a time step it is under wins over the stack colors, so low stacks or a running-out buff both show." },
            } },
            { header = "Improvements", items = {
                { title = "Bar Effects tab",
                    desc = "Works like the icon Effects tab: each trigger in the list shows a small picture of how it paints the bar, its effects sit on tabs with + Add effect, and on an aura stack bar arrows pick whether Time left or Stacks wins." },
                { title = "Red remove buttons",
                    desc = "Remove trigger and the other remove buttons on both Effects tabs are red, so they stand apart." },
                { title = "Gain in percent",
                    desc = "Find upgrades and item tooltips can show a gain as a percent of the piece you wear; no simulator needed. Turn it on for tooltips under Gear value in tooltips." },
                { title = "Fonts",
                    desc = "Fonts from media addons and the options window's own font load more reliably on the first login after starting the game." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Bar editor",
                    desc = "A thin blue strip no longer stays on other tabs after picking a trigger on Effects." },
                { title = "Find upgrades",
                    desc = "Lists every upgrade on the auction house: gear read early in a big search, or valued on a scale ticked afterwards, was left out. A single slot also searches in a second or two." },
                { title = "Minimap button",
                    desc = "Minimap addons now list, place and fade the Arc Auras button like the others, and it stays on a square minimap after a reload." },
                { title = "Minimap button drag",
                    desc = "The minimap button drags again without an error." },
            } },
        },
    },
    {
        version = "3.3.5",
        intro = "More triggers for the aura on a cooldown icon, its cooldown text over the aura, swipe and border effects, gear goals and upgrades from the auction house.",
        sections = {
            { header = "New Features", items = {
                { title = "Aura missing on cooldown icons",
                    desc = "A spell, item or trinket icon with an aura on it can fade, tint, glow or play a sound while that aura is missing, so a spell can glow while your target lacks your debuff." },
                { title = "Aura sounds on cooldown icons",
                    desc = "The aura on a cooldown icon can play a sound when it appears, gains a stack or drops." },
                { title = "Swipe and Border effects",
                    desc = "Effects > + Add effect can change an aura's swipe and its border color while the aura is up, on aura icons and cooldown icons." },
                { title = "Four glows",
                    desc = "The aura on a cooldown icon has four glows, as an aura icon does." },
                { title = "Cooldown text over the aura",
                    desc = "A cooldown icon with an aura on it can show its cooldown's number at a spot of its own, over the aura too, so the aura's time and the cooldown show at once." },
                { title = "Charges at their own spot",
                    desc = "A charge spell with an aura on it can show its charges apart from the aura's stack count." },
                { title = "Gear goals",
                    desc = "Each Gear Value scale can carry goals (critical strike, haste, mastery, versatility): set what your gear should give, see how close your worn gear is, and the stat stops counting once you reach it. Goals travel with the scale's export, and tooltips can show them." },
                { title = "Effects and set bonuses",
                    desc = "A Gear Value scale can count an item's special effect or a set bonus: add the item or the set, then type its value or let it be read." },
                { title = "Find upgrades",
                    desc = "With Gear Value on, the auction house gets a Find Upgrades tab: pick your scales and slots, and it lists only the gear that beats what you wear, best first, by points, DPS or DPS %." },
            } },
            { header = "Improvements", items = {
                { title = "Gear Value page",
                    desc = "Pick at the top which scales your tooltips show; below it, a scale editor with Weights, Goals and Extras tabs beside the preview." },
                { title = "Gear Value import",
                    desc = "Paste one or more weights strings at once; a scale with the same name is updated in place, goals included." },
            } },
        },
    },
    {
        version = "3.3.4",
        intro = "Pick which aura an icon shows when several are up, and a trigger for each aura.",
        sections = {
            { header = "New Features", items = {
                { title = "When several are up",
                    desc = "An icon that lists several auras can pick which one shows while more than one is up: the first one up, the newest, by time left, or in list order, where the first aura listed always wins." },
                { title = "A trigger for each aura",
                    desc = "In list order, Effects > + Add a trigger also offers a trigger for each listed aura, each with its own glow." },
            } },
        },
    },
    {
        version = "3.3.3",
        intro = "A count of your totems out, aura tooltips, rounding per group, more ring thicknesses and Arc UI import fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Totems out",
                    desc = "A totem icon or totem bar set to Which one: Any shows how many of its totems are out. Icons can change their look at a count, and bars can color by it under Effects > Stacks." },
            } },
            { header = "Improvements", items = {
                { title = "Aura tooltips",
                    desc = "Aura icons and Aura Groups show the aura's own tooltip on hover, Close gaps included. It follows your Show tooltip setting." },
                { title = "Show tooltip",
                    desc = "Now on an icon's Tracking tab and a group's Appearance > Icons, so one group or icon can show tooltips, hide them, or show them only while the options window is open." },
                { title = "Round timer numbers per group",
                    desc = "A group can round its icons' timers up or down (Appearance > Icons > Timers). An icon can still pick its own." },
                { title = "Ring thickness",
                    desc = "Rings come in seven thicknesses, from Extra thin to Thick." },
                { title = "Only on-use trinkets",
                    desc = "A passive trinket now dims while the options window is open, so you can see the option take effect." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Arc UI import",
                    desc = "Buffs watched on you and your target import as buffs, and custom tick values carry over on every bar." },
                { title = "Defaults page",
                    desc = "A font set there now reaches icons brought in from Arc UI, and Change them too now also changes icons and bars that hold their own value for that row, such as a keybind size." },
                { title = "Texture timers",
                    desc = "A texture's countdown follows a new rounding right away." },
                { title = "Fonts",
                    desc = "A font from another addon now shows on every icon and bar, even when it loads late." },
                { title = "Missing glows",
                    desc = "A glow shown while the aura is missing now has its own Strata and Level, so it can sit above other frames." },
                { title = "Aura over a spell",
                    desc = "A spell icon that shows an aura no longer blinks out for a moment when it comes off cooldown or the aura procs." },
            } },
        },
    },
    {
        version = "3.3.2",
        intro = "Gear Value module, simpler totem tracking and a fix for the While freeze on bars.",
        sections = {
            { header = "New Features", items = {
                { title = "Gear Value",
                    desc = "A new module: gear tooltips show what an item is worth to stat weights you set, against what you wear. Set your own weights or paste a weights string from a simulator, and pick which scales show for each spec. Turn it on in Modules > Gear Value." },
            } },
            { header = "Improvements", items = {
                { title = "Follow the newest",
                    desc = "Totem icons, totem bars and aura icons that show their totem can move to the newest one when you cast again, as the Cooldown Manager does. It replaces Cooldown Manager sync, and icons set to it follow the newest." },
                { title = "Totem options on aura icons",
                    desc = "An aura icon set to show its totem first now has Which one, Counted by, Several from one cast and Wait for its slot." },
                { title = "Skip these items",
                    desc = "A trinket icon can skip trinkets by item ID: while one of them is worn in its slot, the icon hides." },
                { title = "Bar Effects tab",
                    desc = "A tidier While page and trigger list, and the state table on power bars sits in its own box." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Totem tracking",
                    desc = "A summon keeps its timer when you cast another spell, and totem bars follow a summon whose time is extended, such as Dreadstalkers with Summon Demonic Tyrant." },
                { title = "Effects: While",
                    desc = "Opening While on a bar, or ticking one of its conditions, no longer freezes the game." },
                { title = "Effects: While",
                    desc = "Remove trigger now removes a bar's While rules." },
            } },
            { header = "Removed", items = {
                { title = "Show from the cast",
                    desc = "Totem icons and bars now light when their totem lands." },
            } },
        },
    },
    {
        version = "3.3.1",
        intro = "Search finds more of the panel, and Show while equipped on the Tracking tab.",
        sections = {
            { header = "Improvements", items = {
                { title = "Search",
                    desc = "Finds options by the choices they show, such as While equipped, and names the effect they sit on." },
                { title = "Show while equipped",
                    desc = "Trinket and item icons now also have Show (While equipped, While in stock) on their Tracking tab." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Bar fonts",
                    desc = "A bar text's font no longer falls back to the game's font on the first character you log in after starting the game." },
                { title = "Totem bars",
                    desc = "The countdown now shows in combat." },
            } },
        },
    },
    {
        version = "3.3.0",
        intro = "A new Add New window, and bars get the Effects tab.",
        sections = {
            { header = "New Features", items = {
                { title = "Add New window",
                    desc = "Every kind is now a button with a picture, sorted into Icons, Bars, Groups, Text and Textures, Wheels and Sounds. Your class's ready-made icons and bars sit on a line at the top, and Spell and Aura show them as you fill in the form. Pick another class's with Ready-mades for in the title bar." },
                { title = "Classic view",
                    desc = "Prefer the old window? Classic view in its title bar brings back the tabs and dropdowns, and it stays that way until you pick New view." },
                { title = "Effects tab on bars",
                    desc = "Every bar now has the Effects tab icons have, in place of Conditions. Colors by stacks, time left, health, points and distance, glows, fades and hides are triggers in one list, each with its own steps. Your saved colors carry over." },
                { title = "Colors by stacks on Custom Bars",
                    desc = "A Custom Bar in stack mode can now change color at a stack count." },
                { title = "Fill color while",
                    desc = "A While trigger can now change a bar's fill color while its condition holds, on every bar except aura bars." },
            } },
            { header = "Improvements", items = {
                { title = "Blizzard's Bar",
                    desc = "Its settings are now under Appearance > Size & Frame." },
                { title = "Remove trigger",
                    desc = "Removing a trigger that holds rows of colors asks first." },
            } },
        },
    },
    {
        version = "3.2.9",
        intro = "Show the icon at a stack count, and fixes for Effects and totem timers.",
        sections = {
            { header = "Improvements", items = {
                { title = "Show the icon",
                    desc = "On a spell icon whose aura shows only its glows, a Stacks at a count trigger can now show the icon at that count. Find it in the trigger's Look." },
            } },
            { header = "Bug Fixes", items = {
                { title = "+ Add effect",
                    desc = "Stacks and Charges at a count triggers can add a Look after a Glow, and + Add effect always adds to the trigger on screen." },
                { title = "Totem timers",
                    desc = "A spell that summons nothing, like Ruination, no longer takes the timer of a summon cast right after it, like Call Dreadstalkers." },
            } },
        },
    },
    {
        version = "3.2.8",
        intro = "Aura groups for your party and raid that you can click to dispel, and automatic combat logging.",
        sections = {
            { header = "New Features", items = {
                { title = "Party and raid auras",
                    desc = "An All auras on a unit group can now watch Any party member, Party 1 to 4 or Any raid member, with the same debuff type filters you use on yourself." },
                { title = "Click the icons",
                    desc = "On those groups, the new Members tab lets a click target that player or cast your dispel on them. Pick what Left click and Right click do." },
                { title = "On each party frame",
                    desc = "The Members tab can also place each player's auras on their own party or raid frame, on the side you choose." },
                { title = "Auto Combat Log",
                    desc = "Logs combat in the dungeons and raids you pick, and asks first if you want it to. Turn it on in Modules > Auto Combat Log." },
            } },
            { header = "Improvements", items = {
                { title = "Delete buttons",
                    desc = "Delete buttons in the panel are now red." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Expressway font",
                    desc = "Bar texts and the panel now show Expressway when another addon has already loaded it, instead of falling back to the default font." },
            } },
        },
    },
    {
        version = "3.2.7",
        intro = "Tighter countdown text, charge spells that grey out on time, and a fix for the trinket Empty slot effect.",
        sections = {
            { header = "Improvements", items = {
                { title = "Space before units",
                    desc = "Countdowns now read 3m instead of 3 m, like the game's own cooldown numbers. Settings > Timers > Space before units sets how many spaces go between the number and its unit, for every icon, bar and text, and each icon can pick its own under Text > Duration." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Last charge",
                    desc = "A spell with charges now greys out as soon as its last charge is spent, instead of a second or two later (Lava Burst, Healing Stream Totem and others)." },
                { title = "Skip short locks",
                    desc = "Now off by default, since it only suits spells with a short lock after each cast. Shimmer players can turn it on in the icon's Tracking tab." },
                { title = "Empty slot effect",
                    desc = "Show on a trinket's Empty slot effect now works the right way round: pick Always or While equipped. An item's Out of stock effect gets the same choices as its Tracking tab." },
            } },
        },
    },
    {
        version = "3.2.6",
        intro = "Stack counts on cooldown icons and an order for effects.",
        sections = {
            { header = "New Features", items = {
                { title = "Stacks on cooldown icons",
                    desc = "A spell, item or trinket icon that also tracks an aura can now show, hide, dim or glow at a stack count of that aura: Icon > Effects > + Add > Stacks at a count." },
                { title = "Several stack counts",
                    desc = "An icon can hold up to three Stacks at a count effects, each with its own range and look, for example a glow at 5 stacks and a dim below 3." },
                { title = "Effects order",
                    desc = "On spell, item and trinket icons the Effects list now has arrows: the higher effect wins while both hold, for opacity and grey out." },
                { title = "Only its glows",
                    desc = "A spell icon tracking an aura can keep its own look and cooldown while the aura is up and show only the aura's glows: Tracking > On this icon > While the aura is up, show." },
            } },
            { header = "Improvements", items = {
                { title = "Stacks effect",
                    desc = "When Stacks at a count cannot work on an icon, it now shows in red in + Add with the reason, instead of being missing." },
            } },
        },
    },
    {
        version = "3.2.5",
        intro = "Trinket icons show an empty trinket slot instead of a question mark, and can dim while nothing is equipped.",
        sections = {
            { header = "Improvements", items = {
                { title = "Empty trinket slot",
                    desc = "A trinket icon with no trinket equipped now shows the empty trinket slot instead of a question mark." },
                { title = "Empty slot effect",
                    desc = "A trinket icon can change its opacity, grey out or take a tint while nothing is equipped: Icon > Effects > + Add > Empty slot." },
            } },
        },
    },
    {
        version = "3.2.4",
        intro = "Your own art for empty totem slots, smoother aura swipes and the Expressway font fixed.",
        sections = {
            { header = "New Features", items = {
                { title = "Empty slot art",
                    desc = "A totem slot icon can show any icon of your own while its slot is empty: Icon > Look > Art > Empty slot art > Custom." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Aura swipe",
                    desc = "The swipe on aura icons now has a smooth edge, like spell cooldowns." },
                { title = "Expressway font",
                    desc = "Bar texts and the panel now show Expressway when it is picked, instead of falling back to the default font." },
            } },
        },
    },
    {
        version = "3.2.3",
        intro = "An update for WoW Forever only; nothing changes on retail.",
        sections = {
        },
    },
    {
        version = "3.2.2",
        intro = "An update for WoW Forever only; nothing changes on retail.",
        sections = {
        },
    },
    {
        version = "3.2.1",
        intro = "Your castbar can give each spell its own look.",
        sections = {
            { header = "New Features", items = {
                { title = "Per Spell castbar looks",
                    desc = "Your castbar can give any of your spells its own color, texture and ticks (Castbar > Per Spell)." },
            } },
            { header = "Improvements", items = {
                { title = "Arc UI import",
                    desc = "Spell overrides on your Arc UI castbar come over as Per Spell looks." },
            } },
        },
    },
    {
        version = "3.2.0",
        intro = "A login freeze with Arc UI fixed, and out-of-range looks that work on their own.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Freeze at login with Arc UI",
                    desc = "A totem icon set to Cooldown Manager sync no longer freezes the game when Arc UI also shows that Cooldown Manager icon." },
                { title = "Out of range",
                    desc = "The out-of-range shadow, grey-out, opacity, glow and own looks now show without the out-of-range tint switched on." },
            } },
        },
    },
    {
        version = "3.1.9",
        intro = "A Call Dreadstalkers fix.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Call Dreadstalkers",
                    desc = "When the Dreadstalkers leave, the totem icon no longer switches over to the Charhound's last seconds." },
            } },
        },
    },
    {
        version = "3.1.8",
        intro = "Pick which summon a totem icon follows, and a Call Dreadstalkers fix.",
        sections = {
            { header = "Improvements", items = {
                { title = "Several from one cast",
                    desc = "When one cast summons more than one, totem tracking can follow the first or the last summoned, or sync with the Cooldown Manager's icon and hide it." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Call Dreadstalkers",
                    desc = "The totem icon always follows the Dreadstalkers, never the Charhound summoned with them." },
            } },
        },
    },
    {
        version = "3.1.7",
        intro = "Clearer option names, percent signs, a Reincarnation template for Shamans, and an Export selection fix.",
        sections = {
            { header = "Improvements", items = {
                { title = "Shorter option names",
                    desc = "Rows inside a text's box no longer repeat its name (Font, not Duration text font)." },
                { title = "Percent boxes",
                    desc = "Sliders that set a percent show the % sign." },
                { title = "Clearer sizes",
                    desc = "An icon's Width and Height say what 0 does: the group's size, or 36 for an icon outside a group." },
                { title = "Reincarnation template",
                    desc = "Shamans get a Reincarnation square in Add > Spell Cooldown that tracks the ID its cooldown really runs on, so the icon shows it right after you come back." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Export selection",
                    desc = "Opens the Export tab with the string ready, whatever tab you had open." },
                { title = "Defaults page",
                    desc = "The line about icons that keep their own value no longer gets cut off." },
            } },
        },
    },
    {
        version = "3.1.6",
        intro = "Pick what you import from the Cooldown Manager, and fixes for totem icons and glows.",
        sections = {
            { header = "New Features", items = {
                { title = "Pick what you import from the Cooldown Manager",
                    desc = "From Cooldown Manager now opens a window where you tick the spells and buffs you want, and choose Aura or Totem only for each Tracked Buff." },
            } },
            { header = "Improvements", items = {
                { title = "Smooth window dragging",
                    desc = "Text and borders no longer jitter while you drag or resize a window. Thanks Laxx for the assist!" },
            } },
            { header = "Bug Fixes", items = {
                { title = "Totem icons",
                    desc = "Call Dreadstalkers shows the Dreadstalkers again, not the Charhound, and Summon Demonic Tyrant extends it." },
                { title = "Glows",
                    desc = "Unticking a glow no longer locks its options; you can tick it back on." },
            } },
        },
    },
    {
        version = "3.1.5",
        intro = "Stealth and dead-target looks, an active border, and performance and bug fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Own looks: Stealthed and Target is dead",
                    desc = "A look can wait on being stealthed, or on your target being dead (a finisher greyed on a corpse)." },
                { title = "Active border",
                    desc = "The border takes its own color while the aura is up, a skin's border too." },
            } },
            { header = "Improvements", items = {
                { title = "Performance",
                    desc = "Arc Auras does less work in the background." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Bug fixes",
                    desc = "General fixes, including issues around cutscenes." },
            } },
        },
    },
    {
        version = "3.1.4",
        intro = "Ring bars, the aura picker for bars, and an Add window that always fits.",
        sections = {
            { header = "New Features", items = {
                { title = "Ring bars",
                    desc = "Aura and cooldown bars can be a ring that drains around, with its own thickness, start and border." },
                { title = "Aura picker for bars",
                    desc = "Aura bars get the same Cooldown Manager squares as aura icons when you make them." },
            } },
            { header = "Improvements", items = {
                { title = "Aura picker",
                    desc = "Folds after you pick an aura; click its title to open it again." },
                { title = "Aura bars with several IDs",
                    desc = "The Tracking tab shows and edits every ID the bar tracks." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Add window",
                    desc = "The form no longer runs out of the window under a long aura list." },
                { title = "Texture rings",
                    desc = "A texture shown as a ring now goes all the way around." },
                { title = "Big setups",
                    desc = "Importing several characters from Arc UI, or keeping layouts for many characters, no longer slows the game to a crawl: each character only builds what it can load." },
                { title = "Graphics memory",
                    desc = "Icons, glows and bars that are not on screen no longer hold on to graphics memory." },
            } },
        },
    },
    {
        version = "3.1.3",
        intro = "Arc Pings and Kick Assist modules, Custom Icons in one place, items that show while equipped, and charge spell fixes.",
        sections = {
            { header = "New Features", items = {
                { title = "Arc Pings and Kick Assist",
                    desc = "Now modules on the Modules page, off until you switch them on; the Arc UI import brings their setup." },
                { title = "Show while equipped",
                    desc = "Item icons for trinkets and other gear can show only while worn (Arc UI's Hide when unequipped imports as this)." },
                { title = "Import groups only",
                    desc = "The Arc UI import can bring your layouts and groups in empty." },
                { title = "Flip a draining texture",
                    desc = "A texture shown as a fill can be flipped and still drain." },
            } },
            { header = "Improvements", items = {
                { title = "Custom Icons",
                    desc = "Everything now lives in Tracking: Rules, Timer and active, Icon, and On the icon. The Triggers tab is gone." },
                { title = "Buff groups from Arc UI",
                    desc = "Arc UI buff groups that close their gaps import as Aura Groups." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Short charge locks",
                    desc = "Spells like Shimmer no longer grey out after each cast and show their recharge timer." },
                { title = "Proc charges",
                    desc = "Crash Lightning and Stormstrike show ready, with the action bar's charge count, when a proc gives a charge." },
                { title = "Ignore spell overrides",
                    desc = "The icon keeps its own picture (Blink with Shimmer talented)." },
                { title = "Custom Icons",
                    desc = "Effects names the active state after Active while." },
                { title = "Flip on a draining texture",
                    desc = "The Flip rows now show while a texture is set to drain." },
            } },
        },
    },
    {
        version = "3.1.2",
        intro = "A 0 at no stacks, Clear anchors, solid cooldown bars, and trinket icons that keep their picture in raids.",
        sections = {
            { header = "New Features", items = {
                { title = "Show 0 at no stacks",
                    desc = "Aura icons (Text > Stacks > Show count at 0 stacks) and aura bars (turn off Stack hides at zero) can show a 0 in the stack count's place while the aura is missing." },
                { title = "Clear anchors",
                    desc = "Edit on screen has a Clear anchors button: every item in the layout lets go of its anchor and stays where it is. Undo brings them back." },
                { title = "Solid cooldown bars",
                    desc = "A cooldown bar's fill can be solid while on cooldown and empty when ready, with no draining." },
                { title = "Cast bar icon between casts",
                    desc = "A cast bar can fill its icon box with the bar's background between casts, so an always-shown bar reads as one block." },
            } },
            { header = "Improvements", items = {
                { title = "Anchor list",
                    desc = "The anchor list leaves out groups, bars and icons of layouts that don't load on this character." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Trinket and item icons while their buff is up",
                    desc = "They show the buff's picture with its timer, so a question mark no longer appears after a loading screen or in a raid. A custom Active icon still shows instead." },
                { title = "Bar glows while an aura is missing",
                    desc = "A bar's \"While the aura is missing\" glow now shows at the bar's opacity, and still goes away while the aura is up after the bar was hidden and shown again." },
            } },
        },
    },
    {
        version = "3.1.1",
        intro = "A new Effects tab, looks at a stack or charge count, Arc Procs on New Layout and empowered casts.",
        sections = {
            { header = "New Features", items = {
                { title = "Effects tab",
                    desc = "The Conditions tab on icons is now Effects: your triggers in a list down the left, each with a small preview of how the icon looks then, and the picked trigger's effects beside it. + Add a trigger brings in another." },
                { title = "Stacks and charges at a count",
                    desc = "An aura icon can hide, fade, grey, tint or glow at a stack count, and a charge spell at a charge count, for example at 5 or more stacks or at 1 charge or fewer." },
                { title = "Arc Procs on New Layout",
                    desc = "New Layout has an Arc Procs card: tick the procs your class can use and get a layout with them ready to go." },
                { title = "Empowered casts",
                    desc = "The player cast bar shows empowered casts like Fire Breath and Soar, with a divider at each stage and optional stage colors." },
            } },
            { header = "Improvements", items = {
                { title = "Performance",
                    desc = "Aura icons and layout changes use less CPU." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Masque skins on Missing-only icons",
                    desc = "A Masque skin's border now hides with the icon while the aura is up." },
                { title = "Glows on round Masque skins",
                    desc = "A glow now sits around a round skin's border instead of over the icon." },
                { title = "Crafting on the cast bar",
                    desc = "The player cast bar shows crafting casts." },
                { title = "Spoken alerts",
                    desc = "The Channel setting shows only for sound files, since spoken words always play at WoW's text to speech volume." },
                { title = "Cooldown numbers under an aura",
                    desc = "An icon showing its aura (a trinket's on-use buff, for example) no longer shows its own cooldown number next to the aura's timer when that number sits outside the icon." },
            } },
        },
    },
    {
        version = "3.1.0",
        intro = "Steadier aura stack bars, and item pictures that come in after a login.",
        sections = {
            { header = "Bug Fixes", items = {
                { title = "Aura stack bars in and out of combat",
                    desc = "A stack bar no longer blinks empty for a moment when you enter or leave combat or get stunned." },
                { title = "Ammo and item pictures after login",
                    desc = "Ammo, trinket and item icons show their item's picture after a login or loading screen, without opening the options panel." },
            } },
        },
    },
    {
        version = "3.0.9",
        intro = "Your attacks as triggers, totem and duration timers on the icon, and general performance optimization.",
        sections = {
            { header = "New Features", items = {
                { title = "Your attacks as triggers",
                    desc = "Custom Icons, Custom Bars and the Sound item can now react to your attacks on your target: dodged, parried, blocked, missed, a hit or a crit, listed under Your target." },
            } },
            { header = "Improvements", items = {
                { title = "Performance",
                    desc = "General performance optimization." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Totem and duration timers on icons",
                    desc = "A spell icon showing its totem or a set duration now runs that time on the icon itself, with no spell cooldown showing through it." },
                { title = "Totem time after combat",
                    desc = "A totem's time stays on its icon when combat ends while the totem is still up." },
                { title = "Trinket pictures",
                    desc = "Trinket icons no longer show a question mark after a loading screen or a hearthstone." },
                { title = "Minimap button",
                    desc = "The minimap button follows the edge of a square minimap." },
                { title = "Aura opacity on spell icons",
                    desc = "A spell icon showing an aura no longer applies its opacity twice." },
            } },
        },
    },
    {
        version = "3.0.8",
        intro = "Bars that anchor to one icon in a group.",
        sections = {
            { header = "New Features", items = {
                { title = "Anchor to one icon in a group",
                    desc = "Pick Frame now offers the icon under your cursor as well as its group: Shift-click takes the icon, and the bar stays on that icon wherever it moves." },
            } },
            { header = "Improvements", items = {
                { title = "Pick Frame button",
                    desc = "The little crosshair on each anchor row is now a plain Pick Frame button." },
            } },
        },
    },
    {
        version = "3.0.7",
        intro = "Cooldown icons that turn into their aura, a Gain Preview for resource bars, and Never load.",
        sections = {
            { header = "New Features", items = {
                { title = "Cooldown icons turn into their aura",
                    desc = "A spell, item or trinket icon set to show an aura now becomes that aura while it is up: the aura's picture and timer, with nothing of the cooldown underneath. Charges, keybind and your texts stay on top. Set its opacity while the aura is up to 0 to keep the cooldown and show just a glow." },
                { title = "Gain Preview",
                    desc = "A resource bar can show what a cast will add while you cast it, like Maelstrom from Lightning Bolt; it learns each spell from your first cast." },
                { title = "Never load",
                    desc = "Load Conditions starts with a Never load switch: keep an icon, bar, group or layout without loading it anywhere, until you untick it." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Buffs on icons that load once learned",
                    desc = "An aura icon set to load once learned now always shows when its buff is up, so set and trinket buffs no longer go missing for a whole fight." },
                { title = "Group lock",
                    desc = "Lock in place on a group now holds only the group itself; you can still rearrange, add and remove its icons by dragging." },
                { title = "Group icon row",
                    desc = "A group with many icons wraps its icon row onto more lines, so the + button never disappears." },
                { title = "Cost Preview",
                    desc = "Pressing another key mid-cast no longer hides the cost." },
            } },
        },
    },
    {
        version = "3.0.6",
        intro = "Totems and guardians: one icon each when several are out, and ones that land late.",
        sections = {
            { header = "New Features", items = {
                { title = "Which one",
                    desc = "A totem or guardian icon or bar following a spell can show the First, Second, Third or Fourth when several are out at once, counted by the totem slots in use or by the order they came out." },
                { title = "Show from the cast",
                    desc = "A totem or guardian icon or bar can light the moment you cast, timed from the cast, before it lands." },
            } },
            { header = "Improvements", items = {
                { title = "Translations",
                    desc = "A few tooltips and messages that stayed in English now show in your language." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Guardians that land late",
                    desc = "A guardian that appears a moment after your cast now lights its icon. Out of combat it needs nothing; in combat, set Wait for its slot on the Tracking tab." },
                { title = "Charges on icons showing an aura",
                    desc = "A spell icon that shows an aura on it keeps its charge count on top, over its glows, and its Stack text strata can be set there too." },
            } },
        },
    },
    {
        version = "3.0.5",
        intro = "Move texts by hand, pin any text, and Arc Proc texts.",
        sections = {
            { header = "New Features", items = {
                { title = "Drag on screen",
                    desc = "Move any icon or bar text by dragging it while the options are open; its X and Y follow. The switch sits right under each text's Y." },
                { title = "Arc Proc text",
                    desc = "Add New > Text > Arc Proc text shows an Arc Proc's deck, procs or proc chance anywhere on screen." },
            } },
            { header = "Improvements", items = {
                { title = "Text pins",
                    desc = "The duration text on icons and on cooldown, timer and enchant bars can be pinned to a frame, an action button or a Cooldown Manager icon, like the other texts." },
                { title = "Arc Proc icons",
                    desc = "No tooltip while the icon is click-through or its art is hidden; Tracking has a Tooltip on hover switch." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Duration text on a charge spell",
                    desc = "The recharge countdown starts the moment you cast instead of after the global cooldown." },
            } },
        },
    },
    {
        version = "3.0.4",
        intro = "Text strata, smoother imports, and fixes from player reports.",
        sections = {
            { header = "New Features", items = {
                { title = "Text strata",
                    desc = "Every text on icons and bars has its own strata setting, so a duration, charge count or custom text can draw over or under other frames." },
                { title = "Home",
                    desc = "Hide a layout from Home with its x; a line under My Layouts brings them back." },
            } },
            { header = "Improvements", items = {
                { title = "Big imports",
                    desc = "Importing a big layout shows a loading screen and no longer freezes the game." },
                { title = "Pasting import strings",
                    desc = "Pasting a big import string no longer freezes the game." },
                { title = "Item icons",
                    desc = "An item you can't use right now, like a Healthstone already used this fight, takes the Can't use it look, as the game's own buttons do." },
                { title = "Shorter tooltips",
                    desc = "Every tooltip in the options says what it does in a line or two." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Potions and Healthstones",
                    desc = "One used in combat shows its cooldown right away instead of looking ready until the fight ends." },
                { title = "Aura icon glow strata",
                    desc = "An aura icon's glow set to its own strata now draws there, in Dynamic groups too, so it can show above icons that cover its own." },
                { title = "Imported names",
                    desc = "Icons named after their spell show in your language, and names your game cannot draw get a readable name instead of boxes." },
                { title = "Arc UI import",
                    desc = "Vertical bars come in standing up, as Arc UI drew them." },
            } },
        },
    },
    {
        version = "3.0.3",
        intro = "Arc Auras in your language, all the way through.",
        sections = {
            { header = "Improvements", items = {
                { title = "Translations everywhere",
                    desc = "Popups, tooltips, notices and option descriptions show in your language too (German, Russian, Korean and Chinese), not just the main labels." },
                { title = "AddOns list",
                    desc = "Arc Auras describes itself in your language in the game's AddOns list." },
                { title = "Trinket buffs",
                    desc = "A trinket icon's buff follows the trinket you are wearing, also after a swap, the way the Cooldown Manager shows it." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Arc UI import",
                    desc = "Cooldown Manager icons styled in Arc UI only come over to the specs whose Cooldown Manager lists them." },
            } },
        },
    },
    {
        version = "3.0.2",
        intro = "Totem bars, more languages, and a smoother Arc UI import.",
        sections = {
            { header = "New Features", items = {
                { title = "Totem bars",
                    desc = "A new bar for the time left on one of your totems or guardians, picked by the spell that puts it down or by its slot." },
                { title = "More languages",
                    desc = "German, Russian and Chinese (Simplified and Traditional). Spanish, French, Italian and Portuguese can be translated by players on CurseForge." },
            } },
            { header = "Improvements", items = {
                { title = "Arc UI import",
                    desc = "Nothing comes pre-ticked: you pick what to bring over." },
                { title = "Imported bars",
                    desc = "Bars load on every character of their class by their own spec and talent settings, with a tick to keep them on one character." },
                { title = "Imported icons",
                    desc = "Cooldown Manager icons show their totem first, icons Arc UI hid behind a bar stay hidden, and totem bars come over as totem bars." },
                { title = "Delete buttons",
                    desc = "Every Delete button says what it deletes." },
                { title = "Pixel glows",
                    desc = "Aura icons and bars draw the same pixel glow as cooldown icons with the same settings." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Resource bar states",
                    desc = "Power states like \"at or above 90\" color the bar, its text, its points and its glows during fights, dungeons and raids too." },
                { title = "Stagger",
                    desc = "The stagger percent and stagger states follow your stagger, not the Stagger stat." },
                { title = "Arc UI import",
                    desc = "A one-row group no longer wraps to two rows, and the GCD swipe matches Arc UI." },
            } },
        },
    },
    {
        version = "3.0.1",
        intro = "Import from Arc UI (work in progress), bar skins, and shaped glows.",
        sections = {
            { header = "New Features", items = {
                { title = "Import from Arc UI (work in progress)",
                    desc = "Bring your Arc UI icons, groups and bars over (Import / Export > Arc UI)." },
                { title = "ArcUI ProcTracker moves in",
                    desc = "With ArcUI ProcTracker installed, Arc Auras asks at login which of its trackers to bring over, in the same places with the same looks." },
                { title = "Bar skins",
                    desc = "Save a bar's look as a skin and use it on any bar, switching by class, spec or talent." },
                { title = "Glows on shaped icons",
                    desc = "Glows take the shape of circle, diamond and hexagon icons." },
            } },
            { header = "Improvements", items = {
                { title = "Sliders",
                    desc = "Smoother dragging, with - and + steppers." },
                { title = "Faster options panel",
                    desc = "No more stutter on clicks." },
                { title = "Glow speed",
                    desc = "Ants and Proc glows have a Speed setting too." },
                { title = "Tidier sidebar",
                    desc = "Each layout lists + Add New first, then its groups, with bars and free icons in folds of their own." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Icons stay in place",
                    desc = "Icons in a group no longer move on their own after a login or spec change." },
                { title = "Glow fixes",
                    desc = "Glows on missing icons no longer get cut off, and button glows on masked icons run at the right speed." },
                { title = "Stack bar colors",
                    desc = "No more flash on the first stack or a new color after a reload." },
                { title = "Proc Tracker import",
                    desc = "\"Draw Behind Border\" glows keep their backing." },
                { title = "ArcUI ProcTracker move",
                    desc = "Trackers switched off in ArcUI ProcTracker show in the move window too, so you can bring them over for your other specs." },
            } },
        },
    },
    {
        version = "3.0.0",
        intro = "Cooldown Manager Bars, potion and healthstone templates, and texts you can pin to your own icons.",
        sections = {
            { header = "New Features", items = {
                { title = "Cooldown Manager Bar",
                    desc = "A new bar that copies one of the Cooldown Manager's Tracked Bars, timer and all, in your own look. Handy for timers no aura can track, like Crusading Strikes' swing timer." },
                { title = "Potion and healthstone templates",
                    desc = "Item icons offer Combat Potion, Health Potion and Healthstone templates. Each follows the one you last used, as the Cooldown Manager does." },
                { title = "Pin a text to your own icons",
                    desc = "A text can sit on any Arc Auras icon or bar, aura icons included. Pick it on screen." },
            } },
            { header = "Improvements", items = {
                { title = "Combat potion duration",
                    desc = "A combat potion icon shows how long your potion's buff has left, also when copied from the Cooldown Manager." },
                { title = "Masque",
                    desc = "Every group shows up in Masque, also ones in the Cooldown Manager look, and Masque Skins is on when Masque is installed." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Buffs copied as debuffs",
                    desc = "Copying your Cooldown Manager no longer turns some buffs, like Crash Lightning, into debuff icons." },
                { title = "Debuffs in Dynamic aura groups",
                    desc = "A debuff copied from the Cooldown Manager, like Flame Shock, now shows in a Dynamic aura group." },
                { title = "Dynamic aura groups after logging in",
                    desc = "Icons that load for a spec or talent no longer stay empty when you log in inside a dungeon or in combat." },
            } },
        },
    },
    {
        version = "2.9.0.a",
        intro = "Own looks for any state, and a fade setting for button glows.",
        sections = {
            { header = "New Features", items = {
                { title = "Own looks",
                    desc = "Give any state its own look while something is true, like Missing with no target or Ready in combat (Conditions > By State)." },
                { title = "Button glow fade out",
                    desc = "Set how long a button glow fades when it stops. By default it stops at once." },
            } },
            { header = "Improvements", items = {
                { title = "Adding an own look",
                    desc = "A green + right after a state's name adds one, instead of an extra row under every state." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Button glow on hidden icons",
                    desc = "A hidden icon no longer leaves its button glow fading behind." },
            } },
        },
    },
    {
        version = "2.8.0",
        intro = "Arc Auras in Korean, Custom Icons that show an aura and a cooldown, and No charges.",
        sections = {
            { header = "New Features", items = {
                { title = "Korean",
                    desc = "Arc Auras now shows in Korean on a Korean client. It is a first translation that Korean players can improve, and Settings has Use English for anyone who prefers English." },
                { title = "Custom Icons show an aura and a cooldown",
                    desc = "A Custom Icon can show a debuff's duration and a spell's cooldown, with By State looks for Aura up, Timer running, On cooldown and Ready, each with its own glow and sound." },
                { title = "Trap templates",
                    desc = "A trap icon, a trap slot, and a Hunter Traps group that shows only the traps you have out." },
            } },
            { header = "Improvements", items = {
                { title = "No charges",
                    desc = "A charge spell's last state is now called No charges (it was Depleted)." },
                { title = "Other languages",
                    desc = "Spell, item, class and power names show in your game's language, the options search finds accented and Cyrillic letters, and buttons fit longer words." },
                { title = "Option labels",
                    desc = "A long label now wraps instead of being cut off." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Bar fonts on Korean and Chinese clients",
                    desc = "Fonts without Korean or Chinese letters are no longer offered there, and a saved one shows in the game's font." },
                { title = "Spell list on non-English clients",
                    desc = "Passive spells no longer slip into the spell picker." },
            } },
        },
    },
    {
        version = "2.7.0",
        intro = "Edit your layouts right on your screen, make a whole layout bigger with one slider, and a new texture picker.",
        sections = {
            { header = "New Features", items = {
                { title = "Edit on screen",
                    desc = "Drag, size and anchor every element of a layout right on your screen, with snap guides, several picked at once, and Undo and Redo (a layout's Overview, or the button on the window's title bar)." },
                { title = "Layout scale",
                    desc = "One slider makes everything in a layout bigger or smaller, the gaps between them included." },
                { title = "Layout Overview",
                    desc = "A layout opens on Overview: its size, where it sits, and a map of everything in it. Icon, group and bar looks share one Looks tab." },
                { title = "Pin a layout",
                    desc = "Keep a layout at the middle, an edge or a corner of your screen when your resolution or UI scale changes." },
                { title = "Center a layout",
                    desc = "Center puts the middle of what you see on the middle of your screen, or drop the cross on screen to pick your own center." },
                { title = "Layout strata",
                    desc = "Put a whole layout on one frame strata, or move each element up or down from its own." },
                { title = "Bar texture picker",
                    desc = "A texture window with a live preview, favorites, your recent picks, and textures sorted by the addon that adds them." },
                { title = "Aura picker",
                    desc = "Adding an aura icon lists your Cooldown Manager's buffs and debuffs to pick from, plus a Bloodlust / Heroism icon." },
                { title = "More Custom Icon templates",
                    desc = "Algeth'ar Puzzle Box and Light's Potential, each a timer from its use." },
                { title = "Aura icons on several units",
                    desc = "On unit has a new Several units choice: tick each unit to watch, and the first one that has the aura shows on top." },
                { title = "States for one power",
                    desc = "On a bar that follows your form, a By State row can be for Energy, Mana or any one power." },
                { title = "Keep the swipe bright",
                    desc = "Dim an icon on cooldown and keep its swipe clear (Conditions > By State)." },
                { title = "End a set duration by casting again",
                    desc = "On this icon > A set duration > When cast again has a new choice, End it: a cast while the timer runs ends it, so the cast works as a toggle." },
            } },
            { header = "Improvements", items = {
                { title = "Resource bar color",
                    desc = "Color by Power color or Fill color, and the texture swatch shows the power's color." },
                { title = "Position",
                    desc = "X and Y can count from the middle of your screen." },
                { title = "Sidebar",
                    desc = "Edit stays on every layout row; +, the eye and the lock show when you hover the row (Settings keeps them shown)." },
                { title = "Group frames while editing",
                    desc = "Show the border and background, the border only, or nothing (Settings)." },
                { title = "Anchors",
                    desc = "Offsets now reach 2000, so you can anchor far away without anything moving." },
                { title = "Proc Tracker import moved into Import / Export",
                    desc = "It is now a tab there: tick the parts to bring, see which are already in Arc Auras, and import again after deleting a layout." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Dispel-type borders",
                    desc = "A hidden aura icon no longer leaves its dispel-type border on screen." },
                { title = "Resource bar color",
                    desc = "A Fill color now shows on resource bars when you pick it." },
            } },
        },
    },
    {
        version = "2.6.0",
        intro = "Copy your Cooldown Manager into a layout, icon shapes and Masque skins, frames that move with a group, and an options window that opens without a freeze.",
        sections = {
            { header = "New Features", items = {
                { title = "From Cooldown Manager",
                    desc = "New Layout copies the game's Cooldown Manager into a layout: its bars, spells, auras, totems and items, in its own look or ours." },
                { title = "Cooldown Manager look",
                    desc = "Any icon or group can wear the Cooldown Manager's icon look." },
                { title = "Icon shapes",
                    desc = "Wide, Tall, Column and Cropped sizes with the picture cropped to fit, and icons cut to a rounded square, circle, diamond or hexagon." },
                { title = "Masque skins",
                    desc = "Skin your icons with any Masque skin (Modules > Masque Skins)." },
                { title = "Frames that move with a group",
                    desc = "Pin up to four game frames, like your player frame, beside a group and they move with it (Position > Anchor)." },
                { title = "Anchor list",
                    desc = "An icon or group can list up to four frames to anchor to and sits on the first one shown." },
                { title = "Several spells on one icon",
                    desc = "One cooldown icon for spells that replace each other: it shows the one you cast or know." },
                { title = "Custom Bars show stacks",
                    desc = "As pips, icons or a segmented bar, with an Arcane Blast template for Mages." },
                { title = "Glow while suggested",
                    desc = "A spell icon glows while the game's Assisted Highlight suggests it next." },
                { title = "Items you can't use yet",
                    desc = "An item icon can take its own look while the game says you can't use it (Conditions > By State)." },
                { title = "Spoken alerts",
                    desc = "Icon alerts can say words you type, with or without a sound." },
                { title = "Glow styles",
                    desc = "A pandemic border with the Cooldown Manager's art, and two styles that match the action bar's queued and toggled-on looks." },
                { title = "Skyriding",
                    desc = "A condition to show or fade anything while skyriding." },
                { title = "Shield equipped",
                    desc = "A condition that loads or shows anything only with a shield on." },
                { title = "Fold the options window",
                    desc = "Fold it to its title bar and keep editing with the Edit buttons on screen." },
            } },
            { header = "Improvements", items = {
                { title = "Totems and guardians",
                    desc = "An icon can show its totem or guardian first, then its aura, as the Cooldown Manager does." },
                { title = "Dynamic aura groups",
                    desc = "Totems line up in a row above the group." },
                { title = "When states overlap",
                    desc = "Pick which state a proc lifts and which one keeps texts bright, and show usability colors on a cooling spell (Conditions > By State)." },
                { title = "Glows",
                    desc = "The game's own glow color, a dark line behind pixel glows, Glow size on button and proc glows, and bigger offsets." },
                { title = "Duration and stack texts",
                    desc = "Left and right anchors, Show under, more color bands, bands in percent, and shadow color and offset." },
                { title = "Keybinds",
                    desc = "An upper-case short style, your own replacements, an outline, and keybinds on items, trinkets and totems." },
                { title = "Borders",
                    desc = "Class color, grey with the icon, the game's debuff border art, an out-of-range shadow and a thickness for group borders." },
                { title = "Swipe",
                    desc = "Thicker edges, and insets for the aura swipe." },
                { title = "On this icon",
                    desc = "Items and trinkets can show an aura, a totem or a set duration over their cooldown." },
                { title = "Textures",
                    desc = "Follow a Custom trigger's stacks, and the dim copy hides with the picture unless you keep it." },
                { title = "Custom timers",
                    desc = "Up to two hours, keep running through a reload, several spells per rule, each stack on its own clock, a count at 0, and new triggers like \"You cast any spell but these\"." },
                { title = "Stack bars",
                    desc = "A mark between each stack." },
                { title = "Fade when",
                    desc = "Can wait until all of its conditions hold." },
                { title = "Cooldown Manager switch",
                    desc = "Turn the game's Cooldown Manager off in Settings, or copy it and turn it off in one click." },
                { title = "New Layout",
                    desc = "The import cards show each addon's icon, and long titles wrap." },
                { title = "Options window",
                    desc = "Opens without a freeze, loads the rest without frame drops, and scales down to 20%." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Totem time",
                    desc = "Shows on icons whose totem is a guardian or carries another name than its spell." },
                { title = "Dynamic groups",
                    desc = "A bigger icon in a one-row or one-column group no longer overlaps its neighbours or shifts when the options open." },
            } },
        },
    },
    {
        version = "2.5.0",
        intro = "A Defaults page, resource bar states, a texture update and icons that wait for the end of a cooldown or aura.",
        sections = {
            { header = "New Features", items = {
                { title = "Defaults page",
                    desc = "Every kind of item's defaults in one place (sidebar > Defaults)." },
                { title = "Resource bar states",
                    desc = "Color the bar, mark costs and glow by spell, aura or power under Conditions > By State." },
                { title = "Opacity near the end",
                    desc = "Hide or fade a cooldown until its last seconds, or an aura until its pandemic window." },
                { title = "Textures",
                    desc = "Stack pictures, ring fills, time left looks and texts, animations, tiling and a full art search." },
                { title = "Item level on tooltips",
                    desc = "Modules > Tooltip IDs." },
            } },
            { header = "Improvements", items = {
                { title = "Arc Procs",
                    desc = "Special Auras are now Arc Procs everywhere." },
                { title = "Import / Export",
                    desc = "Two clear tabs: what you share, and what an import holds and where it goes." },
                { title = "Recharging",
                    desc = "Its own look on charge spells, with its own preview loop." },
                { title = "Weapon enchants",
                    desc = "A No weapon state and an option to load only with a weapon in hand." },
                { title = "Resource bars",
                    desc = "Fold in half on any power, and druid form conditions." },
                { title = "Pet autocast",
                    desc = "Counts as toggled on." },
                { title = "Options window",
                    desc = "A loading bar, draggable scroll bars and clearer tabs." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Centred groups",
                    desc = "No longer shift by a pixel." },
                { title = "Aura icons",
                    desc = "Max stacks color, dispel borders and target swaps fixed." },
                { title = "Comparison tooltips",
                    desc = "The IDs show every time." },
                { title = "Save as Default",
                    desc = "No longer copies an icon's own picture onto its whole kind." },
            } },
        },
    },
    {
        version = "2.4.0",
        intro = "Themes, glows on every bar and talents for any class and spec.",
        sections = {
            { header = "New Features", items = {
                { title = "Themes",
                    desc = "Settings > Theme: Classic, Midnight Ink, Dusk or Graphite, with an optional Soft light. Dusk is the new default." },
                { title = "Bar glows",
                    desc = "Every bar can glow while any aura is up or missing, or by any spell's cooldown. Find them under the bar's Conditions tab (was Show & Hide)." },
                { title = "Talents for any class",
                    desc = "Each class under Class and Spec has a Talents button that opens its trees, with a tab per spec, whatever you play. Picks count only on their own class and spec." },
            } },
            { header = "Improvements", items = {
                { title = "Options look",
                    desc = "Folder tabs, boxed sections and a cleaner font." },
                { title = "Talent swaps",
                    desc = "Icons, bars and glows follow a spell a talent replaces, with its art, tooltip and keybind." },
                { title = "Talent window",
                    desc = "Matches your panel scale." },
                { title = "Combat",
                    desc = "The options window waits until combat ends to open, and closes when a fight starts." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Unloaded items",
                    desc = "No longer show on screen while editing after a group's eye is clicked twice; class Views show only what they list." },
                { title = "Own settings",
                    desc = "Text, picture and reminder items and range bars now follow their Ignore Override." },
            } },
        },
    },
    {
        version = "2.3.0",
        intro = "Stance icons, a lock for layouts and groups, a sidebar View and pack updates you can undo.",
        sections = {
            { header = "New Features", items = {
                { title = "Stance icon",
                    desc = "Add > Icon > Stance shows the stance, form or aura you are in, or one stance that lights up while you are in it." },
                { title = "Lock in place",
                    desc = "A padlock beside a layout's or group's eye keeps it from being dragged on screen. It shows on hover and stays while locked, and Position has the same switch." },
                { title = "Sidebar View",
                    desc = "List everything, only what loads on this character, a section per class, or one class, with class marks." },
                { title = "Pack updates",
                    desc = "Undo the last update, keep your own version of any item, and pack items you deleted stay deleted." },
                { title = "Pack info",
                    desc = "A pack can carry its name, version, link and notes. You see them before you import, with any sounds, fonts or textures you don't have." },
                { title = "Order by time left",
                    desc = "Aura groups with Close gaps on can put the aura closest to running out first, in one shared look." },
                { title = "Conditions in aura groups",
                    desc = "Aura icons in a group with Close gaps off get their own Load When, Never Load When and Fade When." },
                { title = "New conditions",
                    desc = "Pet has no target, Auto Shot or Shoot, Melee attack is on and Not attacking." },
                { title = "Spell queue tick",
                    desc = "Your castbar can mark when you can queue your next spell." },
                { title = "Color each tick",
                    desc = "Each number in a custom tick list can have its own color." },
            } },
            { header = "Improvements", items = {
                { title = "Clearer group options",
                    desc = "Dynamic is now Close gaps, with plainer names for its other options." },
                { title = "Thin ticks",
                    desc = "Tick marks and dividers can be 1 pixel thick." },
                { title = "Home page",
                    desc = "Click a section's heading to fold it." },
                { title = "Performance",
                    desc = "Less CPU while your mana or energy refills." },
                { title = "Texts over glows",
                    desc = "Duration and stack texts always sit over the glows on aura group buttons." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Duration text",
                    desc = "Turning it off on aura icons now sticks without a /reload." },
                { title = "Resource bar looks",
                    desc = "A look per form, spec or talent no longer forgets a switch you turned off when you log in." },
                { title = "Buffs and debuffs",
                    desc = "Aura groups showing both now add their debuffs reliably, and switching back to Buffs or to nameplates removes them at once." },
                { title = "Load When",
                    desc = "No longer promises silence on aura icons: the game still plays their sounds." },
            } },
        },
    },
    {
        version = "2.2.0",
        intro = "The first retail release of Arc Auras. Feedback is welcome on Discord.",
        sections = {
            { header = "New Features", items = {
                { title = "Arc Auras on retail",
                    desc = "Icons, icon groups and bars for your cooldowns, auras and resources, set up from one panel." },
                { title = "Import from ArcUI ProcTracker",
                    desc = "Bring your trackers over, switched-off ones too, with the same looks, sounds and counts. Each one you import is switched off in ArcUI ProcTracker, so nothing shows twice. Arc Auras offers it when it finds ProcTracker set up." },
                { title = "Special Auras",
                    desc = "Doom Winds, Tempest, Storm Unleashed, Elemental Tempest, Deeply Rooted Elements, Soulburst, Nature's Guardian and Power Infusion, as icons or deck bars. Talent decks load only with their talent." },
                { title = "Pin any text",
                    desc = "Stack counts, custom texts, keybinds and bar texts can sit on an action button, a Cooldown Manager icon or any named frame." },
                { title = "Cooldown ID pins",
                    desc = "Pin to one exact Cooldown Manager icon, even when two icons share a spell." },
                { title = "Resource bars",
                    desc = "Rune and Essence recharge countdowns, bar-style slots, charged combo points, fold in half, and an option to hide Blizzard's class bar." },
                { title = "A look per form, spec or talent",
                    desc = "A resource bar can keep its own colors, texts and ticks for each druid form, each spec, or with and without a talent." },
                { title = "Sound item",
                    desc = "A sound or spoken line with nothing on screen, on the same triggers as Custom Icons, a condition, or an aura gained, stacking or fading." },
                { title = "Conditions",
                    desc = "Load, fade or play a sound by combat, aggro, mounted, group, instance, raid encounter and more." },
                { title = "Charge spells",
                    desc = "Their states read Ready, Recharging and Depleted." },
                { title = "Totem slots",
                    desc = "An empty slot shows the totem icon." },
            } },
            { header = "Bug Fixes", items = {
                { title = "Glows over borders",
                    desc = "The glow on an aura icon draws over its border instead of hiding behind it." },
            } },
            { header = "Known Issues", items = {
                { title = "Waiting for patch 12.1.5",
                    desc = "Debuff-colored borders, stack colors on aura bars and debuff type looks are hidden until then." },
                { title = "Sound item aura rules",
                    desc = "Until patch 12.1.5, Quiet for does not limit them, so they play every time." },
                { title = "/arcauras",
                    desc = "With ArcUI installed, /arcauras opens ArcUI. Use /arcui2 instead." },
            } },
        },
    },
}
-- @whatsnew-end

-- Retail shows its own notes; everything older is Forever's history.
if not NS.IsForever and CL.retailVersions then CL.versions = CL.retailVersions end

function CL.CurrentVersion()
    local v = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")
    return type(v) == "string" and v or "?"
end

-- "1.1.0.a" -> "1.1.0". The auto-open tracks the base version, so a
-- hotfix's notes go into its base version's entry.
function CL.BaseVersion()
    return (CL.CurrentVersion():gsub("%.%a+$", ""))
end

local function Hex(c)
    return string.format("ff%02x%02x%02x", math.floor(c[1] * 255 + 0.5),
        math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

function CL.Body(ver)
    local head, ink, dim = Hex(COL.title), Hex(COL.ink), Hex(COL.dim)
    local lines = {}
    if ver.intro then
        lines[#lines + 1] = "|c" .. dim .. ver.intro .. "|r"
        lines[#lines + 1] = " "
    end
    for _, sec in ipairs(ver.sections or {}) do
        lines[#lines + 1] = "|c" .. head .. string.upper(sec.header or "") .. "|r"
        for _, it in ipairs(sec.items or {}) do
            lines[#lines + 1] = "|c" .. head .. ">|r  |c" .. ink .. (it.title or "") .. "|r   |c"
                .. dim .. (it.desc or "") .. "|r"
        end
        lines[#lines + 1] = " "
    end
    return table.concat(lines, "\n")
end

-- Window

local win, scroll, content, blocks, check, switchBtn

function CL.Layout()
    if not win then return end
    local w = scroll:GetWidth()
    -- The scroll frame has no width until the client first lays it out.
    if not w or w < 50 then w = (win:GetWidth() or 560) - 30 end
    w = math.floor(w - 8)
    content:SetWidth(w)
    local y = 0
    -- a card another file puts above the notes: CL.top.Layout(content, w) returns the height it takes, 0 for none
    if CL.top then y = CL.top.Layout(content, w) or 0 end
    for i, b in ipairs(blocks) do
        b.hdr:ClearAllPoints()
        b.hdr:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
        b.hdr:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
        b.chev:SetDown(b.expanded)
        b.label:SetText("|c" .. Hex(COL.ink) .. AT.Tr("Version %s"):format(b.ver.version) .. "|r"
            .. ((i == 1) and ("   |c" .. Hex(COL.arc) .. AT.Tr("Latest") .. "|r") or ""))
        y = y + 26 + 6
        if b.expanded then
            b.body:SetWidth(w - 16)
            b.body:ClearAllPoints()
            b.body:SetPoint("TOPLEFT", content, "TOPLEFT", 8, -y)
            b.body:Show()
            y = y + math.ceil(b.body:GetStringHeight() or 0) + 14
        else
            b.body:Hide()
        end
    end
    content:SetHeight(math.max(y, 1))
    scroll:UpdateScroll()
end

local function SyncCheck()
    local ui = NS.Store and NS.Store.UI and NS.Store.UI()
    if check then check:SetOn(not (ui and ui.changelogOff)) end
end

local function Build()
    if win then return win end
    -- the whole phrase in the client's words; two colours while it reads English
    local news = AT.Tr("What's New in Arc Auras")
    win = AT.CreateWindow("ArcUIv2WhatsNew", {
        w = 580, h = 620, minW = 460, minH = 420, maxW = 1000, maxH = 1200,
        title = news ~= "What's New in Arc Auras" and news or AT.Brand("What's New", " in Arc Auras"),
        version = CL.CurrentVersion(),
        onResize = function() CL.Layout() end,
    })
    -- Above the options window (DIALOG), so opening it from Settings doesn't
    -- land behind the panel.
    win:SetFrameStrata("FULLSCREEN_DIALOG")

    scroll, content = AT.MakeScroll(win)
    scroll:SetPoint("TOPLEFT", 14, -42)
    scroll:SetPoint("BOTTOMRIGHT", -18, 50)

    blocks = {}
    for i, ver in ipairs(CL.versions) do
        local b = { ver = ver, expanded = (i == 1) }
        local hdr = CreateFrame("Button", nil, content, "BackdropTemplate")
        hdr:SetHeight(26)
        AT.Skin(hdr, COL.panel, COL.line)
        b.chev = AT.MakeChevron(hdr)
        b.chev:SetPoint("LEFT", 8, 0)
        b.label = hdr:CreateFontString(nil, "OVERLAY")
        b.label:SetFont(AT.FONT, 12, "")
        b.label:SetPoint("LEFT", b.chev, "RIGHT", 8, 0)
        hdr:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(COL.arc[1], COL.arc[2], COL.arc[3], 1)
        end)
        hdr:SetScript("OnLeave", function(self)
            self:SetBackdropBorderColor(COL.line[1], COL.line[2], COL.line[3], 1)
        end)
        hdr:SetScript("OnClick", function()
            b.expanded = not b.expanded
            CL.Layout()
        end)
        b.hdr = hdr
        local body = content:CreateFontString(nil, "OVERLAY")
        body:SetFont(AT.FONT, 12, "")
        body:SetJustifyH("LEFT")
        body:SetJustifyV("TOP")
        body:SetSpacing(4)
        body:SetText(CL.Body(ver))
        b.body = body
        blocks[i] = b
    end

    -- Footer: a hairline, the auto-open switch (the whole label clicks) and
    -- Close, clear of the resize grip.
    local hr = win:CreateTexture(nil, "ARTWORK")
    hr:SetColorTexture(COL.line[1], COL.line[2], COL.line[3], 1)
    hr:SetPoint("BOTTOMLEFT", 12, 42)
    hr:SetPoint("BOTTOMRIGHT", -12, 42)
    hr:SetHeight(AT.Hairline(win))

    local sw = CreateFrame("Button", nil, win)
    sw:SetSize(260, 22)
    sw:SetPoint("BOTTOMLEFT", 14, 12)
    check = AT.MakeCheckbox(sw)
    check:SetPoint("LEFT", 0, 0)
    check:EnableMouse(false)
    local lbl = sw:CreateFontString(nil, "OVERLAY")
    lbl:SetFont(AT.FONT, 12, "")
    lbl:SetPoint("LEFT", check, "RIGHT", 8, 0)
    lbl:SetTextColor(COL.dim[1], COL.dim[2], COL.dim[3])
    lbl:SetText(AT.Tr("Show after each update"))
    sw:SetScript("OnEnter", function() check:SetHover(true) end)
    sw:SetScript("OnLeave", function() check:SetHover(false) end)
    sw:SetScript("OnClick", function()
        local ui = NS.Store and NS.Store.UI and NS.Store.UI()
        if not ui then return end
        ui.changelogOff = (not ui.changelogOff) or nil
        SyncCheck()
        PlaySound(ui.changelogOff and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF
            or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end)
    AT.Tooltip(sw, "Show after each update",
        "The first time you log in after Arc Auras updates, this window opens once with what changed. Settings has the same switch.")
    switchBtn = sw

    local close = AT.MakeSmallButton(win, "Close", 90)
    close:SetPoint("BOTTOMRIGHT", -28, 12)
    close:SetScript("OnClick", function() win:Hide() end)
    -- closing answers a top card that waits on an answer
    win:HookScript("OnHide", function()
        if CL.top and CL.top.OnClose then CL.top.OnClose() end
    end)
    return win
end

function CL.Show()
    Build()
    for i, b in ipairs(blocks) do b.expanded = (i == 1) end
    SyncCheck()
    win:Show()
    win:Raise()
    scroll:SetVerticalScroll(0)
    CL.Layout()
    -- Widths resolve after the first frame, so lay out again then.
    C_Timer.After(0, CL.Layout)
end

function CL.Hide()
    if win then win:Hide() end
end

function CL.Toggle()
    if win and win:IsShown() then win:Hide() else CL.Show() end
end

function CL.IsShown()
    return win ~= nil and win:IsShown()
end

-- Read-only handles for the offline test harness.
function CL.Blocks() return blocks or {} end
function CL.SwitchButton() return switchBtn end

-- Once-per-update open

-- Returns true when it opened. The version is marked seen before opening,
-- so an error can't make it open on every login.
function CL.CheckOnLogin()
    local Store = NS.Store
    local ui = Store and Store.UI and Store.UI()
    if not ui then return false end
    if ui.changelogOff then return false end
    local cur = CL.BaseVersion()
    if cur == "?" or ui.changelogSeen == cur then return false end
    ui.changelogSeen = cur
    CL.Show()
    return true
end

if NS.IsForever then
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        -- Wait for the store to settle on the live saved variables (AD_Init can
        -- re-point it on this event) and for the screen to clear.
        C_Timer.After(3, CL.CheckOnLogin)
    end)
end

-- Slash commands. The window is the answer, with no chat output.
SLASH_ARCUIVTWOCL1 = "/arccl2"
if NS.IsForever then
    SLASH_ARCUIVTWOCL2 = "/arccl"
    SLASH_ARCUIVTWOCL3 = "/arcchangelog"
end
SlashCmdList["ARCUIVTWOCL"] = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if msg == "reset" or msg == "test" then
        -- Forget the seen version and the off switch, so the next login or
        -- /reload opens it by itself again.
        local ui = NS.Store and NS.Store.UI and NS.Store.UI()
        if ui then
            ui.changelogSeen = nil
            ui.changelogOff = nil
        end
        CL.Show()
        return
    end
    CL.Toggle()
end
