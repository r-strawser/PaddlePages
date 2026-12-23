PADDLE PAGES v0.5.2
Extra gamepad & controller action bars for WoW Forever.

WHY
Forever's gamepad crossbar has four layers of 8 slots (base, LT, RT, LT + RT) and
cannot be extended. Many controllers have back paddles that the game does not use.
Paddle Pages uses those paddles to add extra pages of slots.

WHAT IT DOES
Gives you extra spell pages, opened with your controller's back paddles or any other
extra buttons. Hold a paddle and the D-pad + face buttons use that paddle's page of
8 slots. Release it and the native crossbar is back. Pages look like the native
crossbar and work in combat.

Icons turn red when the target is out of range, blue when you are low on mana, rage or
energy, and gray when unusable. Item counts and spell charges show in the corner.

The face buttons use the Xbox controller naming (A, B, X, Y).

INSTALL
Copy the PaddlePages folder into your AddOns folder:
  World of Warcraft\_forever_\Interface\AddOns\PaddlePages
If the AddOns list says "out of date", tick "Load out of date AddOns".

SETUP
1. In your controller software (GameSir Nexus, Steam Input, reWASD, ...) map each
   back paddle to a key nothing in WoW uses, e.g. F15 and F16.
   Turn off any "continuous" or "turbo" option for those keys.
2. In game, type /pp to open the settings. Click Change next to Left paddle and
   press the left paddle, then do the same for the right paddle.
   If your controller's paddles reach WoW directly, you can skip step 1.
3. Drag spells, items or macros from your spellbook or bags onto the slots
   (out of combat). Dropping onto a filled slot swaps the two. Hold Shift and
   drag to take one off.

SETTINGS (/pp)
- Left paddle / Right paddle: the key each paddle sends.
- Lock spell slots: stops spells from being dropped onto the slots.
- Move panels: drag the panels where you want them, then click Lock panels.
- Reset positions: puts the panels back in the bottom corners.
- Advanced: panel size, resting opacity, and "Show only while the Gamepad UI is on".
The settings are also under the game's Options > AddOns.

The panels show only while Forever's "Enable Gamepad UI" option is on
(Options > Gameplay > Gamepad), so the paddle keys work normally on keyboard + mouse.

Paddle keys, panel positions and display options are shared by all characters.
Spell layouts are saved per character.

COMMANDS
/pp                   open or close the settings
/pp help              list the commands
/pp left [KEY]        set the left paddle key (no KEY = press the paddle)
/pp right [KEY]       set the right paddle key
/pp move              unlock / lock the panels for moving
/pp scale 0.5-2       panel size
/pp idle 0-1          resting opacity (0 hides the panels until a paddle is held)
/pp reset             reset panel positions
/pp auto on|off       show the panels only while the Gamepad UI is on (default on)
/pp diag              show the current keys, bindings and settings

KNOWN LIMITS
- Switching specs does not swap to a different layout yet.
- Changes made during combat (moving, binding) apply when combat ends.
- No proc glow.
- The native crossbar is not dimmed while a paddle is held.
