# Food Alert

A small addon for **WoW: Forever** that tells you when your food buff runs out.

When your Well Fed (or other food) buff wears off, a popup appears in the middle of the screen and an alert sound plays every few seconds until you click **OK**. It also flashes the WoW icon on your taskbar.

## Install

1. Download `FoodAlert-x.y.z.zip` from the [latest release](../../releases/latest).
2. Unzip it into `World of Warcraft\_forever_\Interface\AddOns\`.
3. Restart the game (a new addon needs a full restart, not `/reload`).

When it loads you see **"Food Alert: loaded"** in chat. Type `/foodalert test` to see and hear the alert.

**Not loading?**
- Download `FoodAlert-x.y.z.zip`, not "Source code (zip)".
- The file must end up at `Interface\AddOns\FoodAlert\FoodAlert.toc`. A folder inside a folder (`AddOns\FoodAlert-1.1.1\FoodAlert\...` or `AddOns\FoodAlert\FoodAlert\...`) does not load.
- On the character screen, open **AddOns** and make sure Food Alert is ticked.

## How it works

- Watches Well Fed and any food buff with the standard food icon.
- Foods that give a buff with a different name are learned the first time you eat them: a new buff that shows up while you are eating, and is not one of your own spells, is remembered as a food buff.
- It alerts when the buff runs out, and when you die with a food buff on (the popup says you died and lost it). Right-clicking the buff off or eating a different food that replaces it stays quiet.
- The sound plays on the Master channel, so it is heard with sound effects off. With the game in the background you only hear it if **Sound in Background** is on in the sound settings.
- The popup can be dragged anywhere.

## Commands

`/fa` works as a short version of `/foodalert`.

| Command | What it does |
|---|---|
| `/foodalert test` | Show the popup and play the sound |
| `/foodalert repeat 10` | Repeat the sound every 10 seconds (default 5) |
| `/foodalert repeat off` | Play the sound once |
| `/foodalert off` / `on` | Turn alerts off or on |
| `/foodalert death off` / `on` | Turn the alert for dying off or on (default on) |
| `/foodalert status` | How long your food buff has left |
| `/foodalert list` | Food buffs it has learned |
| `/foodalert forget` | Clear the learned food buffs |
