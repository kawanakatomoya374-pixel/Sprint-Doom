# WAD file access (IWAD / PWAD): directory, lumps, little-endian readers.
# A Sprint rewrite of the id Software DOOM source (linuxdoom-1.10, GPL-2.0-or-later): see LICENSE in this directory.
# A WAD is read through a "reader" (an object with read(offset, n) -> typed.u8) so that the same code runs on the host
# (the whole file in memory) and on Sprint OS (blocks read from the file server on demand).
import typed
import fs
import str

export func u16(a, o):
    return a[o] | (a[o + 1] << 8)

export func i16(a, o):
    let v = a[o] | (a[o + 1] << 8)
    if v >= 32768:
        return v - 65536
    return v

export func i32(a, o):
    let v = a[o] | (a[o + 1] << 8) | (a[o + 2] << 16) | (a[o + 3] << 24)
    if v >= 2147483648:
        return v - 4294967296
    return v

export func name8(a, o):
    let s = ""
    for i in range(8):
        let c = a[o + i]
        if c == 0:
            break
        if c >= 97 and c <= 122:
            c = c - 32
        s = s .. str.from_codepoint(c)
    return s

export class MemReader:
    let data = nil
    func init(self, bytes):
        self.data = bytes
    func read(self, off, n):
        return self.data.slice(off, off + n)

export class Wad:
    let rd = nil
    let n = 0
    let names = nil
    let pos = nil
    let size = nil
    let index = nil

    func init(self, reader):
        self.rd = reader
        let h = reader.read(0, 12)
        let magic = str.from_codepoint(h[0]) .. str.from_codepoint(h[1]) .. str.from_codepoint(h[2]) .. str.from_codepoint(h[3])
        if magic != "IWAD" and magic != "PWAD":
            throw error("ValueError", "not a WAD file")
        self.n = i32(h, 4)
        let dirpos = i32(h, 8)
        let dir = reader.read(dirpos, self.n * 16)
        self.names = []
        self.pos = typed.i32(self.n)
        self.size = typed.i32(self.n)
        self.index = {}
        for i in range(self.n):
            let e = i * 16
            self.pos[i] = i32(dir, e)
            self.size[i] = i32(dir, e + 4)
            let name = name8(dir, e + 8)
            self.names.append(name)
            self.index[name] = i    # the last lump of a name wins (PWAD override)

    func find(self, name):
        let v = self.index[name]
        if v == nil:
            return -1
        return v

    func must(self, name):
        let v = self.find(name)
        if v < 0:
            throw error("ValueError", "lump not found: " .. name)
        return v

    func length(self, lump):
        return self.size[lump]

    # the bytes of a lump
    func lump(self, i):
        return self.rd.read(self.pos[i], self.size[i])

export func load(path):
    return Wad(MemReader(fs.read_bytes(path)))
