# Monsters and combat: sight, noise, the chase / attack actions, hit scans, missiles and damage.
# Ported from p_sight.c / p_enemy.c / p_map.c / p_inter.c of the original DOOM source (GPL-2.0-or-later).
# Every function takes the Game `g` first; the Game owns the things, the level and the random numbers.
import math
import doom_info as info
import doom_level as level

export const MELEERANGE = 64.0
export const MISSILERANGE = 2048.0
const PI = 3.141592653589793
const PI2 = 6.283185307179586
const NODIR = 8
const DIAG = 0.717

# ---- sight: the first line that stops a ray, as a fraction of the ray (1.0: nothing in the way) ----
export func ray_block(g, x1, y1, z1, x2, y2, z2):
    let lvl = g.lvl
    let best = 1.0
    let ex = x2 - x1
    let ey = y2 - y1
    let lox = x1
    let hix = x2
    if x2 < x1:
        lox = x2
        hix = x1
    let loy = y1
    let hiy = y2
    if y2 < y1:
        loy = y2
        hiy = y1
    let vx = lvl.vx
    let vy = lvl.vy
    for i in range(lvl.nlines):
        let a = lvl.ld_v1[i]
        let b = lvl.ld_v2[i]
        let ax = vx[a]
        let ay = vy[a]
        let bx = vx[b]
        let by = vy[b]
        if (ax < lox and bx < lox) or (ax > hix and bx > hix) or (ay < loy and by < loy) or (ay > hiy and by > hiy):
            continue
        let dx = bx - ax
        let dy = by - ay
        let den = ex * dy - ey * dx
        if den > -1.0e-9 and den < 1.0e-9:
            continue
        let t = ((ax - x1) * dy - (ay - y1) * dx) / den
        if t < 0.0 or t >= best:
            continue
        let u = ((ax - x1) * ey - (ay - y1) * ex) / den
        if u < 0.0 or u > 1.0:
            continue
        if lvl.ld_s1[i] < 0:
            best = t
            g.hitline = i
            continue
        let fs = lvl.sd_sec[lvl.ld_s0[i]]
        let bs = lvl.sd_sec[lvl.ld_s1[i]]
        let top = lvl.sec_ceil[fs]
        if lvl.sec_ceil[bs] < top:
            top = lvl.sec_ceil[bs]
        let bot = lvl.sec_floor[fs]
        if lvl.sec_floor[bs] > bot:
            bot = lvl.sec_floor[bs]
        let z = z1 + (z2 - z1) * t
        if top <= bot or z > top or z < bot:
            best = t
            g.hitline = i
    return best

export func check_sight(g, a, b):
    let dx = b.x - a.x
    let dy = b.y - a.y
    if dx * dx + dy * dy > 4096.0 * 4096.0:
        return false
    return ray_block(g, a.x, a.y, a.z + a.height * 0.75, b.x, b.y, b.z + b.height * 0.75) >= 1.0

export class Spot:
    let x = 0.0
    let y = 0.0
    func init(self, x, y):
        self.x = x
        self.y = y

# a point on the sector's edge, where a door or a lift is heard
export func sec_spot(g, sec):
    let lvl = g.lvl
    for li in g.sec_lines[sec]:
        let a = lvl.ld_v1[li]
        let b = lvl.ld_v2[li]
        return Spot((lvl.vx[a] + lvl.vx[b]) * 0.5, (lvl.vy[a] + lvl.vy[b]) * 0.5)
    return nil

export func dist(a, b):
    let dx = b.x - a.x
    let dy = b.y - a.y
    return math.sqrt(dx * dx + dy * dy)

# ---- noise: the sound of a shot flows through the sectors; every monster in them wakes up ----
func sound_flood(g, sec, blocks, target):
    let lvl = g.lvl
    if g.snd_vc[sec] == g.vc and g.snd_blocks[sec] <= blocks:
        return nil
    g.snd_vc[sec] = g.vc
    g.snd_blocks[sec] = blocks
    g.snd[sec] = target
    for li in g.sec_lines[sec]:
        if lvl.ld_s1[li] < 0:
            continue
        let fs = lvl.sd_sec[lvl.ld_s0[li]]
        let bs = lvl.sd_sec[lvl.ld_s1[li]]
        let top = lvl.sec_ceil[fs]
        if lvl.sec_ceil[bs] < top:
            top = lvl.sec_ceil[bs]
        let bot = lvl.sec_floor[fs]
        if lvl.sec_floor[bs] > bot:
            bot = lvl.sec_floor[bs]
        if top <= bot:
            continue
        let other = bs
        if fs != sec:
            other = fs
        if (lvl.ld_flags[li] & level.ML_SOUNDBLOCK) != 0:
            if blocks == 0:
                sound_flood(g, other, 1, target)
        else:
            sound_flood(g, other, blocks, target)

