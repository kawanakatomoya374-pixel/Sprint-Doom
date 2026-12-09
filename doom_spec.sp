# Line and sector specials: doors, floors, ceilings, lifts, stairs, teleporters, exits, switches, lights, and the animated flats and walls.
# Ported from p_spec.c / p_doors.c / p_floor.c / p_ceilng.c / p_plats.c / p_switch.c / p_telept.c / p_lights.c of the original DOOM source
# (GPL-2.0-or-later). The tables are the Doom 1 line specials; every function takes the Game `g` first.
import math
import doom_info as info
import doom_level as level
import doom_ai as ai
import doom_weapon as weapon

# how a line is triggered
const W1 = 0      # walk over, once
const WR = 1      # walk over, repeatable
const S1 = 2      # switch, once
const SR = 3      # switch, repeatable
const G1 = 4      # shot, once
const GR = 5      # shot, repeatable
const D1 = 6      # a door that is pushed, once
const DR = 7      # a door that is pushed, repeatable
# what it does
const A_DOOR = 0
const A_FLOOR = 1
const A_CEIL = 2
const A_PLAT = 3
const A_STAIRS = 4
const A_TELEPORT = 5
const A_EXIT = 6
const A_LIGHT = 7
const A_STOP = 8

# special -> [trigger, action, type, speed, key]   (key: 1 blue, 2 yellow, 3 red)
let SPECIALS = {}

func def(sp, trig, act, typ, speed, key):
    SPECIALS[to_string(sp)] = [trig, act, typ, speed, key]

