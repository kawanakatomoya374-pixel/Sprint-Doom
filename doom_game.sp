# Game state and the 35 Hz tick: the player (movement, collision, use), things, and the sector movers (doors).
# Ported from p_user.c / p_map.c / p_mobj.c / p_doors.c of the original DOOM source (GPL-2.0-or-later).
import math
import typed
import doom_level as level
import doom_info as info

export const TICRATE = 35
const PLAYERRADIUS = 16.0
const MAXSTEP = 24.0
const VIEWHEIGHT = 41.0
const USERANGE = 64.0
const FRICTION = 0.90625
const PI2 = 6.283185307179586

# one thing of the level
export class Mobj:
    let x = 0.0
    let y = 0.0
    let z = 0.0
    let angle = 0.0
    let sprite = -1
    let frame = 0
    let sec = 0
    let hidden = false
    let type = -1
    let state = 0
    let tics = 0
    let radius = 20.0
    let height = 16.0
    let flags = 0
    let health = 0
    let mx = 0.0
    let my = 0.0
    let mz = 0.0
    let floorz = 0.0
    let ceilz = 0.0
    let ref = nil
    func init(self):
        pass

# an active door
class Door:
    let sec = 0
    let dir = 1          # 1 opening, -1 closing, 0 waiting
    let top = 0.0
    let speed = 2.0
    let wait = 150
    let count = 0
    let done = false

export class Cmd:
    let forward = 0      # -50 .. 50
    let side = 0
    let turn = 0.0       # radians this tic
    let use = false
    let fire = false