export func noise_alert(g, target):
    g.vc = g.vc + 1
    sound_flood(g, target.sec, 0, target)

# ---- looking for the player ----
func look_for_players(g, m, allaround):
    let p = g.player
    if p.health <= 0:
        return false
    if not check_sight(g, m, p):
        return false
    if not allaround:
        let an = math.atan2(p.y - m.y, p.x - m.x) - m.angle
        while an > PI:
            an = an - PI2
        while an < -PI:
            an = an + PI2
        if an > PI / 2.0 or an < -PI / 2.0:
            if dist(m, p) > MELEERANGE:
                return false
    m.target = p
    return true

func a_look(g, m):
    m.threshold = 0
    let targ = g.snd[m.sec] if g.snd_vc[m.sec] == g.vc and g.vc > 0 else nil
    let see = false
    if targ != nil and (targ.flags & info.MF_SHOOTABLE) != 0 and targ.health > 0:
        m.target = targ
        if (m.flags & info.MF_AMBUSH) != 0:
            if check_sight(g, m, targ):
                see = true
        else:
            see = true
    if not see:
        if not look_for_players(g, m, false):
            return nil
    let ss = info.MI_SEESOUND[m.type]
    if ss == info.sfx_posit1 or ss == info.sfx_posit2 or ss == info.sfx_posit3:
        ss = info.sfx_posit1 + g.rnd() % 3
    elif ss == info.sfx_bgsit1 or ss == info.sfx_bgsit2:
        ss = info.sfx_bgsit1 + g.rnd() % 2
    if m.type == info.MT_SPIDER or m.type == info.MT_CYBORG:
        g.sound(ss, nil)
    else:
        g.sound(ss, m)
    if info.MI_SEESTATE[m.type] != 0:
        g.set_state(m, info.MI_SEESTATE[m.type])

# ---- moving ----
func xspeed(dir):
    if dir == 0:
        return 1.0
    if dir == 4:
        return -1.0
    if dir == 1 or dir == 7:
        return DIAG
    if dir == 3 or dir == 5:
        return -DIAG
    return 0.0

func yspeed(dir):
    if dir == 2:
        return 1.0
    if dir == 6:
        return -1.0
    if dir == 1 or dir == 3:
        return DIAG
    if dir == 5 or dir == 7:
        return -DIAG
    return 0.0

func p_move(g, m):
    if m.movedir == NODIR:
        return false
    let sp = info.MI_SPEED[m.type] + 0.0
    let nx = m.x + sp * xspeed(m.movedir)
    let ny = m.y + sp * yspeed(m.movedir)
    if not g.try_move(m, nx, ny):
        # a closed door in the way: open it
        let li = g.blockline
        if li >= 0 and (m.flags & info.MF_FLOAT) == 0:
            let s = g.lvl.ld_special[li]
            if s == 1 or s == 117 or s == 31 or s == 118:
                g.use_special(m, li)
                return true
        return false
    m.flags = m.flags & ~info.MF_INFLOAT
    if (m.flags & info.MF_FLOAT) == 0:
        m.z = m.floorz
    return true

func try_walk(g, m):
    if not p_move(g, m):
        return false
    m.movecount = g.rnd() & 15
    return true

func new_chase_dir(g, m):
    let t = m.target
    let old = m.movedir
    let turnaround = NODIR
    if old != NODIR:
        turnaround = (old + 4) % 8
    let dx = t.x - m.x
    let dy = t.y - m.y
    let d1 = NODIR
    let d2 = NODIR
    if dx > 10.0:
        d1 = 0
    elif dx < -10.0:
        d1 = 4
    if dy < -10.0:
        d2 = 6
    elif dy > 10.0:
        d2 = 2
    if d1 != NODIR and d2 != NODIR:
        let diag = 3
        if dy < 0.0:
            diag = 7 if dx > 0.0 else 5
        else:
            diag = 1 if dx > 0.0 else 3
        m.movedir = diag
        if m.movedir != turnaround and try_walk(g, m):
            return nil
    if g.rnd() > 200 or math.abs(dy) > math.abs(dx):
        let tmp = d1
        d1 = d2
        d2 = tmp
    if d1 == turnaround:
        d1 = NODIR
    if d2 == turnaround:
        d2 = NODIR
    if d1 != NODIR:
        m.movedir = d1
        if try_walk(g, m):
            return nil
    if d2 != NODIR:
        m.movedir = d2
        if try_walk(g, m):
            return nil
    if old != NODIR:
        m.movedir = old
        if try_walk(g, m):
            return nil
    if (g.rnd() & 1) != 0:
        for d in range(8):
            if d != turnaround:
                m.movedir = d
                if try_walk(g, m):
                    return nil
    else:
        for k in range(8):
            let d = 7 - k
            if d != turnaround:
                m.movedir = d
                if try_walk(g, m):
                    return nil
    if turnaround != NODIR:
        m.movedir = turnaround
        if try_walk(g, m):
            return nil
    m.movedir = NODIR