# doors: type 0 raise and lower, 1 open and stay, 2 close, 3 close, 30 s, open
def(1, DR, A_DOOR, 0, 2.0, 0)
def(2, W1, A_DOOR, 1, 2.0, 0)
def(3, W1, A_DOOR, 2, 2.0, 0)
def(4, W1, A_DOOR, 0, 2.0, 0)
def(16, W1, A_DOOR, 3, 2.0, 0)
def(26, DR, A_DOOR, 0, 2.0, 1)
def(27, DR, A_DOOR, 0, 2.0, 2)
def(28, DR, A_DOOR, 0, 2.0, 3)
def(29, S1, A_DOOR, 0, 2.0, 0)
def(31, D1, A_DOOR, 1, 2.0, 0)
def(32, D1, A_DOOR, 1, 2.0, 1)
def(33, D1, A_DOOR, 1, 2.0, 3)
def(34, D1, A_DOOR, 1, 2.0, 2)
def(42, SR, A_DOOR, 2, 2.0, 0)
def(46, GR, A_DOOR, 1, 2.0, 0)
def(50, S1, A_DOOR, 2, 2.0, 0)
def(61, SR, A_DOOR, 1, 2.0, 0)
def(63, SR, A_DOOR, 0, 2.0, 0)
def(75, WR, A_DOOR, 2, 2.0, 0)
def(76, WR, A_DOOR, 3, 2.0, 0)
def(86, WR, A_DOOR, 1, 2.0, 0)
def(90, WR, A_DOOR, 0, 2.0, 0)
def(99, SR, A_DOOR, 1, 8.0, 1)
def(103, S1, A_DOOR, 1, 2.0, 0)
def(105, WR, A_DOOR, 0, 8.0, 0)
def(106, WR, A_DOOR, 1, 8.0, 0)
def(107, WR, A_DOOR, 2, 8.0, 0)
def(108, W1, A_DOOR, 0, 8.0, 0)
def(109, W1, A_DOOR, 1, 8.0, 0)
def(110, W1, A_DOOR, 2, 8.0, 0)
def(111, S1, A_DOOR, 0, 8.0, 0)
def(112, S1, A_DOOR, 1, 8.0, 0)
def(113, S1, A_DOOR, 2, 8.0, 0)
def(114, SR, A_DOOR, 0, 8.0, 0)
def(115, SR, A_DOOR, 1, 8.0, 0)
def(116, SR, A_DOOR, 2, 8.0, 0)
def(117, DR, A_DOOR, 0, 8.0, 0)
def(118, D1, A_DOOR, 1, 8.0, 0)
def(133, S1, A_DOOR, 1, 8.0, 1)
def(134, SR, A_DOOR, 1, 8.0, 3)
def(135, S1, A_DOOR, 1, 8.0, 3)
def(136, SR, A_DOOR, 1, 8.0, 2)
def(137, S1, A_DOOR, 1, 8.0, 2)
# floors: type 0 raise to the lowest ceiling next door, 1 raise to the next higher floor, 2 lower to the highest neighbour,
# 3 lower to the lowest neighbour, 4 turbo lower, 5 raise 24, 6 raise 512, 7 raise (crushing)
def(5, W1, A_FLOOR, 0, 1.0, 0)
def(18, S1, A_FLOOR, 1, 1.0, 0)
def(19, W1, A_FLOOR, 2, 1.0, 0)
def(20, S1, A_FLOOR, 1, 1.0, 0)
def(22, W1, A_FLOOR, 1, 1.0, 0)
def(23, S1, A_FLOOR, 3, 1.0, 0)
def(24, G1, A_FLOOR, 0, 1.0, 0)
def(30, W1, A_FLOOR, 5, 1.0, 0)
def(36, W1, A_FLOOR, 4, 4.0, 0)
def(37, W1, A_FLOOR, 3, 1.0, 0)
def(38, W1, A_FLOOR, 3, 1.0, 0)
def(45, SR, A_FLOOR, 2, 1.0, 0)
def(47, G1, A_FLOOR, 1, 1.0, 0)
def(55, S1, A_FLOOR, 7, 1.0, 0)
def(56, W1, A_FLOOR, 7, 1.0, 0)
def(58, W1, A_FLOOR, 5, 1.0, 0)
def(59, W1, A_FLOOR, 5, 1.0, 0)
def(60, SR, A_FLOOR, 3, 1.0, 0)
def(64, SR, A_FLOOR, 0, 1.0, 0)
def(65, SR, A_FLOOR, 7, 1.0, 0)
def(69, SR, A_FLOOR, 1, 1.0, 0)
def(70, SR, A_FLOOR, 4, 4.0, 0)
def(71, S1, A_FLOOR, 4, 4.0, 0)
def(82, WR, A_FLOOR, 3, 1.0, 0)
def(83, WR, A_FLOOR, 2, 1.0, 0)
def(84, WR, A_FLOOR, 3, 1.0, 0)
def(91, WR, A_FLOOR, 0, 1.0, 0)
def(92, WR, A_FLOOR, 5, 1.0, 0)
def(93, WR, A_FLOOR, 5, 1.0, 0)
def(94, WR, A_FLOOR, 7, 1.0, 0)
def(96, WR, A_FLOOR, 5, 1.0, 0)
def(98, WR, A_FLOOR, 4, 4.0, 0)
def(101, S1, A_FLOOR, 0, 1.0, 0)
def(102, S1, A_FLOOR, 2, 1.0, 0)
def(119, W1, A_FLOOR, 1, 1.0, 0)
def(128, WR, A_FLOOR, 1, 1.0, 0)
def(129, WR, A_FLOOR, 1, 4.0, 0)
def(130, W1, A_FLOOR, 1, 4.0, 0)
def(131, S1, A_FLOOR, 1, 4.0, 0)
def(132, SR, A_FLOOR, 1, 4.0, 0)
# ceilings: type 0 raise to the highest, 1 lower to the floor, 2 crush and raise, 3 fast crush, 4 lower and crush
def(40, W1, A_CEIL, 0, 1.0, 0)
def(41, S1, A_CEIL, 1, 1.0, 0)
def(43, SR, A_CEIL, 1, 1.0, 0)
def(44, W1, A_CEIL, 4, 1.0, 0)
def(49, S1, A_CEIL, 2, 1.0, 0)
def(72, WR, A_CEIL, 4, 1.0, 0)
def(6, W1, A_CEIL, 3, 2.0, 0)
def(25, W1, A_CEIL, 2, 1.0, 0)
def(73, WR, A_CEIL, 2, 1.0, 0)
def(77, WR, A_CEIL, 3, 2.0, 0)
# lifts: type 0 down, wait, up; 1 perpetual
def(10, W1, A_PLAT, 0, 4.0, 0)
def(21, S1, A_PLAT, 0, 4.0, 0)
def(62, SR, A_PLAT, 0, 4.0, 0)
def(88, WR, A_PLAT, 0, 4.0, 0)
def(120, WR, A_PLAT, 0, 8.0, 0)
def(121, W1, A_PLAT, 0, 8.0, 0)
def(122, S1, A_PLAT, 0, 8.0, 0)
def(123, SR, A_PLAT, 0, 8.0, 0)
def(53, W1, A_PLAT, 1, 1.0, 0)
def(87, WR, A_PLAT, 1, 1.0, 0)
def(54, W1, A_STOP, 1, 0.0, 0)
def(89, WR, A_STOP, 1, 0.0, 0)
# stairs: type = the step
def(7, S1, A_STAIRS, 8, 0.25, 0)
def(8, W1, A_STAIRS, 8, 0.25, 0)
def(100, W1, A_STAIRS, 16, 4.0, 0)
def(127, S1, A_STAIRS, 16, 4.0, 0)
# teleporters and exits
def(39, W1, A_TELEPORT, 0, 0.0, 0)
def(97, WR, A_TELEPORT, 0, 0.0, 0)
def(11, S1, A_EXIT, 1, 0.0, 0)
def(51, S1, A_EXIT, 2, 0.0, 0)
def(52, W1, A_EXIT, 1, 0.0, 0)
def(124, W1, A_EXIT, 2, 0.0, 0)
# lights: type 0 to the brightest neighbour, 1 to 255, 2 to 35, 3 to the darkest neighbour
def(12, W1, A_LIGHT, 0, 0.0, 0)
def(13, W1, A_LIGHT, 1, 0.0, 0)
def(35, W1, A_LIGHT, 2, 0.0, 0)
def(79, WR, A_LIGHT, 2, 0.0, 0)
def(80, WR, A_LIGHT, 0, 0.0, 0)
def(81, WR, A_LIGHT, 1, 0.0, 0)
def(104, W1, A_LIGHT, 3, 0.0, 0)
def(138, SR, A_LIGHT, 1, 0.0, 0)
def(139, SR, A_LIGHT, 2, 0.0, 0)

