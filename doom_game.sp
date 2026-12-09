# Game state and the 35 Hz tick: the player (movement, collision, use), things, and the sector movers (doors).
# Ported from p_user.c / p_map.c / p_mobj.c / p_doors.c of the original DOOM source (GPL-2.0-or-later).
import math
import typed
import doom_level as level
import doom_info as info
import doom_ai as ai
import doom_weapon as weapon
import doom_spec as spec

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
    let target = nil
    let reactiontime = 0
    let movedir = 8
    let movecount = 0
    let threshold = 0
    let tracer = nil
    let removed = false
    func init(self):
        pass

export class Cmd:
    let forward = 0      # -50 .. 50
    let side = 0
    let turn = 0.0       # radians this tic
    let use = false
    let fire = false
    let weapon = 0       # 1..7: a weapon key was pressed
    let key = 0          # a menu key pressed in this tic (set-1 scan code, 0: none)

export class Game:
    let lvl = nil
    let dat = nil
    let things = nil
    let player = nil
    let viewz = 0.0
    let bob = 0.0
    let movers = nil
    let active = nil       # sector -> the mover that owns it
    let moved = nil        # sectors whose heights changed in this tic
    let walk_lines = nil
    let sw_pair = nil
    let flat_next = nil
    let wall_next = nil
    let anim_sides = nil
    let exit_level = 0     # 1 normal exit, 2 secret exit
    let secrets_total = 0
    let hitline = -1
    let sndq = nil
    let skill = 3        # 1 baby .. 5 nightmare
    let dat_ref = nil
    let tic = 0
    let message = ""
    let adj = nil        # sector -> list of neighbouring sectors
    let pl = nil         # the player's stats (ammo, weapons, ...)
    let cmd = nil
    let seed = 12345
    let snd = nil        # noise: the thing that made it, per sector
    let snd_vc = nil
    let snd_blocks = nil
    let vc = 0
    let sec_lines = nil
    let blockline = -1
    let extralight = 0
    let dead_tics = 0
    let restart = false
    let kills_total = 0
    let items_total = 0

    func init(self, lvl, dat, skill = 3):
        self.skill = skill
        self.lvl = lvl
        self.dat = dat
        self.things = []
        self.movers = []
        self.moved = {}
        self.sndq = []
        self.pl = weapon.Player()
        self.pl.dbl = skill == 1 or skill == 5
        self.cmd = Cmd()
        self.build_adjacency()
        self.snd = []
        self.snd_vc = []
        self.snd_blocks = []
        for i in range(lvl.nsecs):
            self.snd.append(nil)
            self.snd_vc.append(0)
            self.snd_blocks.append(0)
        self.spawn_things()
        spec.spawn_specials(self)
        spec.init_anims(self)

    func build_adjacency(self):
        let lvl = self.lvl
        self.adj = []
        self.sec_lines = []
        for i in range(lvl.nsecs):
            self.adj.append([])
            self.sec_lines.append([])
        for i in range(lvl.nlines):
            if lvl.ld_s1[i] < 0 or lvl.ld_s0[i] < 0:
                continue
            self.sec_lines[lvl.sd_sec[lvl.ld_s0[i]]].append(i)
            if lvl.sd_sec[lvl.ld_s1[i]] != lvl.sd_sec[lvl.ld_s0[i]]:
                self.sec_lines[lvl.sd_sec[lvl.ld_s1[i]]].append(i)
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
            let sbit = 1 if self.skill <= 2 else (2 if self.skill == 3 else 4)
            if (th[4] & 16) != 0 or (th[4] & sbit) == 0:
                continue
            let m = self.spawn_mobj(th[0] + 0.0, th[1] + 0.0, mt, th[2] * PI2 / 360.0)
            if m.tics > 0:
                m.tics = 1 + self.rnd() % m.tics
            if (th[4] & 8) != 0:
                m.flags = m.flags | info.MF_AMBUSH
            if (m.flags & info.MF_COUNTKILL) != 0:
                self.kills_total = self.kills_total + 1
            if (m.flags & info.MF_COUNTITEM) != 0:
                self.items_total = self.items_total + 1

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
        m.reactiontime = info.MI_REACTIONTIME[mt]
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
        p.flags = info.MF_SOLID | info.MF_SHOOTABLE | info.MF_DROPOFF | info.MF_PICKUP
        p.type = info.MT_PLAYER
        self.player = p
        self.viewz = p.z + VIEWHEIGHT
        weapon.start_weapons(self)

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
        let missile = (p.flags & info.MF_MISSILE) != 0
        self.blockline = -1
        # solid things in the way (a missile is stopped by them in missile_move instead)
        if not missile and (p.flags & info.MF_SOLID) != 0:
            if p != self.player and (self.player.flags & info.MF_SOLID) != 0:
                let q = self.player
                if math.abs(nx - q.x) < r + q.radius and math.abs(ny - q.y) < r + q.radius:
                    return false
            for t in self.things:
                if t == p or (t.flags & info.MF_SOLID) == 0 or t.removed:
                    continue
                if math.abs(nx - t.x) < r + t.radius and math.abs(ny - t.y) < r + t.radius:
                    return false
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
                self.blockline = i
                return false
            if (lvl.ld_flags[i] & 1) != 0 and not missile:
                self.blockline = i
                return false
            if (lvl.ld_flags[i] & 1) != 0 and missile:
                self.blockline = i
                return false
            if (lvl.ld_flags[i] & level.ML_BLOCKMONSTERS) != 0 and p != self.player and not missile:
                self.blockline = i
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
        if fz - p.z > MAXSTEP and not missile:
            return false
        if cz - p.z < p.height and (p.flags & info.MF_FLOAT) == 0:
            return false
        if p != self.player and not missile and (p.flags & (info.MF_DROPOFF | info.MF_FLOAT)) == 0 and p.floorz - fz > MAXSTEP and p.health > 0:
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

    func use_special(self, mo, line):
        return spec.activate(self, line, mo, 0)

    func shot_line(self, mo, line):
        return spec.activate(self, line, mo, 2)

    # things standing in a sector that cannot fit in its gap (a closing door, a rising floor)
    func tallest_in(self, sec):
        let h = 0.0
        for t in self.things:
            if t.sec == sec and (t.flags & info.MF_SOLID) != 0 and not t.removed and t.height > h:
                h = t.height
        let p = self.player
        if p.sec == sec and p.health > 0 and p.height > h:
            h = p.height
        return h

    func blocked_in(self, sec):
        let gap = self.lvl.sec_ceil[sec] - self.lvl.sec_floor[sec]
        if gap < 0.0:
            gap = 0.0
        return self.tallest_in(sec) > gap

    func crush_in(self, sec, dmg):
        let gap = self.lvl.sec_ceil[sec] - self.lvl.sec_floor[sec]
        for t in self.things:
            if t.sec != sec or t.removed or t.height <= gap:
                continue
            if (t.flags & info.MF_SHOOTABLE) != 0 and t.health > 0:
                ai.damage_mobj(self, t, nil, nil, dmg)
            elif (t.flags & info.MF_CORPSE) != 0:
                t.height = 0.0
                t.radius = 0.0
                t.flags = t.flags & ~info.MF_SOLID
        let p = self.player
        if p.sec == sec and p.health > 0 and p.height > gap:
            ai.damage_mobj(self, p, nil, nil, dmg)

    # a sound for the mixer: `origin` is the thing that makes it (the player and nil: heard in the middle)
    func sound(self, id, origin):
        if id > 0:
            self.sndq.append([id, origin if origin != self.player else nil])

    # ---- random numbers (0..255) ----
    func rnd(self):
        self.seed = (self.seed * 1103515245 + 12345) & 2147483647
        return (self.seed >> 16) & 255

    # ---- the state machine of a thing (P_SetMobjState) ----
    func set_state(self, m, st):
        while true:
            if st == 0:
                m.state = 0
                m.removed = true
                m.hidden = true
                m.sprite = -1
                return false
            m.state = st
            m.tics = info.ST_TICS[st]
            m.sprite = info.ST_SPRITE[st]
            m.frame = info.ST_FRAME[st]
            let act = info.ST_ACTION[st]
            let nxt = info.ST_NEXT[st]
            if act != 0:
                self.run_action(m, info.ACTIONS[act])
                if m.state == 0:
                    return false
                nxt = info.ST_NEXT[m.state]
            if m.tics != 0:
                return true
            st = nxt

    func run_action(self, m, name):
        if name == "A_BFGSpray":
            weapon.bfg_spray(self, m)
        else:
            ai.run_action(self, m, name)

    # when the last boss of the level is dead: the floors lower or the level ends (E1M8 barons, E2M8 cyberdemon, E3M8 spider, E4M6 and E4M8)
    func boss_death(self, m):
        let name = self.lvl.name
        let ep = to_int(name.slice(1, 2))
        let map = to_int(name.slice(3, 4))
        let want = -1
        if ep == 1 and map == 8:
            want = info.MT_BRUISER
        elif ep == 2 and map == 8:
            want = info.MT_CYBORG
        elif ep == 3 and map == 8:
            want = info.MT_SPIDER
        elif ep == 4 and map == 6:
            want = info.MT_CYBORG
        elif ep == 4 and map == 8:
            want = info.MT_SPIDER
        if want < 0 or m.type != want:
            return nil
        for t in self.things:
            if t != m and t.type == want and t.health > 0 and not t.removed:
                return nil
        if self.player.health <= 0:
            return nil
        if (ep == 1 and map == 8) or (ep == 4 and map == 8):
            spec.floors_tagged(self, 666, 3)
        elif ep == 4 and map == 6:
            spec.doors_tagged(self, 666, 1, 8.0)
        else:
            self.exit_level = 1

    func missile_ok(self, m):
        return self.try_move(m, m.x, m.y)

    # a missile moves in short steps; it explodes on a thing, a wall, the floor or the ceiling
    func missile_move(self, m):
        let n = math.ceil(math.max(math.abs(m.mx), math.abs(m.my)) / 8.0)
        if n < 1:
            n = 1
        let sx = m.mx / n
        let sy = m.my / n
        let sz = m.mz / n
        let shooter = m.target
        for k in range(n):
            let nx = m.x + sx
            let ny = m.y + sy
            let cand = [self.player]
            for t in self.things:
                cand.append(t)
            for t in cand:
                if t == shooter or (t.flags & info.MF_SHOOTABLE) == 0 or t.health <= 0 or t.removed:
                    continue
                if shooter != nil and shooter.type == t.type and t != self.player:
                    continue
                let rr = m.radius + t.radius
                if math.abs(nx - t.x) >= rr or math.abs(ny - t.y) >= rr:
                    continue
                if m.z > t.z + t.height or m.z + m.height < t.z:
                    continue
                let dmg = ((self.rnd() % 8) + 1) * info.MI_DAMAGE[m.type]
                ai.damage_mobj(self, t, m, shooter, dmg)
                ai.missile_explode(self, m)
                return nil
            if not self.try_move(m, nx, ny):
                ai.missile_explode(self, m)
                return nil
            m.z = m.z + sz
            if m.z <= m.floorz:
                m.z = m.floorz
                ai.missile_explode(self, m)
                return nil
            if m.z + m.height > m.ceilz:
                ai.missile_explode(self, m)
                return nil

    func skull_move(self, m):
        let nx = m.x + m.mx
        let ny = m.y + m.my
        let cand = [self.player]
        for t in self.things:
            cand.append(t)
        for t in cand:
            if t == m or (t.flags & info.MF_SHOOTABLE) == 0 or t.health <= 0 or t.removed:
                continue
            let rr = m.radius + t.radius
            if math.abs(nx - t.x) >= rr or math.abs(ny - t.y) >= rr:
                continue
            ai.damage_mobj(self, t, m, m, ((self.rnd() % 8) + 1) * info.MI_DAMAGE[m.type])
            m.flags = m.flags & ~info.MF_SKULLFLY
            m.mx = 0.0
            m.my = 0.0
            m.mz = 0.0
            self.set_state(m, info.MI_SPAWNSTATE[m.type])
            return nil
        if not self.try_move(m, nx, ny):
            m.flags = m.flags & ~info.MF_SKULLFLY
            m.mx = 0.0
            m.my = 0.0
            m.mz = 0.0
            self.set_state(m, info.MI_SPAWNSTATE[m.type])
            return nil
        m.z = m.z + m.mz
        if m.z < m.floorz:
            m.z = m.floorz
        if m.z + m.height > m.ceilz:
            m.z = m.ceilz - m.height

    # a thing with momentum: knocked back, thrown by an explosion, a falling item
    func xy_move(self, m):
        if (m.flags & info.MF_MISSILE) != 0:
            self.missile_move(m)
            return nil
        if (m.flags & info.MF_SKULLFLY) != 0:
            self.skull_move(m)
            return nil
        if m.mx < 0.0625 and m.mx > -0.0625 and m.my < 0.0625 and m.my > -0.0625:
            m.mx = 0.0
            m.my = 0.0
            return nil
        let ox = m.x
        let oy = m.y
        if not self.try_move(m, m.x + m.mx, m.y + m.my):
            if not self.try_move(m, m.x + m.mx, m.y):
                if not self.try_move(m, m.x, m.y + m.my):
                    m.mx = 0.0
                    m.my = 0.0
        if m.z <= m.floorz:
            m.mx = m.mx * FRICTION
            m.my = m.my * FRICTION

    func z_move(self, m):
        let lvl = self.lvl
        if (m.flags & (info.MF_SHOOTABLE | info.MF_CORPSE | info.MF_SPECIAL)) != 0:
            m.floorz = lvl.sec_floor[m.sec]
            m.ceilz = lvl.sec_ceil[m.sec]
        if (m.flags & info.MF_MISSILE) != 0:
            return nil
        if (m.flags & info.MF_FLOAT) != 0 and m.target != nil and (m.flags & info.MF_SKULLFLY) == 0 and (m.flags & info.MF_INFLOAT) == 0 and m.health > 0:
            let dist = ai.dist(m, m.target)
            let delta = m.target.z + m.height * 0.5 - (m.z + m.height * 0.5)
            if dist < 700.0 and dist > 1.0:
                if delta < -4.0:
                    m.z = m.z - 4.0
                elif delta > 4.0:
                    m.z = m.z + 4.0
        if (m.flags & info.MF_SKULLFLY) != 0:
            return nil
        if m.z < m.floorz:
            m.z = m.floorz
            m.mz = 0.0
        elif m.z > m.floorz and (m.flags & info.MF_NOGRAVITY) == 0:
            m.mz = m.mz - 1.0
            m.z = m.z + m.mz
            if m.z <= m.floorz:
                m.z = m.floorz
                m.mz = 0.0
        elif m.mz != 0.0 and (m.flags & info.MF_NOGRAVITY) == 0:
            m.z = m.z + m.mz
            m.mz = m.mz * 0.5
            if math.abs(m.mz) < 0.1:
                m.mz = 0.0
        if m.z + m.height > m.ceilz:
            m.z = m.ceilz - m.height
        if (m.flags & info.MF_FLOAT) != 0 and m.z < m.floorz:
            m.z = m.floorz

    func mobj_think(self, m):
        if m.mx != 0.0 or m.my != 0.0 or (m.flags & (info.MF_MISSILE | info.MF_SKULLFLY)) != 0:
            self.xy_move(m)
            if m.removed:
                return nil
        if m.z != m.floorz or m.mz != 0.0 or (m.flags & info.MF_FLOAT) != 0 or (m.flags & info.MF_SHOOTABLE) != 0:
            self.z_move(m)
        if m.tics != -1:
            m.tics = m.tics - 1
            if m.tics <= 0:
                self.set_state(m, info.ST_NEXT[m.state])

    # the player touches the items lying around
    func pickups(self):
        let p = self.player
        for t in self.things:
            if (t.flags & info.MF_SPECIAL) == 0 or t.removed:
                continue
            let rr = t.radius + p.radius
            if math.abs(p.x - t.x) >= rr or math.abs(p.y - t.y) >= rr:
                continue
            if p.z > t.z + t.height or p.z + p.height < t.z:
                continue
            if weapon.touch_special(self, t):
                t.removed = true
                t.hidden = true
                t.sprite = -1

    # ---- one tic (P_PlayerThink + P_Ticker) ----
    func tick(self, cmd):
        self.cmd = cmd
        let p = self.player
        let pl = self.pl
        if pl.dead:
            self.death_think(cmd)
        else:
            self.player_think(cmd)
        weapon.tick_weapons(self)
        if not pl.dead:
            self.pickups()
            # a floor that hurts
            let sp = self.lvl.sec_special[p.sec]
            if sp != 0 and (self.tic & 31) == 0 and p.z <= p.floorz and pl.ironfeet == 0:
                if sp == 5:
                    ai.damage_mobj(self, p, nil, nil, 10)
                elif sp == 7:
                    ai.damage_mobj(self, p, nil, nil, 5)
                elif sp == 16 or sp == 4:
                    ai.damage_mobj(self, p, nil, nil, 20)
        # the things (new ones spawned on the way run in this tic too)
        let i = 0
        while i < len(self.things):
            let m = self.things[i]
            if not m.removed:
                self.mobj_think(m)
            i = i + 1
        if (self.tic & 15) == 0:
            let live = []
            for m in self.things:
                if not m.removed:
                    live.append(m)
            self.things = live
        self.moved = {}
        spec.tick_movers(self)
        spec.tick_anims(self)
        self.refresh_moved()
        if self.lvl.sec_special[p.sec] == 9 and not pl.dead:
            self.lvl.sec_special[p.sec] = 0
            pl.secrets = pl.secrets + 1
            pl.message = "A secret is revealed!"
        self.tic = self.tic + 1

    # the heights of a sector changed: what stands in it follows
    func refresh_moved(self):
        let lvl = self.lvl
        let p = self.player
        if self.moved[to_string(p.sec)] == true:
            p.floorz = lvl.sec_floor[p.sec]
            p.ceilz = lvl.sec_ceil[p.sec]
            if p.z < p.floorz:
                p.z = p.floorz
            if p.z + p.height > p.ceilz and p.ceilz - p.floorz >= p.height:
                p.z = p.ceilz - p.height

    # the stats of the player of the level before (health, armor, weapons, ammo; the keys and powers stay behind)
    func carry(self, old):
        let a = old.pl
        let b = self.pl
        b.armor = a.armor
        b.armortype = a.armortype
        b.ammo = a.ammo
        b.maxammo = a.maxammo
        b.owned = a.owned
        b.ready = a.ready
        b.berserk = a.berserk
        self.player.health = old.player.health
        weapon.start_weapons(self)

    func death_think(self, cmd):
        let p = self.player
        # slide to a stop, the eyes sink to the floor
        self.slide_move(p)
        p.mx = p.mx * FRICTION
        p.my = p.my * FRICTION
        if self.viewz > p.z + 6.0:
            self.viewz = self.viewz - 1.0
        if p.z > p.floorz:
            p.z = p.floorz
        self.dead_tics = self.dead_tics + 1
        if cmd.use and self.dead_tics > 35:
            self.restart = true

    func player_think(self, cmd):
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
        let ox = p.x
        let oy = p.y
        self.slide_move(p)
        if p.x != ox or p.y != oy:
            spec.cross_lines(self, p, ox, oy)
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