func check_melee_range(g, m):
    let t = m.target
    if t == nil or t.health <= 0:
        return false
    if dist(m, t) >= MELEERANGE - 20.0 + t.radius:
        return false
    return check_sight(g, m, t)

func check_missile_range(g, m):
    let t = m.target
    if not check_sight(g, m, t):
        return false
    if (m.flags & info.MF_JUSTHIT) != 0:
        m.flags = m.flags & ~info.MF_JUSTHIT
        return true
    if m.reactiontime > 0:
        return false
    let d = dist(m, t) - 64.0
    if info.MI_MELEESTATE[m.type] == 0:
        d = d - 128.0
    if m.type == info.MT_SKULL:
        d = d / 2.0
    if d > 200.0:
        d = 200.0
    if m.type == info.MT_CYBORG and d > 160.0:
        d = 160.0
    return not (g.rnd() < d)

func face_target(g, m):
    let t = m.target
    if t == nil:
        return nil
    m.flags = m.flags & ~info.MF_AMBUSH
    m.angle = math.atan2(t.y - m.y, t.x - m.x)
    if (t.flags & info.MF_SHADOW) != 0:
        m.angle = m.angle + (g.rnd() - g.rnd()) * 0.0015
    norm_angle(m)

func norm_angle(m):
    while m.angle >= PI2:
        m.angle = m.angle - PI2
    while m.angle < 0.0:
        m.angle = m.angle + PI2

func a_chase(g, m):
    if m.reactiontime > 0:
        m.reactiontime = m.reactiontime - 1
    if m.threshold > 0:
        if m.target == nil or m.target.health <= 0:
            m.threshold = 0
        else:
            m.threshold = m.threshold - 1
    # turn towards the movement direction in steps of 45 degrees
    if m.movedir < 8:
        let want = m.movedir * PI / 4.0
        let diff = want - m.angle
        while diff > PI:
            diff = diff - PI2
        while diff < -PI:
            diff = diff + PI2
        if diff > 0.1:
            m.angle = m.angle + PI / 4.0
        elif diff < -0.1:
            m.angle = m.angle - PI / 4.0
        else:
            m.angle = want
        norm_angle(m)
    if m.target == nil or (m.target.flags & info.MF_SHOOTABLE) == 0 or m.target.health <= 0:
        if look_for_players(g, m, true):
            return nil
        g.set_state(m, info.MI_SPAWNSTATE[m.type])
        return nil
    if (m.flags & info.MF_JUSTATTACKED) != 0:
        m.flags = m.flags & ~info.MF_JUSTATTACKED
        new_chase_dir(g, m)
        return nil
    if info.MI_MELEESTATE[m.type] != 0 and check_melee_range(g, m):
        g.sound(info.MI_ATTACKSOUND[m.type], m)
        g.set_state(m, info.MI_MELEESTATE[m.type])
        return nil
    if info.MI_MISSILESTATE[m.type] != 0 and m.movecount == 0 and check_missile_range(g, m):
        g.set_state(m, info.MI_MISSILESTATE[m.type])
        m.flags = m.flags | info.MF_JUSTATTACKED
        return nil
    m.movecount = m.movecount - 1
    if m.movecount < 0 or not p_move(g, m):
        new_chase_dir(g, m)
    if info.MI_ACTIVESOUND[m.type] != 0 and g.rnd() < 3:
        g.sound(info.MI_ACTIVESOUND[m.type], m)