# something that moves a sector (door, floor, ceiling, lift, light)
class Mover:
    let kind = ""
    let sec = 0
    let dir = 1
    let speed = 1.0
    let typ = 0
    let top = 0.0
    let bot = 0.0
    let dest = 0.0
    let wait = 0
    let count = 0
    let done = false
    let crush = false
    let delay = 0
    let a = 0
    let b = 0
    let c = 0
    let d = 0

export func trigger_of(sp):
    let e = SPECIALS[to_string(sp)]
    if e == nil:
        return -1
    return e[0]

# the boss is dead: a floor (type as in spawn_floor) or a door of every sector with the tag
export func floors_tagged(g, tag, typ):
    for sec in tag_sectors(g, tag):
        if not has_mover(g, sec):
            spawn_floor(g, sec, typ, 1.0)

export func doors_tagged(g, tag, typ, speed):
    for sec in tag_sectors(g, tag):
        door_activate(g, sec, typ, speed)

# ---- the neighbours of a sector ----
func lowest_adj_floor(g, sec):
    let lvl = g.lvl
    let v = lvl.sec_floor[sec]
    for n in g.adj[sec]:
        if lvl.sec_floor[n] < v:
            v = lvl.sec_floor[n]
    return v

func highest_adj_floor(g, sec):
    let lvl = g.lvl
    let v = -1.0e9
    for n in g.adj[sec]:
        if lvl.sec_floor[n] > v:
            v = lvl.sec_floor[n]
    if v < -1.0e8:
        v = lvl.sec_floor[sec]
    return v

func lowest_adj_ceil(g, sec):
    let lvl = g.lvl
    let v = 1.0e9
    for n in g.adj[sec]:
        if lvl.sec_ceil[n] < v:
            v = lvl.sec_ceil[n]
    if v > 1.0e8:
        v = lvl.sec_ceil[sec]
    return v

func highest_adj_ceil(g, sec):
    let lvl = g.lvl
    let v = -1.0e9
    for n in g.adj[sec]:
        if lvl.sec_ceil[n] > v:
            v = lvl.sec_ceil[n]
    if v < -1.0e8:
        v = lvl.sec_ceil[sec]
    return v

func next_higher_floor(g, sec):
    let lvl = g.lvl
    let cur = lvl.sec_floor[sec]
    let v = 1.0e9
    for n in g.adj[sec]:
        let f = lvl.sec_floor[n]
        if f > cur and f < v:
            v = f
    if v > 1.0e8:
        return cur
    return v

func light_max_adj(g, sec):
    let lvl = g.lvl
    let v = 0
    for n in g.adj[sec]:
        if lvl.sec_light[n] > v:
            v = lvl.sec_light[n]
    return v

func light_min_adj(g, sec):
    let lvl = g.lvl
    let v = lvl.sec_light[sec]
    for n in g.adj[sec]:
        if lvl.sec_light[n] < v:
            v = lvl.sec_light[n]
    return v

func tag_sectors(g, tag):
    let r = []
    for i in range(g.lvl.nsecs):
        if g.lvl.sec_tag[i] == tag:
            r.append(i)
    return r

# ---- spawning the movers ----
func has_mover(g, sec):
    return g.active[sec] != nil

func add_mover(g, m):
    g.movers.append(m)
    g.active[m.sec] = m

func spawn_door(g, sec, typ, speed):
    g.sound((info.sfx_bdopn if speed > 4.0 else info.sfx_doropn) if typ != 2 else (info.sfx_bdcls if speed > 4.0 else info.sfx_dorcls), ai.sec_spot(g, sec))
    let m = Mover()
    m.kind = "door"
    m.sec = sec
    m.typ = typ
    m.speed = speed
    m.top = lowest_adj_ceil(g, sec) - 4.0
    m.wait = 150
    m.dir = 1
    if typ == 2:
        m.dir = -1
    elif typ == 3:
        m.dir = -1
    add_mover(g, m)
    return m

func door_activate(g, sec, typ, speed):
    if has_mover(g, sec):
        return false
    spawn_door(g, sec, typ, speed)
    return true

