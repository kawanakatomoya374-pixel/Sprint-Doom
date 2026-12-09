# The player's side: ammo, weapons and their sprite state machines, pickups, powers.
# Ported from p_pspr.c / p_inter.c / d_items.c of the original DOOM source (GPL-2.0-or-later).
import math
import typed
import doom_info as info
import doom_ai as ai

export const WP_FIST = 0
export const WP_PISTOL = 1
export const WP_SHOTGUN = 2
export const WP_CHAINGUN = 3
export const WP_MISSILE = 4
export const WP_PLASMA = 5
export const WP_BFG = 6
export const WP_CHAINSAW = 7
export const WP_SUPERSHOTGUN = 8
export const NOCHANGE = -1
const AM_NONE = 4
const WEAPONTOP = 32.0
const WEAPONBOTTOM = 128.0
const LOWERSPEED = 6.0
const RAISESPEED = 6.0
export const KEY_BLUECARD = 1
export const KEY_YELLOWCARD = 2
export const KEY_REDCARD = 4
export const KEY_BLUESKULL = 8
export const KEY_YELLOWSKULL = 16
export const KEY_REDSKULL = 32

# per weapon: ammo type, ammo per shot, up, down, ready, attack, flash states
export const W_AMMO = [AM_NONE, 0, 1, 0, 3, 2, 2, AM_NONE, 1]
const W_USE = [0, 1, 1, 1, 1, 1, 40, 0, 2]
const W_UP = [info.S_PUNCHUP, info.S_PISTOLUP, info.S_SGUNUP, info.S_CHAINUP, info.S_MISSILEUP, info.S_PLASMAUP, info.S_BFGUP, info.S_SAWUP, info.S_DSGUNUP]
const W_DOWN = [info.S_PUNCHDOWN, info.S_PISTOLDOWN, info.S_SGUNDOWN, info.S_CHAINDOWN, info.S_MISSILEDOWN, info.S_PLASMADOWN, info.S_BFGDOWN, info.S_SAWDOWN, info.S_DSGUNDOWN]
const W_READY = [info.S_PUNCH, info.S_PISTOL, info.S_SGUN, info.S_CHAIN, info.S_MISSILE, info.S_PLASMA, info.S_BFG, info.S_SAW, info.S_DSGUN]
const W_ATK = [info.S_PUNCH1, info.S_PISTOL1, info.S_SGUN1, info.S_CHAIN1, info.S_MISSILE1, info.S_PLASMA1, info.S_BFG1, info.S_SAW1, info.S_DSGUN1]
const W_FLASH = [0, info.S_PISTOLFLASH, info.S_SGUNFLASH1, info.S_CHAINFLASH1, info.S_MISSILEFLASH1, info.S_PLASMAFLASH1, info.S_BFGFLASH1, 0, info.S_DSGUNFLASH1]
const CLIPAMMO = [10, 4, 20, 1]
const MAXAMMO = [200, 50, 300, 50]

export class Player:
    let armor = 0
    let armortype = 0
    let ammo = nil
    let maxammo = nil
    let owned = nil
    let ready = WP_PISTOL
    let pending = WP_PISTOL
    let keys = 0
    let berserk = false
    let invuln = 0
    let invis = 0
    let ironfeet = 0
    let allmap = false
    let psp_state = nil
    let psp_tics = nil
    let psp_sx = nil
    let psp_sy = nil
    let attackdown = false
    let refire = 0
    let bob = 0.0
    let damagecount = 0
    let bonuscount = 0
    let attacker = nil
    let dead = false
    let kills = 0
    let items = 0
    let secrets = 0
    let message = ""
    let dbl = false          # baby and nightmare: double ammo
    let facecount = 0
    let faceindex = 0
    let lastattack = 0
    func init(self):
        self.ammo = [50, 0, 0, 0]
        self.maxammo = [200, 50, 300, 50]
        self.owned = [true, true, false, false, false, false, false, false, false]
        self.psp_state = [0, 0]
        self.psp_tics = [0, 0]
        self.psp_sx = [0.0, 0.0]
        self.psp_sy = [0.0, 0.0]