# ---- shooting ----
# the slope of the first shootable thing near the line of fire: [slope, thing] (thing nil: nothing)
export func aim(g, shooter, ang, range):
    let sz = shooter.z + shooter.height * 0.5 + 8.0
    let dx = math.cos(ang)
    let dy = math.sin(ang)
    let best = nil
    let bestd = range
    let slope = 0.0
    let cand = []
    for t in g.things:
        cand.append(t)
    cand.append(g.player)
    for t in cand:
        if t == shooter or (t.flags & info.MF_SHOOTABLE) == 0 or t.health <= 0 or t.removed:
            continue
        let ox = t.x - shooter.x
        let oy = t.y - shooter.y
        let along = ox * dx + oy * dy
        if along <= 0.0 or along >= bestd:
            continue
        if math.abs(ox * dy - oy * dx) > t.radius:
            continue
        let top = (t.z + t.height - sz) / along
        let bot = (t.z - sz) / along
        if bot > 0.625 or top < -0.625:
            continue
        if ray_block(g, shooter.x, shooter.y, sz, t.x, t.y, t.z + t.height * 0.5) < 1.0:
            continue
        if top > 0.625:
            top = 0.625
        if bot < -0.625:
            bot = -0.625
        best = t
        bestd = along
        slope = (top + bot) * 0.5
    return [slope, best]

func spawn_effect(g, mt, x, y, z):
    let e = g.spawn_mobj(x, y, mt, 0.0)
    e.z = z
    e.tics = e.tics - (g.rnd() & 3)
    if e.tics < 1:
        e.tics = 1
    return e

func lvl_special(g, li):
    return g.lvl.ld_special[li]

# a bullet: damage the first thing along the ray, or leave a puff on the wall
export func line_attack(g, shooter, ang, range, slope, damage):
    let sz = shooter.z + shooter.height * 0.5 + 8.0
    let dx = math.cos(ang)
    let dy = math.sin(ang)
    let tw = ray_block(g, shooter.x, shooter.y, sz, shooter.x + dx * range, shooter.y + dy * range, sz + slope * range)
    let wallrange = tw * range
    let best = nil
    let bestd = wallrange
    let cand = []
    for t in g.things:
        cand.append(t)
    cand.append(g.player)
    for t in cand:
        if t == shooter or (t.flags & info.MF_SHOOTABLE) == 0 or t.health <= 0 or t.removed:
            continue
        let ox = t.x - shooter.x
        let oy = t.y - shooter.y
        let along = ox * dx + oy * dy
        if along <= 0.0 or along >= bestd:
            continue
        if math.abs(ox * dy - oy * dx) > t.radius:
            continue
        let zz = sz + slope * along
        if zz > t.z + t.height or zz < t.z:
            continue
        best = t
        bestd = along
    if best != nil:
        let hx = shooter.x + dx * (bestd - 4.0)
        let hy = shooter.y + dy * (bestd - 4.0)
        let hz = sz + slope * bestd
        if (best.flags & info.MF_NOBLOOD) != 0:
            let pf = spawn_effect(g, info.MT_PUFF, hx, hy, hz)
            pf.mz = 1.0
        else:
            let bl = spawn_effect(g, info.MT_BLOOD, hx, hy, hz)
            bl.mz = 2.0
            if damage <= 12 and damage >= 9:
                g.set_state(bl, info.S_BLOOD2)
            elif damage < 9:
                g.set_state(bl, info.S_BLOOD3)
        damage_mobj(g, best, shooter, shooter, damage)
    elif tw < 1.0:
        let hl = g.hitline
        if hl >= 0 and lvl_special(g, hl) != 0:
            g.shot_line(shooter, hl)
        let hx = shooter.x + dx * (wallrange - 4.0)
        let hy = shooter.y + dy * (wallrange - 4.0)
        let hz = sz + slope * wallrange + (g.rnd() - g.rnd()) * 0.03
        let pf = spawn_effect(g, info.MT_PUFF, hx, hy, hz)
        pf.mz = 1.0
        if range <= MELEERANGE + 1.0:
            g.set_state(pf, info.S_PUFF3)

# ---- missiles ----
func explode_missile(g, m):
    m.mx = 0.0
    m.my = 0.0
    m.mz = 0.0
    g.sound(info.MI_DEATHSOUND[m.type], m)
    g.set_state(m, info.MI_DEATHSTATE[m.type])
    m.tics = m.tics - (g.rnd() & 3)
    if m.tics < 1:
        m.tics = 1
    m.flags = m.flags & ~info.MF_MISSILE

export func missile_explode(g, m):
    explode_missile(g, m)

