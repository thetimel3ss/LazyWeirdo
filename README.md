Unofficial fork of LazyWeirdo, maintained with bug fixes and optional quality-of-life improvements.

# LazyWeirdo 1.8.2
Automatic loot rules for instances and groups. Have loot handle itself.
---
`/lazyweirdo` or `/lw` for in game options. `/lazyweirdo reset` or `/lw reset` to reset frame position.
Works on the stock Vanilla client, with optional [ClassicAPI](https://github.com/brues-code/ClassicAPI) or [SuperWoW](https://github.com/balakethelock/SuperWoW/) enhancements.

### ClassicAPI, SuperWoW & Auto-loot
* LazyWeirdo handles all autolooting itself, deciding what to pick up based on your settings. If SuperAPI is detected, LazyWeirdo disables its built-in auto-loot setting to prevent conflicts.
* API priority is ClassicAPI > SuperWoW > Vanilla. Missing or unavailable extension functions fall back to the existing client APIs. Use `/lw api` to see the preferred provider.
* SuperWoW auto-loot is disabled whenever available, with or without ClassicAPI. LazyWeirdo keeps control of item collection and its filters; ClassicAPI supplies enhanced data and optional nearby-corpse access.

> **Note:** If you see "Already looted" messages, your client likely has a patch that enables auto-loot by default. Disable it and let LazyWeirdo handle looting instead to avoid this message.

### Raid Loot Options
* Per-raid loot rules with icon toggles for ZG, AQ20, MC, BWL, ES, AQ40, Naxx, and Kara.
* * Configure coins, bijous, idols, scarabs, mats, trash BoPs, and BoE items per raid.
* * General BoE rule for world and dungeon drops, configured under Other and disabled (Off) by default.

### Vendor Options
* Auto-buy reagent list. Specify items and quantities to automatically restock at vendors.
* * Individual items can be toggled on/off.
* * Enter `20x 12345` or `20 12345` to restock an item ID to 20 units; an ID/link without quantity defaults to 20.
* Auto-sell specific items list.
* * Individual items can be toggled on/off.
* Auto-sell grey items.
* Auto-repair.
* Hold Ctrl when opening a vendor to bypass automatic buying, selling and repairs.

### Quality of Life Options
* Auto-accept invites from friends and guildmates.
* Auto-accept summons.
* Auto-accept resurrections.
* Auto-dismount and auto-stand.
* Auto-unshift for druids when their form disallows actions (outside of combat).
* Auto-accept Call to Arms weekly quests.
* Automation of many common gossip actions; hold Ctrl when opening the conversation to bypass Auto-Gossip.
* Optional repeatable-quest recording and replay while holding Alt, including the selected reward.
* Need All in Battlegrounds (Options > Battlegrounds): automatically roll Need in battlegrounds, including BoP items. Disabled by default; specific Need/Greed/Pass lists take priority.
* Auto Queue (Options > Battlegrounds): selecting a battleground at a battlemaster queues for the first available instance without opening the signup window. Group leaders retain group signup; disabling the option restores the normal window.
* Automatically turn in Bijou by clicking on Altar of Zanza.
* Automatically collect Argent Dawn Scourgestones and Viewing Room Key, including under Master Loot; an active matching Pass List entry still blocks collection.
* Combat plates: show enemy nameplates in combat, hide outside.
* Combat names: hide player, NPC, and own names in combat, restore when leaving.
* Raid untrack: automatically remove Find Herbs and Find Minerals tracking when entering a raid instance.
* World Chat visibility controls for dungeons, raids and battlegrounds, plus optional spam and loot-message filters.
* Optional Salvation removal, mana-buff removal and Warrior/Druid stance assistance.
* Native shortcuts under Esc > Key Bindings > LazyWeirdo.

### Looting Options
* Autoloot behavior selection.
* With supported ClassicAPI loot functions, **Loot Nearby Corpses** visits nearby lootable corpses one at a time using the existing collection rules, including Pass and Master Loot restrictions. The action does not move your character.
* Assign **Loot Nearby Corpses** under Esc > Key Bindings > LazyWeirdo. Press the key to start the sequence, or press it again to stop. No key is assigned by default; Shift-to-Loot/bypass still applies. Other clients keep normal single-corpse looting.
* When ClassicAPI provides reliable Unique ownership data, items whose carried/banked quantity is already at the limit are left in the corpse.
* Pass on greys option.
* Holy Water Only option for Stratholme chests.

### Whitelists
* Whitelists for making specific items always roll need, greed, or pass. Includes BoP items.
* * Each whitelist and its individual entries can be toggled on/off independently.
* Matching enabled lists take priority over general loot rules and battleground Need All, in this order: Need > Greed > Pass.
* Pass also prevents automatic collection from corpses and containers, unless a higher-priority list matches. You can still loot the item manually.
* All item lists accept a full item name, numeric item ID, or item link. Shift-click an item while adding to capture its ID. Names match exactly, ignoring case.
* IDs work without a cached name; the list displays `Item ID ...` until the client can resolve it.
* * Hunters would want to specify Doomshot here for example.
___
* Made by and for Weird Vibes of Turtle Wow

MarcelineVQ has explicitly permitted the use, modification and redistribution of her work, with or without attribution. This fork retains the original credits. See [the author's permission](https://github.com/MarcelineVQ/LazyWeirdo/issues/8#issuecomment-7708939926).