# ---- the sprite state machine of the weapon (psp 0) and its flash (psp 1) ----
export func set_psp(g, i, st):
    let pl = g.pl
    while true:
        if st == 0:
            pl.psp_state[i] = 0
            return nil
        pl.psp_state[i] = st
        pl.psp_tics[i] = info.ST_TICS[st]
        let act = info.ST_ACTION[st]
        let nxt = info.ST_NEXT[st]
        if act != 0:
            weapon_action(g, i, info.ACTIONS[act])
            if pl.psp_state[i] == 0:
                return nil
            nxt = info.ST_NEXT[pl.psp_state[i]]
        if pl.psp_tics[i] != 0:
            return nil
        st = nxt

func bring_up(g):
    let pl = g.pl
    if pl.pending == NOCHANGE:
        pl.pending = pl.ready
    pl.psp_sy[0] = WEAPONBOTTOM
    pl.pending = pl.pending
    set_psp(g, 0, W_UP[pl.pending])
    pl.ready = pl.pending
    pl.pending = NOCHANGE

export func start_weapons(g):
    let pl = g.pl
    pl.pending = pl.ready
    pl.psp_sy[0] = WEAPONBOTTOM
    pl.psp_sx[0] = 0.0
    pl.psp_sy[1] = 0.0
    bring_up(g)

func have_ammo(pl, w):
    let at = W_AMMO[w]
    if at == AM_NONE:
        return true
    return pl.ammo[at] >= W_USE[w]

export func check_ammo(g):
    let pl = g.pl
    if have_ammo(pl, pl.ready):
        return true
    if pl.owned[WP_PLASMA] and pl.ammo[2] > 0:
        pl.pending = WP_PLASMA
    elif pl.owned[WP_SUPERSHOTGUN] and pl.ammo[1] > 2:
        pl.pending = WP_SUPERSHOTGUN
    elif pl.owned[WP_CHAINGUN] and pl.ammo[0] > 0:
        pl.pending = WP_CHAINGUN
    elif pl.owned[WP_SHOTGUN] and pl.ammo[1] > 0:
        pl.pending = WP_SHOTGUN
    elif pl.ammo[0] > 0:
        pl.pending = WP_PISTOL
    elif pl.owned[WP_CHAINSAW]:
        pl.pending = WP_CHAINSAW
    elif pl.owned[WP_MISSILE] and pl.ammo[3] > 0:
        pl.pending = WP_MISSILE
    elif pl.owned[WP_BFG] and pl.ammo[2] > 40:
        pl.pending = WP_BFG
    else:
        pl.pending = WP_FIST
    set_psp(g, 0, W_DOWN[pl.ready])
    return false

func fire_weapon(g):
    let pl = g.pl
    if not check_ammo(g):
        return nil
    set_psp(g, 0, W_ATK[pl.ready])
    ai.noise_alert(g, g.player)

func use_ammo(pl, n):
    let at = W_AMMO[pl.ready]
    if at != AM_NONE:
        pl.ammo[at] = pl.ammo[at] - n
        if pl.ammo[at] < 0:
            pl.ammo[at] = 0

# the slope of the bullets of this volley (found once)
func bullet_slope(g):
    let p = g.player
    let a = ai.aim(g, p, p.angle, 1024.0)
    if a[1] == nil:
        a = ai.aim(g, p, p.angle + 0.098, 1024.0)
        if a[1] == nil:
            a = ai.aim(g, p, p.angle - 0.098, 1024.0)
    return a[0]

func gun_shot(g, accurate, slope):
    let p = g.player
    let dmg = 5 * ((g.rnd() % 3) + 1)
    let ang = p.angle
    if not accurate:
        ang = ang + (g.rnd() - g.rnd()) * 0.000383
    ai.line_attack(g, p, ang, 2048.0, slope, dmg)