func spawn_floor(g, sec, typ, speed):
    let lvl = g.lvl
    let m = Mover()
    m.kind = "floor"
    m.sec = sec
    m.speed = speed
    let cur = lvl.sec_floor[sec]
    if typ == 0:
        m.dest = lowest_adj_ceil(g, sec)
        if m.dest > lvl.sec_ceil[sec]:
            m.dest = lvl.sec_ceil[sec]
        m.dir = 1
    elif typ == 1:
        m.dest = next_higher_floor(g, sec)
        m.dir = 1
    elif typ == 2:
        m.dest = highest_adj_floor(g, sec)
        m.dir = -1
    elif typ == 3:
        m.dest = lowest_adj_floor(g, sec)
        m.dir = -1
    elif typ == 4:
        m.dest = highest_adj_floor(g, sec)
        if m.dest != cur:
            m.dest = m.dest + 8.0
        m.dir = -1
    elif typ == 5:
        m.dest = cur + 24.0
        m.dir = 1
    elif typ == 6:
        m.dest = cur + 512.0
        m.dir = 1
    else:
        m.dest = lvl.sec_ceil[sec] - 8.0
        m.dir = 1
        m.crush = true
    if m.dest < cur:
        m.dir = -1
    elif m.dest > cur:
        m.dir = 1
    else:
        return nil
    add_mover(g, m)
    return m

func spawn_ceil(g, sec, typ, speed):
    let lvl = g.lvl
    let m = Mover()
    m.kind = "ceil"
    m.sec = sec
    m.typ = typ
    m.speed = speed
    if typ == 0:
        m.dest = highest_adj_ceil(g, sec)
        m.dir = 1
    elif typ == 1:
        m.dest = lvl.sec_floor[sec]
        m.dir = -1
    elif typ == 4:
        m.dest = lvl.sec_floor[sec] + 8.0
        m.dir = -1
        m.crush = true
    else:
        m.top = lvl.sec_ceil[sec]
        m.bot = lvl.sec_floor[sec] + 8.0
        m.dir = -1
        m.crush = true
    add_mover(g, m)
    return m

func spawn_plat(g, sec, typ, speed):
    let lvl = g.lvl
    g.sound(info.sfx_pstart, ai.sec_spot(g, sec))
    let m = Mover()
    m.kind = "plat"
    m.sec = sec
    m.typ = typ
    m.speed = speed
    m.top = lvl.sec_floor[sec]
    m.bot = lowest_adj_floor(g, sec)
    if m.bot > m.top:
        m.bot = m.top
    if typ == 1:
        m.top = highest_adj_floor(g, sec)
        if m.top < lvl.sec_floor[sec]:
            m.top = lvl.sec_floor[sec]
        m.bot = lowest_adj_floor(g, sec)
        if m.bot > lvl.sec_floor[sec]:
            m.bot = lvl.sec_floor[sec]
        m.dir = 1 if (g.rnd() & 1) != 0 else -1
        m.speed = 1.0
    else:
        m.dir = -1
    m.wait = 105
    add_mover(g, m)
    return m

func spawn_stairs(g, sec, step, speed):
    let lvl = g.lvl
    if has_mover(g, sec):
        return false
    let height = lvl.sec_floor[sec] + step
    let m = Mover()
    m.kind = "floor"
    m.sec = sec
    m.speed = speed
    m.dest = height
    m.dir = 1
    add_mover(g, m)
    let cur = sec
    let delay = 0
    let flat = lvl.sec_ffl[sec]
    let used = {}
    used[to_string(sec)] = true
    while true:
        let found = false
        for li in g.sec_lines[cur]:
            if lvl.sd_sec[lvl.ld_s0[li]] != cur:
                continue
            let tsec = lvl.sd_sec[lvl.ld_s1[li]]
            if lvl.sec_ffl[tsec] != flat or used[to_string(tsec)] == true or has_mover(g, tsec):
                continue
            height = height + step
            delay = delay + 1
            let nm = Mover()
            nm.kind = "floor"
            nm.sec = tsec
            nm.speed = speed
            nm.dest = height
            nm.dir = 1
            nm.delay = math.floor(delay * step / speed)
            add_mover(g, nm)
            used[to_string(tsec)] = true
            cur = tsec
            found = true
            break
        if not found:
            break
    return true

func light_to(g, sec, v):
    g.lvl.sec_light[sec] = v

# ---- activating a line ----
func key_ok(g, key):
    let pl = g.pl
    if key == 0:
        return true
    let bits = 0
    let name = ""
    if key == 1:
        bits = weapon.KEY_BLUECARD | weapon.KEY_BLUESKULL
        name = "blue"
    elif key == 2:
        bits = weapon.KEY_YELLOWCARD | weapon.KEY_YELLOWSKULL
        name = "yellow"
    else:
        bits = weapon.KEY_REDCARD | weapon.KEY_REDSKULL
        name = "red"
    if (pl.keys & bits) != 0:
        return true
    pl.message = "You need a " .. name .. " key to open this door"
    return false

