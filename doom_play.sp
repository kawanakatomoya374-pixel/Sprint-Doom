# The session: which level is running, the intermission between levels, the end of an episode, and what carries over.
import doom_level as level
import doom_game as game
import doom_view as view
import doom_menu as menu

# the map reached by a secret exit is E?M9; leaving it returns to
const RETURN_MAP = [0, 4, 6, 7, 3]

export func next_map(name, secret):
    let ep = to_int(name.slice(1, 2))
    let m = to_int(name.slice(3, 4))
    if secret:
        return "E" .. to_string(ep) .. "M9"
    if m == 9:
        return "E" .. to_string(ep) .. "M" .. to_string(RETURN_MAP[ep])
    if m == 8:
        return nil
    return "E" .. to_string(ep) .. "M" .. to_string(m + 1)

export class Session:
    let w = nil
    let d = nil
    let rnd = nil
    let hud = nil
    let g = nil
    let lvl = nil
    let map = "E1M1"
    let mode = "play"       # play, inter (the statistics), end (the episode is over)
    let inter = 0
    let nextmap = nil
    let stats = nil
    let restarts = 0
    let snd = nil           # a doom_sound.Sound, or nil for a silent game
    let menu = nil
    let menu_open = false
    let skill = 3
    let volume_steps = 11
    let quit = false

    func init(self, w, d, rnd, hud):
        self.w = w
        self.d = d
        self.rnd = rnd
        self.hud = hud
        self.menu = menu.Menu(hud)

    # start a level; `old` is the Game whose player carries over (nil: a fresh start)
    func load(self, name, old):
        self.map = name
        self.lvl = level.Level()
        self.lvl.load(self.w, self.d, name)
        self.rnd.set_level(self.lvl, "SKY" .. name.slice(1, 2))
        self.g = game.Game(self.lvl, self.d, self.skill)
        if old != nil:
            self.g.carry(old)
        self.mode = "play"

    func set_volume(self, v):
        self.volume_steps = v
        if self.snd != nil:
            self.snd.volume = v / 15.0

    func tick(self, cmd):
        if self.menu_open:
            let r = self.menu.key(cmd.key, self)
            if r == "close":
                self.menu_open = false
            elif r == "quit":
                self.quit = true
            elif r != nil:
                self.skill = r[2]
                self.menu_open = false
                self.load("E" .. to_string(r[1]) .. "M1", nil)
            return nil
        if cmd.key == 1 and self.mode == "play":
            self.menu_open = true
            self.menu.open()
            return nil
        if self.mode == "play":
            self.g.tick(cmd)
            self.flush_sounds()
            if self.g.restart:
                self.restarts = self.restarts + 1
                self.load(self.map, nil)
            elif self.g.exit_level != 0:
                let g = self.g
                self.nextmap = next_map(self.map, g.exit_level == 2)
                self.stats = [g.pl.kills, g.kills_total, g.pl.items, g.items_total, g.pl.secrets, g.secrets_total, g.tic // 35]
                self.mode = "inter"
                self.inter = 0
        else:
            self.inter = self.inter + 1
            if self.inter > 35 and (cmd.use or cmd.fire):
                if self.mode == "end" or self.nextmap == nil:
                    self.load("E1M1", nil)
                else:
                    self.load(self.nextmap, self.g)

    func flush_sounds(self):
        let g = self.g
        if self.snd != nil:
            let p = g.player
            for e in g.sndq:
                self.snd.start(e[0], e[1], p.x, p.y, p.angle)
        g.sndq = []

    func pct(self, a, b):
        if b <= 0:
            return 100
        return a * 100 // b

    func draw(self):
        if self.mode == "play":
            view.draw_frame(self.g, self.rnd, self.hud)
            if self.menu_open:
                self.menu.draw()
                if self.menu.screen == "options":
                    self.menu.slider(self.volume_steps)
            return nil
        let hud = self.hud
        let l = self.d.w.find("INTERPIC")
        if l >= 0:
            hud.blit(self.d.patch(l), 0, 0)
        else:
            self.rnd.fb.fill(0)
        let s = self.stats
        if self.nextmap == nil:
            hud.text("THE END OF THE EPISODE", 70, 30)
            hud.text("PRESS USE OR FIRE", 100, 160)
            self.mode = "end"
            return nil
        hud.text("FINISHED " .. self.map, 100, 30)
        hud.text("KILLS    " .. to_string(self.pct(s[0], s[1])) .. "%", 80, 70)
        hud.text("ITEMS    " .. to_string(self.pct(s[2], s[3])) .. "%", 80, 90)
        hud.text("SECRETS  " .. to_string(self.pct(s[4], s[5])) .. "%", 80, 110)
        hud.text("TIME     " .. to_string(s[6] // 60) .. ":" .. (("0" .. to_string(s[6] % 60)) if s[6] % 60 < 10 else to_string(s[6] % 60)), 80, 130)
        hud.text("ENTERING " .. self.nextmap, 100, 160)
