# Software renderer: BSP front-to-back walk, per-column wall drawing with Doom's ceiling/floor clip arrays,
# flats drawn per column with a per-row distance table, sky, and a per-pixel depth buffer used by sprites.
# Output: 8-bit palette indices in `fb` (320x200), shaded through the COLORMAP like the original.
import typed
import math
import doom_level as level

export const SW = 320
export const SH = 200
export const VH = 168       # the 3D view: the status bar takes the rest
const NEAR = 1.0
const FOCAL = 160.0
const CX = 160.0
const CY = 84.0

export class Renderer:
    let fb = nil
    let zb = nil
    let lvl = nil
    let dat = nil
    let cmap = nil
    let ceilclip = nil
    let floorclip = nil
    let filled = nil
    let left = 0
    let camx = 0.0
    let camy = 0.0
    let viewz = 0.0
    let fx = 1.0
    let fy = 0.0
    let rx = 0.0
    let ry = -1.0
    let extralight = 0
    let colx = nil       # ray direction per column (world)
    let coly = nil
    let rowinv = nil     # FOCAL / |y + 0.5 - CY|
    let wlight = nil     # [lightnum * 48 + j] -> colormap row * 256
    let zlight = nil     # [lightnum * 128 + j]
    let sky_tex = nil
    let sky_cols = nil
    let sky_h = 0
    let sky_w = 0
    let angle = 0.0
    let fixed = -1       # fixed colormap row (invulnerability), -1 none
    let nsegs_drawn = 0

    func init(self, dat):
        self.dat = dat
        self.cmap = dat.cmap
        self.fb = typed.u8(SW * SH)
        self.zb = typed.f32(SW * SH)
        self.ceilclip = typed.i32(SW)
        self.floorclip = typed.i32(SW)
        self.filled = typed.u8(SW)
        self.colx = typed.f64(SW)
        self.coly = typed.f64(SW)
        self.rowinv = typed.f64(SH)
        for y in range(SH):
            let dy = y + 0.5 - CY
            if dy < 0.0:
                dy = -dy
            if dy < 0.01:
                dy = 0.01
            self.rowinv[y] = FOCAL / dy
        self.wlight = typed.i32(16 * 48)
        self.zlight = typed.i32(16 * 128)
        for i in range(16):
            let startmap = ((15 - i) * 2) * 32 // 16
            for j in range(48):
                let lv = startmap - j // 2
                if lv < 0:
                    lv = 0
                if lv > 31:
                    lv = 31
                self.wlight[i * 48 + j] = lv * 256
            for j in range(128):
                let sc = (655360 // (j + 1)) >> 12
                let lv = startmap - sc // 2
                if lv < 0:
                    lv = 0
                if lv > 31:
                    lv = 31
                self.zlight[i * 128 + j] = lv * 256

    func set_level(self, lvl, sky):
        self.lvl = lvl
        let st = self.dat.texnum(sky)
        if st >= 0:
            let t = self.dat.texture(st)
            self.sky_cols = t.cols
            self.sky_h = t.height
            self.sky_w = t.width

    func light_num(self, sec):
        let n = (self.lvl.sec_light[sec] >> 4) + self.extralight
        if n < 0:
            n = 0
        if n > 15:
            n = 15
        return n

    func render(self, x, y, z, ang):
        self.camx = x
        self.camy = y
        self.viewz = z
        self.angle = ang
        self.fx = math.cos(ang)
        self.fy = math.sin(ang)
        self.rx = self.fy
        self.ry = -self.fx
        let colx = self.colx
        let coly = self.coly
        for i in range(SW):
            let k = (i + 0.5 - CX) / FOCAL
            colx[i] = self.fx + self.rx * k
            coly[i] = self.fy + self.ry * k
        self.ceilclip.fill(-1)
        self.floorclip.fill(VH)
        self.filled.fill(0)
        self.left = SW
        self.zb.fill(1.0e9)
        self.nsegs_drawn = 0
        self.bsp(self.lvl.nnodes - 1)

    # the picture is drawn at even columns only (half the work); copy each even column of the 3D view to the next one.
    # dupfn(fb, width, rows) may be a native implementation supplied by the client.
    let dupfn = nil
    func dup_cols(self):
        if self.dupfn != nil:
            self.dupfn(self.fb, SW, VH)
            return nil
        let fb = self.fb
        for y in range(VH):
            let o = y * SW
            for x in range(0, SW, 2):
                fb[o + x + 1] = fb[o + x]

    func check_box(self, node, c):
        let lvl = self.lvl
        let b = node * 8 + c * 4
        let top = lvl.nd_box[b]
        let bot = lvl.nd_box[b + 1]
        let lft = lvl.nd_box[b + 2]
        let rgt = lvl.nd_box[b + 3]
        # inside the box: always visible
        if self.camx >= lft and self.camx <= rgt and self.camy >= bot and self.camy <= top:
            return true
        let minx = 1.0e9
        let maxx = -1.0e9
        let anyfront = false
        for k in range(4):
            let px = lft
            if (k & 1) != 0:
                px = rgt
            let py = bot
            if (k & 2) != 0:
                py = top
            let dx = px - self.camx
            let dy = py - self.camy
            let d = dx * self.fx + dy * self.fy
            if d < NEAR:
                if d > -1.0e-9 or true:
                    anyfront = true
                    minx = -1.0e9
                    maxx = 1.0e9
                continue
            anyfront = true
            let sx = CX + (dx * self.rx + dy * self.ry) * FOCAL / d
            if sx < minx:
                minx = sx
            if sx > maxx:
                maxx = sx
        if not anyfront:
            return false
        let a = math.floor(minx)
        let e = math.floor(maxx)
        if a < 0:
            a = 0
        if e > SW - 1:
            e = SW - 1
        if a > e:
            return false
        let filled = self.filled
        for x in range(a, e + 1):
            if filled[x] == 0:
                return true
        return false

    func bsp(self, node):
        if self.left <= 0:
            return
        let lvl = self.lvl
        if node < 0:
            self.draw_ss(-1 - node)
            return
        let side = 1
        if (self.camx - lvl.nd_x[node]) * lvl.nd_dy[node] - (self.camy - lvl.nd_y[node]) * lvl.nd_dx[node] > 0.0:
            side = 0
        self.bsp(lvl.nd_child[node * 2 + side])
        if self.check_box(node, side ^ 1):
            self.bsp(lvl.nd_child[node * 2 + (side ^ 1)])

    func draw_ss(self, ss):
        let lvl = self.lvl
        let first = lvl.ss_first[ss]
        for i in range(first, first + lvl.ss_n[ss]):
            self.add_seg(i)

    func add_seg(self, i):
        let lvl = self.lvl
        let v1 = lvl.sg_v1[i]
        let v2 = lvl.sg_v2[i]
        let x1 = lvl.vx[v1]
        let y1 = lvl.vy[v1]
        let x2 = lvl.vx[v2]
        let y2 = lvl.vy[v2]
        let s = (x2 - x1) * (self.camy - y1) - (y2 - y1) * (self.camx - x1)
        if s >= 0.0:
            return
        let ax = x1 - self.camx
        let ay = y1 - self.camy
        let bx = x2 - self.camx
        let by = y2 - self.camy
        let d1 = ax * self.fx + ay * self.fy
        let l1 = ax * self.rx + ay * self.ry
        let d2 = bx * self.fx + by * self.fy
        let l2 = bx * self.rx + by * self.ry
        if d1 < NEAR and d2 < NEAR:
            return
        let t1 = 0.0
        let t2 = 1.0
        if d1 < NEAR:
            let t = (NEAR - d1) / (d2 - d1)
            l1 = l1 + t * (l2 - l1)
            d1 = NEAR
            t1 = t
        elif d2 < NEAR:
            let t = (NEAR - d1) / (d2 - d1)
            l2 = l1 + t * (l2 - l1)
            d2 = NEAR
            t2 = t
        let sx1 = CX + l1 * FOCAL / d1
        let sx2 = CX + l2 * FOCAL / d2
        if sx1 >= sx2:
            return
        let xs = -math.floor(0.5 - sx1 + CX - CX)
        let xe = -math.floor(0.5 - sx2) - 1
        if xs < 0:
            xs = 0
        if xe > SW - 1:
            xe = SW - 1
        if xs > xe:
            return
        let front = lvl.sg_front[i]
        let back = lvl.sg_back[i]
        let solid = false
        if back < 0:
            solid = true
        else:
            if lvl.sec_ceil[back] <= lvl.sec_floor[front] or lvl.sec_floor[back] >= lvl.sec_ceil[front]:
                solid = true
            elif lvl.sec_ceil[back] == lvl.sec_ceil[front] and lvl.sec_floor[back] == lvl.sec_floor[front] and lvl.sec_cfl[back] == lvl.sec_cfl[front] and lvl.sec_ffl[back] == lvl.sec_ffl[front] and lvl.sec_light[back] == lvl.sec_light[front] and lvl.sd_mid[lvl.sg_sd[i]] < 0:
                return
        let sd = lvl.sg_sd[i]
        let base = lvl.sg_off[i] + lvl.sd_xoff[sd]
        let len = lvl.sg_len[i]
        self.wall(i, sd, front, back, solid, l1, d1, l2, d2, base + t1 * len, base + t2 * len, xs, xe, v1 == v2)

    func wall(self, i, sd, front, back, solid, l1, d1, l2, d2, u1, u2, xs, xe, dummy):
        let lvl = self.lvl
        let dat = self.dat
        let viewz = self.viewz
        let fb = self.fb
        let zb = self.zb
        let ceilclip = self.ceilclip
        let floorclip = self.floorclip
        let filled = self.filled
        let cmapd = self.cmap
        let ld = lvl.sg_ld[i]
        let flags = lvl.ld_flags[ld]
        let fc = lvl.sec_ceil[front]
        let ff = lvl.sec_floor[front]
        let worldtop = fc - viewz
        let worldbottom = ff - viewz
        # lighting with the fake contrast of the original
        let lightnum = self.light_num(front)
        let vy1 = lvl.vy[lvl.sg_v1[i]]
        let vy2 = lvl.vy[lvl.sg_v2[i]]
        let vx1 = lvl.vx[lvl.sg_v1[i]]
        let vx2 = lvl.vx[lvl.sg_v2[i]]
        if vy1 == vy2:
            lightnum = lightnum - 1
        elif vx1 == vx2:
            lightnum = lightnum + 1
        if lightnum < 0:
            lightnum = 0
        if lightnum > 15:
            lightnum = 15
        let wl = self.wlight
        let wlbase = lightnum * 48
        let mid_tex = -1
        let top_tex = -1
        let bot_tex = -1
        let midcols = nil
        let midh = 0
        let midmask = 0
        let topcols = nil
        let toph = 0
        let topmask = 0
        let botcols = nil
        let both = 0
        let botmask = 0
        let midtexmid = 0.0
        let toptexmid = 0.0
        let bottexmid = 0.0
        let worldhigh = 0.0
        let worldlow = 0.0
        let markfloor = true
        let markceil = true
        let bc = 0.0
        let bf = 0.0
        let skyceil = lvl.sec_cfl[front] == lvl.sky_flat
        if back < 0:
            mid_tex = lvl.sd_mid[sd]
            if mid_tex >= 0:
                let t = dat.texture(mid_tex)
                midcols = t.cols
                midh = t.height
                let m = 1
                while m * 2 <= t.width:
                    m = m * 2
                midmask = m - 1
                if (flags & level.ML_DONTPEGBOTTOM) != 0:
                    midtexmid = (ff + midh) - viewz
                else:
                    midtexmid = worldtop
                midtexmid = midtexmid + lvl.sd_yoff[sd]
        else:
            bc = lvl.sec_ceil[back]
            bf = lvl.sec_floor[back]
            worldhigh = bc - viewz
            worldlow = bf - viewz
            if skyceil and lvl.sec_cfl[back] == lvl.sky_flat:
                worldhigh = worldtop
            if worldlow != worldbottom or lvl.sec_ffl[back] != lvl.sec_ffl[front] or lvl.sec_light[back] != lvl.sec_light[front]:
                markfloor = true
            else:
                markfloor = false
            if worldhigh != worldtop or lvl.sec_cfl[back] != lvl.sec_cfl[front] or lvl.sec_light[back] != lvl.sec_light[front]:
                markceil = true
            else:
                markceil = false
            if bc <= ff or bf >= fc:
                markceil = true
                markfloor = true
            if worldhigh < worldtop:
                top_tex = lvl.sd_top[sd]
                if top_tex >= 0:
                    let t = dat.texture(top_tex)
                    topcols = t.cols
                    toph = t.height
                    let m = 1
                    while m * 2 <= t.width:
                        m = m * 2
                    topmask = m - 1
                    if (flags & level.ML_DONTPEGTOP) != 0:
                        toptexmid = worldtop
                    else:
                        toptexmid = (bc + toph) - viewz
                    toptexmid = toptexmid + lvl.sd_yoff[sd]
            if worldlow > worldbottom:
                bot_tex = lvl.sd_bot[sd]
                if bot_tex >= 0:
                    let t = dat.texture(bot_tex)
                    botcols = t.cols
                    both = t.height
                    let m = 1
                    while m * 2 <= t.width:
                        m = m * 2
                    botmask = m - 1
                    if (flags & level.ML_DONTPEGBOTTOM) != 0:
                        bottexmid = worldtop
                    else:
                        bottexmid = worldlow
                    bottexmid = bottexmid + lvl.sd_yoff[sd]
        let two = back >= 0
        let has_top = topcols != nil
        let has_bot = botcols != nil
        let dl = l2 - l1
        let dd = d2 - d1
        for x in range(xs + (xs & 1), xe + 1, 2):
            if filled[x] != 0:
                continue
            let k = (x + 0.5 - CX) / FOCAL
            let den = dl - k * dd
            let sp = 0.0
            if den > 1.0e-9 or den < -1.0e-9:
                sp = (k * d1 - l1) / den
            if sp < 0.0:
                sp = 0.0
            if sp > 1.0:
                sp = 1.0
            let depth = d1 + sp * dd
            if depth < NEAR:
                depth = NEAR
            let scale = FOCAL / depth
            let u = u1 + sp * (u2 - u1)
            let yl = -math.floor(0.5 - (CY - worldtop * scale))
            let yh = -math.floor(0.5 - (CY - worldbottom * scale)) - 1
            let cc = ceilclip[x]
            let fl = floorclip[x]
            if yl < cc + 1:
                yl = cc + 1
            let j = math.floor(2560.0 / depth)
            if j > 47:
                j = 47
            let rowoff = wl[wlbase + j]
            if markceil:
                let top = cc + 1
                let bottom = yl - 1
                if bottom >= fl:
                    bottom = fl - 1
                if top <= bottom:
                    self.flat_col(x, top, bottom, fc - viewz, lvl.sec_cfl[front], self.light_num(front), skyceil)
            if yh >= fl:
                yh = fl - 1
            if markfloor:
                let top = yh + 1
                let bottom = fl - 1
                if top <= cc:
                    top = cc + 1
                if top <= bottom:
                    self.flat_col(x, top, bottom, ff - viewz, lvl.sec_ffl[front], self.light_num(front), false)
            if not two:
                if midcols != nil and yl <= yh:
                    let col = (math.floor(u) & midmask) * midh
                    let iscale = depth / FOCAL
                    let row = midtexmid + (yl + 0.5 - CY) * iscale
                    let p = yl * SW + x
                    for y in range(yl, yh + 1):
                        let c = midcols[col + math.floor(row) % midh]
                        if c >= 0:
                            fb[p] = cmapd[rowoff + c]
                            zb[p] = depth
                        row = row + iscale
                        p = p + SW
                ceilclip[x] = VH
                floorclip[x] = -1
            else:
                if has_top:
                    let mid = math.floor(0.0)
                    mid = -math.floor(0.5 - (CY - worldhigh * scale)) - 1
                    if mid >= fl:
                        mid = fl - 1
                    if mid >= yl:
                        let col = (math.floor(u) & topmask) * toph
                        let iscale = depth / FOCAL
                        let row = toptexmid + (yl + 0.5 - CY) * iscale
                        let p = yl * SW + x
                        for y in range(yl, mid + 1):
                            let c = topcols[col + math.floor(row) % toph]
                            if c >= 0:
                                fb[p] = cmapd[rowoff + c]
                                zb[p] = depth
                            row = row + iscale
                            p = p + SW
                        ceilclip[x] = mid
                    else:
                        ceilclip[x] = yl - 1
                elif markceil:
                    ceilclip[x] = yl - 1
                if has_bot:
                    let mid = -math.floor(0.5 - (CY - worldlow * scale))
                    if mid <= ceilclip[x]:
                        mid = ceilclip[x] + 1
                    if mid <= yh:
                        let col = (math.floor(u) & botmask) * both
                        let iscale = depth / FOCAL
                        let row = bottexmid + (mid + 0.5 - CY) * iscale
                        let p = mid * SW + x
                        for y in range(mid, yh + 1):
                            let c = botcols[col + math.floor(row) % both]
                            if c >= 0:
                                fb[p] = cmapd[rowoff + c]
                                zb[p] = depth
                            row = row + iscale
                            p = p + SW
                        floorclip[x] = mid
                    else:
                        floorclip[x] = yh + 1
                elif markfloor:
                    floorclip[x] = yh + 1
            if solid:
                filled[x] = 1
                filled[x + 1] = 1
                self.left = self.left - 2

    # a vertical run of a flat (floor or ceiling) or sky in column x, rows y0..y1
    func flat_col(self, x, y0, y1, hh, flatid, lightnum, sky):
        let fb = self.fb
        let zb = self.zb
        if hh < 0.0:
            hh = -hh
        if sky or flatid == self.lvl.sky_flat:
            self.sky_col(x, y0, y1)
            return
        let flat = self.lvl.flats[flatid]
        if flat == nil:
            return
        let cmapd = self.cmap
        let zl = self.zlight
        let zbase = lightnum * 128
        let rowinv = self.rowinv
        let dx = self.colx[x]
        let dy = self.coly[x]
        let camx = self.camx + 32768.0
        let camy = 32768.0 - self.camy
        let p = y0 * SW + x
        for y in range(y0, y1 + 1):
            let depth = hh * rowinv[y]
            let wx = camx + dx * depth
            let wy = camy - dy * depth
            let ui = math.floor(wx) & 63
            let vi = math.floor(wy) & 63
            let j = math.floor(depth * 0.0625)
            if j > 127:
                j = 127
            fb[p] = cmapd[zl[zbase + j] + flat[vi * 64 + ui]]
            zb[p] = depth
            p = p + SW

    func sky_col(self, x, y0, y1):
        let fb = self.fb
        let zb = self.zb
        let cols = self.sky_cols
        if cols == nil:
            return
        let h = self.sky_h
        let w = self.sky_w
        let a = math.atan2(self.coly[x], self.colx[x])
        let col = (math.floor(a * 1024.0 / 6.283185307179586) & (w - 1)) * h
        let p = y0 * SW + x
        for y in range(y0, y1 + 1):
            let r = y
            if r >= h:
                r = h - 1
            let c = cols[col + r]
            if c >= 0:
                fb[p] = c
            zb[p] = 1.0e9
            p = p + SW

    # ---- sprites: things sorted far to near, drawn column by column with a per-pixel depth test against the walls and flats ----
    func draw_things(self, things, sprnames):
        let vis = []
        let dat = self.dat
        let camx = self.camx
        let camy = self.camy
        for t in things:
            if t.sprite < 0 or t.hidden:
                continue
            let dx = t.x - camx
            let dy = t.y - camy
            let d = dx * self.fx + dy * self.fy
            if d < NEAR:
                continue
            let lat = dx * self.rx + dy * self.ry
            # quick reject: far outside the view
            if lat * FOCAL / d < -CX - 200.0 or lat * FOCAL / d > CX + 200.0:
                continue
            let frames = dat.sprframes[sprnames[t.sprite]]
            if frames == nil:
                continue
            let fr = frames[t.frame & 31]
            let rot = 0
            if fr[0][0] != fr[0][1] or fr[0][0] != fr[0][4]:
                let a = math.atan2(dy, dx)
                rot = math.floor((a - t.angle) / 0.7853981633974483 + 4.5) % 8
            let lump = fr[0][rot]
            if lump < 0:
                continue
            vis.append([d, lat, t, lump, fr[1][rot]])
        vis.sort(func(a, b): b[0] - a[0])
        for v in vis:
            self.draw_sprite(v[0], v[1], v[2], v[3], v[4])

    func draw_sprite(self, depth, lat, t, lump, flip):
        let p = self.dat.patch(lump)
        let scale = FOCAL / depth
        let sxc = CX + lat * scale
        let left = p.left
        if flip:
            left = p.width - p.left
        let x1f = sxc - left * scale
        let x2f = x1f + p.width * scale
        let ytop = CY - (t.z + p.top - self.viewz) * scale
        let ybot = ytop + p.height * scale
        let xs = -math.floor(0.5 - x1f)
        let xe = -math.floor(0.5 - x2f) - 1
        if xs < 0:
            xs = 0
        if xe > SW - 1:
            xe = SW - 1
        let ys = -math.floor(0.5 - ytop)
        let ye = -math.floor(0.5 - ybot) - 1
        if ys < 0:
            ys = 0
        if ye > VH - 1:
            ye = VH - 1
        if xs > xe or ys > ye:
            return
        let fb = self.fb
        let zb = self.zb
        let cols = p.cols
        let ph = p.height
        let pw = p.width
        let cmapd = self.cmap
        let lightnum = self.light_num(t.sec)
        let j = math.floor(2560.0 / depth)
        if j > 47:
            j = 47
        let rowoff = self.wlight[lightnum * 48 + j]
        if (t.frame & 32768) != 0:
            rowoff = 0
        if self.fixed >= 0:
            rowoff = self.fixed * 256
        let inv = 1.0 / scale
        let dz = depth - 2.0
        for x in range(xs + (xs & 1), xe + 1, 2):
            let u = math.floor((x + 0.5 - x1f) * inv)
            if u < 0 or u >= pw:
                continue
            if flip:
                u = pw - 1 - u
            let col = u * ph
            let row = (ys + 0.5 - ytop) * inv
            let q = ys * SW + x
            for y in range(ys, ye + 1):
                if zb[q] >= dz:
                    let r = math.floor(row)
                    if r >= 0 and r < ph:
                        let c = cols[col + r]
                        if c >= 0:
                            fb[q] = cmapd[rowoff + c]
                row = row + inv
                q = q + SW

    # the weapon sprite (and its flash) at (sx, sy) of the 320x200 screen: no depth test, lit by its sector (or full bright)
    func draw_psp(self, name, frame, sx, sy, sec, fullbright):
        let frames = self.dat.sprframes[name]
        if frames == nil:
            return nil
        let fr = frames[frame & 31]
        let lump = fr[0][0]
        if lump < 0:
            return nil
        let p = self.dat.patch(lump)
        let flip = fr[1][0]
        let left = p.left
        if flip:
            left = p.width - p.left
        let x1 = math.floor(sx - left)
        let y1 = math.floor(CY - 100.0 + sy - p.top)
        let rowoff = 0
        if not fullbright and (frame & 32768) == 0:
            rowoff = self.wlight[self.light_num(sec) * 48 + 47]
        if self.fixed >= 0:
            rowoff = self.fixed * 256
        let fb = self.fb
        let cmapd = self.cmap
        let h = p.height
        let cols = p.cols
        for cx in range(p.width):
            let x = x1 + cx
            if x < 0 or x >= SW or (x & 1) != 0:
                continue
            let u = cx
            if flip:
                u = p.width - 1 - cx
            let base = u * h
            for cy in range(h):
                let y = y1 + cy
                if y < 0 or y >= VH:
                    continue
                let c = cols[base + cy]
                if c >= 0:
                    fb[y * SW + x] = cmapd[rowoff + c]
