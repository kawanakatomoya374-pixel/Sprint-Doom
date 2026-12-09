# Sound effects: the DS* lumps of the WAD (8 bit, mostly 11025 Hz, mono) mixed into the 48000 Hz 16 bit stereo that audiod plays.
# After i_sound.c / s_sound.c of the original DOOM source (GPL-2.0-or-later). Music (MUS) is not played.
import math
import typed
import doom_wad as wad
import doom_info as info

export const RATE = 48000
const NCHAN = 8
const MAXDIST = 1200.0
const CLOSE = 160.0

class Chan:
    let data = nil        # typed.i16 mono samples
    let step = 0.0        # input samples per output sample
    let pos = 0.0
    let vl = 0.0
    let vr = 0.0
    let sfx = 0
    let origin = nil
    let busy = false

export class Sound:
    let w = nil
    let cache = nil
    let rates = nil
    let chans = nil
    let mixl = nil
    let mixr = nil
    let volume = 0.7
    let started = 0

    func init(self, w):
        self.w = w
        self.cache = {}
        self.rates = {}
        self.chans = []
        for i in range(NCHAN):
            self.chans.append(Chan())

    func load(self, id):
        let key = to_string(id)
        let d = self.cache[key]
        if d != nil:
            return d
        let name = info.SFXNAMES[id]
        let l = self.w.find("DS" .. name.upper())
        if l < 0 and info.SFXLINK[id] > 0:
            return self.load(info.SFXLINK[id])
        if l < 0:
            self.cache[key] = false
            return false
        let b = self.w.lump(l)
        let rate = wad.i16(b, 2)
        let n = wad.i32(b, 4) - 32
        if n < 1 or n > len(b) - 24:
            n = len(b) - 24
        let s = typed.i16(n)
        for i in range(n):
            s[i] = (b[24 + i] - 128) * 192
        self.cache[key] = s
        self.rates[key] = rate
        return s

    # start a sound; `origin` is the thing that makes it (nil: heard at full volume in the middle); the listener is (lx, ly) looking at `ang`
    func start(self, id, origin, lx, ly, ang):
        if id <= 0 or id >= len(info.SFXNAMES):
            return nil
        let s = self.load(id)
        if s == false:
            return nil
        let vol = 1.0
        let pan = 0.0
        if origin != nil:
            let dx = origin.x - lx
            let dy = origin.y - ly
            let d = math.sqrt(dx * dx + dy * dy)
            if d > MAXDIST:
                return nil
            if d > CLOSE:
                vol = 1.0 - (d - CLOSE) / (MAXDIST - CLOSE)
                vol = vol * vol * 0.9 + 0.1 * vol
            if d > 1.0:
                pan = math.sin(math.atan2(dy, dx) - ang)        # the listener's left is +, so the sound's side is minus
        # a thing makes one sound of a kind at a time; otherwise a free channel, or the oldest
        let slot = nil
        for c in self.chans:
            if c.busy and c.origin == origin and origin != nil and c.sfx == id:
                slot = c
        if slot == nil:
            for c in self.chans:
                if not c.busy:
                    slot = c
                    break
        if slot == nil:
            slot = self.chans[self.started % NCHAN]
        self.started = self.started + 1
        slot.data = s
        slot.pos = 0.0
        slot.step = self.rates[to_string(id)] / (RATE + 0.0)
        slot.sfx = id
        slot.origin = origin
        slot.busy = true
        let v = vol * self.volume
        slot.vl = v * (1.0 + pan) * 0.5 + v * 0.25
        slot.vr = v * (1.0 - pan) * 0.5 + v * 0.25

    # n stereo frames of 16 bit little endian PCM
    func mix(self, n):
        if self.mixl == nil or len(self.mixl) < n:
            self.mixl = typed.f64(n)
            self.mixr = typed.f64(n)
        let ml = self.mixl
        let mr = self.mixr
        for i in range(n):
            ml[i] = 0.0
            mr[i] = 0.0
        for c in self.chans:
            if not c.busy:
                continue
            let data = c.data
            let dn = len(data)
            let pos = c.pos
            let step = c.step
            let vl = c.vl
            let vr = c.vr
            let i = 0
            while i < n:
                let k = math.floor(pos)
                if k >= dn:
                    c.busy = false
                    break
                let v = data[k]
                ml[i] = ml[i] + v * vl
                mr[i] = mr[i] + v * vr
                pos = pos + step
                i = i + 1
            c.pos = pos
        let out = typed.u8(n * 4)
        for i in range(n):
            let l = math.floor(ml[i])
            let r = math.floor(mr[i])
            if l > 32767:
                l = 32767
            elif l < -32768:
                l = -32768
            if r > 32767:
                r = 32767
            elif r < -32768:
                r = -32768
            l = l & 65535
            r = r & 65535
            out[4 * i] = l & 255
            out[4 * i + 1] = l >> 8
            out[4 * i + 2] = r & 255
            out[4 * i + 3] = r >> 8
        return out
