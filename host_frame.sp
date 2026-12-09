# Host test: runs a few tics of E1M1 (walk, fire) and writes one picture (frame.png). usage: sprint run --allow-read=. --allow-write=. host_frame.sp   (needs freedoom1.wad, or any WAD, in the current directory)
import doom_wad as wad
import doom_data as data
import doom_level as level
import doom_render as render
import doom_info as info
import doom_game as game
import doom_hud as hudm
import doom_view as view
import gfx
let w = wad.load("freedoom1.wad")
let d = data.Data(w)
let l = level.Level()
l.load(w, d, "E1M1")
let r = render.Renderer(d)
r.set_level(l, "SKY1")
let g = game.Game(l, d)
let hud = hudm.Hud(d, r.fb)
let cmd = game.Cmd()
let c = gfx.canvas(320, 200, 0)
cmd.forward = 50
for k in range(100):
    g.tick(cmd)
cmd.forward = 0
cmd.fire = true
for k in range(4):
    g.tick(cmd)
g.pl.message = "Picked up a clip."
view.draw_frame(g, r, hud)
for y in range(200):
    for x in range(320):
        c.pixel(x, y, d.pal[r.fb[y * 320 + x]])
c.save_png("frame.png")
print("ok", g.pl.ammo)