func weapon_action(g, i, name):
    let pl = g.pl
    let p = g.player
    if name == "A_WeaponReady":
        if pl.ready == WP_CHAINSAW and pl.psp_state[0] == info.S_SAW:
            pass
        if pl.pending != NOCHANGE or p.health <= 0:
            set_psp(g, 0, W_DOWN[pl.ready])
            return nil
        if g.cmd.fire:
            if not pl.attackdown or (pl.ready != WP_MISSILE and pl.ready != WP_BFG):
                pl.attackdown = true
                fire_weapon(g)
                return nil
        else:
            pl.attackdown = false
        # bob the weapon with the walk
        let ang = (128 * g.tic) % 8192
        pl.psp_sx[0] = 1.0 + pl.bob * math.cos(ang * 0.0007669903939428206)
        let ang2 = (128 * g.tic) % 4096
        pl.psp_sy[0] = WEAPONTOP + pl.bob * math.sin(ang2 * 0.0007669903939428206)
    elif name == "A_Lower":
        pl.psp_sy[0] = pl.psp_sy[0] + LOWERSPEED
        if pl.psp_sy[0] < WEAPONBOTTOM:
            return nil
        if pl.dead or p.health <= 0:
            pl.psp_sy[0] = WEAPONBOTTOM
            return nil
        pl.ready = pl.pending
        pl.pending = NOCHANGE
        pl.psp_sy[0] = WEAPONBOTTOM
        set_psp(g, 0, W_UP[pl.ready])
    elif name == "A_Raise":
        pl.psp_sy[0] = pl.psp_sy[0] - RAISESPEED
        if pl.psp_sy[0] > WEAPONTOP:
            return nil
        pl.psp_sy[0] = WEAPONTOP
        set_psp(g, 0, W_READY[pl.ready])
    elif name == "A_ReFire":
        if g.cmd.fire and pl.pending == NOCHANGE and p.health > 0:
            pl.refire = pl.refire + 1
            fire_weapon(g)
        else:
            pl.refire = 0
            check_ammo(g)
    elif name == "A_Light0":
        g.extralight = 0
    elif name == "A_Light1":
        g.extralight = 1
    elif name == "A_Light2":
        g.extralight = 2
    elif name == "A_Punch":
        let dmg = ((g.rnd() % 10) + 1) * 2
        if pl.berserk:
            dmg = dmg * 10
        let ang = p.angle + (g.rnd() - g.rnd()) * 0.000383
        let a = ai.aim(g, p, ang, ai.MELEERANGE)
        ai.line_attack(g, p, ang, ai.MELEERANGE, a[0], dmg)
        if a[1] != nil:
            g.sound(info.sfx_punch, nil)
            p.angle = math.atan2(a[1].y - p.y, a[1].x - p.x)
    elif name == "A_Saw":
        let dmg = 2 * ((g.rnd() % 10) + 1)
        let ang = p.angle + (g.rnd() - g.rnd()) * 0.000383
        let a = ai.aim(g, p, ang, ai.MELEERANGE + 1.0)
        ai.line_attack(g, p, ang, ai.MELEERANGE + 1.0, a[0], dmg)
        g.sound(info.sfx_sawhit if a[1] != nil else info.sfx_sawful, nil)
        if a[1] != nil:
            p.angle = math.atan2(a[1].y - p.y, a[1].x - p.x)
    elif name == "A_FirePistol":
        g.sound(info.sfx_pistol, nil)
        use_ammo(pl, 1)
        set_psp(g, 1, W_FLASH[WP_PISTOL])
        gun_shot(g, pl.refire == 0, bullet_slope(g))
    elif name == "A_FireShotgun":
        g.sound(info.sfx_shotgn, nil)
        use_ammo(pl, 1)
        set_psp(g, 1, W_FLASH[WP_SHOTGUN])
        let sl = bullet_slope(g)
        for k in range(7):
            gun_shot(g, false, sl)
    elif name == "A_FireShotgun2":
        g.sound(info.sfx_dshtgn, nil)
        use_ammo(pl, 2)
        set_psp(g, 1, W_FLASH[WP_SUPERSHOTGUN])
        let sl = bullet_slope(g)
        for k in range(20):
            let dmg = 5 * ((g.rnd() % 3) + 1)
            let ang = p.angle + (g.rnd() - g.rnd()) * 0.000767
            ai.line_attack(g, p, ang, 2048.0, sl + (g.rnd() - g.rnd()) * 0.000488, dmg)
    elif name == "A_FireCGun":
        if pl.ammo[0] <= 0:
            return nil
        g.sound(info.sfx_pistol, nil)
        use_ammo(pl, 1)
        set_psp(g, 1, W_FLASH[WP_CHAINGUN] + pl.psp_state[0] - info.S_CHAIN1)
        gun_shot(g, pl.refire == 0, bullet_slope(g))
    elif name == "A_GunFlash":
        set_psp(g, 1, W_FLASH[pl.ready])
    elif name == "A_FireMissile":
        use_ammo(pl, 1)
        let a = ai.aim(g, p, p.angle, 1024.0)
        ai.launch(g, p, info.MT_ROCKET, p.angle, a[0])
    elif name == "A_FirePlasma":
        use_ammo(pl, 1)
        set_psp(g, 1, W_FLASH[WP_PLASMA] + (g.rnd() & 1))
        let a = ai.aim(g, p, p.angle, 1024.0)
        ai.launch(g, p, info.MT_PLASMA, p.angle, a[0])
    elif name == "A_FireBFG":
        use_ammo(pl, 40)
        let a = ai.aim(g, p, p.angle, 1024.0)
        ai.launch(g, p, info.MT_BFG, p.angle, a[0])
    elif name == "A_BFGsound":
        g.sound(info.sfx_bfg, nil)
    elif name == "A_OpenShotgun2":
        g.sound(info.sfx_dbopn, nil)
    elif name == "A_LoadShotgun2":
        g.sound(info.sfx_dbload, nil)
    elif name == "A_CloseShotgun2":
        g.sound(info.sfx_dbcls, nil)
        weapon_action(g, i, "A_ReFire")
    elif name == "A_CheckReload":
        pass
    else:
        pass

