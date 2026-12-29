# EatMe

GTA VI single-player mod (VISE script and plugin), for game v1.0.2.1.

![EatMe](screenshots/cover.png)

**Download:** see [Releases](../../releases) (`EatMe-1.0.1.zip`, with checksums).

![The app on the phone](screenshots/app.jpg)

![A courier with your order](screenshots/courier.jpg)

EatMe does two things: food delivery on the game's own phone, and a fridge at home
that's really yours.

## Your fridge

- The fridges in your safehouses show what you bought, and how many of each. No more paying for your own beer.
- Fill it with a delivery or your own shopping: bring the box or the bag home, open the fridge, Put Away Groceries.
- What you take is gone, in the fridge and in the kitchen cupboard. When it's empty, go shopping.
- The shelves follow: take a beer and there's one less in there. Changed your mind? Put it back.
- Lucia and Jason share it, and your food is still there after you restart the game.

![The fridge at home](screenshots/fridge.jpg)

## The app

  * 24 places of the game, 176 dishes and drinks: pizza, burgers, tacos, seafood,
    sweets, cocktails, groceries. Closest first, by category.
  * A basket, a delivery fee, a service fee, and a fee for the other fees. You pay
    at the door, from your wallet or from BuckMe.
  * A real courier, on a scooter or in a car, who drives from the restaurant's side
    of town, finds you and hands you the bag. You can follow them on the map.
  * The bag is a real object of the game: hold it, put it down, stow it in a trunk.
    What you eat or drink uses the game's own animations and does what it does in
    the game.
  * Groceries come in a box, for your fridge. Or do your own shopping: "Take a Bag"
    at the till of a store, and what you pay for on the shelves goes in it.
  * The closest places come first. As an option, those more than 3 km (2 miles) away
    are in a list of their own, take longer and cost more, by the distance.
  * Your favorite places, in a list of their own. Places closed in the game can be closed here too.
  * Deals now and then, past orders you can order again, and EatMe Whole, the
    subscription that only removes one of the fees.

Everything happens in memory while the game runs. No game file is modified, and this
download contains no game files, code or assets. The pictures of the app were drawn
for this mod.


## Requirements
  * GTA VI v1.0.2.1, played on PC with a runner that loads VISE.
  * VISE with its ViceHook.dll, its Luau runtime (plugins/vise-luau.asi) and its
    script library (scripts/lib/). All of it is in the VISE package. Tested with
    VISE 0.9.8 and 1.0.0.
  * Your own copy of the game.

Works on LMB and VODKA, with keyboard and controller. Played on LMB 0.8.1. Feedback
welcome.


## Install
Easy way:

1. Close the game and extract the whole zip anywhere.

2. Double-click Install.cmd. It looks for your LMB and VODKA installs (and other
   VISE runners), shows which ones have VISE, and installs where you choose.
   If yours is not listed, pick [B] and select the folder that contains
   vise_core.dll (LMB: the bin folder; VODKA: the vodka.exe folder).
   The installer is a plain PowerShell script (installer/install.ps1): it only
   copies the mod's files. On update it keeps your key.

By hand:

1. Close the game.

2. Find your VISE folder: the one that contains vise_core.dll and plugins/.

3. Copy the "plugins" and "scripts" folders from the zip into it.


## How to use
  * Take your phone out and open EatMe. It may be on the second page of the phone.
    Arrows to move, Enter to pick, Backspace to go back. Y on a controller opens
    your basket.
  * A favorite: open a place, go up to the heart, pick it. The heart next to "All" lists
    yours.
  * When the courier is at your side, look at them (left trigger, or right mouse
    button) to say hello, or to take your order and pay, with a tip or without.
    Left and right change the tip.
  * F6 eats the next thing of your bag, or pick one in the app: You, Your bag.
    Shift+F6 throws away what you are eating.
  * Without F6: stand still with the bag in your arms, away from vehicles, and the
    game's prompt offers to eat. While you eat, it offers to throw it away.
  * Groceries: stand by your fridge with the box or the bag, open the fridge and
    pick "Put Away Groceries", the first row.

