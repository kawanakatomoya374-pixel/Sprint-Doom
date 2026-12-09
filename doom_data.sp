# Palette, colormaps, wall textures (composited from patches), flats and sprite patches.
import typed
import str
import doom_wad as wad

export class Patch:
    let width = 0
    let height = 0
    let left = 0
    let top = 0
    let cols = nil      # column-major typed.i16, -1 = transparent

export class Tex:
    let name = ""
    let width = 0
    let height = 0
    let masked = 0
    let np = 0
    let pat = nil       # array of [originx, originy, patchlump]
    let cols = nil      # typed.i16 [x * height + y], built on first use

export class Data:
    let w = nil
    let pal = nil
    let playpal = nil
    let cmap = nil
    let ncmap = 0
    let textures = nil
    let texindex = nil
    let pnames = nil
    let flatlump = nil
    let flatcache = nil
    let patchcache = nil
    let bytecache = nil
    let sprframes = nil

    func init(self, w):
        self.w = w
        self.flatcache = {}
        self.patchcache = {}
        self.bytecache = {}
        self.playpal = w.lump(w.must("PLAYPAL"))
        self.pal = typed.i32(256)
        for i in range(256):
            self.pal[i] = (self.playpal[i * 3] << 16) | (self.playpal[i * 3 + 1] << 8) | self.playpal[i * 3 + 2]
        self.cmap = w.lump(w.must("COLORMAP"))
        self.ncmap = len(self.cmap) // 256
        self.load_flats()
        self.load_textures()
        self.load_sprites()

    func load_flats(self):
        let w = self.w
        self.flatlump = {}
        let a = w.find("F_START")
        let b = w.find("F_END")
        if a < 0 or b < 0:
            a = w.find("FF_START")
            b = w.find("FF_END")
        for i in range(a + 1, b):
            if w.length(i) == 4096:
                self.flatlump[w.names[i]] = i

    func flat(self, name):
        let f = self.flatcache[name]
        if f != nil:
            return f
        let l = self.flatlump[name]
        if l == nil:
            return nil
        f = self.w.lump(l)
        self.flatcache[name] = f
        return f

    func load_textures(self):
        let w = self.w
        let pn = w.lump(w.must("PNAMES"))
        let n = wad.i32(pn, 0)
        self.pnames = []
        for i in range(n):
            self.pnames.append(wad.name8(pn, 4 + i * 8))
        self.textures = []
        self.texindex = {}
        for t in ["TEXTURE1", "TEXTURE2"]:
            let l = w.find(t)
            if l < 0:
                continue
            let lb = w.lump(l)
            let cnt = wad.i32(lb, 0)
            for i in range(cnt):
                let m = wad.i32(lb, 4 + i * 4)
                let tx = Tex()
                tx.name = wad.name8(lb, m)
                tx.masked = wad.i32(lb, m + 8)
                tx.width = wad.i16(lb, m + 12)
                tx.height = wad.i16(lb, m + 14)
                tx.np = wad.i16(lb, m + 20)
                tx.pat = []
                for k in range(tx.np):
                    let p = m + 22 + k * 10
                    let pl = w.find(self.pnames[wad.i16(lb, p + 4)])
                    tx.pat.append([wad.i16(lb, p), wad.i16(lb, p + 2), pl])
                self.texindex[tx.name] = len(self.textures)
                self.textures.append(tx)

    # texture number for a sidedef name; -1 for "-" (none), -2 for unknown
    func texnum(self, name):
        if name == "-" or name == "":
            return -1
        let v = self.texindex[name]
        if v == nil:
            return -2
        return v

    func texture(self, i):
        let t = self.textures[i]
        if t.cols == nil:
            self.build_texture(t)
        return t

    func build_texture(self, t):
        let w = self.w
        let h = t.height
        let wd = t.width
        let cols = typed.i16(wd * h)
        cols.fill(-1)
        for p in t.pat:
            if p[2] < 0:
                continue
            let pb = self.patch_bytes(p[2])
            let pw = wad.i16(pb, 0)
            for px in range(pw):
                let x = p[0] + px
                if x < 0 or x >= wd:
                    continue
                let c = wad.i32(pb, 8 + px * 4)
                while true:
                    let td = pb[c]
                    if td == 255:
                        break
                    let len = pb[c + 1]
                    for k in range(len):
                        let y = p[1] + td + k
                        if y >= 0 and y < h:
                            cols[x * h + y] = pb[c + 3 + k]
                    c = c + len + 4
        t.cols = cols

    # the frames of the sprites: name -> array indexed by frame letter (A = 0) of [rot0..rot7 lump or -1, flip flags (8 bools)]; rotation 0 (all) is stored in every slot
    func load_sprites(self):
        let w = self.w
        self.sprframes = {}
        let a = w.find("S_START")
        let b = w.find("S_END")
        if a < 0 or b < 0:
            a = w.find("SS_START")
            b = w.find("SS_END")
        for i in range(a + 1, b):
            let nm = w.names[i]
            if len(nm) < 6:
                continue
            let bt = str.to_bytes(nm)
            self.add_sprite(nm.slice(0, 4), bt[4] - 65, bt[5] - 48, i, false)
            if len(nm) >= 8:
                self.add_sprite(nm.slice(0, 4), bt[6] - 65, bt[7] - 48, i, true)

    func add_sprite(self, name, frame, rot, lump, flip):
        if frame < 0 or frame > 28:
            return nil
        let fr = self.sprframes[name]
        if fr == nil:
            fr = []
            for k in range(29):
                fr.append([[-1, -1, -1, -1, -1, -1, -1, -1], [false, false, false, false, false, false, false, false]])
            self.sprframes[name] = fr
        let e = fr[frame]
        if rot == 0:
            for r in range(8):
                e[0][r] = lump
                e[1][r] = flip
        else:
            e[0][rot - 1] = lump
            e[1][rot - 1] = flip

    func patch_bytes(self, lump):
        let b = self.bytecache[lump]
        if b == nil:
            b = self.w.lump(lump)
            self.bytecache[lump] = b
        return b

    # a picture lump (sprite, status bar graphic, ...)
    func patch(self, lump):
        let pc = self.patchcache[lump]
        if pc != nil:
            return pc
        let w = self.w
        let pb = w.lump(lump)
        let p = Patch()
        p.width = wad.i16(pb, 0)
        p.height = wad.i16(pb, 2)
        p.left = wad.i16(pb, 4)
        p.top = wad.i16(pb, 6)
        let cols = typed.i16(p.width * p.height)
        cols.fill(-1)
        for x in range(p.width):
            let c = wad.i32(pb, 8 + x * 4)
            while true:
                let td = pb[c]
                if td == 255:
                    break
                let len = pb[c + 1]
                for k in range(len):
                    let y = td + k
                    if y < p.height:
                        cols[x * p.height + y] = pb[c + 3 + k]
                c = c + len + 4
        p.cols = cols
        self.patchcache[lump] = p
        return p