# do what the special of `line` says; `mo` is the thing that triggered it; returns true when something happened
func do_special(g, line, mo, e):
    let lvl = g.lvl
    let act = e[1]
    let typ = e[2]
    let speed = e[3]
    let tag = lvl.ld_tag[line]
    let ok = false
    if act == A_DOOR:
        if e[0] == D1 or e[0] == DR:
            # a door that is pushed: the sector behind the line
            if lvl.ld_s1[line] < 0:
                return false
            let sec = lvl.sd_sec[lvl.ld_s1[line]]
            if not key_ok(g, e[4]):
                return false
            let cur = g.active[sec]
            if cur != nil and cur.kind == "door":
                # pushing a door in motion turns it round
                if cur.dir == 1:
                    cur.dir = -1
                    return true
                elif cur.dir == -1 or cur.dir == 0:
                    cur.dir = 1
                    return true
                return false
            ok = door_activate(g, sec, typ, speed)
        else:
            if not key_ok(g, e[4]):
                return false
            for sec in tag_sectors(g, tag):
                if door_activate(g, sec, typ, speed):
                    ok = true
    elif act == A_FLOOR:
        for sec in tag_sectors(g, tag):
            if not has_mover(g, sec):
                if spawn_floor(g, sec, typ, speed) != nil:
                    ok = true
    elif act == A_CEIL:
        for sec in tag_sectors(g, tag):
            if not has_mover(g, sec):
                spawn_ceil(g, sec, typ, speed)
                ok = true
    elif act == A_PLAT:
        for sec in tag_sectors(g, tag):
            if not has_mover(g, sec):
                spawn_plat(g, sec, typ, speed)
                ok = true
    elif act == A_STOP:
        for m in g.movers:
            if m.kind == "plat" and m.typ == 1 and m.dir != 0:
                m.a = m.dir
                m.dir = 0
                ok = true
    elif act == A_STAIRS:
        for sec in tag_sectors(g, tag):
            if spawn_stairs(g, sec, typ + 0.0, speed):
                ok = true
    elif act == A_EXIT:
        g.exit_level = typ
        ok = true
    elif act == A_TELEPORT:
        ok = teleport(g, line, mo)
    elif act == A_LIGHT:
        for sec in tag_sectors(g, tag):
            if typ == 0:
                light_to(g, sec, light_max_adj(g, sec))
            elif typ == 1:
                light_to(g, sec, 255)
            elif typ == 2:
                light_to(g, sec, 35)
            else:
                light_to(g, sec, light_min_adj(g, sec))
            ok = true
    return ok

func teleport(g, line, mo):
    let lvl = g.lvl
    let tag = lvl.ld_tag[line]
    for t in g.things:
        if t.type != info.MT_TELEPORTMAN or t.removed:
            continue
        if lvl.sec_tag[t.sec] != tag:
            continue
        let ox = mo.x
        let oy = mo.y
        let oz = mo.z
        let fog = g.spawn_mobj(ox, oy, info.MT_TFOG, 0.0)
        fog.z = oz
        mo.x = t.x
        mo.y = t.y
        mo.sec = t.sec
        mo.floorz = lvl.sec_floor[t.sec]
        mo.ceilz = lvl.sec_ceil[t.sec]
        mo.z = mo.floorz
        mo.angle = t.angle
        mo.mx = 0.0
        mo.my = 0.0
        mo.mz = 0.0
        let f2 = g.spawn_mobj(t.x + math.cos(t.angle) * 20.0, t.y + math.sin(t.angle) * 20.0, info.MT_TFOG, 0.0)
        f2.z = mo.z
        g.sound(info.sfx_telept, f2)
        if mo == g.player:
            g.viewz = mo.z + 41.0
            mo.mz = 0.0
        return true
    return false

# a switch texture on this line: swap it (and, for a repeatable switch, swap it back after a second)
func flip_switch(g, line, back):
    let lvl = g.lvl
    let s = lvl.ld_s0[line]
    let changed = false
    for arr in [lvl.sd_top, lvl.sd_mid, lvl.sd_bot]:
        let other = g.sw_pair[to_string(arr[s])]
        if other != nil:
            arr[s] = other
            changed = true
    if changed and back:
        let m = Mover()
        m.kind = "switch"
        m.sec = -1
        m.count = 35
        m.a = line
        g.movers.append(m)
    return changed

# trigger kinds: 0 use (switches and pushed doors), 1 walk, 2 shot
export func activate(g, line, mo, how):
    let lvl = g.lvl
    let sp = lvl.ld_special[line]
    let e = SPECIALS[to_string(sp)]
    if e == nil:
        return false
    let trig = e[0]
    if how == 0 and not (trig == S1 or trig == SR or trig == D1 or trig == DR):
        return false
    if how == 1 and not (trig == W1 or trig == WR):
        return false
    if how == 2 and not (trig == G1 or trig == GR):
        return false
    # only the player pushes switches and shoots; monsters cross lines to open doors and teleport
    if mo != g.player and (how != 1 or e[1] != A_TELEPORT):
        if not (how == 0 and trig == DR and e[4] == 0):
            return false
    let ok = do_special(g, line, mo, e)
    if not ok:
        return false
    if trig == S1 or trig == SR or trig == G1 or trig == GR:
        g.sound(info.sfx_swtchx if e[1] == A_EXIT else info.sfx_swtchn, ai.sec_spot(g, lvl.sd_sec[lvl.ld_s0[line]]))
    let repeat = trig == SR or trig == WR or trig == GR or trig == DR
    if trig == S1 or trig == SR:
        flip_switch(g, line, repeat)
    elif trig == G1 or trig == GR:
        flip_switch(g, line, repeat)
    if not repeat:
        lvl.ld_special[line] = 0
    return true

