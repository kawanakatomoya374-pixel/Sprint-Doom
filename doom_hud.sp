# The status bar and the heads-up message, drawn into the 320x200 picture (rows 168..199 belong to the bar).
# After st_stuff.c / st_lib.c / hu_stuff.c of the original DOOM source (GPL-2.0-or-later).
import math
import str
import doom_weapon as weapon

const SW = 320

class Pic:
    let p = nil
    func init(self, p):
        self.p = p

export class Hud:
    let dat = nil
    let fb = nil
    let bar = nil
    let arms_bg = nil
    let num = nil          # STTNUM0..9
    let prcnt = nil
    let minus = nil
    let ynum = nil         # STYSNUM0..9 (small yellow)
    let gnum = nil         # STGNUM2..7 (grey), index 0..9
    let keys = nil
    let faces = nil        # name -> patch
    let font = nil         # ASCII 33..95 -> patch
    let facetimer = 0
    let facelook = 0

    func init(self, dat, fb):
        self.dat = dat
        self.fb = fb
        let w = dat.w
        self.bar = self.get("STBAR")
        self.arms_bg = self.get("STARMS")
        self.num = []
        self.ynum = []
        self.gnum = []
        for i in range(10):
            self.num.append(self.get("STTNUM" .. to_string(i)))
            self.ynum.append(self.get("STYSNUM" .. to_string(i)))
            self.gnum.append(self.get("STGNUM" .. to_string(i)))
        self.prcnt = self.get("STTPRCNT")
        self.minus = self.get("STTMINUS")
        self.keys = []
        for i in range(6):
            self.keys.append(self.get("STKEYS" .. to_string(i)))
        self.faces = {}
        for pn in range(5):
            for lk in range(3):
                let nm = "STFST" .. to_string(pn) .. to_string(lk)
                self.faces[nm] = self.get(nm)
            self.faces["STFOUCH" .. to_string(pn)] = self.get("STFOUCH" .. to_string(pn))
            self.faces["STFKILL" .. to_string(pn)] = self.get("STFKILL" .. to_string(pn))
            self.faces["STFEVL" .. to_string(pn)] = self.get("STFEVL" .. to_string(pn))
        self.faces["STFGOD0"] = self.get("STFGOD0")
        self.faces["STFDEAD0"] = self.get("STFDEAD0")
        self.font = []
        for c in range(33, 96):
            let nm = "STCFN" .. (("00" .. to_string(c)) if c < 100 else to_string(c))
            self.font.append(self.get(nm))

    func get(self, name):
        let l = self.dat.w.find(name)
        if l < 0:
            return nil
        return self.dat.patch(l)

    # a picture at (x, y) of the 320x200 screen, offsets applied, palette indexes as they are
    func blit(self, p, x, y):
        if p == nil:
            return nil
        let fb = self.fb
        let x0 = x - p.left
        let y0 = y - p.top
        let h = p.height
        let cols = p.cols
        for cx in range(p.width):
            let sx = x0 + cx
            if sx < 0 or sx >= SW:
                continue
            let base = cx * h
            for cy in range(h):
                let sy = y0 + cy
                if sy < 0 or sy >= 200:
                    continue
                let c = cols[base + cy]
                if c >= 0:
                    fb[sy * SW + sx] = c

    # a number whose right edge is at x
    func number(self, set, x, y, v, width):
        let neg = v < 0
        if neg:
            v = -v
        let w = set[0].width if set[0] != nil else 14
        let digits = []
        if v == 0:
            digits.append(0)
        while v > 0 and len(digits) < width:
            digits.append(v % 10)
            v = v // 10
        let cx = x
        for d in digits:
            cx = cx - w
            self.blit(set[d], cx, y)
        if neg and self.minus != nil:
            self.blit(self.minus, cx - 8, y)

    func face(self, g):
        let pl = g.pl
        let hp = g.player.health
        if hp < 0:
            hp = 0
        let pain = ((100 - (hp if hp < 100 else 100)) * 5) // 101
        if pl.dead:
            return "STFDEAD0"
        if pl.invuln > 0:
            return "STFGOD0"
        if pl.damagecount > 20:
            return "STFOUCH" .. to_string(pain)
        if pl.damagecount > 0:
            return "STFKILL" .. to_string(pain)
        self.facetimer = self.facetimer - 1
        if self.facetimer <= 0:
            self.facetimer = 17 + g.rnd() % 20
            self.facelook = g.rnd() % 3
        return "STFST" .. to_string(pain) .. to_string(self.facelook)

    func draw(self, g):
        let pl = g.pl
        self.blit(self.bar, 0, 168)
        self.blit(self.arms_bg, 104, 168)
        # ammo of the ready weapon
        let at = weapon.W_AMMO[pl.ready]
        if at < 4:
            self.number(self.num, 44, 171, pl.ammo[at], 3)
        self.number(self.num, 90, 171, g.player.health, 3)
        self.blit(self.prcnt, 90, 171)
        self.number(self.num, 221, 171, pl.armor, 3)
        self.blit(self.prcnt, 221, 171)
        # which weapons the player has
        for i in range(6):
            let w = i + 1               # weapons 2..7 are shown as 2..7 (index 1..6)
            let owned = pl.owned[w] or (w == 2 and pl.owned[8])
            let set = self.ynum if owned else self.gnum
            self.blit(set[i + 2], 111 + (i % 3) * 12, 172 + (i // 3) * 10)
        self.blit(self.faces[self.face(g)], 143, 168)
        # keys
        for k in range(3):
            let card = (pl.keys & (1 << k)) != 0
            let skull = (pl.keys & (8 << k)) != 0
            if skull:
                self.blit(self.keys[3 + k], 239, 171 + k * 10)
            elif card:
                self.blit(self.keys[k], 239, 171 + k * 10)
        # the small ammo counters
        let ys = [173, 179, 191, 185]
        for k in range(4):
            self.number(self.ynum, 288, ys[k], pl.ammo[k], 3)
            self.number(self.ynum, 314, ys[k], pl.maxammo[k], 3)

    # a line of text in the HU font at (x, y)
    func text(self, s, x, y):
        let bt = str.to_bytes(s)
        let cx = x
        for c in bt:
            if c >= 97 and c <= 122:
                c = c - 32
            if c < 33 or c > 95:
                cx = cx + 4
                continue
            let p = self.font[c - 33]
            if p == nil:
                cx = cx + 4
                continue
            self.blit(p, cx, y)
            cx = cx + p.width