To change F6: scripts/lib/eatme_keys.luau, then restart the game.


## Settings (in the app: You, Settings)

```
  Delivery           a courier, or instant
  Prices             30%, 80% or 200% more than in the shops, the game's prices, or free
  Courier rides      scooter, car, or both
  Deals              on or off
  Closed places      on: a place robbed or closed in the game does not deliver
  Long distance      on: over 3 km away, it takes longer and costs more
  Home fridge        off gives the game's own fridge back
  Grocery shopping   off: stores work as without the mod
  Theme              dark or light
  Language           the game's, or one you pick
  Bags and orders    clears everything on the way or in your bags. Use it if
                     loading an older save left things behind.
  Fridge stock       empties your fridge for good
```

## Languages
EatMe speaks the language of the game when it knows it: English and French for now.
Anything not translated yet shows in English.

To add one: copy scripts/lib/eatme_words_fr.luau, translate the right side of each
line, and add one line to Words.languages in scripts/lib/eatme_words.luau. A new dish
only needs its line in eatme_menus.luau: translations can follow later.


## Good to know
  * The kitchen waits while you are in a mission, chased, fighting, driving or
    swimming.
  * Couriers do not take the elevator: they wait for you downstairs.
  * What is in your fridge is kept in your save by the game. A few products the
    game has no place for, your bags and your past orders are kept by the mod, in
    scripts/.data/eatme.json: loading an older save does not bring them back.
  * If "Take a Bag" or an instant delivery does not come after loading a save, take
    your phone out and put it away. If "Take a Bag" still does not come, hold a snack
    from the shelves for a few seconds: vise.log then says why.
  * With Home fridge off, no groceries can be ordered.
  * If your safehouse has a cupboard, chips and bars are in it, drinks are in the
    fridge. Groceries are always put away at the fridge.
  * During a mission, the fridge and the cupboard work as in the game.
  * Homestead (0.3 and later): its fridge shows your food too. Its free drinks only
    show when you have nothing at home.


## Uninstall
Turn Home fridge off, save, close the game, run Install.cmd, pick your install and
choose [R]emove. Or delete by hand plugins/eatme_screen.asi, scripts/eatme.luau,
scripts/eatme/ and every file starting with scripts/lib/eatme_. Your orders and
settings stay in scripts/.data/eatme.json: delete it too if you want.


## If something does not work
Look at vise.log (lines starting with [eatme]) and plugins/eatme_screen.log. The
plugin checks the game's code before touching it: if the game is not the version it
expects, or another mod changed the same place, it leaves that part alone and says
so there.


## Known limits
  * Only works with game version 1.0.2.1.
  * The app and the messages are in English and French only, for now.
  * When an article goes into the shopping bag, the sleeve can look wrong for a
    moment.
  * Some products have no model on the fridge's shelves: they are in its list only.
  * Other mods that change the fridges, or that draw on the phone's screen at the
    same time, may conflict.


## Building from source
The scripts are plain Luau. The plugin: Visual Studio 2022 (x64 tools), run
src/build.bat, which produces eatme_screen.asi.


## License
Copyright (c) 2026 Vausito, all rights reserved. The code is there to be read, not
to be reused: please do not reupload the mod or use parts of it without asking.
Videos and pictures are welcome. See LICENSE.txt.
Positions of the places: "GTA VI Landmarks Data" by gtadb.org and contributors
(CC BY 4.0). Hooks: MinHook by Tsuda Kageyu. See THIRD-PARTY.txt.


## Disclaimer
Fan-made, free, single-player only. Do not use online. Not affiliated with or
endorsed by Rockstar Games or Take-Two Interactive. Grand Theft Auto and GTA VI are
trademarks of Take-Two Interactive. Use at your own risk.