# ---- the thinker of every mover ----
func tick_door(g, m):
    let lvl = g.lvl
    let sec = m.sec
    if m.dir == 0:
        m.count = m.count - 1
        if m.count <= 0:
            if m.typ == 3:
                m.dir = 1
                m.typ = 1
            elif m.typ == 4:
                m.dir = 1
                m.typ = 1
            else:
                m.dir = -1
        return nil
    if m.dir == 1:
        lvl.sec_ceil[sec] = lvl.sec_ceil[sec] + m.speed
        if lvl.sec_ceil[sec] >= m.top:
            lvl.sec_ceil[sec] = m.top
            if m.typ == 1:
                m.done = true
            else:
                m.dir = 0
                m.count = m.wait
        return nil
    # closing; a thing in the way turns the door round
    lvl.sec_ceil[sec] = lvl.sec_ceil[sec] - m.speed
    if lvl.sec_ceil[sec] <= lvl.sec_floor[sec]:
        lvl.sec_ceil[sec] = lvl.sec_floor[sec]
        if m.typ == 3:
            m.dir = 0
            m.count = 1050
        else:
            m.done = true
        return nil
    if m.typ != 2 or true:
        if g.blocked_in(sec):
            lvl.sec_ceil[sec] = lvl.sec_ceil[sec] + m.speed
            if m.typ == 2:
                m.dir = 1
                m.typ = 1
            else:
                m.dir = 1

func tick_floor(g, m):
    let lvl = g.lvl
    let sec = m.sec
    if m.delay > 0:
        m.delay = m.delay - 1
        return nil
    let f = lvl.sec_floor[sec]
    if m.dir == 1:
        f = f + m.speed
        if f >= m.dest:
            f = m.dest
            m.done = true
        lvl.sec_floor[sec] = f
        if lvl.sec_ceil[sec] - f < g.tallest_in(sec):
            if m.crush:
                g.crush_in(sec, 10)
            else:
                lvl.sec_floor[sec] = f - m.speed
                m.dir = -1 if not m.done else 1
                m.done = false if m.dir == -1 else m.done
    else:
        f = f - m.speed
        if f <= m.dest:
            f = m.dest
            m.done = true
        lvl.sec_floor[sec] = f

func tick_ceil(g, m):
    let lvl = g.lvl
    let sec = m.sec
    let c = lvl.sec_ceil[sec]
    if m.typ == 2 or m.typ == 3:
        # a crusher: down to the floor, back up, for ever
        if m.dir == 1:
            c = c + m.speed
            if c >= m.top:
                c = m.top
                m.dir = -1
        else:
            c = c - m.speed
            if c <= m.bot:
                c = m.bot
                m.dir = 1
            if lvl.sec_ceil[sec] - lvl.sec_floor[sec] < g.tallest_in(sec) and (g.tic & 3) == 0:
                g.crush_in(sec, 10)
        lvl.sec_ceil[sec] = c
        return nil
    if m.dir == 1:
        c = c + m.speed
        if c >= m.dest:
            c = m.dest
            m.done = true
    else:
        c = c - m.speed
        if c <= m.dest:
            c = m.dest
            m.done = true
        if m.crush and lvl.sec_ceil[sec] - lvl.sec_floor[sec] < g.tallest_in(sec) and (g.tic & 3) == 0:
            g.crush_in(sec, 10)
    lvl.sec_ceil[sec] = c

func tick_plat(g, m):
    let lvl = g.lvl
    let sec = m.sec
    if m.dir == 0 and m.count > 0:
        m.count = m.count - 1
        if m.count <= 0:
            m.dir = m.a
        return nil
    if m.dir == 0:
        return nil
    let f = lvl.sec_floor[sec]
    if m.dir == 1:
        f = f + m.speed
        if f >= m.top:
            f = m.top
            lvl.sec_floor[sec] = f
            if m.typ == 1:
                m.dir = 0
                m.a = -1
                m.count = m.wait
            else:
                m.done = true
            return nil
    else:
        f = f - m.speed
        if f <= m.bot:
            f = m.bot
            lvl.sec_floor[sec] = f
            m.dir = 0
            m.a = 1
            m.count = m.wait
            return nil
    lvl.sec_floor[sec] = f