# a missile leaving `src` with the given direction and slope
export func launch(g, src, mt, ang, slope):
    let m = g.spawn_mobj(src.x, src.y, mt, ang)
    m.z = src.z + 32.0
    m.target = src
    let sp = info.MI_SPEED[mt] + 0.0
    m.mx = math.cos(ang) * sp
    m.my = math.sin(ang) * sp
    m.mz = slope * sp
    m.tics = m.tics - (g.rnd() & 3)
    if m.tics < 1:
        m.tics = 1
    g.sound(info.MI_SEESOUND[mt], m)
    # a first quarter step, so that a point-blank shot does not start inside the wall
    m.x = m.x + m.mx * 0.5
    m.y = m.y + m.my * 0.5
    m.z = m.z + m.mz * 0.5
    m.sec = g.lvl.point_sector(m.x, m.y)
    if not g.missile_ok(m):
        explode_missile(g, m)
    return m

func spawn_missile(g, src, dest, mt):
    let ang = math.atan2(dest.y - src.y, dest.x - src.x)
    if (dest.flags & info.MF_SHADOW) != 0:
        ang = ang + (g.rnd() - g.rnd()) * 0.0015
    let sp = info.MI_SPEED[mt] + 0.0
    let d = dist(src, dest) / sp
    if d < 1.0:
        d = 1.0
    let slope = (dest.z + dest.height * 0.5 - (src.z + 32.0)) / d / sp
    return launch(g, src, mt, ang, slope)

# ---- the attack actions ----
func a_pos_attack(g, m, shots, mult):
    face_target(g, m)
    g.sound(info.sfx_pistol if shots == 1 and m.type != info.MT_CHAINGUY else info.sfx_shotgn, m)
    let a = aim(g, m, m.angle, MISSILERANGE)
    for k in range(shots):
        let ang = m.angle + (g.rnd() - g.rnd()) * 0.0015
        line_attack(g, m, ang, MISSILERANGE, a[0], ((g.rnd() % 5) + 1) * mult)

func melee_or_missile(g, m, dmg_n, dmg_mult, mt):
    face_target(g, m)
    let t = m.target
    if t == nil:
        return nil
    if check_melee_range(g, m):
        if mt == info.MT_TROOPSHOT or mt == info.MT_BRUISERSHOT:
            g.sound(info.sfx_claw, m)
        damage_mobj(g, t, m, m, ((g.rnd() % dmg_n) + 1) * dmg_mult)
        return nil
    if mt >= 0:
        spawn_missile(g, m, t, mt)

func a_skull_attack(g, m):
    let t = m.target
    if t == nil:
        return nil
    m.flags = m.flags | info.MF_SKULLFLY
    g.sound(info.MI_ATTACKSOUND[m.type], m)
    face_target(g, m)
    m.mx = math.cos(m.angle) * 20.0
    m.my = math.sin(m.angle) * 20.0
    let d = dist(m, t) / 20.0
    if d < 1.0:
        d = 1.0
    m.mz = (t.z + t.height * 0.5 - (m.z + m.height * 0.5)) / d

func a_explode(g, m):
    radius_attack(g, m, m.target, 128.0)

# ---- damage ----
export func radius_attack(g, spot, source, dmg):
    let cand = []
    for t in g.things:
        cand.append(t)
    cand.append(g.player)
    for t in cand:
        if (t.flags & info.MF_SHOOTABLE) == 0 or t.health <= 0 or t.removed:
            continue
        if t.type == info.MT_CYBORG or t.type == info.MT_SPIDER:
            continue
        let dx = math.abs(t.x - spot.x)
        let dy = math.abs(t.y - spot.y)
        let d = dx
        if dy > dx:
            d = dy
        d = d - t.radius
        if d < 0.0:
            d = 0.0
        if d >= dmg:
            continue
        if ray_block(g, spot.x, spot.y, spot.z + 8.0, t.x, t.y, t.z + t.height * 0.5) < 1.0:
            continue
        damage_mobj(g, t, spot, source, math.floor(dmg - d))

