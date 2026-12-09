# Doom for Sprint

A Sprint rewrite of the renderer and game logic of id Software's linuxdoom-1.10.
It is a derived work of the GPL-2.0 DOOM source release and is licensed
**GPL-2.0-or-later**; see the notice below. It is kept in this directory so the rest
of the repository is not affected.

A WAD is not included. Freedoom works (`freedoom1.wad`).

Files: `doom_wad` (WAD reader), `doom_data`, `doom_level`, `doom_render` (float BSP renderer),
`doom_info` (generated from info.c by `tools/gen_info.py`), `doom_game` (play simulation).
The SprintOS client is `client/doom.sp` (+ `client/doomboot.sp`); test with `tests/doom_test.py`. Check this repository out as `examples/doom` of the Sprint checkout (next to the Sprint-OS checkout in `os/`).

Status: the whole game loop of Doom 1 - renderer, monsters (including the big ones), weapons, pickups, specials, lights, level progression, menu, sound effects. Music (MUS) is not played; Doom 2 only features (the icon of sin, Keen) are missing.

DOOM Source Code (C) 1993-1996 id Software, Inc.
This program is free software; you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation; either version 2 of the License, or (at your option) any later version.