# lights: kinds "strobe", "flicker", "glow", "blink"
func tick_light(g, m):
    let lvl = g.lvl
    let sec = m.sec
    if m.typ == 0:
        # fire flicker
        m.count = m.count - 1
        if m.count > 0:
            return nil
        let amount = (g.rnd() & 3) * 16
        if lvl.sec_light[sec] - amount < m.bot:
            lvl.sec_light[sec] = m.bot
        else:
            lvl.sec_light[sec] = m.top - amount
        m.count = 4
    elif m.typ == 1:
        # strobe
        m.count = m.count - 1
        if m.count > 0:
            return nil
        if lvl.sec_light[sec] == m.top:
            lvl.sec_light[sec] = m.bot
            m.count = m.b
        else:
            lvl.sec_light[sec] = m.top
            m.count = 5
    elif m.typ == 2:
        # glow
        if m.dir == -1:
            lvl.sec_light[sec] = lvl.sec_light[sec] - 8
            if lvl.sec_light[sec] <= m.bot:
                lvl.sec_light[sec] = m.bot
                m.dir = 1
        else:
            lvl.sec_light[sec] = lvl.sec_light[sec] + 8
            if lvl.sec_light[sec] >= m.top:
                lvl.sec_light[sec] = m.top
                m.dir = -1
    else:
        # random blink
        m.count = m.count - 1
        if m.count > 0:
            return nil
        if lvl.sec_light[sec] == m.top:
            lvl.sec_light[sec] = m.bot
            m.count = (g.rnd() & 7) + 1
        else:
            lvl.sec_light[sec] = m.top
            m.count = (g.rnd() & 64) + 1

func add_light(g, sec, typ):
    let lvl = g.lvl
    let m = Mover()
    m.kind = "light"
    m.sec = sec
    m.typ = typ
    m.top = lvl.sec_light[sec]
    m.bot = light_min_adj(g, sec)
    m.dir = -1
    m.count = 1
    if typ == 0:
        m.bot = light_min_adj(g, sec) + 16
        m.count = 4
    elif typ == 1:
        if m.bot == m.top:
            m.bot = 0
        m.count = (g.rnd() & 7) + 1
    g.movers.append(m)
    return m

# sector specials at the start of the level
export func spawn_specials(g):
    let lvl = g.lvl
    g.active = []
    for i in range(lvl.nsecs):
        g.active.append(nil)
    g.movers = []
    g.walk_lines = []
    for i in range(lvl.nlines):
        let sp = lvl.ld_special[i]
        if sp != 0:
            let e = SPECIALS[to_string(sp)]
            if e != nil and (e[0] == W1 or e[0] == WR):
                g.walk_lines.append(i)
    for i in range(lvl.nsecs):
        let sp = lvl.sec_special[i]
        if sp == 1:
            let m = add_light(g, i, 3)
            m.b = 0
        elif sp == 2 or sp == 4:
            let m = add_light(g, i, 1)
            m.b = 15
        elif sp == 3:
            let m = add_light(g, i, 1)
            m.b = 35
        elif sp == 8:
            add_light(g, i, 2)
        elif sp == 12:
            let m = add_light(g, i, 1)
            m.b = 35
            m.count = 1
        elif sp == 13:
            let m = add_light(g, i, 1)
            m.b = 15
            m.count = 1
        elif sp == 17:
            add_light(g, i, 0)
        elif sp == 9:
            g.secrets_total = g.secrets_total + 1
        elif sp == 10:
            let m = Mover()
            m.kind = "door"
            m.sec = i
            m.typ = 2
            m.speed = 2.0
            m.dir = 0
            m.count = 30 * 35
            m.wait = 150
            m.top = lowest_adj_ceil(g, i) - 4.0
            add_mover(g, m)
        elif sp == 14:
            let m = Mover()
            m.kind = "door"
            m.sec = i
            m.typ = 4
            m.speed = 2.0
            m.dir = 0
            m.count = 300 * 35
            m.wait = 150
            m.top = lowest_adj_ceil(g, i) - 4.0
            add_mover(g, m)
    # switch textures
    g.sw_pair = {}
    let dat = g.dat
    for i in range(len(dat.textures)):
        let nm = dat.textures[i].name
        if nm.slice(0, 3) == "SW1":
            let o = dat.texnum("SW2" .. nm.slice(3, len(nm)))
            if o >= 0:
                g.sw_pair[to_string(i)] = o
                g.sw_pair[to_string(o)] = i

export func tick_movers(g):
    let live = []
    for m in g.movers:
        if m.kind == "door":
            tick_door(g, m)
        elif m.kind == "floor":
            tick_floor(g, m)
        elif m.kind == "ceil":
            tick_ceil(g, m)
        elif m.kind == "plat":
            tick_plat(g, m)
        elif m.kind == "light":
            tick_light(g, m)
        elif m.kind == "switch":
            m.count = m.count - 1
            if m.count <= 0:
                flip_switch(g, m.a, false)
                m.done = true
        if m.done:
            if m.sec >= 0:
                g.active[m.sec] = nil
        else:
            live.append(m)
        if m.sec >= 0 and m.kind != "light":
            g.moved[m.sec] = true
    g.movers = live