export func damage_mobj(g, target, inflictor, source, damage):
    if (target.flags & info.MF_SHOOTABLE) == 0 or target.health <= 0:
        return nil
    if (target.flags & info.MF_SKULLFLY) != 0:
        target.mx = 0.0
        target.my = 0.0
        target.mz = 0.0
    let isplayer = target == g.player
    # kickback
    if inflictor != nil and (target.flags & info.MF_NOCLIP) == 0:
        let ang = math.atan2(target.y - inflictor.y, target.x - inflictor.x)
        let th = damage * 12.5 / info.MI_MASS[target.type]
        if damage < 40 and damage > target.health and target.z - inflictor.z > 64.0 and (g.rnd() & 1) != 0:
            ang = ang + PI
            th = th * 4.0
        target.mx = target.mx + math.cos(ang) * th
        target.my = target.my + math.sin(ang) * th
    if isplayer:
        if g.pl.invuln > 0:
            return nil
        if g.skill == 1:
            damage = damage // 2
        if g.pl.armortype != 0:
            let saved = damage // 3
            if g.pl.armortype == 2:
                saved = damage // 2
            if g.pl.armor <= saved:
                saved = g.pl.armor
                g.pl.armortype = 0
            g.pl.armor = g.pl.armor - saved
            damage = damage - saved
        if g.pl.damagecount == 0:
            g.sound(info.sfx_plpain, nil)
        g.pl.damagecount = g.pl.damagecount + damage
        if g.pl.damagecount > 100:
            g.pl.damagecount = 100
        g.pl.attacker = source
    target.health = target.health - damage
    if target.health <= 0:
        kill_mobj(g, source, target)
        return nil
    if g.rnd() < info.MI_PAINCHANCE[target.type] and (target.flags & info.MF_SKULLFLY) == 0:
        target.flags = target.flags | info.MF_JUSTHIT
        if info.MI_PAINSTATE[target.type] != 0:
            g.set_state(target, info.MI_PAINSTATE[target.type])
    target.reactiontime = 0
    if (target.threshold == 0) and source != nil and source != target and not isplayer:
        target.target = source
        target.threshold = 100
        if target.state == info.MI_SPAWNSTATE[target.type] and info.MI_SEESTATE[target.type] != 0:
            g.set_state(target, info.MI_SEESTATE[target.type])

export func kill_mobj(g, source, target):
    target.flags = target.flags & ~(info.MF_SHOOTABLE | info.MF_FLOAT | info.MF_SKULLFLY)
    if target.type != info.MT_SKULL:
        target.flags = target.flags & ~info.MF_NOGRAVITY
    target.flags = target.flags | info.MF_CORPSE | info.MF_DROPOFF
    target.height = target.height / 4.0
    if source == g.player and target != g.player:
        g.pl.kills = g.pl.kills + 1
    if target == g.player:
        g.pl.dead = true
        target.flags = target.flags & ~info.MF_SOLID
        g.pl.psp_state[0] = 0
        g.pl.psp_state[1] = 0
    if target.health < -info.MI_SPAWNHEALTH[target.type] and info.MI_XDEATHSTATE[target.type] != 0:
        g.set_state(target, info.MI_XDEATHSTATE[target.type])
    else:
        g.set_state(target, info.MI_DEATHSTATE[target.type])
    target.tics = target.tics - (g.rnd() & 3)
    if target.tics < 1:
        target.tics = 1
    # what a dead man drops
    let drop = -1
    if target.type == info.MT_WOLFSS or target.type == info.MT_POSSESSED:
        drop = info.MT_CLIP
    elif target.type == info.MT_SHOTGUY:
        drop = info.MT_SHOTGUN
    elif target.type == info.MT_CHAINGUY:
        drop = info.MT_CHAINGUN
    if drop >= 0:
        let it = g.spawn_mobj(target.x, target.y, drop, 0.0)
        it.flags = it.flags | info.MF_DROPPED
        it.z = target.floorz


# ---- the big ones ----
func fat_attack(g, m, a1, a2):
    face_target(g, m)
    if m.target == nil:
        return nil
    m.angle = m.angle + a1
    norm_angle(m)
    spawn_missile(g, m, m.target, info.MT_FATSHOT)
    let mo = spawn_missile(g, m, m.target, info.MT_FATSHOT)
    let ang = m.angle + a2 - a1
    mo.angle = ang
    let sp = info.MI_SPEED[info.MT_FATSHOT] + 0.0
    mo.mx = math.cos(ang) * sp
    mo.my = math.sin(ang) * sp

# a lost soul in front of a pain elemental
func pain_shoot_skull(g, m, ang):
    let d = m.radius + info.MI_RADIUS[info.MT_SKULL] + 4.0
    let x = m.x + math.cos(ang) * d
    let y = m.y + math.sin(ang) * d
    let n = 0
    for t in g.things:
        if t.type == info.MT_SKULL and t.health > 0 and not t.removed:
            n = n + 1
    if n > 20:
        return nil
    let sk = g.spawn_mobj(x, y, info.MT_SKULL, ang)
    sk.z = m.z + 8.0
    if not g.try_move(sk, x, y):
        damage_mobj(g, sk, m, m, 10000)
        return nil
    sk.target = m.target
    a_skull_attack(g, sk)

