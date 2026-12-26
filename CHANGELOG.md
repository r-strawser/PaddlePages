# Changelog

## 0.5.4

- Hovering over a slot with the mouse now shows the tooltip of its spell, item or macro.

## 0.5.3

- Fixed Shadowform on a paddle page: pressing it again now leaves the form instead of saying
  the spell is not ready. Other forms and stances use the same fix.
- Fixed the stuck, flickering cooldown on a spell whose cooldown only starts later, such as
  Shadowform while you are in the form.
- A form's icon now changes while the form is on, like on the native bar. Shadowform also
  needs to be on one of the game's own bars for this.
- `/pp diag` also lists forms.

## 0.5.2

- Slots now match the native crossbar: same spacing, rounded corners, smooth round face
  buttons, dark borders, and arrows or Y / X / B / A on empty slots.
- Icons turn red when the target is out of range, blue when you are low on mana, rage or
  energy, and gray when unusable or when you have none of an item left.
- Item counts and spell charges show in the corner.
- Fixed icons not graying out during combat.
- README: Shift-drag takes a spell off a slot.

## 0.5.1

- New name in the AddOns list: "Paddle Pages - Extra Gamepad & Controller Action Bars",
  with a new description and icon.
- MIT license.
- Rewritten README with setup steps and known limits.
- Removed the check for a second enabled copy of the addon.

## 0.5.0

- Settings menu: type `/pp`, or open it from the game options under AddOns. It opens by
  itself the first time you log in with no paddle keys set.
  - Left and right paddle keys, each with a Change button (hover for help, Esc cancels).
  - Lock spell slots: stops spells being dropped on or dragged off the slots.
  - Move panels, Reset positions.
  - Advanced: panel size, resting opacity, show only while the Gamepad UI is on.
  - While the menu is open the panels show at full brightness, even with the Gamepad UI off.
- `/pp help` lists the slash commands (plain `/pp` now opens the menu).
- If two copies of the addon are enabled, the second one stays off and says so.

## 0.4.0

- Layouts are saved per character and per spec. Switching spec swaps the pages
  (in combat, the swap waits until combat ends).
- Layouts from 0.3 and earlier move into the current spec the first time a character logs in.

## 0.3.1

- The panels now follow Forever's "Enable Gamepad UI" option (InputDeviceInterfaceStyle).
  0.3 followed GamePadEnable, which stays on while a controller is in use, so the panels never hid.

## 0.3

- Panels show, and paddle keys are bound, only while the Gamepad UI is on. `/pp auto off` turns this off.