export class Game:
    let lvl = nil
    let dat = nil
    let things = nil
    let player = nil
    let viewz = 0.0
    let bob = 0.0
    let doors = nil
    let tic = 0
    let message = ""
    let adj = nil        # sector -> list of neighbouring sectors

    func init(self, lvl, dat):
        self.lvl = lvl
        self.dat = dat
        self.things = []
        self.doors = []
        self.build_adjacency()
        self.spawn_things()

    func build_adjacency(self):
        let lvl = self.lvl
        self.adj = []
        for i in range(lvl.nsecs):
            self.adj.append([])
        for i in range(lvl.nlines):
            if lvl.ld_s1[i] < 0 or lvl.ld_s0[i] < 0:
                continue
            let a = lvl.sd_sec[lvl.ld_s0[i]]
            let b = lvl.sd_sec[lvl.ld_s1[i]]
            if a != b:
                if not (b in self.adj[a]):
                    self.adj[a].append(b)
                if not (a in self.adj[b]):
                    self.adj[b].append(a)

    func spawn_things(self):
        let lvl = self.lvl
        # doomednum -> mobjtype
        let byednum = {}
        for i in range(info.NUMMOBJTYPES):
            if info.MI_DOOMEDNUM[i] > 0:
                byednum[info.MI_DOOMEDNUM[i]] = i
        for th in lvl.things:
            let num = th[3]
            if num == 1:
                self.spawn_player(th)
                continue
            if num >= 2 and num <= 4 or num == 11:
                continue          # other player starts, deathmatch starts
            let mt = byednum[num]
            if mt == nil:
                continue
            # skill / multiplayer flags: show everything for skill 3 (bit 4 = "hurt me plenty" and above), not "multiplayer only"
            if (th[4] & 16) != 0 or (th[4] & 4) == 0:
                continue
            self.spawn_mobj(th[0] + 0.0, th[1] + 0.0, mt, th[2] * PI2 / 360.0)

    func spawn_mobj(self, x, y, mt, ang):
        let m = Mobj()
        m.x = x
        m.y = y
        m.type = mt
        m.angle = ang
        m.state = info.MI_SPAWNSTATE[mt]
        m.tics = info.ST_TICS[m.state]
        m.sprite = info.ST_SPRITE[m.state]
        m.frame = info.ST_FRAME[m.state]
        m.radius = info.MI_RADIUS[mt] + 0.0
        m.height = info.MI_HEIGHT[mt] + 0.0
        m.flags = info.MI_FLAGS[mt]
        m.health = info.MI_SPAWNHEALTH[mt]
        m.sec = self.lvl.point_sector(x, y)
        m.floorz = self.lvl.sec_floor[m.sec]
        m.ceilz = self.lvl.sec_ceil[m.sec]
        m.z = m.floorz
        if (m.flags & info.MF_SPAWNCEILING) != 0:
            m.z = m.ceilz - m.height
        self.things.append(m)
        return m

    func spawn_player(self, th):
        let p = Mobj()
        p.x = th[0] + 0.0
        p.y = th[1] + 0.0
        p.angle = th[2] * PI2 / 360.0
        p.type = info.MT_PLAYER
        p.radius = PLAYERRADIUS
        p.height = 56.0
        p.sec = self.lvl.point_sector(p.x, p.y)
        p.floorz = self.lvl.sec_floor[p.sec]
        p.ceilz = self.lvl.sec_ceil[p.sec]
        p.z = p.floorz
        p.health = 100
        p.sprite = -1          # the player is not drawn from its own eyes
        self.player = p
        self.viewz = p.z + VIEWHEIGHT

    # ---- collision (P_CheckPosition, simplified: the lines near the box decide; the floor is that of the sector at the new centre) ----
    func try_move(self, p, nx, ny):
        let lvl = self.lvl
        let r = p.radius
        let x0 = nx - r
        let x1 = nx + r
        let y0 = ny - r
        let y1 = ny + r
        let vx = lvl.vx
        let vy = lvl.vy
        let openbottom = -1.0e9
        let opentop = 1.0e9
        let dropoff = 1.0e9
        for i in range(lvl.nlines):
            let a = lvl.ld_v1[i]
            let b = lvl.ld_v2[i]
            let ax = vx[a]
            let ay = vy[a]
            let bx = vx[b]
            let by = vy[b]
            # bounding box of the line against the box of the thing
            if ax < bx:
                if ax > x1 or bx < x0:
                    continue
            elif bx > x1 or ax < x0:
                continue
            if ay < by:
                if ay > y1 or by < y0:
                    continue
            elif by > y1 or ay < y0:
                continue
            # does the segment cross the box? (corners on both sides of the line)
            let dx = bx - ax
            let dy = by - ay
            let s0 = dx * (y0 - ay) - dy * (x0 - ax)
            let s1 = dx * (y0 - ay) - dy * (x1 - ax)
            let s2 = dx * (y1 - ay) - dy * (x0 - ax)
            let s3 = dx * (y1 - ay) - dy * (x1 - ax)
            if (s0 > 0.0 and s1 > 0.0 and s2 > 0.0 and s3 > 0.0) or (s0 < 0.0 and s1 < 0.0 and s2 < 0.0 and s3 < 0.0):
                continue
            if lvl.ld_s1[i] < 0:
                return false
            if (lvl.ld_flags[i] & 1) != 0:
                return false
            let fs = lvl.sd_sec[lvl.ld_s0[i]]
            let bs = lvl.sd_sec[lvl.ld_s1[i]]
            let top = lvl.sec_ceil[fs]
            if lvl.sec_ceil[bs] < top:
                top = lvl.sec_ceil[bs]
            let bot = lvl.sec_floor[fs]
            if lvl.sec_floor[bs] > bot:
                bot = lvl.sec_floor[bs]
            if top < opentop:
                opentop = top
            if bot > openbottom:
                openbottom = bot
        let sec = lvl.point_sector(nx, ny)
        let fz = lvl.sec_floor[sec]
        let cz = lvl.sec_ceil[sec]
        if openbottom > fz:
            fz = openbottom
        if opentop < cz:
            cz = opentop
        if cz - fz < p.height:
            return false
        if fz - p.z > MAXSTEP:
            return false
        if cz - p.z < p.height:
            return false
        p.x = nx
        p.y = ny
        p.sec = sec
        p.floorz = fz
        p.ceilz = cz
        return true

    func slide_move(self, p):
        let nx = p.x + p.mx
        let ny = p.y + p.my
        if self.try_move(p, nx, ny):
            return nil
        if self.try_move(p, p.x + p.mx, p.y):
            p.my = 0.0
            return nil
        if self.try_move(p, p.x, p.y + p.my):
            p.mx = 0.0
            return nil
        p.mx = 0.0
        p.my = 0.0

    # ---- use: the first line along the use vector with a special (or a solid one that stops it) ----
    func use_lines(self, p):
        let lvl = self.lvl
        let x1 = p.x
        let y1 = p.y
        let x2 = x1 + math.cos(p.angle) * USERANGE
        let y2 = y1 + math.sin(p.angle) * USERANGE
        let best = -1
        let bestt = 2.0
        for i in range(lvl.nlines):
            let a = lvl.ld_v1[i]
            let b = lvl.ld_v2[i]
            let ax = lvl.vx[a]
            let ay = lvl.vy[a]
            let dx = lvl.vx[b] - ax
            let dy = lvl.vy[b] - ay
            let ex = x2 - x1
            let ey = y2 - y1
            let den = ex * dy - ey * dx
            if den > -1.0e-9 and den < 1.0e-9:
                continue
            let t = ((ax - x1) * dy - (ay - y1) * dx) / den       # along the use vector
            let u = ((ax - x1) * ey - (ay - y1) * ex) / den       # along the line
            if t < 0.0 or t > 1.0 or u < 0.0 or u > 1.0:
                continue
            if t >= bestt:
                continue
            # only from the front side
            if dx * (y1 - ay) - dy * (x1 - ax) >= 0.0:
                continue
            if lvl.ld_special[i] != 0:
                best = i
                bestt = t
            elif lvl.ld_s1[i] < 0:
                best = -2 - i       # a plain wall stops the use
                bestt = t
        if best >= 0:
            self.use_special(p, best)

    func use_special(self, p, line):
        let lvl = self.lvl
        let sp = lvl.ld_special[line]
        let back = lvl.ld_s1[line]
        if sp == 1 or sp == 117 or sp == 31 or sp == 118:
            # a door: the sector behind the line
            if back < 0:
                return nil
            let sec = lvl.sd_sec[back]
            for d in self.doors:
                if d.sec == sec and not d.done:
                    if sp == 1 or sp == 117:
                        if d.dir == 1:
                            d.dir = -1
                        elif d.dir == -1 or d.dir == 0:
                            d.dir = 1
                    return nil
            self.start_door(sec, sp == 31 or sp == 118, 8.0 if sp >= 117 else 2.0)
        elif sp == 26 or sp == 27 or sp == 28 or sp == 32 or sp == 33 or sp == 34:
            self.message = "You need a key to open this door"

    func start_door(self, sec, stay, speed):
        let lvl = self.lvl
        let d = Door()
        d.sec = sec
        d.speed = speed
        d.top = 1.0e9
        for n in self.adj[sec]:
            if lvl.sec_ceil[n] < d.top:
                d.top = lvl.sec_ceil[n]
        d.top = d.top - 4.0
        if stay:
            d.wait = -1
        self.doors.append(d)

    func tick_doors(self):
        let lvl = self.lvl
        let live = []
        for d in self.doors:
            if d.dir == 1:
                lvl.sec_ceil[d.sec] = lvl.sec_ceil[d.sec] + d.speed
                if lvl.sec_ceil[d.sec] >= d.top:
                    lvl.sec_ceil[d.sec] = d.top
                    if d.wait < 0:
                        d.done = true
                    else:
                        d.dir = 0
                        d.count = d.wait
            elif d.dir == 0:
                d.count = d.count - 1
                if d.count <= 0:
                    d.dir = -1
            else:
                lvl.sec_ceil[d.sec] = lvl.sec_ceil[d.sec] - d.speed
                if lvl.sec_ceil[d.sec] <= lvl.sec_floor[d.sec]:
                    lvl.sec_ceil[d.sec] = lvl.sec_floor[d.sec]
                    d.done = true
            if not d.done:
                live.append(d)
        self.doors = live

    # ---- one tic (P_PlayerThink + P_Ticker) ----
    func tick(self, cmd):
        let p = self.player
        p.angle = p.angle + cmd.turn
        if p.angle >= PI2:
            p.angle = p.angle - PI2
        if p.angle < 0.0:
            p.angle = p.angle + PI2
        # thrust: forward * 2048/65536 per tic, side the same (P_Thrust)
        let f = cmd.forward / 32.0
        let s = cmd.side / 32.0
        p.mx = p.mx + math.cos(p.angle) * f + math.sin(p.angle) * s
        p.my = p.my + math.sin(p.angle) * f - math.cos(p.angle) * s
        self.slide_move(p)
        p.mx = p.mx * FRICTION
        p.my = p.my * FRICTION
        if p.mx > -0.0625 and p.mx < 0.0625 and cmd.forward == 0 and cmd.side == 0:
            p.mx = 0.0
        if p.my > -0.0625 and p.my < 0.0625 and cmd.forward == 0 and cmd.side == 0:
            p.my = 0.0
        # the floor under the player: step up at once, fall by gravity
        if p.z < p.floorz:
            p.z = p.floorz
        elif p.z > p.floorz:
            p.mz = p.mz - 1.0
            p.z = p.z + p.mz
            if p.z <= p.floorz:
                p.z = p.floorz
                p.mz = 0.0
        if p.z + p.height > p.ceilz:
            p.z = p.ceilz - p.height
        # view bob
        let speed2 = p.mx * p.mx + p.my * p.my
        let bobamp = speed2 / 4.0
        if bobamp > 16.0:
            bobamp = 16.0
        self.bob = math.sin(self.tic * 0.3926990816987241) * bobamp * 0.5
        self.viewz = p.z + VIEWHEIGHT + self.bob
        if self.viewz > p.ceilz - 4.0:
            self.viewz = p.ceilz - 4.0
        if cmd.use:
            self.use_lines(p)
        self.tick_doors()
        self.tic = self.tic + 1