# the BFG ball's rays (A_BFGSpray) as called from a missile's death state
export func bfg_spray(g, m):
    let src = m.target
    if src == nil:
        return nil
    for k in range(40):
        let ang = m.angle - 0.7853981633974483 + 1.5707963267948966 / 40.0 * k
        let a = ai.aim(g, src, ang, 1024.0)
        if a[1] == nil:
            continue
        let e = g.spawn_mobj(a[1].x, a[1].y, info.MT_EXTRABFG, 0.0)
        e.z = a[1].z + a[1].height * 0.25
        let dmg = 0
        for j in range(15):
            dmg = dmg + (g.rnd() & 7) + 1
        ai.damage_mobj(g, a[1], src, src, dmg)

# ---- weapon keys (1..7) ----
export func change_weapon(g, key):
    let pl = g.pl
    let w = key - 1
    if w == WP_FIST and pl.owned[WP_CHAINSAW] and not (pl.ready == WP_CHAINSAW and pl.berserk):
        w = WP_CHAINSAW
    if w == WP_SHOTGUN and pl.owned[WP_SUPERSHOTGUN] and pl.ready != WP_SUPERSHOTGUN:
        w = WP_SUPERSHOTGUN
    if w < 0 or w > 8 or not pl.owned[w]:
        return nil
    if w != pl.ready:
        pl.pending = w

# ---- one tic of the player's weapons ----
export func tick_weapons(g):
    let pl = g.pl
    let p = g.player
    let speed2 = p.mx * p.mx + p.my * p.my
    pl.bob = speed2 / 4.0
    if pl.bob > 16.0:
        pl.bob = 16.0
    if pl.dead:
        return nil
    if g.cmd.weapon > 0:
        change_weapon(g, g.cmd.weapon)
    for i in range(2):
        if pl.psp_state[i] != 0:
            if pl.psp_tics[i] != -1:
                pl.psp_tics[i] = pl.psp_tics[i] - 1
                if pl.psp_tics[i] == 0:
                    set_psp(g, i, info.ST_NEXT[pl.psp_state[i]])
    pl.psp_sx[1] = pl.psp_sx[0]
    pl.psp_sy[1] = pl.psp_sy[0]
    if pl.damagecount > 0:
        pl.damagecount = pl.damagecount - 1
    if pl.bonuscount > 0:
        pl.bonuscount = pl.bonuscount - 1
    if pl.invuln > 0:
        pl.invuln = pl.invuln - 1
    if pl.invis > 0:
        pl.invis = pl.invis - 1
        if pl.invis == 0:
            p.flags = p.flags & ~info.MF_SHADOW
    if pl.ironfeet > 0:
        pl.ironfeet = pl.ironfeet - 1