# ---- walking over lines ----
export func cross_lines(g, mo, ox, oy):
    let lvl = g.lvl
    let nx = mo.x
    let ny = mo.y
    for li in g.walk_lines:
        if lvl.ld_special[li] == 0:
            continue
        let a = lvl.ld_v1[li]
        let b = lvl.ld_v2[li]
        let ax = lvl.vx[a]
        let ay = lvl.vy[a]
        let dx = lvl.vx[b] - ax
        let dy = lvl.vy[b] - ay
        let s0 = dx * (oy - ay) - dy * (ox - ax)
        let s1 = dx * (ny - ay) - dy * (nx - ax)
        if (s0 >= 0.0) == (s1 >= 0.0):
            continue
        # where the move crosses the line's own extent
        let ex = nx - ox
        let ey = ny - oy
        let den = ex * dy - ey * dx
        if den > -1.0e-9 and den < 1.0e-9:
            continue
        let u = ((ax - ox) * ey - (ay - oy) * ex) / den
        if u < 0.0 or u > 1.0:
            continue
        # a teleporter is only used from the front
        let e = SPECIALS[to_string(lvl.ld_special[li])]
        if e != nil and e[1] == A_TELEPORT and s0 < 0.0:
            continue
        activate(g, li, mo, 1)
        if e != nil and e[1] == A_TELEPORT:
            return nil

# ---- animated flats and walls (every 8 tics) ----
const FLAT_ANIMS = [["NUKAGE1", "NUKAGE3"], ["FWATER1", "FWATER4"], ["SWATER1", "SWATER4"], ["LAVA1", "LAVA4"], ["BLOOD1", "BLOOD3"],
                    ["RROCK05", "RROCK08"], ["SLIME01", "SLIME04"], ["SLIME05", "SLIME08"], ["SLIME09", "SLIME12"]]
const WALL_ANIMS = [["BLODGR1", "BLODGR4"], ["SLADRIP1", "SLADRIP3"], ["BLODRIP1", "BLODRIP4"], ["FIREWALA", "FIREWALL"], ["GSTFONT1", "GSTFONT3"],
                    ["FIRELAV3", "FIRELAVA"], ["FIREMAG1", "FIREMAG3"], ["FIREBLU1", "FIREBLU2"], ["ROCKRED1", "ROCKRED3"]]

export func init_anims(g):
    let lvl = g.lvl
    let dat = g.dat
    let w = dat.w
    g.flat_next = {}
    for an in FLAT_ANIMS:
        let a = w.find(an[0])
        let b = w.find(an[1])
        if a < 0 or b < 0 or b <= a:
            continue
        let ids = []
        let used = false
        for i in range(a, b + 1):
            let nm = w.names[i]
            let id = -1
            for k in range(len(lvl.flatnames)):
                if lvl.flatnames[k] == nm:
                    id = k
            if id >= 0:
                used = true
            ids.append(id)
        if not used:
            continue
        # the flats of the cycle that this level does not use yet are added, so that the picture can change
        for k in range(len(ids)):
            if ids[k] < 0:
                ids[k] = lvl.flat_id(dat, w.names[a + k])
        for k in range(len(ids)):
            g.flat_next[to_string(ids[k])] = ids[(k + 1) % len(ids)]
    g.wall_next = {}
    for an in WALL_ANIMS:
        let a = dat.texnum(an[0])
        let b = dat.texnum(an[1])
        if a < 0 or b < 0 or b <= a:
            continue
        for i in range(a, b + 1):
            g.wall_next[to_string(i)] = i + 1 if i < b else a
    g.anim_sides = []
    for s in range(lvl.nsides):
        if g.wall_next[to_string(lvl.sd_top[s])] != nil or g.wall_next[to_string(lvl.sd_mid[s])] != nil or g.wall_next[to_string(lvl.sd_bot[s])] != nil:
            g.anim_sides.append(s)

export func tick_anims(g):
    if (g.tic & 7) != 0:
        return nil
    let lvl = g.lvl
    for i in range(lvl.nsecs):
        let n = g.flat_next[to_string(lvl.sec_ffl[i])]
        if n != nil:
            lvl.sec_ffl[i] = n
        n = g.flat_next[to_string(lvl.sec_cfl[i])]
        if n != nil:
            lvl.sec_cfl[i] = n
    for s in g.anim_sides:
        let n = g.wall_next[to_string(lvl.sd_top[s])]
        if n != nil:
            lvl.sd_top[s] = n
        n = g.wall_next[to_string(lvl.sd_mid[s])]
        if n != nil:
            lvl.sd_mid[s] = n
        n = g.wall_next[to_string(lvl.sd_bot[s])]
        if n != nil:
            lvl.sd_bot[s] = n
