-- EatMe: the courier. Made on a road out of sight, drives to the road nearest you, parks, walks to you with the bag,
-- hands it over (look at him: the game's own way of asking people), gets back in and leaves. Every step is written in vise.log and has a time limit.
-- He is only ever paid at the door: whatever goes wrong on the way costs nothing.

local B = require("eatme_base")
local Director = require("npc_director").Director
local WorldNav = require("world_nav")
local Prompt = require("prompt_helpers")
local Ask = require("eatme_ask")
local Command = require("eatme_prompt")
local BodyProp = require("body_prop")
local Parcel = require("eatme_parcel")
local game, log = B.game, B.log

-- When the staff of the place can't be had: the game's own drivers of the Ryde Me app, in plain clothes. (Its food delivery
-- driver exists only as a man, and half the time with a mask on.)
local DRIVER = { m = "a_m_x_aa_rydemedriver_mixed_mixed_mid_00", f = "a_f_x_aa_rydemedriver_mixed_mixed_mid_00" }
local BAGS = { "prop_am_con_bag_player_store_01b", "prop_am_con_bag_player_grocery_01a" }
-- Scooters, with their own delivery parts: { pizza box, delivery service }.
local RIDES = {
    scooter = { { model = "ragno", pizza = 0x5B09D427, box = 0x6ACB73AA }, { model = "nimbe", pizza = 0x735006F3, box = 0x8115A27E } },
    car = { { model = "asterope2" }, { model = "primo" }, { model = "blista2" } },
}
local NOBODY = string.rep("\0", 16)
local DRIVE_FLAGS = 0x104083 -- the game's own, for its calm drivers
local BLIP_OBJECTIVE = 0x1857A152
local FOUND_ANY = 127 -- GET_CLOSEST_VEHICLE: also those made by scripts

export type Job = {
    name: string, words: string, cook: number, pizza: boolean?, ride: string?,
    sex: string, who: string?,   -- "m" or "f", and the model of the place's staff
    box: boolean?,               -- groceries: a box in his arms, not a bag
    pay: (boolean?) -> boolean,  -- at the door: true once paid and handed over; true: with a tip
    asks: () -> { string },      -- what you can ask him at the door: the order, then the order and a tip when you have enough
    tip_by: (number) -> boolean, -- a tip of that many dollars more, or less; false at either end
    tip_word: () -> string,      -- what left and right change
    event: (string, any?) -> (), -- what happens, for the app
    tag: (() -> string)?,        -- his name on the map
}

local Courier = {}
Courier.__index = Courier

function Courier.new(): any
    return setmetatable({
        stage = "idle", t = 0, poll = 0, job = nil, tries = 0, distance = nil, ride = "scooter",
        ped = nil, veh = nil, prompt = nil, blip = nil, bag = nil, bag_on = false,
        yours = { bag = Parcel.new(Parcel.KINDS.bag), box = Parcel.new(Parcel.KINDS.box) }, pack = Parcel.KINDS.bag, -- what you have; what he brings
        cast = Director.new(), next_kind = 0, away = false, clock = 0, trail = {}, next_step = 0,
    }, Courier)
end

function Courier:to(stage: string)
    log("courier: %s -> %s after %.1f s%s", self.stage, stage, self.t,
        if self.distance then string.format(", %.0f m away", self.distance) else "")
    self.stage, self.t, self.poll = stage, 0, 0
end

function Courier:tell(what: string, more: any?)
    local job = self.job
    if job ~= nil then
        local ok, err = pcall(job.event, what, more)
        if not ok then
            B.log_once("courier: event %s failed: %s", what, tostring(err))
        end
    end
end

local function alive_thing(e: any): boolean
    return e ~= nil and vise.native.handle_valid(e) and game("exists", e) == true
end

-- You fight: with the fists, a gun, or against people who are after you (30 m, 512: as the game's scripts ask).
local clock, fought = 0, -math.huge
local how_seen = ""
local function fighting(ped: any): boolean
    local how = ""
    if game("in_combat", ped, NOBODY) == true then
        how = "in combat"
    elseif game("in_melee", ped) == true then
        how = "with the fists"
    else
        local x, y, z = game("coords", ped, false)
        local n = if type(x) == "number" then game("attackers", ped, x, y, z, 30, 512) or 0 else 0
        how = if n > 0 then "somebody is after you" else ""
    end
    if how ~= how_seen then
        how_seen = how
        log("fight: %s", if how == "" then "no more" else how)
    end
    return how ~= ""
end

-- Nobody comes in the middle of a mission, a chase or a fight.
local CALM = 5 -- s
local function busy(ped: any): string?
    if ped == nil or game("is_dead", ped) ~= false then
        return "dead"
    elseif game("mission") == true then
        return "mission"
    elseif (game("wanted", ped) or 0) > 0 then
        return "police"
    elseif fighting(ped) then
        fought = clock
        return "fight"
    elseif clock - fought < CALM then
        return "fight"
    elseif game("in_water", ped) == true then
        return "water"
    elseif game("in_vehicle", ped, true, false, false) == true and (game("speed", ped) or 0) > 4 then
        return "driving"
    end
    return nil
end

-- Why nothing can be brought to you now, or nil.
function Courier.not_now(ped: any): string?
    return busy(ped)
end

-- Putting things away ---------------------------------------------------------------

function Courier:drop_prompt()
    if self.prompt ~= nil then
        Prompt.remove(self.prompt)
        self.prompt = nil
    end
    if self.ask ~= nil then
        Ask.remove(self.ask)
        self.ask = nil
    end
    self:drop_tip()
    self.unseen = nil
end
function Courier:drop_tip()
    if self.tip_cmd ~= nil then
        Command.remove(self.tip_cmd)
        self.tip_cmd, self.tip_said = nil, nil
    end
end
-- While you look at him: left and right on the D-pad (or the arrows) change the tip, a dollar at a time, faster when held.
-- Read from the buttons: the game's command has both and does not say which.
local FIRST, NEXT = 0.45, 0.1
local function down(how: any, name: string): boolean
    local ok, yes = pcall(how, name)
    return ok and yes == true
end
local function side(): number
    local left = down(vise.input.pad_is_down, "DPAD_LEFT") or B.pad("DPAD_LEFT") or down(vise.input.is_down, "LEFT")
    local right = down(vise.input.pad_is_down, "DPAD_RIGHT") or B.pad("DPAD_RIGHT") or down(vise.input.is_down, "RIGHT")
    return if left == right then 0 elseif left then -1 else 1
end
function Courier:tip_tick(dt: number)
    local ask = self.ask
    local looks = ask ~= nil and (self.distance or math.huge) < 4 and (Ask.looking(ask) or down(vise.input.pad_is_down, "LT") or B.pad("LT"))
    self.unseen = if looks then 0 else (self.unseen or 1) + dt
    if ask == nil or #ask.options < 2 or self.unseen > 0.3 then
        self:drop_tip()
        self.tip_side = nil
        return
    end
    if self.tip_cmd ~= nil and not Command.exists(self.tip_cmd) then
        self:drop_tip()
    end
    local word = self.job.tip_word() -- with the amount: it is seen to change
    if self.tip_cmd ~= nil and self.tip_said ~= word then
        self:drop_tip() -- made again: its words are then sure to be the new ones
    end
    if self.tip_cmd == nil and not self.no_tip_cmd then
        local cmd, why = Command.show(word, Command.LEFT, Command.RIGHT)
        self.tip_cmd, self.tip_said = cmd, word
        if cmd == nil then
            self.no_tip_cmd = true -- the buttons work all the same
            log("courier: no command for the tip (%s)", tostring(why))
        end
    end
    local to = side()
    if self.tip_side == nil then -- held since before you looked at him: not for the tip
        self.tip_side, self.tip_wait = to, math.huge
    elseif to ~= self.tip_side then
        self.tip_side, self.tip_wait, self.tip_held = to, 0, false
    end
    if to == 0 then
        return
    end
    self.looked, self.stood = 0, 0 -- you are at it: the floating button can wait
    self.tip_wait -= dt
    if self.tip_wait <= 0 then
        self.tip_wait, self.tip_held = if self.tip_held then NEXT else FIRST, true
        local changed = self.job.tip_by(to)
        log("courier: tip, %s: %s", if to < 0 then "left" else "right", if changed then self.job.tip_word() else "no change")
        if changed then
            self:say_again()
        end
    end
end
-- What he can be asked, said again when it changed: the tip, your money, the language.
function Courier:say_again()
    local ask, words = self.ask, self.job.asks()
    if ask == nil then
        return
    elseif #words ~= #ask.options then
        Ask.remove(ask) -- enough for a tip now, or not any more: made again at the next look
        self.ask = nil
        return
    end
    for i, text in words do
        if self.said[i] ~= text then
            self.said[i] = text
            Ask.label(ask, i, text)
        end
    end
end
-- The game's own way of asking people. The button that floats on him comes back when the game makes no such thing, or when you look at him
-- (or stand by him) for long and nothing is asked: an order must never stay in his hands.
local LOOKS, STANDS = 5, 20
function Courier:offer(dt: number)
    if not self.no_ask then
        if self.ask ~= nil and not Ask.exists(self.ask) then
            self:drop_prompt() -- the game took it away: made again below
        end
        if self.ask == nil then
            local words = self.job.asks()
            local ask, why = Ask.show(self.ped, self.job.name, words, not self.greeted)
            self.ask, self.said, self.look_said = ask, words, self.t + 0.5
            if ask == nil then
                self.no_ask = true
                log("courier: %s, the floating button then", tostring(why))
            end
        end
        if self.ask ~= nil and self.t >= self.look_said then
            self.look_said = self.t + 0.5
            self:say_again()
        end
        local ask = self.ask
        if ask ~= nil and (self.distance or math.huge) < 3 then
            self.stood = (self.stood or 0) + dt
            if Ask.looking(ask) then
                self.looked = (self.looked or 0) + dt
                B.log_once("courier: you look at him, the game knows it")
            end
            if (self.looked or 0) > LOOKS or self.stood > STANDS then
                log("courier: nothing asked (looked at for %.1f s, near for %.1f s), the floating button too", self.looked or 0, self.stood)
                self.no_ask = true
            end
        end
    end
    if self.no_ask and self.t >= self.look_prompt and (self.prompt == nil or not Prompt.exists(self.prompt)) then
        self.look_prompt = self.t + 1
        local id, why = Prompt.on(self.ped, self.job.words(), 0, 0, 0.3)
        self.prompt = id
        if id == nil or why ~= nil then
            B.log_once("courier: prompt: %s", tostring(why))
        end
    end
end
function Courier:drop_blip()
    if self.blip ~= nil then
        local cell = buffer.create(16)
        buffer.writei32(cell, 0, self.blip)
        game("blip_remove", cell)
        self.blip = nil
    end
    if self.tag_key ~= nil then
        pcall(vise.gameui.text_key_release, self.tag_key)
        self.tag_key = nil
    end
end
-- The game's objective, in yellow. The game may ignore the colour of a single blip, so it is a style of ours; without it, the game's own.
local style = nil :: number?
local function yellow(): number
    if style == nil then
        style = BLIP_OBJECTIVE
        local map = vise.gameui ~= nil and vise.gameui.map
        if map and map.style_add ~= nil then
            local ok, id, why = pcall(map.style_add, "eatme_courier", { parent = BLIP_OBJECTIVE, sprite_color = 0xF5C542 })
            if ok and type(id) == "number" and id ~= 0 then
                style = id
            else
                B.log_once("courier: no yellow of our own (%s)", tostring(if ok then why else id))
            end
        end
    end
    return style :: number
end
-- Without a name of ours, the map gives him one of the game's.
function Courier:name_blip(id: number)
    local gui, tag = vise.gameui, self.job ~= nil and self.job.tag
    if not tag or gui == nil or gui.text_key == nil then
        return
    end
    local ok, key, why = pcall(gui.text_key, tag())
    if ok and type(key) == "number" and key ~= 0 then
        self.tag_key = key
        game("blip_name", id, key)
    else
        B.log_once("courier: no name on the map (%s)", tostring(if ok then why else key))
    end
end
function Courier:mark(entity: any)
    self:drop_blip()
    -- As the game's scripts ask for theirs. (VISE's BlipTracker gives 0 for the third value: the game made none.)
    local id = game("blip_add", yellow(), entity, 0xEA2BE367, 0, 0, 0, 0, true)
    if (type(id) ~= "number" or id == 0) and style ~= BLIP_OBJECTIVE then
        style = BLIP_OBJECTIVE
        id = game("blip_add", BLIP_OBJECTIVE, entity, 0xEA2BE367, 0, 0, 0, 0, true)
    end
    if type(id) == "number" and id ~= 0 then
        self.blip = id
        self:name_blip(id)
        local done = game("blip_colour", id, true, WorldNav.COLORS.YELLOW)
        B.log_once("courier: on the map (blip %d, %s style, yellow: %s)", id, if style == BLIP_OBJECTIVE then "the game's" else "our", tostring(done))
    else
        B.log_once("courier: no blip from the game (%s)", tostring(id))
    end
end

-- A bag pinned to a hand turns with it: flat when he runs, in his face when he bends his arm. So every frame it is pinned
-- again to stay upright and hang under the hand. Where the hand is and how it is turned is read from the bag itself.
local HANG, OUTWARD = 0.27, 0.04
local function times(a: any, b: any): any
    local o = {}
    for i = 1, 3 do
        o[i] = {}
        for j = 1, 3 do
            o[i][j] = a[i][1] * b[1][j] + a[i][2] * b[2][j] + a[i][3] * b[3][j]
        end
    end
    return o
end
local function flip(m: any): any
    return { { m[1][1], m[2][1], m[3][1] }, { m[1][2], m[2][2], m[3][2] }, { m[1][3], m[2][3], m[3][3] } }
end
local function turned(m: any, x: number, y: number, z: number): (number, number, number)
    return m[1][1] * x + m[1][2] * y + m[1][3] * z, m[2][1] * x + m[2][2] * y + m[2][3] * z, m[3][1] * x + m[3][2] * y + m[3][3] * z
end
function Courier:hang_bag()
    local bag = self.bag
    if not self.bag_on or self.ped == nil or not bag:is_worn() or bag.loc == nil or bag.off_b == nil or bag.fit == nil then
        return
    end
    local now, body = bag:frame(bag.obj), bag:frame(self.ped)
    if now == nil or body == nil then
        return
    end
    local rx, ry = body.m[1][1], body.m[2][1] -- his right, flat on the ground
    local size = math.sqrt(rx * rx + ry * ry)
    if size < 0.3 then
        return -- lying down
    end
    rx, ry = rx / size, ry / size
    local hand = times(now.m, flip(bag.loc)) -- the axes of the hand's bone
    local to_hand = flip(hand)
    -- The bag's long side along his step: its x ahead of him, its y to his left.
    local axes = times(to_hand, { { -ry, -rx, 0 }, { rx, -ry, 0 }, { 0, 0, 1 } })
    local x, y, z = turned(to_hand, rx * OUTWARD, ry * OUTWARD, -HANG)
    if bag:pin_at({ x, y, z }, axes) then
        B.log_once("bag: kept upright under his hand")
    end
end

-- The bag under his arm, or the box in his arms, with the game's own way of carrying things: the same call, thing and hand as in its scripts
-- (for the bag "nieauthored", which gives it to passers-by). If the game does not take it, he holds a bag in his hand (hang_bag).
local ARM_FLAGS, YOUR_FLAGS = Parcel.HIS_FLAGS, Parcel.YOUR_FLAGS

function Courier:near_bag(at: any): any
    for _, mission in { true, false } do
        local h = game("near_object", at.x, at.y, at.z, 1.5, self.bag_model, 0, mission)
        if alive_thing(h) then
            return h
        end
    end
    return nil
end

function Courier:arm_off()
    local arm = self.arm
    self.arm = nil
    if arm ~= nil and arm.bag ~= nil and alive_thing(arm.bag) then
        if self.ped ~= nil and alive_thing(self.ped) and game("held_by", arm.bag, self.ped) == true then
            game("put_down", arm.bag, false, false)
        end
        game("delete_object", buffer.fromstring(arm.bag))
    end
end

-- One step at a time while he stands by his vehicle. True: under his arm. False: the game will not. Nil: wait.
function Courier:arm_on(dt: number): boolean?
    local arm = self.arm
    if arm == nil then
        local x, y, z = game("offset", self.ped, self.pack.side, self.pack.ahead, 0)
        if type(x) ~= "number" then
            return false
        end
        arm = { step = "make", t = 0, all = 0, at = { x = x, y = y, z = z } }
        self.arm = arm
        arm.old = self:near_bag(arm.at) -- somebody else's bag is not his
        game("carry_ask", self.pack.carry, self.ped)
    end
    local pack = self.pack
    arm.t += dt
    arm.all += dt
    if arm.step == "make" then
        -- A true item, so that the game treats it like any grocery bag; a plain object only if that can't be had.
        if not arm.plain and pack.object ~= nil and B.make_item(pack.object, arm.at.x, arm.at.y, arm.at.z) then
            arm.step, arm.t = "come", 0
        elseif game("make_object", self.bag_model, arm.at.x, arm.at.y, arm.at.z, true) == 1 then
            arm.plain = true
            log("%s: a plain object, not an item", pack.name)
            arm.step, arm.t = "come", 0
        elseif arm.t > 2 then
            log("%s: the game is too busy to make one", pack.name)
            return false
        end
    elseif arm.step == "come" then
        local h = self:near_bag(arm.at)
        if h ~= nil and h ~= arm.old then
            arm.bag, arm.step, arm.t = h, "load", 0
            game("keep_entity", h, true, true)
        elseif arm.t > 4 and not arm.plain then
            log("%s: the item never came", pack.name)
            arm.plain, arm.step, arm.t = true, "make", 0
        elseif arm.t > 4 then
            log("%s: %s never came", pack.name, pack.model)
            return false
        end
    elseif arm.step == "load" then
        if game("carry_here", pack.carry, self.ped) == true or arm.t > 2.5 then
            log("%s: way of carrying loaded: %s, after %.1f s", pack.name, if arm.t > 2.5 then "no answer" else "yes", arm.all)
            game("carry_flag", arm.bag, ARM_FLAGS, true)
            game("carry", arm.bag, pack.carry, self.ped, pack.hand, 0)
            arm.step, arm.t = "given", 0
        end
    elseif arm.step == "given" then
        local held, says = game("held_by", arm.bag, self.ped), game("carrying", self.ped)
        if held == true then
            log("%s: %s after %.1f s (carrying: %s)", pack.name, if pack.two then "in his arms" else "under his arm", arm.all, tostring(says))
            arm.step = "held"
            return true
        elseif arm.t > 3 then
            log("%s: the game did not give it to him (attached: %s, carrying: %s)", pack.name, tostring(held), tostring(says))
            return false
        end
    end
    return nil
end

-- From his arm to yours. He holds the bag out with the game's own gesture for "give what is in the left hand", then you
-- take it with the call the game uses when Lucia or Jason pick up this very bag. No to anything: the bag just goes, as before.
local GIVE_LEFT = 0x7D5039E3
local GIVE_TIME = 1.6 -- how long he holds it out before you take it

local function give_order(bag: any, to: any): buffer
    local b = buffer.create(96)
    buffer.writeu32(b, 0x08, GIVE_LEFT)
    buffer.writestring(b, 0x10, to) -- to whom
    buffer.writeu32(b, 0x34, 2) -- "to" is somebody, not a place
    buffer.writestring(b, 0x44, bag)
    return b
end

function Courier:can_take(me: any): boolean
    if me == nil or self.arm == nil or self.arm.step ~= "held" or (self.distance or 99) >= 4 or game("held_by", self.arm.bag, self.ped) ~= true then
        return false
    elseif self.pack.two then
        return true -- he puts it down: your hands can wait
    end
    return self:your_load() == nil
        and game("in_vehicle", me, true, false, false) == false
        and game("in_water", me) ~= true
        and game("carrying", me) ~= true
        and game("running", me, false) == false
end

-- What you hold of ours: the bag, the box, or nothing.
function Courier:your_load(): any
    local yours = self.yours
    return if yours.bag:held() then yours.bag elseif yours.box:held() then yours.box else nil
end
-- Your own bag or box, for what he brings now.
function Courier:mine(): any
    return self.yours[self.pack.name]
end

-- Only looks: whatever else you carry is written down once, for the comparison.
function Courier:look_at_hands(me: any)
    local thing = if me ~= nil then game("first_carried", me) else nil
    if thing == self.last_thing then
        return
    end
    self.last_thing = thing
    if thing ~= nil and alive_thing(thing) then
        for _, parcel in self.yours do
            if parcel.gift ~= nil and parcel.gift.it == thing then
                return
            end
        end
        Parcel.describe("carried, not ours", thing)
    end
end

-- With the bag in your arms you can't throw a punch, as the game's own missions do it: the key of "put down" is also a punch, and
-- the punch leaves the bag where it is. Only what was not already off is turned off, and all of it comes back with your hands free.
local BUTTONS = { reload = 0xE30CD707, punch = 0xB2F377E8, punch_held = 0xADEAF48C, pick_up = 0xE6360A8E }
function Courier:fists(held: any)
    local who = if held ~= nil then held.gift.who else nil
    local off = self.fists_off
    if off ~= nil and off.who ~= who then
        if alive_thing(off.who) then
            for _, flag in off.flags do
                game("punch_on", off.who, flag)
            end
        end
        self.fists_off = nil
        log("fists: back")
    end
    if who == nil or self.fists_off ~= nil then
        return
    end
    local flags = {}
    local ask = buffer.create(0x30) -- a list of one number, the way the game's scripts write them
    buffer.writeu32(ask, 0x08, 1)
    buffer.writeu32(ask, 0x10, 4)
    for flag = 0, 63 do
        buffer.writeu32(ask, 0x28, flag)
        if game("punch_is_off", who, ask) ~= true then
            game("punch_off", who, flag)
            table.insert(flags, flag)
        end
    end
    self.fists_off = { who = who, flags = flags, at = self.clock, lines = 0, buttons = false, hit = false, what = held.kind.name }
    log("fists: off while you hold the %s (%d of 64)", held.kind.name, #flags)
end

-- What the key really does, for the log: the buttons the game hears, and whether a punch starts all the same.
function Courier:fists_watch()
    local off = self.fists_off
    if off == nil then
        return
    end
    local now = self.clock - off.at
    if off.lines < 40 then
        local heard = {}
        for name, button in BUTTONS do
            if game("pressed", 0, button) == true then
                table.insert(heard, name)
            end
        end
        if #heard > 0 then
            table.sort(heard)
            off.lines += 1
            log("key at %.1f s with the %s: %s", now, off.what, table.concat(heard, ", "))
        end
    end
    local hit = game("punching", off.who, -1, 0) == true
    if hit ~= off.hit then
        off.hit = hit
        if off.lines < 40 then
            off.lines += 1
            log("fists: %s at %.1f s", if hit then "a punch all the same" else "punch over", now)
        end
        off.buttons = off.buttons or hit
    end
    if off.buttons then -- the first way was not enough: the punch buttons too, frame by frame
        game("button_off", 0, BUTTONS.punch, true)
        game("button_off", 0, BUTTONS.punch_held, true)
    end
end

-- What is yours, every frame.
function Courier:yours_tick(dt: number)
    self.clock += dt
    clock = self.clock
    for _, parcel in self.yours do
        parcel:watch(dt)
    end
    self:fists(if game("mission") ~= true then self:your_load() else nil)
    self:fists_watch()
    self.look_yours = (self.look_yours or 0) - dt
    if self.look_yours > 0 then
        return
    end
    self.look_yours = 0.25
    local me = B.player()
    local handing = if self.arm ~= nil then self.arm.bag else nil
    for _, parcel in self.yours do
        parcel:tick(me, handing)
    end
    self:look_at_hands(me)
end

-- Hands full: no scratching his head with the bag.
function Courier:hands_full(yes: boolean)
    if self.ped ~= nil and alive_thing(self.ped) then
        game("idle_moves", self.ped, not yes)
        game("gestures", self.ped, not yes, 2)
    end
end

-- Where you walked lately, one point every five metres. In a room high up the game finds no road: he then comes to the last
-- place on your way in that has one, which is where you took the elevator.
local STEP, STEPS = 5, 60
function Courier:follow(dt: number)
    self.next_step -= dt
    if self.next_step > 0 then
        return
    end
    self.next_step = 0.5
    local me = B.player()
    local at = if me ~= nil then B.where(me) else nil
    if at == nil then
        return
    end
    local trail = self.trail
    if #trail == 0 or B.apart(at, trail[#trail]) >= STEP then
        for i = #trail, 1, -1 do
            if B.apart(at, trail[i]) < STEP - 1 then
                table.remove(trail, i) -- been here before: walking round a room must not push out the way in
            end
        end
        table.insert(trail, at)
        if #trail > STEPS then
            table.remove(trail, 1)
        end
    end
end
local DROPS = { 4, 8, 12, 16, 22, 30, 40, 55, 75, 100, 130 }
-- The game can refuse the road nearest you (seen on a motel's parking lot): then the next ones, then the roads around.
local RINGS = { 40, 80, 120, 180 }
local function road_around(at: any): any
    local best, best_d = nil :: any, 350
    local function try(p: any, which: number?)
        local road = B.road(p, p, which)
        if road ~= nil and math.abs(road.side.z - at.z) < 15 then
            local d = B.flat(at, road.side)
            if d < best_d then
                best, best_d = road, d
            end
        end
    end
    for which = 2, 8 do
        try(at, which)
    end
    for _, far in RINGS do
        if best_d <= far then
            break
        end
        for k = 0, 7 do
            local angle = k * math.pi / 4
            try({ x = at.x + math.cos(angle) * far, y = at.y + math.sin(angle) * far, z = at.z }, nil)
        end
    end
    return best
end
local function indoors(): boolean
    local me = B.player()
    local id = if me ~= nil then game("interior", me) else nil
    return type(id) == "number" and id ~= 0 and game("interior_valid", id) == true
end
-- The road he drives to, and where he waits when he can't come all the way up.
function Courier:road_here(at: any): (any, any)
    local function near(p: any): any
        local road = B.road(p, p)
        return if road ~= nil and B.flat(p, road.side) <= 200 then road else nil
    end
    local road = near(at)
    if road ~= nil then
        return road, nil
    end
    local trail = self.trail
    local function way_in(from: number, to: number): (any, any)
        local asked = 0
        for i = #trail, 2, -1 do
            local p, before = trail[i], trail[i - 1]
            local d = B.flat(p, at)
            -- on a floor (two points at the same height: not in the cabin), another one than yours, and not across the map
            if math.abs(p.z - before.z) < 1 and math.abs(p.z - at.z) > 3 and d >= from and d < to then
                asked += 1
                local found = near(p)
                if found ~= nil then
                    log("courier: no road from %.0f %.0f %.0f, he waits on your way in: %.0f %.0f %.0f", at.x, at.y, at.z, p.x, p.y, p.z)
                    return found, p
                elseif asked >= 25 then
                    break
                end
            end
        end
        return nil, nil
    end
    if not indoors() then
        road = road_around(at)
        if road ~= nil then
            log("courier: the nearest road was refused, another one is %.0f m from you: he walks from there", B.flat(at, road.side))
            return road, nil
        end
    end
    -- Upstairs: the way in right below you, else the one you took from farther.
    local meet
    road, meet = way_in(0, 60)
    if road == nil then
        road, meet = way_in(60, 250)
    end
    if road ~= nil then
        return road, meet
    end
    for _, down in DROPS do
        road = near({ x = at.x, y = at.y, z = at.z - down })
        if road ~= nil then
            log("courier: no road from %.0f %.0f %.0f, but one from %d m lower", at.x, at.y, at.z, down)
            return road, nil
        end
    end
    return nil, nil
end
-- You are still up there, and he waits below.
function Courier:above(at: any): boolean
    return self.meet ~= nil and at ~= nil and math.abs(at.z - self.meet.z) > 4
end

-- Runs from far, walks the last metres.
function Courier:come()
    local to = self.meet
    if to ~= nil and self:above(self.at) then
        self.runs = false
        game("go_to", self.ped, to.x, to.y, to.z, 1, NOBODY, false, DRIVE_FLAGS, -1)
        return
    end
    self.runs = (self.distance or 0) > 22
    game("walk_to", self.ped, self.player, -1, 1.6, if self.runs then 1.6 else 1)
end

-- Riding: he turns round and leaves, like after a delivery. Never deleted then: the game takes the rider away but keeps his vehicle,
-- which goes on alone all the way to you (seen in game, twice). True when he does.
function Courier:turn_back(): boolean
    if not alive_thing(self.ped) or not alive_thing(self.veh) or game("in_this", self.ped, self.veh, false, false, false) ~= true then
        return false
    end
    game("drive_off", self.ped, self.veh, 15, DRIVE_FLAGS, false)
    log("courier: he turns back")
    return true
end

-- Called off, or not possible now.
function Courier:send_away()
    self:let_go(not self:turn_back() and self:hidden())
end

-- Gives him back to the city, or takes him away when nobody can see it.
function Courier:let_go(vanish: boolean)
    self:drop_prompt()
    self:drop_blip()
    self:hands_full(false)
    self:arm_off()
    self.arm_no = nil
    self.bag_on = false
    if self.bag ~= nil then
        self.bag:remove("done")
    end
    local ped, veh = self.ped, self.veh
    self.ped, self.veh, self.distance = nil, nil, nil
    self.cast:cleanup(if vanish then "delete" else "release") -- also a ped still on its way
    if veh ~= nil and alive_thing(veh) then
        game("free_vehicle", buffer.fromstring(veh))
    end
    if self.bag_model ~= nil then
        game("model_free", self.bag_model)
        self.bag_model = nil
    end
    if ped ~= nil or veh ~= nil then
        log("courier: %s", if vanish then "taken away" else "given back to the city")
    end
    if self.model ~= nil then
        game("model_free", self.model)
        self.model = nil
    end
end

function Courier:hidden(): boolean
    for _, e in { self.ped or false, self.veh or false } do
        if e and alive_thing(e) and game("on_screen", e) ~= false then
            return false
        end
    end
    return true
end

function Courier:finish(what: string?)
    if what ~= nil then
        self:tell(what)
    end
    self:let_go(false)
    self:to("idle")
    self.job = nil
end

-- Something went wrong: once more from the kitchen, three times at most.
function Courier:again(why: string)
    self.tries += 1
    log("courier: try %d failed: %s", self.tries, why)
    self:send_away()
    if why == "stuck on the road" and self.ride == "scooter" then
        self.ride, self.next_kind = "car", 0 -- a second scooter was often stuck too (seen in game)
    end
    if self.tries >= 3 then
        self:finish(if why == "no road" then "no road" else "lost")
        return
    end
    self.cooking = 4
    self:to("cook")
end

-- The orders from outside -------------------------------------------------------------

function Courier:active(): boolean
    return self.job ~= nil and self.stage ~= "leave" and self.stage ~= "gone"
end

function Courier:send(job: Job)
    if self.stage ~= "idle" then
        self:let_go(false) -- the last one, on his way home
    end
    self.job, self.tries, self.cooking, self.held = job, 0, job.cook, nil
    self.ride = job.ride or "scooter"
    self.pack = if job.box then Parcel.KINDS.box else Parcel.KINDS.bag
    self.next_kind = 0
    self.no_ask, self.looked, self.stood = false, 0, 0
    self.greeted, self.talk = false, nil
    log("courier: %s, by %s, cooking %.0f s", job.name, self.ride, job.cook)
    self:to("cook")
end

function Courier:cancel(why: string)
    if self.stage == "idle" then
        return
    end
    log("courier: called off (%s)", why)
    self:send_away()
    self:to("idle")
    self.job = nil
end

-- The steps -------------------------------------------------------------------------

local S: { [string]: (any, number, any, any) -> () } = {}

function S.cook(self, _dt, me, _at)
    if self.t < self.cooking then
        return
    end
    local why = busy(me)
    if why ~= nil then
        if self.held ~= why then
            self.held = why
            self:tell("hold", why)
        end
        self.t = self.cooking - 1 -- asked again in a second
        return
    end
    self.held = nil
    self.look, self.dest, self.start, self.meet = 0, nil, nil, nil
    self.next_look = 0
    self:to("look")
end

local FAR = { 180, 230, 150, 280, 330 }
function S.look(self, _dt, _me, at)
    if self.dest == nil then
        if self.t < self.next_look then
            return
        end
        self.next_look = self.t + 1.5
        local road, meet = self:road_here(at)
        if road == nil then
            if self.t > 5 then
                log("courier: no road near you (%.0f %.0f %.0f, %d points of your way in)", at.x, at.y, at.z, #self.trail)
                self:again("no road")
            end
            return
        end
        self.dest, self.anchor, self.meet = road.side, at, meet
        log("courier: your road is %.0f m away", B.flat(at, road.side))
    end
    for _ = 1, 3 do
        self.look += 1
        local k = self.look
        local angle, far = k * 2.3999, FAR[k % #FAR + 1]
        local dest = self.dest -- measured from the road, not from you: you may be thirty floors above it
        local near = { x = dest.x + math.cos(angle) * far, y = dest.y + math.sin(angle) * far, z = dest.z }
        local road = B.road(near, dest)
        if road ~= nil then
            local d = math.min(B.flat(dest, road :: any), B.flat(at, road :: any))
            local unseen = game("seen", road.x, road.y, road.z + 1, 3) == false
            if d > 100 and d < 400 and math.abs(road.z - dest.z) < 40 and (unseen or (k > 40 and d > 200)) then
                self.start = road
                log("courier: starts %.0f m away (try %d%s)", d, k, if unseen then "" else ", in sight")
                self:to("load")
                return
            end
        end
    end
    if self.look >= 80 then
        self:again("no place to start from")
    end
end

local function next_ride(self): boolean
    local list = RIDES[self.ride]
    self.next_kind += 1
    if self.next_kind > #list then
        if self.ride == "scooter" then
            log("courier: no scooter, a car then")
            self.ride, self.next_kind = "car", 1
        else
            return false
        end
    end
    self.kind = RIDES[self.ride][self.next_kind]
    return true
end

function S.load(self, _dt, _me, _at)
    if self.model == nil then
        if not next_ride(self) then
            self:again("no vehicle")
            return
        end
        self.model = vise.mm3_64(self.kind.model)
        if game("model_valid", self.model) ~= true then
            log("courier: %s is not a model of this game", self.kind.model)
            self.model = nil
            return
        end
        game("model_ask", self.model)
        self.t = 0
    end
    if game("model_here", self.model) == true then
        self.asked = false
        self:to("car")
    elseif self.t > 12 then
        log("courier: %s did not load", self.kind.model)
        game("model_free", self.model)
        self.model = nil
    end
end

function S.car(self, _dt, _me, _at)
    local from = self.start
    if not self.asked then
        if game("make_vehicle", self.model, from.x, from.y, from.z + 0.5, from.heading) == 1 then
            self.asked = true
        elseif self.t > 5 then
            self:again("the game is too busy to make a vehicle")
        end
        return
    end
    local veh = game("near_vehicle", from.x, from.y, from.z, 12, self.model, FOUND_ANY)
    if not alive_thing(veh) then
        if self.t > 8 then
            log("courier: %s never came", self.kind.model)
            game("model_free", self.model)
            self.model = nil
            self:to("load") -- the next one of the list
        end
        return
    end
    self.veh = veh
    game("keep_entity", veh, true, true)
    game("on_ground", veh, false, 0, false)
    local part = if self.job.pizza then self.kind.pizza else self.kind.box
    if part ~= nil then
        game("add_part", veh, part)
        log("courier: %s, part %08X on: %s", self.kind.model, part, tostring(game("has_part", veh, part)))
    else
        log("courier: %s", self.kind.model)
    end
    game("model_free", self.model)
    self.model, self.no_ped = nil, nil
    self.plain = false
    self:hire()
    self:to("ped")
end
-- One of the staff of the place, in its uniform; one of the app's drivers if the game can't give one.
function Courier:hire()
    local job, from = self.job, self.start
    local who = if self.plain then nil else job.who
    if who ~= nil and game("model_valid", vise.mm3_64(who)) ~= true then
        log("courier: %s is not a model of this game", who)
        who = nil
    end
    if who == nil then
        self.plain, who = true, DRIVER[job.sex]
    end
    self.wears, self.no_ped = who, nil
    local x, y, z = WorldNav.offset_from_heading(from.x, from.y, from.z, from.heading, 0, 2.5, 0.5)
    self.cast:spawn_async({ model = who, x = x, y = y, z = z, heading = from.heading, behavior = "none",
        block_non_temp_events = true, timeout_ms = 9000 }, function(ped, err)
        self.ped, self.no_ped = ped, err
    end)
end

function S.ped(self, _dt, _me, _at)
    if self.ped ~= nil then
        self.life = game("health", self.ped)
        self.sat = 0
        log("courier: %s is %s, a %s", self.job.name, self.wears, if game("is_male", self.ped) == true then "man" else "woman")
        self:to("seat")
    elseif self.no_ped ~= nil and not self.plain then
        log("courier: no %s (%s), a driver of the app then", self.wears, tostring(self.no_ped))
        self.plain, self.t = true, 0
        self:hire()
    elseif self.no_ped ~= nil or self.t > 20 then
        self:again("no courier: " .. tostring(self.no_ped or "too long"))
    end
end

function Courier:drive()
    local d = self.dest
    game("drive_to", self.ped, self.veh, d.x, d.y, d.z, 15, 0, 0, DRIVE_FLAGS, 6, -1)
    self.still, self.last_at = 0, nil
end

function S.seat(self, _dt, _me, _at)
    if game("in_this", self.ped, self.veh, false, false, false) == true then
        game("engine", self.veh, true, true, false)
        game("keep_task", self.ped, true)
        self:mark(self.veh)
        self.nudges, self.drift, self.thrown = 0, 0, 0
        self:drive()
        self.bag_model = vise.mm3_64(self.pack.model) -- the bag loads on the way: ready when he parks
        game("model_ask", self.bag_model)
        self:tell("way", self.ride)
        self:to("way")
    elseif self.t >= self.sat * 1.5 then
        self.sat += 1
        if self.sat > 4 then
            self:again("he would not get in")
            return
        end
        game("seat", self.ped, self.veh, -1)
    end
end

function S.way(self, dt, me, at)
    local here = B.where(self.veh)
    if here == nil then
        self:again("the vehicle is gone")
        return
    end
    if game("in_this", self.ped, self.veh, false, false, false) == false then
        self.thrown = (self.thrown or 0) + dt
        if self.thrown > 2 then
            log("courier: off his vehicle, he walks")
            self:to("grab")
        end
        return
    end
    self.thrown = 0
    local left, speed = B.flat(here, self.dest), game("speed", self.veh) or 0
    if (left < 14 and speed < 1.5) or left < 6 then
        self:to("out")
        return
    end
    -- You moved: the end of the road moves too.
    self.drift += dt
    if self.drift > 2 then
        self.drift = 0
        local moving = game("in_vehicle", me, true, false, false) == true and (game("speed", me) or 0) > 3
        if self.distance > 700 then
            self:again("you went too far")
            return
        elseif not moving and B.flat(at, self.anchor) > 45 then
            local road, meet = self:road_here(at)
            self.anchor = at
            if road ~= nil then
                self.dest, self.meet = road.side, meet
                log("courier: you moved, new road %.0f m from you", B.flat(at, road.side))
                self:drive()
            end
        end
    end
    -- Stuck: told again where to go, three times, then on foot if he is close.
    if self.last_at == nil or B.flat(here, self.last_at) > 3 then
        self.last_at, self.still = here, 0
    else
        self.still += dt
    end
    if self.still > 10 or self.t > 200 then
        self.nudges += 1
        log("courier: stuck %.0f m from the end (%d)", left, self.nudges)
        if self.nudges > 3 or self.t > 200 then
            if self.distance < 110 then
                self:to("out")
            else
                self:again("stuck on the road")
            end
        else
            self:drive()
        end
    end
end

function S.out(self, _dt, _me, _at)
    if game("in_this", self.ped, self.veh, false, false, false) == false then
        self:to("grab")
        return
    end
    if self.t == 0 or self.t > (self.out_again or 0) then
        self.out_again = self.t + 7
        game("get_out", self.ped, self.veh, 1, NOBODY, 0, 0)
    end
    if self.t > 22 then
        log("courier: he stays in his seat, come to him")
        self.blocked = true
        self:to("door")
        self:tell("blocked", self.distance)
    end
end

-- The right hand's bone: by name, else the bone nearest where a hand hangs.
local HANDS = { "ph_r_hand", "skel_r_hand", "bone_r_hand", "r_hand", "mh_r_hand", "ik_r_hand" }
function Courier:hand(ped: any): number?
    local ox, oy, oz = game("offset", ped, 0, 0, 0)
    local rx, ry, rz = game("offset", ped, 1, 0, 0)
    local fx, fy, fz = game("offset", ped, 0, 1, 0)
    if ox == nil or rx == nil or fx == nil then
        return nil
    end
    local function place(bone: number): (number?, number?, number?)
        local x, y, z = game("bone_at", ped, bone)
        if type(x) ~= "number" or (x == 0 and y == 0) then
            return nil
        end
        local dx, dy, dz = x - ox, y - oy, z - oz
        return dx * (rx - ox) + dy * (ry - oy) + dz * (rz - oz), dx * (fx - ox) + dy * (fy - oy) + dz * (fz - oz), dz
    end
    for _, name in HANDS do
        local bone = game("bone_named", ped, vise.joaat(name))
        if type(bone) == "number" and bone > 0 then
            local side, ahead, up = place(bone)
            if side ~= nil and side > 0.08 and math.abs(ahead :: number) < 0.8 and math.abs(up :: number) < 0.8 then
                log("courier: hand bone %s = %d (%.2f right, %.2f ahead, %.2f up)", name, bone, side, ahead, up)
                return bone
            end
        end
    end
    local best, best_d = nil :: number?, 0.35
    for bone = 1, 300 do
        local side, ahead, up = place(bone)
        if side ~= nil and math.abs(side) < 3 then
            local d = math.sqrt((side - 0.28) ^ 2 + ((ahead :: number) - 0.05) ^ 2 + ((up :: number) + 0.12) ^ 2)
            if d < best_d then
                best, best_d = bone, d
            end
        end
    end
    log("courier: no hand bone by name, nearest one %s (%.2f m off)", tostring(best), best_d)
    return best
end

-- He stands a moment by his vehicle: the bag is put in his hand.
function S.grab(self, dt, me, _at)
    if self.t == 0 and self.arm == nil then
        if me ~= nil then
            game("carry_ask", self.pack.carry, me) -- your moves for the bag, so they are there when he holds it out
        end
        self:mark(self.ped)
        game("clear_tasks", self.ped, true, false)
        self.bag_model = self.bag_model or vise.mm3_64(self.pack.model)
    end
    local ready = false
    if not self.arm_no then
        local held = self:arm_on(dt)
        if held == nil and self.t < 9 then
            return
        end
        ready = held == true
        if not ready then
            self.arm_no, self.t = true, 0
            self:arm_off()
        end
    end
    if not ready and not self.bag_on then
        self:hands_full(true)
        local bone = self:hand(self.ped)
        if bone ~= nil then
            if self.bag == nil or self.bag_bone ~= bone then
                self.bag_bone = bone
                if vise.storage.get("bag_fit") == nil then
                    vise.storage.set("bag_fit", "0|rad|1|bone") -- how this game reads a pin's turn, measured on 25/12/2026
                end
                self.bag = BodyProp.new({ models = BAGS, side = 0.27, forward = 0.04, height = -0.34, yaw = 90, bone = bone,
                    looks = 1, storage_key = "bag_fit", place_key = "bag_place_1",
                    log = function(line: string) log("bag: %s", line) end })
            end
            self.bag_on = true
        end
    end
    if ready or not self.bag_on or self.bag:is_worn() or self.t > 5 then
        self.best, self.best_t, self.blocked, self.walks = math.huge, 0, false, 0
        self:to("walk")
    end
end

function S.walk(self, _dt, _me, at)
    if self.t == 0 then
        local _, meet = self:road_here(at) -- you may have gone up since he left
        self.meet = meet
        self:come()
        self.up = self:above(at)
    end
    local up = self:above(at)
    if up ~= self.up then
        self.up, self.best, self.best_t = up, math.huge, self.t
        self:come()
    end
    if up then
        local left = B.apart(self.his, self.meet)
        if left < 3 then
            self.blocked = true
            self:to("door")
            self:tell("below")
            return
        elseif left < self.best - 0.6 then
            self.best, self.best_t = left, self.t
        elseif self.t - self.best_t > 10 then
            log("courier: can't get closer than %.0f m to the elevator", self.best)
            self.blocked = true
            self:to("door")
            self:tell("blocked", self.distance)
        end
        return
    end
    if self.runs and self.distance < 14 then
        self:come()
    end
    if self.distance < 2.7 then
        self.blocked = false
        self:to("door")
        self:tell("here")
        return
    end
    if self.distance < self.best - 0.6 then
        self.best, self.best_t = self.distance, self.t
    elseif self.t - self.best_t > 10 then
        log("courier: can't get closer than %.0f m", self.best)
        self.blocked = true
        self:to("door")
        self:tell("blocked", self.distance)
    end
end

function S.door(self, dt, _me, at)
    local up = self:above(at)
    if self.turn == nil or self.t == 0 or self.t > self.turn or up ~= self.up then
        self.turn, self.up = self.t + (if self.blocked then 7 else 4), up
        if up then
            if B.apart(self.his, self.meet) > 4 then
                self:come()
            end
        elseif self.blocked and self.distance < 60 and self.distance > 3 then
            self:come() -- the way may be open now
        else
            game("face", self.ped, self.player, -1, -1, 0, 0)
        end
    end
    if self.t == 0 then
        self.look_prompt = 0
    end
    self:offer(dt)
    if not self.blocked and self.walks < 6 then
        self.away = if self.distance > 7 then (self.away or 0) + dt else 0
        if self.away > 2 then
            self.away, self.walks = 0, self.walks + 1
            self:drop_prompt()
            self.best, self.best_t = math.huge, 0
            self:to("walk")
            return
        end
    end
    local patience = if self.blocked then 180 else 100 -- the way down is long
    if self.t > patience and not self.warned then
        self.warned = true
        self:tell("last")
    elseif self.t > patience + 120 then
        self:go_home("late")
    end
end

-- He puts the box down between you two, the way the game's passers-by put theirs down (nieauthored 0x12357): the ped, then what and how.
local PUT_DOWN = 4
local function down_order(thing: any): buffer
    local b = buffer.create(128)
    buffer.writeu32(b, 0x00, PUT_DOWN)
    buffer.writestring(b, 0x04, thing)
    return b
end
local function set_down(self: any, me: any)
    local arm = self.arm
    if self.t == 0 then
        arm.landed = nil
        game("carry_ask", self.pack.carry, me)
        game("carry_flag", arm.bag, ARM_FLAGS, false)
        game("carry_flag", arm.bag, YOUR_FLAGS, true)
        game("drop", self.ped, down_order(arm.bag))
    elseif game("held_by", arm.bag, self.ped) == true then
        if self.t > 3 and not arm.forced then
            arm.forced = true
            log("box: he does not put it down (state %s), it is taken off his hands", tostring(game("carry_state", arm.bag)))
            game("put_down", arm.bag, false, false)
        elseif self.t > 4.5 then
            log("box: it stays in his hands")
            self:go_home(nil)
        end
    elseif arm.landed == nil then
        arm.landed = self.t
        log("box: out of his hands after %.1f s", self.t)
    elseif self.t - arm.landed > 0.6 and (game("carry_here", self.pack.carry, me) == true or self.t - arm.landed > 2) then -- your own moves first
        local box = arm.bag
        local at, it = B.where(me), B.where(box)
        local far = if at ~= nil and it ~= nil then B.apart(at, it) else nil
        local free = game("in_vehicle", me, true, false, false) == false and game("carrying", me) ~= true and game("running", me, false) == false
        if far ~= nil and far < 3 and free then
            log("box: %.1f m from you, you take it (way of carrying loaded: %s)", far, tostring(game("carry_here", self.pack.carry, me)))
            game("carry", box, self.pack.carry, me, self.pack.hand, 0)
        else
            log("box: left at your feet (%.1f m, hands free: %s)", far or -1, tostring(free))
        end
        self.arm = nil
        self:mine():own(box, me, "on the ground")
        self:go_home(nil)
    end
end

-- Paid: the bag goes from his arm to yours, or the box to the ground, then he leaves.
function S.hand(self, _dt, me, _at)
    local arm = self.arm
    if arm == nil or arm.bag == nil or not alive_thing(arm.bag) then
        self:go_home(nil)
        return
    end
    if self.pack.two then
        set_down(self, me)
        return
    end
    local pack = self.pack
    if self.t == 0 then
        arm.asked, arm.out = nil, nil
        game("carry_ask", pack.carry, me)
    end
    if arm.out == nil then
        -- Your own moves for this bag first: without them the game gives it to you but may not know how to put it down.
        local ready = game("carry_here", pack.carry, me) == true
        if not ready and self.t < 1.5 then
            return
        end
        log("bag: your way of carrying loaded: %s, after %.1f s", tostring(ready), self.t)
        arm.out = self.t
        game("carry_flag", arm.bag, ARM_FLAGS, false)
        game("carry_flag", arm.bag, YOUR_FLAGS, true)
        arm.offered = game("hand_over", self.ped, give_order(arm.bag, me)) == true
        log("bag: he holds it out: %s", tostring(arm.offered))
        return
    end
    if game("held_by", arm.bag, me) == true then
        log("bag: in your arms after %.1f s (%s)", self.t, if arm.asked then "taken" else "given by the game")
        self:mine():own(arm.bag, me, "in your arms")
        self.arm = nil
        self:go_home(nil)
    elseif arm.asked == nil then
        local his = game("held_by", arm.bag, self.ped) == true
        if not his or not arm.offered or self.t - arm.out >= GIVE_TIME then
            log("bag: you take it (still under his arm: %s, way of carrying loaded: %s)", tostring(his),
                tostring(game("carry_here", pack.carry, me)))
            if his then
                game("put_down", arm.bag, false, false)
            end
            game("carry", arm.bag, pack.carry, me, pack.hand, 0)
            arm.asked = self.t
        end
    elseif self.t - arm.asked > 3 then
        log("bag: the game did not give it to you (carrying: %s)", tostring(game("carrying", me)))
        self:go_home(nil)
    end
end

-- The game's own lines, each in the voice of who says it. The request is filled as the game's scripts fill theirs (VISE's notes on speech).
local THANKS, HELLO, HELLO_FRIENDLY, BYE = 0x697B520F, 0x9C023ECA, 0x9123729A, 0x9AE2B3FC
local function speak(who: any, line: number, to: any): any
    local b = buffer.create(0x60)
    buffer.writeu32(b, 0x10, line)
    buffer.writei32(b, 0x18, -1) -- any of their ways to say it
    buffer.writeu32(b, 0x1C, 0xA7D938A5)
    buffer.writeu32(b, 0x24, 4)
    buffer.writeu32(b, 0x28, 2)
    buffer.writestring(b, 0x2C, to)
    buffer.writeu32(b, 0x40, 2)
    buffer.writeu32(b, 0x44, 0x00010101)
    return game("say", who, b)
end

-- What you and he say, one after the other. Not every voice has every line: the next one of the list is tried then.
local WAIT, LONGEST, FAR_OFF = 1.5, 5, 15
function Courier:speak_up(turns: { any })
    local you, he = self.player, self.ped
    if you == nil or not alive_thing(he) then
        return
    end
    for _, turn in turns do
        turn.who, turn.to = if turn.you then you else he, if turn.you then he else you
    end
    self.talk = { turns = turns, turn = 1, try = 0, t = 0, quiet = 0, heard = false }
end

-- "Greet": you say hello, and he answers.
function Courier:hello()
    if self.ask ~= nil then
        Ask.no_hello(self.ask)
    end
    self.greeted = true
    self:speak_up({ { name = "hello, you", you = true, lines = { HELLO_FRIENDLY, HELLO } }, { name = "hello, he", lines = { HELLO, HELLO_FRIENDLY } } })
end

-- The order is yours: you thank him, he thanks you for the tip, if any, and says goodbye. Whatever was still being said is dropped.
function Courier:goodbye(tipped: boolean)
    local turns: { any } = { { name = "thanks, you", you = true, lines = { THANKS, BYE } } }
    if tipped then
        table.insert(turns, { name = "thanks for the tip, he", lines = { THANKS } })
    end
    table.insert(turns, { name = "goodbye, he", lines = { BYE } })
    self:speak_up(turns)
end

function Courier:talk_tick(dt: number)
    local s = self.talk
    if s == nil then
        return
    end
    local turn = s.turns[s.turn]
    if turn == nil or not alive_thing(turn.who) or not alive_thing(turn.to) then
        self.talk = nil
        return
    end
    self.looked, self.stood = 0, 0 -- the floating button can wait
    s.t += dt
    local over = false
    -- The game does not always give back the very line it was asked for: anything new from that mouth is ours.
    local now = if s.try > 0 then game("says", turn.who) or 0 else 0
    if s.try > 0 and not s.heard then
        local last = game("last_said", turn.who) or 0
        s.heard = (now ~= 0 and now ~= s.was) or last ~= s.last
        s.what = if now ~= 0 then now else last
    end
    if s.heard and now ~= 0 then
        s.quiet = 0
    elseif s.heard then
        s.quiet += dt
        over = s.quiet > 0.25
    elseif s.try == 0 or s.taken ~= true or s.t > WAIT then
        local here, there = B.where(turn.who), B.where(turn.to)
        if here == nil or there == nil or B.apart(here, there) > FAR_OFF then
            self.talk = nil -- he is gone
            return
        end
        s.try += 1
        s.t = 0
        if turn.lines[s.try] ~= nil then
            s.was, s.last = game("says", turn.who) or 0, game("last_said", turn.who) or 0
            s.taken = speak(turn.who, turn.lines[s.try], turn.to)
        else
            over = true
        end
    end
    if over or s.t > LONGEST then
        log("courier: %s: %s", turn.name, if s.heard then string.format("heard (%08X)", s.what) else string.format("not heard (taken: %s, says %08X, last %08X)", tostring(s.taken), now, s.last or 0))
        s.turn, s.try, s.t, s.quiet, s.heard, s.taken = s.turn + 1, 0, 0, 0, false, nil
    end
end

-- Every frame at the door: the press must not be missed.
function Courier:door_press(dt: number)
    if self.stage ~= "door" then
        return
    end
    self:tip_tick(dt)
    if self.ask ~= nil and Ask.said_hello(self.ask) then
        self:hello()
    end
    local which = if self.ask ~= nil then Ask.pressed(self.ask) else nil
    if which == nil and self.prompt ~= nil and Prompt.pressed(self.prompt) then
        which = 1
    end
    if which ~= nil then
        local ok, paid = pcall(self.job.pay, which == 2)
        if not ok then
            log("courier: handing over failed: %s", tostring(paid))
        end
        if ok and paid and self:can_take(self.player) then
            self:mine():together()
            self:tell("paid")
            self:drop_prompt()
            self:drop_blip()
            game("clear_tasks", self.ped, true, false)
            self:to("hand")
        else
            if ok and paid then
                self:mine():together()
            end
            self:go_home(if ok and paid then "paid" else "broke")
        end
    end
end

function Courier:go_home(what: string?)
    if what ~= nil then
        self:tell(what)
    end
    self:drop_prompt()
    self:drop_blip()
    self:hands_full(false)
    self:arm_off()
    self.bag_on, self.warned = false, false
    if alive_thing(self.veh) and game("drivable", self.veh, true, true) ~= false then
        if game("in_this", self.ped, self.veh, false, false, false) ~= true then
            game("get_in", self.ped, self.veh, 20000, -1, 1.5, 1)
        end
        self:to("leave")
    else
        self:finish(nil)
    end
end

function S.leave(self, _dt, _me, _at)
    if game("in_this", self.ped, self.veh, false, false, false) == true then
        game("drive_off", self.ped, self.veh, 15, DRIVE_FLAGS, false)
        self:to("gone")
    elseif self.t > 25 then
        self:finish(nil) -- his vehicle was taken: he goes home on foot
    end
end

function S.gone(self, _dt, _me, _at)
    if self.t > 8 or (self.distance or 0) > 80 then
        self:finish(nil)
    end
end

local WITH_PED = { seat = true, way = true, out = true, grab = true, walk = true, door = true, hand = true, leave = true, gone = true }
local RIDING = { load = true, car = true, ped = true, seat = true, way = true }
local COMING = { load = true, car = true, ped = true, seat = true, way = true, out = true, grab = true, walk = true, door = true }

function Courier:tick(dt: number)
    self:yours_tick(dt)
    self:follow(dt)
    self:talk_tick(dt)
    self.cast:tick(dt)
    if self.bag ~= nil then
        self.bag:update(dt, self.bag_on and self.ped ~= nil, self.ped)
        self:hang_bag()
    end
    if self.stage == "idle" then
        return
    end
    self:door_press(dt)
    if self.stage == "idle" then
        return -- paid, and his vehicle is gone: he left on foot
    end
    self.poll -= dt
    if self.poll > 0 then
        self.t += dt
        return
    end
    local step = 0.1
    self.poll = step
    local me = B.player()
    local at = if me ~= nil then B.where(me) else nil
    self.player, self.at = me, at
    if WITH_PED[self.stage] then
        if not alive_thing(self.ped) then
            if COMING[self.stage] then
                self:again("the courier is gone")
            else
                self:finish(nil)
            end
            return
        end
        if game("is_dead", self.ped) == true then
            self:finish(if COMING[self.stage] then "killed" else nil)
            return
        end
        local his = B.where(self.ped)
        self.his = his or self.his
        self.distance = if at ~= nil and his ~= nil then B.apart(at, his) else self.distance
    end
    if COMING[self.stage] then
        local life = if self.ped ~= nil then game("health", self.ped) else nil
        if type(life) == "number" and type(self.life) == "number" and life < self.life - 5 and self.stage ~= "way" then
            log("courier: hurt (%d -> %d), he runs", self.life, life)
            game("calm", self.ped, false)
            self:finish("hurt")
            return
        end
        if game("mission") == true then
            log("courier: a mission starts, he comes back later")
            self:send_away()
            self.cooking = 3
            self:to("cook")
            return
        end
        -- Still on the road: he does not ride into a fight that lasts. At your door he stays.
        self.brawl = if RIDING[self.stage] and me ~= nil and fighting(me) then (self.brawl or 0) + step else 0
        if self.brawl > 3 then
            log("courier: you are in a fight, he comes back later")
            self:send_away()
            self.brawl, self.cooking = 0, 3
            self:to("cook")
            return
        end
    end
    if (at == nil or me == nil) and self.stage ~= "cook" then
        return -- loading, or changing character
    end
    local before = self.stage
    S[self.stage](self, step, me, at)
    if self.stage == before then
        self.t += dt
    end
end

-- When the script is reloaded or removed. The peds, prompts and blips have their own clean-up in VISE's modules.
function Courier:close()
    pcall(function() self:fists(nil) end)
    for _, parcel in self.yours do
        pcall(parcel.put_away, parcel, "the script stops")
    end
    pcall(function() self:let_go(not self:turn_back()) end)
end

return Courier