# the revenant's homing missile
func a_tracer(g, m):
    if (g.tic & 3) != 0:
        return nil
    let dest = m.tracer
    if dest == nil or dest.health <= 0:
        return nil
    let exact = math.atan2(dest.y - m.y, dest.x - m.x)
    let diff = exact - m.angle
    while diff > PI:
        diff = diff - PI2
    while diff < -PI:
        diff = diff + PI2
    if diff > 0.2949:
        diff = 0.2949
    elif diff < -0.2949:
        diff = -0.2949
    m.angle = m.angle + diff
    let sp = info.MI_SPEED[m.type] + 0.0
    m.mx = math.cos(m.angle) * sp
    m.my = math.sin(m.angle) * sp
    let d = dist(m, dest) / sp
    if d < 1.0:
        d = 1.0
    let slope = (dest.z + 40.0 - m.z) / d
    if slope < m.mz:
        m.mz = m.mz - 0.25
    else:
        m.mz = m.mz + 0.25

# the arch-vile: walks like the others, and raises the dead in front of it
func a_vile_chase(g, m):
    if m.movedir < 8:
        let want = m.movedir * PI / 4.0
        m.angle = want
        let sp = info.MI_SPEED[m.type] + 0.0
        for t in g.things:
            if (t.flags & info.MF_CORPSE) == 0 or t.removed or info.MI_RAISESTATE[t.type] == 0:
                continue
            if math.abs(t.x - (m.x + math.cos(want) * sp)) > 40.0 or math.abs(t.y - (m.y + math.sin(want) * sp)) > 40.0:
                continue
            if t.tics != -1:
                continue
            # raise it
            let ts = t.type
            t.height = info.MI_HEIGHT[ts] + 0.0
            t.radius = info.MI_RADIUS[ts] + 0.0
            g.sound(info.sfx_slop, t)
            g.set_state(t, info.MI_RAISESTATE[ts])
            t.flags = info.MI_FLAGS[ts]
            t.health = info.MI_SPAWNHEALTH[ts]
            t.target = nil
            face_target(g, m)
            g.set_state(m, info.S_VILE_HEAL1)
            return nil
    a_chase(g, m)

func a_vile_target(g, m):
    if m.target == nil:
        return nil
    face_target(g, m)
    let f = g.spawn_mobj(m.target.x, m.target.y, info.MT_FIRE, 0.0)
    f.z = m.target.z
    m.tracer = f
    f.target = m
    f.tracer = m.target

func a_vile_attack(g, m):
    if m.target == nil:
        return nil
    face_target(g, m)
    if not check_sight(g, m, m.target):
        return nil
    g.sound(info.sfx_barexp, m)
    damage_mobj(g, m.target, m, m, 20)
    m.target.mz = 1000.0 / info.MI_MASS[m.target.type]
    let f = m.tracer
    if f != nil:
        f.x = m.target.x - math.cos(m.angle) * 24.0
        f.y = m.target.y - math.sin(m.angle) * 24.0
        radius_attack(g, f, m, 70.0)

# the flames of the arch-vile follow what they were aimed at
func a_fire(g, f, name):
    let dest = f.tracer
    let src = f.target
    if dest == nil or src == nil:
        return nil
    if not check_sight(g, src, dest):
        return nil
    f.x = dest.x + math.cos(src.angle) * 24.0
    f.y = dest.y + math.sin(src.angle) * 24.0
    f.z = dest.z

