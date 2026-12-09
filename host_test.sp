import doom_wad as wad
import doom_data as data
import doom_level as level
import doom_render as render
import doom_info as info
import doom_game as game
import gfx
import time
let w = wad.load("/tmp/claude-0/s/738225591970/scratchpad/wadpkg/x/usr/share/games/doom/freedoom1.wad")
let d = data.Data(w)
let l = level.Level()
l.load(w, d, "E1M1")
let r = render.Renderer(d)
r.set_level(l, "SKY1")
let g = game.Game(l, d)
let cmd = game.Cmd()
let c = gfx.canvas(320, 200, 0)
let t0 = time.now()
cmd.forward = 50
for k in range(140):
    cmd.turn = 0.0
    if k > 60 and k < 80:
        cmd.turn = 0.05
    g.tick(cmd)
let p = g.player
print("player", p.x, p.y, p.z, p.angle, "tick s", (time.now() - t0))
r.render(p.x, p.y, g.viewz, p.angle)
r.draw_things(g.things, info.SPRNAMES)
for y in range(200):
    for x in range(320):
        c.pixel(x, y, d.pal[r.fb[y * 320 + x]])
c.save_png("/tmp/claude-0/s/738225591970/scratchpad/f2.png")
