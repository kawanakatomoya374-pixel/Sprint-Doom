# One finished picture: the 3D view, the weapon, the status bar and the message line (shared by the OS client and the host test).
import doom_info as info

export func draw_frame(g, rnd, hud):
    let p = g.player
    let pl = g.pl
    rnd.extralight = g.extralight
    rnd.fixed = 32 if pl.invuln > 0 and (pl.invuln > 140 or (pl.invuln & 8) != 0) else -1
    rnd.render(p.x, p.y, g.viewz, p.angle)
    rnd.draw_things(g.things, info.SPRNAMES)
    if not pl.dead:
        for i in range(2):
            let st = pl.psp_state[i]
            if st != 0:
                rnd.draw_psp(info.SPRNAMES[info.ST_SPRITE[st]], info.ST_FRAME[st], pl.psp_sx[i], pl.psp_sy[i], p.sec, i == 1)
    rnd.dup_cols()
    hud.draw(g)
    if pl.message != "":
        hud.text(pl.message, 2, 2)
