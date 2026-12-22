# Paddle Pages - Extra Gamepad & Controller Action Bars

<p align="center"><img src="media/logo.png" width="200" alt="Paddle Pages logo"></p>

Extra spell pages for WoW Forever's gamepad crossbar, accessible with your controller's back paddles or any other extra buttons your controller has that are able to be mapped to keys. **The goal is to make it easier for us to lay back on our couches and play WoW with a controller after a hard day's work.**

![The two extra spell pages below the native crossbar](https://media.forgecdn.net/attachments/description/1891171/description_ba4c23a5-7e28-4b37-a75e-ff67a2c492de.png)

## Why

Forever's gamepad crossbar has four layers of 8 slots (base, LT, RT, LT + RT) and cannot be extended. Many controllers have back paddles that the game does not use. Paddle Pages uses those paddles to add extra pages of slots.

## Features

- **Extra pages:** one page of 8 slots per back paddle (left and right).
- **Hold to use:** hold a paddle and the D-pad + face buttons use that paddle's page. Release it and the native crossbar is back.
- **Native look:** Layout built to look and feel as close to Forever's native gamepad UI as possible, with pages laid out and styled like the native crossbar.
- **Works in combat.**
- **Spells, items and macros** can all go on the slots.
- **Any button works:** use your back paddles or any other extra button you can map to a key.
- **Settings menu:** set paddle keys, move, resize and lock the panels with `/pp`.
- **Gamepad only:** panels show only while Forever's "Enable Gamepad UI" option is on.

![The settings menu with the two extra spell pages](https://media.forgecdn.net/attachments/description/1891171/description_3ec26630-7611-41ff-9476-7a2d3d9f4299.png)

## Install

Get it from [CurseForge](https://www.curseforge.com/wow/addons/paddle-pages-extra-gamepad-controller-action-bars), or install it by hand:

1. Download the zip from [Releases](https://github.com/r-strawser/PaddlePages/releases/latest).
2. Unzip it into `World of Warcraft\_forever_\Interface\AddOns`, so you end up with `AddOns\PaddlePages\PaddlePages.toc`.
3. Restart the game.

## Setup

1. In your controller software (GameSir Nexus, Steam Input, reWASD, ...) map each back paddle to a key nothing in WoW uses, e.g. F15 and F16. I prefer the left and right brackets `[` and `]`. Turn off any "continuous" or "turbo" option for those keys.
2. In game, type `/pp` to open the settings. Click **Change** next to Left paddle and press the left paddle, then do the same for the right paddle.
3. Drag spells, items or macros from your spellbook or bags onto the slots (out of combat).

If your controller's paddles reach WoW directly, you can skip step 1.

## Settings

Type `/pp`, or open Options > AddOns.

- **Left / Right paddle:** the key each paddle sends.
- **Lock spell slots:** stops spells from being dropped onto the slots.
- **Move panels / Reset positions:** place the panels where you want them.
- **Advanced:** panel size, resting opacity, and "Show only while the Gamepad UI is on".

## Available Commands

| Command | What it does |
| --- | --- |
| `/pp` | Open or close the settings |
| `/pp help` | List the commands |
| `/pp left [KEY]` | Set the left paddle key (no KEY = press the paddle) |
| `/pp right [KEY]` | Set the right paddle key |
| `/pp move` | Unlock / lock the panels for moving |
| `/pp scale 0.5-2` | Panel size |
| `/pp idle 0-1` | Resting opacity (0 hides the panels until a paddle is held) |
| `/pp reset` | Reset panel positions |
| `/pp auto on\|off` | Show the panels only while the Gamepad UI is on (default on) |
| `/pp diag` | Show the current keys, bindings and settings |

## Known limits

Current known limits that I will work to prioritize and address are based off of community requests over time. Please feel free to discuss in the [CurseForge comments](https://www.curseforge.com/wow/addons/paddle-pages-extra-gamepad-controller-action-bars) or by reaching out to me. At the moment, I really just fix whatever bothers me or improves my experience. This addon was initially built to simply give me more spell pages as I became higher level and got tired of navigating menus to click spells. The more comments and feedback will let me know what improvements are desired.

- Switching specs does not swap to a different layout yet.
- Removing a spell from a slot is not supported yet; drop another spell on it to replace it.
- Changes made during combat (moving, binding) apply when combat ends.
- Cooldowns and usable coloring are basic: no range, proc glow or charges.

## Bugs and ideas

Open an [issue](https://github.com/r-strawser/PaddlePages/issues) or leave a comment on [CurseForge](https://www.curseforge.com/wow/addons/paddle-pages-extra-gamepad-controller-action-bars).

## License

[MIT](LICENSE)
