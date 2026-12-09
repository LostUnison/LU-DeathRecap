# LU - Death Recap v1.0

Shows what killed you on WoW 3.3.5a (Warmane, Interface 30300). It lists your last hits, heals and absorbs before death, with health after each event, like the retail death recap.

Standalone. It needs no other addon. If ElvUI or LU - UI is loaded, the window is skinned to match.

## Screenshots
![Death Recap window](screenshots/recap%20window.png)

The Report button output in chat:

![Report in chat](screenshots/report%20chat.png)

## Install
Download `LU-DeathRecap v1.0.zip` from the [Releases](../../releases) page (not the green Code button).
1. Close the game.
2. Unzip so you get `Interface\AddOns\LU-DeathRecap\` (the folder must be named `LU-DeathRecap`).
3. Start the game and check the addon is enabled on the character select AddOns screen.

## Use
- When you die, a chat line shows the killer and a clickable `[Show Death Recap]` link. A "Death Recap" button also appears under the Release Spirit popup.
- `/recap` or `/deathrecap`: open or close the window.
- `/recap chat`: turn the death chat message on or off.
- `/recap clear`: erase the saved history.
- In the window: hover a row for details, shift-click a row to link the spell, Previous and Next browse older deaths, scroll with the mouse wheel.
- **Report** sends the killing blow and up to 4 earlier hits to raid or party chat (or only to you when solo). It posts publicly, so use it on purpose.

## Data
Last 10 deaths per character are saved in `WTF\...\SavedVariables\DeathRecapDB.lua`. Only combat events that hit you are stored (spell, source name, amounts, your health). Nothing is sent anywhere by the addon.

## Known limits
- Only events seen by the combat log are recorded. Deaths without a logged cause (some scripted or instant kills) may show no data or "You died".
- The last 20 seconds and 40 events before death are kept.
- Damage shields and splits are counted as damage. Absorbs, resists and blocks show as grey amounts.
- Developed and checked on Warmane (3.3.5a). Other servers are not verified.

## Report a bug
Open an [issue](../../issues) and fill in:

Please include:
```
Addon version: 1.0
Other addons (ElvUI / LU - UI / others):
What happened:
What you expected:
Steps to reproduce:
Error text (use /console scriptErrors 1 to see Lua errors):
```

## Announcement text
Plain text for a YouTube community post or a Discord message:

```
LU - Death Recap v1.0 is out!

Died in a raid and not sure why? Death Recap shows the last 20 seconds before your death: every hit, heal and absorb, with your health after each one. Like the retail death recap, for WotLK 3.3.5a.

- Click [Show Death Recap] in chat, or type /recap
- Hover a row for details, shift-click to link the spell
- Browse your last 10 deaths
- Works alone, skinned automatically if you use ElvUI

Free and open source (MIT).
Download: https://github.com/LostUnison/LU-DeathRecap/releases/tag/v1.0
Guide and install steps: https://lostunison.github.io/guides/lu-death-recap.html
Bugs and ideas: https://github.com/LostUnison/LU-DeathRecap/issues
Discord: https://discord.gg/8RkvPmG8gt
```

## License
MIT, see LICENSE.