# ---- pickups ----
func give_ammo(pl, at, clips, dropped):
    if at == AM_NONE:
        return false
    if pl.ammo[at] >= pl.maxammo[at]:
        return false
    let n = clips * CLIPAMMO[at]
    if clips == 0:
        n = CLIPAMMO[at] // 2
    if dropped:
        n = n // 2
    if pl.dbl:
        n = n * 2
    pl.ammo[at] = pl.ammo[at] + n
    if pl.ammo[at] > pl.maxammo[at]:
        pl.ammo[at] = pl.maxammo[at]
    return true

func give_weapon(g, w, dropped):
    let pl = g.pl
    let gave = false
    let at = W_AMMO[w]
    if at != AM_NONE:
        if give_ammo(pl, at, 2, dropped):
            gave = true
    if not pl.owned[w]:
        gave = true
        pl.owned[w] = true
        pl.pending = w
    return gave

func give_health(g, n, maxh):
    let p = g.player
    if p.health >= maxh:
        return false
    p.health = p.health + n
    if p.health > maxh:
        p.health = maxh
    return true

func give_armor(pl, typ, amount):
    let hits = amount
    if pl.armor >= hits:
        return false
    pl.armortype = typ
    pl.armor = hits
    return true

func give_key(g, bit, msg):
    let pl = g.pl
    if (pl.keys & bit) != 0:
        return false
    pl.keys = pl.keys | bit
    pl.message = msg
    return true

