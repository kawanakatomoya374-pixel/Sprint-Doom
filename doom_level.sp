# Level (map) loading: the on-disk structures of a Doom map as struct-of-arrays, plus BSP point queries.
import math
import typed
import doom_wad as wad
import doom_data as data

export const ML_BLOCKING = 1
export const ML_BLOCKMONSTERS = 2
export const ML_TWOSIDED = 4
export const ML_DONTPEGTOP = 8
export const ML_DONTPEGBOTTOM = 16
export const ML_SECRET = 32
export const ML_SOUNDBLOCK = 64
export const ML_DONTDRAW = 128
export const ML_MAPPED = 256

export class Level:
    let name = ""
    # vertices
    let nverts = 0
    let vx = nil
    let vy = nil
    # linedefs
    let nlines = 0
    let ld_v1 = nil
    let ld_v2 = nil
    let ld_flags = nil
    let ld_special = nil
    let ld_tag = nil
    let ld_s0 = nil
    let ld_s1 = nil
    # sidedefs
    let nsides = 0
    let sd_xoff = nil
    let sd_yoff = nil
    let sd_top = nil
    let sd_bot = nil
    let sd_mid = nil
    let sd_sec = nil
    # sectors
    let nsecs = 0
    let sec_floor = nil
    let sec_ceil = nil
    let sec_ffl = nil
    let sec_cfl = nil
    let sec_light = nil
    let sec_special = nil
    let sec_tag = nil
    let flatnames = nil
    let flats = nil
    let sky_flat = -1
    # segs, subsectors, nodes
    let nsegs = 0
    let sg_v1 = nil
    let sg_v2 = nil
    let sg_ld = nil
    let sg_side = nil
    let sg_off = nil
    let sg_len = nil
    let sg_front = nil
    let sg_back = nil
    let sg_sd = nil
    let nss = 0
    let ss_n = nil
    let ss_first = nil
    let ss_sec = nil
    let nnodes = 0
    let nd_x = nil
    let nd_y = nil
    let nd_dx = nil
    let nd_dy = nil
    let nd_box = nil
    let nd_child = nil
    let things = nil
    let blockmap = nil

    func flat_id(self, d, name):
        for i in range(len(self.flatnames)):
            if self.flatnames[i] == name:
                return i
        self.flatnames.append(name)
        self.flats.append(d.flat(name))
        return len(self.flatnames) - 1

    func load(self, w, d, mapname):
        self.name = mapname
        let m = w.must(mapname)
        # lump order after the marker: THINGS LINEDEFS SIDEDEFS VERTEXES SEGS SSECTORS NODES SECTORS REJECT BLOCKMAP
        let L_THINGS = m + 1
        let L_LINES = m + 2
        let L_SIDES = m + 3
        let L_VERTS = m + 4
        let L_SEGS = m + 5
        let L_SS = m + 6
        let L_NODES = m + 7
        let L_SECS = m + 8
        self.flatnames = []
        self.flats = []
        self.sky_flat = self.flat_id(d, "F_SKY1")
        # vertices
        let b = w.lump(L_VERTS)
        self.nverts = w.length(L_VERTS) // 4
        self.vx = typed.f64(self.nverts)
        self.vy = typed.f64(self.nverts)
        for i in range(self.nverts):
            self.vx[i] = wad.i16(b, i * 4)
            self.vy[i] = wad.i16(b, i * 4 + 2)
        # sectors
        b = w.lump(L_SECS)
        self.nsecs = w.length(L_SECS) // 26
        let n = self.nsecs
        self.sec_floor = typed.f64(n)
        self.sec_ceil = typed.f64(n)
        self.sec_ffl = typed.i32(n)
        self.sec_cfl = typed.i32(n)
        self.sec_light = typed.i32(n)
        self.sec_special = typed.i32(n)
        self.sec_tag = typed.i32(n)
        for i in range(n):
            let e = i * 26
            self.sec_floor[i] = wad.i16(b, e)
            self.sec_ceil[i] = wad.i16(b, e + 2)
            self.sec_ffl[i] = self.flat_id(d, wad.name8(b, e + 4))
            self.sec_cfl[i] = self.flat_id(d, wad.name8(b, e + 12))
            self.sec_light[i] = wad.i16(b, e + 20)
            self.sec_special[i] = wad.i16(b, e + 22)
            self.sec_tag[i] = wad.i16(b, e + 24)
        # sidedefs
        b = w.lump(L_SIDES)
        self.nsides = w.length(L_SIDES) // 30
        n = self.nsides
        self.sd_xoff = typed.f64(n)
        self.sd_yoff = typed.f64(n)
        self.sd_top = typed.i32(n)
        self.sd_bot = typed.i32(n)
        self.sd_mid = typed.i32(n)
        self.sd_sec = typed.i32(n)
        for i in range(n):
            let e = i * 30
            self.sd_xoff[i] = wad.i16(b, e)
            self.sd_yoff[i] = wad.i16(b, e + 2)
            self.sd_top[i] = d.texnum(wad.name8(b, e + 4))
            self.sd_bot[i] = d.texnum(wad.name8(b, e + 12))
            self.sd_mid[i] = d.texnum(wad.name8(b, e + 20))
            self.sd_sec[i] = wad.i16(b, e + 28)
        # linedefs
        b = w.lump(L_LINES)
        self.nlines = w.length(L_LINES) // 14
        n = self.nlines
        self.ld_v1 = typed.i32(n)
        self.ld_v2 = typed.i32(n)
        self.ld_flags = typed.i32(n)
        self.ld_special = typed.i32(n)
        self.ld_tag = typed.i32(n)
        self.ld_s0 = typed.i32(n)
        self.ld_s1 = typed.i32(n)
        for i in range(n):
            let e = i * 14
            self.ld_v1[i] = wad.u16(b, e)
            self.ld_v2[i] = wad.u16(b, e + 2)
            self.ld_flags[i] = wad.u16(b, e + 4)
            self.ld_special[i] = wad.u16(b, e + 6)
            self.ld_tag[i] = wad.i16(b, e + 8)
            self.ld_s0[i] = wad.u16(b, e + 10)
            let s1 = wad.u16(b, e + 12)
            if s1 == 65535:
                s1 = -1
            self.ld_s1[i] = s1
            if self.ld_s0[i] == 65535:
                self.ld_s0[i] = -1
        # segs
        b = w.lump(L_SEGS)
        self.nsegs = w.length(L_SEGS) // 12
        n = self.nsegs
        self.sg_v1 = typed.i32(n)
        self.sg_v2 = typed.i32(n)
        self.sg_ld = typed.i32(n)
        self.sg_side = typed.i32(n)
        self.sg_off = typed.f64(n)
        self.sg_len = typed.f64(n)
        self.sg_front = typed.i32(n)
        self.sg_back = typed.i32(n)
        self.sg_sd = typed.i32(n)
        for i in range(n):
            let e = i * 12
            let v1 = wad.u16(b, e)
            let v2 = wad.u16(b, e + 2)
            let ld = wad.u16(b, e + 6)
            let side = wad.u16(b, e + 8)
            self.sg_v1[i] = v1
            self.sg_v2[i] = v2
            self.sg_ld[i] = ld
            self.sg_side[i] = side
            self.sg_off[i] = wad.i16(b, e + 10)
            let dx = self.vx[v2] - self.vx[v1]
            let dy = self.vy[v2] - self.vy[v1]
            self.sg_len[i] = math.sqrt(dx * dx + dy * dy)
            let sd = self.ld_s0[ld]
            let osd = self.ld_s1[ld]
            if side != 0:
                sd = self.ld_s1[ld]
                osd = self.ld_s0[ld]
            self.sg_sd[i] = sd
            self.sg_front[i] = self.sd_sec[sd]
            self.sg_back[i] = -1
            if (self.ld_flags[ld] & 4) != 0 and osd >= 0:
                self.sg_back[i] = self.sd_sec[osd]
        # subsectors
        b = w.lump(L_SS)
        self.nss = w.length(L_SS) // 4
        n = self.nss
        self.ss_n = typed.i32(n)
        self.ss_first = typed.i32(n)
        self.ss_sec = typed.i32(n)
        for i in range(n):
            self.ss_n[i] = wad.u16(b, i * 4)
            self.ss_first[i] = wad.u16(b, i * 4 + 2)
            self.ss_sec[i] = self.sg_front[self.ss_first[i]]
        # nodes
        b = w.lump(L_NODES)
        self.nnodes = w.length(L_NODES) // 28
        n = self.nnodes
        self.nd_x = typed.f64(n)
        self.nd_y = typed.f64(n)
        self.nd_dx = typed.f64(n)
        self.nd_dy = typed.f64(n)
        self.nd_box = typed.f64(n * 8)
        self.nd_child = typed.i32(n * 2)
        for i in range(n):
            let e = i * 28
            self.nd_x[i] = wad.i16(b, e)
            self.nd_y[i] = wad.i16(b, e + 2)
            self.nd_dx[i] = wad.i16(b, e + 4)
            self.nd_dy[i] = wad.i16(b, e + 6)
            for k in range(8):
                self.nd_box[i * 8 + k] = wad.i16(b, e + 8 + k * 2)
            for c in range(2):
                let v = wad.u16(b, e + 24 + c * 2)
                if (v & 32768) != 0:
                    self.nd_child[i * 2 + c] = -1 - (v & 32767)
                else:
                    self.nd_child[i * 2 + c] = v
        # things
        b = w.lump(L_THINGS)
        n = w.length(L_THINGS) // 10
        self.things = []
        for i in range(n):
            let e = i * 10
            self.things.append([wad.i16(b, e), wad.i16(b, e + 2), wad.i16(b, e + 4), wad.i16(b, e + 6), wad.i16(b, e + 8)])

    # subsector containing a point
    func point_ss(self, x, y):
        let node = self.nnodes - 1
        while node >= 0:
            let side = 1
            if (x - self.nd_x[node]) * self.nd_dy[node] - (y - self.nd_y[node]) * self.nd_dx[node] > 0.0:
                side = 0
            node = self.nd_child[node * 2 + side]
        return -1 - node

    func point_sector(self, x, y):
        return self.ss_sec[self.point_ss(x, y)]
