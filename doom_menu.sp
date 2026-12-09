# The menu: new game (episode, skill), the sound volume, quit. After m_menu.c of the original DOOM source (GPL-2.0-or-later).
const K_ESC = 1
const K_ENTER = 28
const K_UP = 328
const K_DOWN = 336
const K_LEFT = 331
const K_RIGHT = 333
const K_Y = 21
const K_N = 49

export class Menu:
    let screen = "main"       # main, episode, skill, options, quit
    let sel = 0
    let episode = 0
    let tics = 0
    let nepisodes = 4
    let hud = nil

    func init(self, hud):
        self.hud = hud

    func open(self):
        self.screen = "main"
        self.sel = 0

    func count(self):
        if self.screen == "main":
            return 3
        if self.screen == "episode":
            return self.nepisodes
        if self.screen == "skill":
            return 5
        if self.screen == "options":
            return 1
        return 1

    # one key; returns "close" (leave the menu), "quit", or ["new", episode, skill], or nil
    func key(self, k, ses):
        if k == 0:
            return nil
        if self.screen == "quit":
            if k == K_Y or k == K_ENTER:
                return "quit"
            if k == K_N or k == K_ESC:
                self.screen = "main"
                self.sel = 2
            return nil
        if k == K_ESC:
            if self.screen == "main":
                return "close"
            self.screen = "main"
            self.sel = 0
            return nil
        let n = self.count()
        if k == K_UP:
            self.sel = (self.sel + n - 1) % n
        elif k == K_DOWN:
            self.sel = (self.sel + 1) % n
        elif self.screen == "options" and (k == K_LEFT or k == K_RIGHT):
            let v = ses.volume_steps + (1 if k == K_RIGHT else -1)
            if v < 0:
                v = 0
            if v > 15:
                v = 15
            ses.set_volume(v)
        elif k == K_ENTER:
            if self.screen == "main":
                if self.sel == 0:
                    self.screen = "episode"
                    self.sel = 0
                elif self.sel == 1:
                    self.screen = "options"
                    self.sel = 0
                else:
                    self.screen = "quit"
            elif self.screen == "episode":
                self.episode = self.sel + 1
                self.screen = "skill"
                self.sel = 2
            elif self.screen == "skill":
                let r = ["new", self.episode, self.sel + 1]
                self.screen = "main"
                self.sel = 0
                return r
        return nil

    func draw(self):
        let hud = self.hud
        self.tics = self.tics + 1
        let skull = "M_SKULL1" if (self.tics // 8) % 2 == 0 else "M_SKULL2"
        if self.screen == "main":
            hud.blit(hud.get("M_DOOM"), 94, 2)
            let names = ["M_NGAME", "M_OPTION", "M_QUITG"]
            for i in range(3):
                hud.blit(hud.get(names[i]), 97, 64 + 16 * i)
            hud.blit(hud.get(skull), 65, 59 + 16 * self.sel)
        elif self.screen == "episode":
            hud.blit(hud.get("M_EPISOD"), 54, 38)
            for i in range(self.nepisodes):
                hud.blit(hud.get("M_EPI" .. to_string(i + 1)), 48, 63 + 16 * i)
            hud.blit(hud.get(skull), 16, 58 + 16 * self.sel)
        elif self.screen == "skill":
            hud.blit(hud.get("M_NEWG"), 96, 14)
            hud.blit(hud.get("M_SKILL"), 54, 38)
            let names = ["M_JKILL", "M_ROUGH", "M_HURT", "M_ULTRA", "M_NMARE"]
            for i in range(5):
                hud.blit(hud.get(names[i]), 48, 63 + 16 * i)
            hud.blit(hud.get(skull), 16, 58 + 16 * self.sel)
        elif self.screen == "options":
            hud.blit(hud.get("M_OPTTTL"), 108, 15)
            hud.blit(hud.get("M_SVOL"), 60, 64)
            hud.blit(hud.get(skull), 28, 59)
            hud.text("USE LEFT AND RIGHT", 90, 140)
        else:
            hud.text("ARE YOU SURE YOU WANT TO QUIT THIS GREAT GAME?", 12, 80)
            hud.text("PRESS Y OR N", 118, 100)

    # the volume slider under the title of the options screen
    func slider(self, steps):
        let hud = self.hud
        hud.blit(hud.get("M_THERML"), 60, 80)
        for i in range(16):
            hud.blit(hud.get("M_THERMM"), 68 + i * 8, 80)
        hud.blit(hud.get("M_THERMR"), 68 + 16 * 8, 80)
        hud.blit(hud.get("M_THERMO"), 68 + steps * 8, 80)