# the player touches a special thing; returns true when it was taken
export func touch_special(g, t):
    let pl = g.pl
    let s = t.sprite
    let dropped = (t.flags & info.MF_DROPPED) != 0
    let msg = ""
    let ok = true
    if s == info.SPR_ARM1:
        ok = give_armor(pl, 1, 100)
        msg = "Picked up the armor."
    elif s == info.SPR_ARM2:
        ok = give_armor(pl, 2, 200)
        msg = "Picked up the MegaArmor!"
    elif s == info.SPR_BON1:
        g.player.health = g.player.health + 1
        if g.player.health > 200:
            g.player.health = 200
        msg = "Picked up a health bonus."
        pl.items = pl.items + 1
    elif s == info.SPR_BON2:
        pl.armor = pl.armor + 1
        if pl.armor > 200:
            pl.armor = 200
        if pl.armortype == 0:
            pl.armortype = 1
        msg = "Picked up an armor bonus."
        pl.items = pl.items + 1
    elif s == info.SPR_SOUL:
        g.player.health = g.player.health + 100
        if g.player.health > 200:
            g.player.health = 200
        msg = "Supercharge!"
        pl.items = pl.items + 1
    elif s == info.SPR_MEGA:
        g.player.health = 200
        give_armor(pl, 2, 200)
        msg = "MegaSphere!"
        pl.items = pl.items + 1
    elif s == info.SPR_STIM:
        ok = give_health(g, 10, 100)
        msg = "Picked up a stimpack."
    elif s == info.SPR_MEDI:
        ok = give_health(g, 25, 100)
        msg = "Picked up a medikit."
    elif s == info.SPR_PSTR:
        give_health(g, 100, 100)
        pl.berserk = true
        pl.pending = WP_FIST
        msg = "Berserk!"
        pl.items = pl.items + 1
    elif s == info.SPR_PINV:
        pl.invuln = 30 * 35
        msg = "Invulnerability!"
        pl.items = pl.items + 1
    elif s == info.SPR_PINS:
        pl.invis = 60 * 35
        g.player.flags = g.player.flags | info.MF_SHADOW
        msg = "Partial Invisibility"
        pl.items = pl.items + 1
    elif s == info.SPR_SUIT:
        pl.ironfeet = 60 * 35
        msg = "Radiation Shielding Suit"
        pl.items = pl.items + 1
    elif s == info.SPR_PMAP:
        pl.allmap = true
        msg = "Computer Area Map"
        pl.items = pl.items + 1
    elif s == info.SPR_PVIS:
        msg = "Light Amplification Visor"
        pl.items = pl.items + 1
    elif s == info.SPR_BKEY:
        ok = give_key(g, KEY_BLUECARD, "Picked up a blue keycard.")
    elif s == info.SPR_YKEY:
        ok = give_key(g, KEY_YELLOWCARD, "Picked up a yellow keycard.")
    elif s == info.SPR_RKEY:
        ok = give_key(g, KEY_REDCARD, "Picked up a red keycard.")
    elif s == info.SPR_BSKU:
        ok = give_key(g, KEY_BLUESKULL, "Picked up a blue skull key.")
    elif s == info.SPR_YSKU:
        ok = give_key(g, KEY_YELLOWSKULL, "Picked up a yellow skull key.")
    elif s == info.SPR_RSKU:
        ok = give_key(g, KEY_REDSKULL, "Picked up a red skull key.")
    elif s == info.SPR_CLIP:
        ok = give_ammo(pl, 0, 0 if dropped else 1, false)
        msg = "Picked up a clip."
    elif s == info.SPR_AMMO:
        ok = give_ammo(pl, 0, 5, false)
        msg = "Picked up a box of bullets."
    elif s == info.SPR_ROCK:
        ok = give_ammo(pl, 3, 1, false)
        msg = "Picked up a rocket."
    elif s == info.SPR_BROK:
        ok = give_ammo(pl, 3, 5, false)
        msg = "Picked up a box of rockets."
    elif s == info.SPR_CELL:
        ok = give_ammo(pl, 2, 1, false)
        msg = "Picked up an energy cell."
    elif s == info.SPR_CELP:
        ok = give_ammo(pl, 2, 5, false)
        msg = "Picked up an energy cell pack."
    elif s == info.SPR_SHEL:
        ok = give_ammo(pl, 1, 1, false)
        msg = "Picked up 4 shotgun shells."
    elif s == info.SPR_SBOX:
        ok = give_ammo(pl, 1, 5, false)
        msg = "Picked up a box of shotgun shells."
    elif s == info.SPR_BPAK:
        if pl.maxammo[0] == 200:
            for k in range(4):
                pl.maxammo[k] = pl.maxammo[k] * 2
        for k in range(4):
            give_ammo(pl, k, 1, false)
        msg = "Picked up a backpack full of ammo!"
    elif s == info.SPR_SHOT:
        ok = give_weapon(g, WP_SHOTGUN, dropped)
        msg = "You got the shotgun!"
    elif s == info.SPR_SGN2:
        ok = give_weapon(g, WP_SUPERSHOTGUN, dropped)
        msg = "You got the super shotgun!"
    elif s == info.SPR_MGUN:
        ok = give_weapon(g, WP_CHAINGUN, dropped)
        msg = "You got the chaingun!"
    elif s == info.SPR_LAUN:
        ok = give_weapon(g, WP_MISSILE, dropped)
        msg = "You got the rocket launcher!"
    elif s == info.SPR_PLAS:
        ok = give_weapon(g, WP_PLASMA, dropped)
        msg = "You got the plasma gun!"
    elif s == info.SPR_BFUG:
        ok = give_weapon(g, WP_BFG, dropped)
        msg = "You got the BFG9000!"
    elif s == info.SPR_CSAW:
        ok = give_weapon(g, WP_CHAINSAW, dropped)
        msg = "A chainsaw! Find some meat!"
    else:
        return false
    if not ok:
        return false
    if msg != "":
        pl.message = msg
    pl.bonuscount = pl.bonuscount + 6
    if s == info.SPR_SHOT or s == info.SPR_SGN2 or s == info.SPR_MGUN or s == info.SPR_LAUN or s == info.SPR_PLAS or s == info.SPR_BFUG or s == info.SPR_CSAW:
        g.sound(info.sfx_wpnup, nil)
    elif s == info.SPR_SOUL or s == info.SPR_MEGA or s == info.SPR_PSTR or s == info.SPR_PINV or s == info.SPR_PINS or s == info.SPR_SUIT:
        g.sound(info.sfx_getpow, nil)
    else:
        g.sound(info.sfx_itemup, nil)
    return true