# ---- the dispatcher for the state actions of things ----
export func run_action(g, m, name):
    if name == "A_Chase":
        a_chase(g, m)
    elif name == "A_Look":
        a_look(g, m)
    elif name == "A_FaceTarget":
        face_target(g, m)
    elif name == "A_PosAttack":
        a_pos_attack(g, m, 1, 3)
    elif name == "A_SPosAttack":
        a_pos_attack(g, m, 3, 3)
    elif name == "A_CPosAttack":
        a_pos_attack(g, m, 1, 3)
    elif name == "A_CPosRefire":
        face_target(g, m)
        if g.rnd() < 40:
            return nil
        if m.target == nil or m.target.health <= 0 or not check_sight(g, m, m.target):
            g.set_state(m, info.MI_SEESTATE[m.type])
    elif name == "A_TroopAttack":
        melee_or_missile(g, m, 8, 3, info.MT_TROOPSHOT)
    elif name == "A_SargAttack":
        face_target(g, m)
        if m.target != nil and check_melee_range(g, m):
            damage_mobj(g, m.target, m, m, ((g.rnd() % 10) + 1) * 4)
    elif name == "A_HeadAttack":
        melee_or_missile(g, m, 6, 10, info.MT_HEADSHOT)
    elif name == "A_BruisAttack":
        melee_or_missile(g, m, 8, 10, info.MT_BRUISERSHOT)
    elif name == "A_SkullAttack":
        a_skull_attack(g, m)
    elif name == "A_SkelFist":
        face_target(g, m)
        if m.target != nil and check_melee_range(g, m):
            damage_mobj(g, m.target, m, m, ((g.rnd() % 10) + 1) * 6)
    elif name == "A_SkelMissile":
        face_target(g, m)
        if m.target != nil:
            let mo = spawn_missile(g, m, m.target, info.MT_TRACER)
            mo.x = mo.x + mo.mx
            mo.y = mo.y + mo.my
            mo.tracer = m.target
    elif name == "A_SkelWhoosh":
        face_target(g, m)
        g.sound(info.sfx_skeswg, m)
    elif name == "A_Tracer":
        a_tracer(g, m)
    elif name == "A_FatRaise":
        face_target(g, m)
        g.sound(info.sfx_manatk, m)
    elif name == "A_FatAttack1":
        fat_attack(g, m, 0.19635, 0.19635)
    elif name == "A_FatAttack2":
        fat_attack(g, m, -0.19635, -0.39270)
    elif name == "A_FatAttack3":
        fat_attack(g, m, -0.098175, 0.098175)
    elif name == "A_BspiAttack":
        face_target(g, m)
        if m.target != nil:
            spawn_missile(g, m, m.target, info.MT_ARACHPLAZ)
    elif name == "A_CyberAttack":
        face_target(g, m)
        if m.target != nil:
            spawn_missile(g, m, m.target, info.MT_ROCKET)
    elif name == "A_SpidRefire":
        face_target(g, m)
        if g.rnd() < 10:
            return nil
        if m.target == nil or m.target.health <= 0 or not check_sight(g, m, m.target):
            g.set_state(m, info.MI_SEESTATE[m.type])
    elif name == "A_PainAttack":
        face_target(g, m)
        pain_shoot_skull(g, m, m.angle)
    elif name == "A_PainDie":
        m.flags = m.flags & ~info.MF_SOLID
        pain_shoot_skull(g, m, m.angle + PI / 2.0)
        pain_shoot_skull(g, m, m.angle + PI)
        pain_shoot_skull(g, m, m.angle + PI * 1.5)
    elif name == "A_VileChase":
        a_vile_chase(g, m)
    elif name == "A_VileStart":
        g.sound(info.sfx_vilatk, m)
    elif name == "A_VileTarget":
        a_vile_target(g, m)
    elif name == "A_VileAttack":
        a_vile_attack(g, m)
    elif name == "A_StartFire" or name == "A_FireCrackle" or name == "A_Fire":
        a_fire(g, m, name)
    elif name == "A_Explode":
        a_explode(g, m)
    elif name == "A_Fall":
        m.flags = m.flags & ~info.MF_SOLID
    elif name == "A_Pain":
        g.sound(info.MI_PAINSOUND[m.type], m)
    elif name == "A_Scream":
        let ds = info.MI_DEATHSOUND[m.type]
        if ds == info.sfx_podth1 or ds == info.sfx_podth2 or ds == info.sfx_podth3:
            ds = info.sfx_podth1 + g.rnd() % 3
        elif ds == info.sfx_bgdth1 or ds == info.sfx_bgdth2:
            ds = info.sfx_bgdth1 + g.rnd() % 2
        g.sound(ds, nil if m.type == info.MT_SPIDER or m.type == info.MT_CYBORG else m)
    elif name == "A_XScream":
        g.sound(info.sfx_slop, m)
    elif name == "A_PlayerScream":
        g.sound(info.sfx_pldeth if m.health > -50 else info.sfx_pdiehi, m)
    elif name == "A_Hoof":
        g.sound(info.sfx_hoof, m)
        a_chase(g, m)
    elif name == "A_Metal" or name == "A_BabyMetal":
        g.sound(info.sfx_metal if name == "A_Metal" else info.sfx_bspwlk, m)
        a_chase(g, m)
    elif name == "A_BossDeath":
        g.boss_death(m)
    else:
        pass
