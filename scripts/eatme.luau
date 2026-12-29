-- EatMe 1.1.0, food delivery for GTA VI. (c) 2026 Vausito, all rights reserved (see LICENSE.txt).
--   The app     take the phone out and open EatMe: places by category, a basket, fees, a courier.
--               Arrows, Enter (or Space) to pick, Backspace to go back. Left / Right: another category, or fewer / more.
--               "You", at the top right: the bag, EatMe Whole (no delivery fee), the settings and your past orders.
--   F6          eat or drink the next thing of your bag (the key is in lib\eatme_keys.luau). Shift+F6: throw away what you are eating.
--               The food is in the bag: not on the ground, not in a trunk. Empty, the bag goes.
--   Groceries   delivered in a box, or bought by you: "TAKE A BAG" at the till, then what you take from the shelves is paid and goes in it.
--               At home, open the fridge: "Put Away Groceries".
-- You pay at the door: from the wallet, else from BuckMe. Nothing is taken before the food is in your hands.
-- The page is drawn and put on the phone by plugins\eatme_screen.asi, which also finds the roads for the courier.
-- What happens is written in vise.log, on lines starting with [eatme]. The game's files are not touched.

local Input = require("ui_kit_input")
local G = require("ui_kit_game")
local B = require("eatme_base")
local Menus = require("eatme_menus")
local Courier = require("eatme_courier")
local Fridge = require("eatme_fridge")
local Crate = require("eatme_crate")
local Goods = require("eatme_goods")
local Grocer = require("eatme_grocer")
local Clock = require("eatme_clock")
local Deals = require("eatme_deals")
local Whole = require("eatme_whole")
local History = require("eatme_history")
local Favorites = require("eatme_favorites")
local Doors = require("eatme_doors")
local Settings = require("eatme_settings")
local Look = require("eatme_look")
local Give = require("eatme_give")
local Command = require("eatme_prompt")
local Hands = require("eatme_hands")
local Lines = require("eatme_lines")
local Store = require("eatme_store")
local Words = require("eatme_words")
local T, N, L = Words.t, Words.count, Words.later -- in your language: at once; one or several; when it is shown

local KEY_EAT = "F6" -- or the one written in lib\eatme_keys.luau
do
    local ok, keys = pcall(require, "eatme_keys")
    local key = if ok and type(keys) == "table" then keys.eat else nil
    if type(key) == "string" and pcall(vise.input.is_down, string.upper(key)) then
        KEY_EAT = string.upper(key)
    else
        B.log("lib/eatme_keys.luau: no key in it, %s is used", KEY_EAT)
    end
end
local MOST, MOST_BOX = 8, 12 -- things in one order: a bag, a box

local log, log_once, game, notice, player, tell, screen = B.log, B.log_once, B.game, B.notice, B.player, B.tell, B.screen
local ART = Menus.P

local function phone_open(): boolean
    local gui = vise.gameui
    if gui == nil or gui.phone == nil then
        return false
    end
    local ok, open = pcall(gui.phone.is_open)
    return ok and open == true
end

-- The places and the dishes --------------------------------------------------------

export type Dish = { name: string, about: string, price: number, shop: number, item: number, gestures: { number }, art: number, key: string, cold: number?, kept: boolean?, was: string? } -- shop: the game's price; was: its key before
type Place = {
    name: string, cats: { [string]: boolean }, kind: string, line: string, art: number, tint: number, pizza: boolean?, home: boolean?, dishes: { Dish },
    staff: { [string]: string }, spots: { { number } }, far: number, -- metres from you when the app was opened
    cook: { number }?, -- the spot that serves you: the closest one that is open
}

local PLACES: { Place } = {}
local BY_KEY: { [string]: Dish } = {}
for _, p in ipairs(Menus.places :: { any }) do
    local dishes = {}
    for _, d in ipairs(p.dishes) do
        local key = string.format("%08X", d[4])
        local dish: Dish = { name = d[1], about = d[2], price = 0, shop = d[3], item = d[4], gestures = d[5], art = d[6], key = key }
        table.insert(dishes, dish)
        BY_KEY[key] = BY_KEY[key] or dish
        if d[7] ~= nil then
            local was = string.format("%08X", d[7])
            dish.was = was
            BY_KEY[was] = BY_KEY[was] or { name = d[1], about = d[2], price = 0, shop = d[3], item = d[7], gestures = d[5], art = d[6], key = was }
        end
    end
    local cats = {}
    for _, c in ipairs(p.cats) do
        cats[c] = true
    end
    table.insert(PLACES, { name = p.name, cats = cats, kind = p.kind, line = p.line, art = p.art, tint = p.tint, pizza = p.pizza, home = p.home,
        dishes = dishes, staff = p.staff, spots = p.spots, far = 0 })
end

for _, s in Goods.snacks do -- in the bag since an older version: still good to eat
    local key = string.format("%08X", s[2])
    BY_KEY[key] = BY_KEY[key] or { name = s[1], about = L("Straight from the shelf."), price = 0, shop = 0, item = s[2], gestures = { s[3] }, art = Menus.P[s[4]], key = key }
end

-- What the mod keeps in your fridge itself: eaten the same way, but it comes from there, not from the bag.
local COLD: { [number]: Dish } = {}
for home, c in Goods.cold do
    COLD[home] = { name = c.name, about = "", price = 0, shop = 0, item = c.item, gestures = { c.gesture }, art = Menus.P[c.art], key = "", cold = home }
end

-- What the settings change here. The rest asks them when it needs to.
local function set_prices()
    local markup = Menus.markup[Settings.get("prices")]
    for _, p in ipairs(PLACES) do
        for _, d in ipairs(p.dishes) do
            d.price = math.floor(d.shop * markup + 0.5)
        end
    end
end
set_prices()
local sort_places: () -> ()
Settings.changed = function(key: string)
    if key == "prices" then
        set_prices()
    elseif key == "language" then
        Words.use(Settings.get("language"))
    elseif key == "look" then
        Look.use(Settings.get("look"))
    elseif key == "closings" or key == "distance" then
        sort_places()
    end
end
Words.use(Settings.get("language"))
Look.use(Settings.get("look"))
local function all_free(): boolean
    return Settings.get("prices") == "free"
end
local function home_on(): boolean
    return Settings.get("fridge") == "on"
end
Deals.on = function(): boolean
    return Settings.get("deals") == "on" and not all_free()
end
Fridge.on = home_on
Grocer.on = function(): boolean
    return Settings.get("shopping") == "on" and home_on() -- what you buy has to go somewhere
end

Deals.load(PLACES)

-- Closed for real, see eatme_doors: robbed, trouble around, or shut by the game.
local function closed(spot: any): string?
    return if Settings.get("closings") == "on" and spot ~= nil then Doors.state(spot) else nil
end
local function is_open(p: Place): boolean
    return closed(p.cook) == nil
end
local function why_closed(p: Place): string
    return if closed(p.cook) == "trouble" then T("Closed. Trouble at the place.") else T("Closed for now.")
end

-- With "Long distance" on: farther than that, a place is in a list of its own, below. It takes longer and costs more, by the kilometre.
local NEAR, FAR_FEE, FAR_WAIT = 3000, 2, 15 -- metres; $ and seconds for each kilometre more
local function beyond(p: Place): number -- in kilometres
    return if Settings.get("distance") == "on" then math.max(p.far - NEAR, 0) / 1000 else 0
end

-- The closest first. In each of the two lists, those that are closed at that moment come last.
sort_places = function()
    Doors.look(PLACES)
    Doors.forget()
    local ped = player()
    local at = if ped ~= nil then B.where(ped) else nil
    if at == nil then
        return
    end
    for _, p in ipairs(PLACES) do
        p.far, p.cook = math.huge, nil
        local shut = true
        for _, s in ipairs(p.spots) do
            local far, off = math.sqrt((s[1] - at.x) ^ 2 + (s[2] - at.y) ^ 2), closed(s) ~= nil
            if (shut and not off) or (shut == off and far < p.far) then
                p.far, p.cook, shut = far, s, off
            end
        end
    end
    local shut = {}
    for _, p in ipairs(PLACES) do
        shut[p] = not is_open(p)
    end
    table.sort(PLACES, function(a, b)
        local away = beyond(a) > 0
        if away ~= (beyond(b) > 0) then
            return not away
        elseif shut[a] ~= shut[b] then
            return shut[b]
        end
        return if a.far ~= b.far then a.far < b.far else a.name < b.name
    end)
end

local miles = Words.distance
local dollars = B.dollars
local function full_fee(p: Place): number
    return if all_free() then 0 else math.clamp(2 + math.floor(p.far / 1609.344 * 1.2), 2, 9)
end
local function delivery_fee(p: Place): number
    return if Whole.on() then 0 else full_fee(p)
end
local function far_fee(p: Place): number -- EatMe Whole does not spare this one
    return if all_free() then 0 else math.ceil(beyond(p) * FAR_FEE)
end
-- Seconds before the courier leaves with n things.
local function cook_time(p: Place, n: number): number
    return 8 + n * 2 + math.min(p.far / 800, 12) + beyond(p) * FAR_WAIT
end

-- Your bag: what was delivered and not eaten yet, kept between two sessions ----------

local bag: { [string]: number } = {}
do
    local kept = vise.storage.get("bag")
    if type(kept) == "table" then
        for k, n in pairs(kept) do
            if type(k) == "string" and BY_KEY[k] ~= nil and type(n) == "number" and n >= 1 then
                bag[k] = math.min(math.floor(n), 99)
            end
        end
    end
end
local function put(key: string, n: number)
    local now = math.clamp((bag[key] or 0) + n, 0, 99)
    bag[key] = if now > 0 then now else nil
    if vise.storage.set("bag", bag) ~= true then
        log_once("the bag could not be kept")
    end
end
-- One of it goes, or comes back: from the bag, or from the fridge.
local function count(dish: Dish, n: number)
    if dish.cold ~= nil and dish.kept then
        local home = Store.home()
        if home ~= nil then
            (if n > 0 then Store.add else Store.use)(home, dish.cold, math.abs(n))
        end
    elseif dish.cold ~= nil then
        Crate.cold:put(dish.cold, n)
    else
        put(dish.key, n)
    end
end
local function bag_list(): ({ { dish: Dish, n: number } }, number)
    local list, all = {}, 0
    for k, n in pairs(bag) do
        table.insert(list, { dish = BY_KEY[k], n = n })
        all += n
    end
    table.sort(list, function(a, b) return T(a.dish.name) < T(b.dish.name) end)
    return list, all
end

-- Eating ------------------------------------------------------------------------

local TAG_NO_PROP = 0x278BD33C -- the game gives these items no prop
local WATCH_START = 4 -- seconds for the gesture to begin

local meal = nil :: {
    dish: Dish, t: number, seen: boolean, health: any, drunk: any, state: any, holding: any, poll: number,
}?
local waiting = nil :: { dish: Dish, away: number, t: number }? -- picked in the phone, served once it is put away

-- The prop's 64-bit key, asked the way the game does before it hands food over.
local function prop_of(dish: Dish): (number, number)
    if game("item_tag", dish.item, TAG_NO_PROP, 0) == true then
        return 0, 0
    end
    local info = buffer.create(40)
    if game("item_info", dish.item, info, 0) == true then
        return buffer.readu32(info, 0x10), buffer.readu32(info, 0x14)
    end
    log("%s: no prop from the game", dish.name)
    return 0, 0
end

-- The 96-byte order the game fills for its own food (every field from its script).
local function order_for(dish: Dish, gesture: number): buffer
    local b = buffer.create(96)
    buffer.writeu32(b, 0x00, dish.item)
    buffer.writei32(b, 0x08, -1)
    buffer.writeu32(b, 0x0C, gesture)
    local lo, hi = prop_of(dish)
    buffer.writeu32(b, 0x18, lo)
    buffer.writeu32(b, 0x1C, hi)
    buffer.writef32(b, 0x2C, -1)
    buffer.writeu8(b, 0x3B, 1)
    buffer.writeu8(b, 0x3C, 1)
    buffer.writeu8(b, 0x3E, 1)
    buffer.writeu8(b, 0x40, 1)
    return b
end

local function one_at_a_time()
    notice(if Hands.pad() then T("Finish your food first, or throw it away.")
        else T("Finish your food first, or throw it away (Shift+{key}).", { key = KEY_EAT }))
end
local bag_in_arms: (string) -> boolean = function() return false end -- puts it away; true if there was one
local food_place: () -> string? = function() return nil end
local ELSEWHERE = {
    ground = L("Your food is in the bag on the ground. Pick it up first."),
    trunk = L("Your food is in the trunk. Take the bag out first."),
}
local free_hands: { dish: Dish, t: number }? = nil -- the delivery bag is put away first

local box_in_arms: () -> boolean = function() return false end
local function serve(dish: Dish)
    local ped = player()
    if ped == nil then
        return
    end
    if box_in_arms() then
        notice(T("Put your groceries down first."))
        return
    end
    if meal ~= nil then
        one_at_a_time()
        return
    end
    if game("is_dead", ped) ~= false then
        return
    end
    if game("in_vehicle", ped, true, false, false) ~= false then
        notice(T("Not while driving. EatMe has lawyers."))
        return
    end
    if game("in_water", ped) == true then
        notice(T("Wait until you are out of the water."))
        return
    end
    local place = food_place()
    if dish.cold == nil and place ~= nil and ELSEWHERE[place] ~= nil then
        notice(T(ELSEWHERE[place]))
        return
    end
    local _, left = bag_list()
    if dish.cold == nil and left <= 1 and Crate.bag:count() == 0 and bag_in_arms("the last one is out") then
        free_hands = { dish = dish, t = 0 }
        return
    end
    if game("running", ped, false) ~= false then
        notice(T("Your hands are full."))
        log("%s: refused, the hands are already busy (item %08X)", dish.name, game("held_item", ped, false) or 0)
        return
    end
    if game("item_valid", dish.item, 0) ~= true then
        notice(T("The game does not know this dish."))
        log("%s: item %08X unknown to the game", dish.name, dish.item)
        return
    end
    -- Some dishes have two gestures: the first one the game accepts.
    local gesture, order = dish.gestures[1], nil :: buffer?
    for _, g in ipairs(dish.gestures) do
        local b = order_for(dish, g)
        if order == nil or game("can_start", ped, b) == true then
            gesture, order = g, b
            if game("can_start", ped, b) == true then
                break
            end
        end
    end
    log("%s: item %08X gesture %08X, prop %08X%08X, blocked %s, variant %08X, can start %s", dish.name, dish.item, gesture,
        buffer.readu32(order :: buffer, 0x1C), buffer.readu32(order :: buffer, 0x18), tostring(game("item_blocked", dish.item)),
        game("variant", ped, gesture, dish.item) or 0, tostring(game("can_start", ped, order)))
    if game("can_start", ped, order) ~= true and bag_in_arms("this one takes both hands") then
        free_hands = { dish = dish, t = 0 }
        return
    end
    local health, drunk = game("health", ped), game("drunk", ped)
    local started = game("start", ped, order)
    log("%s: start %s (health %s, drunk %s)", dish.name, tostring(started), tostring(health), tostring(drunk))
    if started ~= true then
        notice(T("The kitchen said no. (see vise.log)"))
        return
    end
    count(dish, -1)
    meal = { dish = dish, t = 0, seen = false, health = health, drunk = drunk, state = nil, holding = nil, poll = 0 }
end

-- Thrown away is thrown away: the food falls to the ground and does not come back in the bag.
local function throw_meal()
    local ped, m = player(), meal
    if ped == nil or m == nil or m.stop ~= nil then
        return
    end
    m.stop = 0
    m.prop = game("meal_prop", ped, 0)
    log("%s: thrown away by the player after %.1f s", m.dish.name, m.t)
    game("clear", ped, false, false, false) -- the hand opens and it falls; "true" for the third would leave it in the hand
end

-- Nothing may stay stuck in the hand.
local function clean_hand(ped: any, m: any)
    local prop = m.prop
    if prop ~= nil and vise.native.handle_valid(prop) and game("exists", prop) == true and game("held_by", prop, ped) == true then
        log("%s: still in the hand, removed", m.dish.name)
        game("delete_object", buffer.fromstring(prop))
    end
end

-- Follows the gesture and writes down what changes.
local function watch_meal(dt: number)
    local m = meal
    if m == nil then
        return
    end
    m.t += dt
    m.poll -= dt
    if m.poll > 0 then
        return
    end
    m.poll = 0.1
    local ped = player()
    if ped == nil then
        return
    end
    local running = game("running", ped, false) == true
    if running then
        m.seen = true
        local s, item = game("state", ped), game("held_item", ped, false)
        if s ~= m.state or item ~= m.holding then
            m.state, m.holding = s, item
            log("%s: %.1f s, state %08X, item %08X, health %s, drunk %s", m.dish.name, m.t, s or 0, item or 0,
                tostring(game("health", ped)), tostring(game("drunk", ped)))
        end
        if m.stop ~= nil then
            m.stop += 0.1
            if m.prop == nil or not vise.native.handle_valid(m.prop) then
                m.prop = game("meal_prop", ped, 0)
            end
            if m.stop > 1.5 and not m.forced then
                m.forced = true
                game("clear", ped, true, false, false)
            elseif m.stop > 3 then
                log("%s: the game will not let go of it", m.dish.name)
                m.stop = nil
            end
        end
    elseif m.stop ~= nil and m.stop < 0.3 then
        m.stop += 0.1 -- the time for the game to let go of it
    elseif m.seen or m.t > WATCH_START then
        if m.stop ~= nil then
            clean_hand(ped, m)
        end
        log("%s: %s after %.1f s, health %s -> %s, drunk %s -> %s", m.dish.name,
            if m.stop ~= nil then "over" elseif m.seen then "finished" else "never began", m.t, tostring(m.health), tostring(game("health", ped)),
            tostring(m.drunk), tostring(game("drunk", ped)))
        if not m.seen and m.stop == nil then
            count(m.dish, 1) -- not eaten: back where it was
        end
        meal = nil
    end
end

-- The basket and the order ---------------------------------------------------------

local basket = { place = nil :: Place?, n = {} :: { [string]: number } }
local function basket_count(): number
    local all = 0
    for _, n in pairs(basket.n) do
        all += n
    end
    return all
end
local function basket_list(): { { dish: Dish, n: number } }
    local list = {}
    if basket.place ~= nil then
        for _, d in ipairs(basket.place.dishes) do
            if basket.n[d.key] then
                table.insert(list, { dish = d, n = basket.n[d.key] })
            end
        end
    end
    return list
end
type Bill = { food: number, delivery: number, far: number, spared: number, service: number, fee: number, total: number, deal: Deals.Cut? }
local function bill(): Bill
    local food = 0
    for _, e in ipairs(basket_list()) do
        food += e.dish.price * e.n
    end
    local place = basket.place
    local delivery = if place ~= nil then delivery_fee(place) else 0
    local deal = Deals.apply(place, basket.n, food)
    food -= if deal ~= nil then deal.off else 0
    if all_free() then
        return { food = 0, delivery = 0, far = 0, spared = 0, service = 0, fee = 0, total = 0 }
    end
    local service = math.max(1, math.floor(food * 0.1 + 0.5)) -- on the price before the discount, like the real ones
    local far = if place ~= nil then far_fee(place) else 0
    return { food = food, delivery = delivery, far = far, spared = if place ~= nil then full_fee(place) - delivery else 0, service = service, fee = 1,
        total = food - (if deal ~= nil then deal.cut else 0) + delivery + far + service + 1, deal = deal }
end

type Perks = { free: Dish?, key: string?, deal: boolean, spared: number } -- the dish on top, or the one with a free one; a deal was used; the delivery not paid
type Order = { place: Place, list: { { dish: Dish, n: number } }, perks: Perks?, total: number, name: string, status: string, paid: string?, line: boolean?, tip: number?,
    pay: (() -> boolean)?, t: number, told: string? } -- pay: instant, nobody brings it
local order = nil :: Order?
local courier = Courier.new()
local my_bag, my_box = courier.yours.bag, courier.yours.box
my_bag.left = function(): number
    local _, all = bag_list()
    return all + Crate.bag:count() + (if Fridge.stocking() or Grocer.open() then 1 else 0)
end
my_box.left = function(): number
    return Crate.box:count() + (if Fridge.stocking() then 1 else 0) -- it stands there until the last thing is on its shelf
end
food_place = function(): string?
    return my_bag:place()
end
bag_in_arms = function(why: string): boolean
    if not my_bag:held() then
        return false
    end
    my_bag:put_away(why)
    return true
end
box_in_arms = function(): boolean
    return my_box:held()
end
-- The groceries can go in the fridge when their box, or your shopping bag, is in your arms or stands near you. Neither: they are simply on you.
local BOX_NEAR = 4
Fridge.lots = function(): ({ any }, boolean, string?)
    local here, arms, why = {}, false, nil :: string?
    for i, parcel in { my_box, my_bag } do
        local lot = if i == 1 then Crate.box else Crate.bag
        local place = parcel:place()
        arms = arms or place == "arms"
        if lot:count() == 0 then
            continue
        elseif place == "trunk" or (place == "ground" and (parcel:far() or 99) >= BOX_NEAR) then
            why = if why == "trunk" then why else place
        else
            table.insert(here, lot)
        end
    end
    return here, arms, why
end
Grocer.parcel = my_bag
Grocer.food = function(key: string)
    put(key, 1)
end
Grocer.count = function(): number
    local _, all = bag_list()
    return all + Crate.bag:count()
end
-- Picked in the fridge: handed over once the game has shut the door and your hands are free.
local from_fridge = nil :: { dish: Dish, t: number, free: number }?
-- What the game keeps at home, taken in a fridge of Homestead: there, no script of the game hands it over.
local function kept_dish(item: number): Dish?
    local home = Store.home()
    local known, other = BY_KEY[string.format("%08X", item)], Goods.kept[item]
    if home == nil or Store.how_many(home, item) < 1 or (known == nil and other == nil) then
        log("fridge: %08X cannot be served", item)
        return nil
    end
    return {
        name = if known ~= nil then known.name else other.name, about = "", price = 0, shop = 0, key = "", cold = item, kept = true,
        item = if known ~= nil then known.item else other.item, gestures = if known ~= nil then known.gestures else { other.gesture },
        art = if known ~= nil then known.art else Menus.P.beer,
    }
end
Fridge.serve = function(item: number)
    local dish = COLD[item] or kept_dish(item)
    if dish ~= nil then
        from_fridge = { dish = dish, t = 0, free = 0 }
    end
end
local function can_have(ped: any, dish: Dish): boolean
    for _, gesture in ipairs(dish.gestures) do
        if game("can_start", ped, order_for(dish, gesture)) == true then
            return true
        end
    end
    return false
end
local function tend_fridge(dt: number)
    local f, ped = from_fridge, player()
    if f == nil or ped == nil then
        return
    end
    f.t += dt
    f.free = if game("running", ped, false) == false and can_have(ped, f.dish) and not Fridge.leaving()
        then f.free + dt else 0
    if f.free > 0.3 or f.t > 8 then
        from_fridge = nil
        log("%s: from the fridge, after %.1f s", f.dish.name, f.t)
        serve(f.dish)
    end
end

local HELD = {
    mission = L("The kitchen waits for your mission."), police = L("The kitchen waits. You have guests."), water = L("The kitchen waits until you are dry."),
    driving = L("The kitchen waits until you stop."), fight = L("The kitchen waits. Finish your fight first."), dead = L("The kitchen waits. Take your time."),
}
local app_open = function(): boolean return false end -- set below, with the page
local told_next: { [string]: boolean } = {}
local function on_event(what: string, more: any?)
    local o = order
    if o == nil then
        return
    end
    local name = { name = o.name }
    log("order: %s%s", what, if more ~= nil then " (" .. tostring(more) .. ")" else "")
    if what == "hold" then
        o.status = "hold"
        notice(T(HELD[tostring(more)] or L("The kitchen waits.")))
    elseif what == "way" then
        o.status = "way"
        if not app_open() then -- the app shows it already
            notice(Lines.say(o.name, "way"), o.name)
        end
    elseif what == "here" then
        o.status = "here"
        notice(Lines.say(o.name, "here"), o.name)
    elseif what == "blocked" then
        o.status = "here"
        notice(Lines.say(o.name, if (tonumber(more) or 0) > 40 then "far" else "blocked"), o.name)
    elseif what == "below" then
        o.status = "here"
        notice(Lines.say(o.name, "below"), o.name)
    elseif what == "last" then
        notice(Lines.say(o.name, "last"), o.name)
    elseif what == "paid" then
        local next_step = if o.place.home then T("Take the box to your fridge.") elseif Hands.pad() then T("Stand still with the bag to eat.")
            else T("Press {key} to eat.", { key = KEY_EAT })
        local from = if o.paid == "free" then "" else T(tostring(o.paid))
        if o.line then -- the game's own line says what it cost: only what to do next, and once is enough
            if not told_next[next_step] then
                told_next[next_step] = true
                notice(next_step)
            end
        else notice(if o.tip ~= nil then T("Paid {total}, {tip} of it a tip ({from}). {next}",
                { total = dollars(o.total + o.tip), tip = dollars(o.tip), from = from, next = next_step })
            elseif o.paid == "free" then T("On the house. {next}", { next = next_step })
            else T("Paid {total} ({from}). {next}", { total = dollars(o.total), from = from, next = next_step }))
        end
        if o.pay == nil then -- instant: nobody brought it
            courier:goodbye(o.tip ~= nil)
        end
        order = nil
    else
        local words = {
            broke = L("Card declined. So was dinner."), late = L("{name} left. The food did too. No charge."),
            killed = L("{name} will not be coming. No charge."), hurt = L("{name} quit. No charge. No stars."),
            lost = L("EatMe can't find a way to you. No charge."),
            ["no road"] = L("EatMe can't find your door. Order from the street. No charge."),
        }
        notice(T(words[what] or L("Order cancelled. No charge."), name))
        order = nil
    end
end

-- Who brings it: a man or a woman, never three of a kind in a row, never the same name twice in a row.
local last_sex, in_a_row, last_name = "", 0, ""
local function pick_courier(): (string, string)
    local sex = if math.random() < 0.5 then "m" else "f"
    if sex == last_sex and in_a_row >= 2 then
        sex = if sex == "m" then "f" else "m"
    end
    in_a_row = if sex == last_sex then in_a_row + 1 else 1
    last_sex = sex
    local names = Menus.couriers[sex]
    local name = names[math.random(#names)]
    while name == last_name do
        name = names[math.random(#names)]
    end
    last_name = name
    return name, sex
end

local TIP = 0.15 -- of the whole order, and never less than $2; yours to change at the door, from $1 to $100, and never more than you have
local function send_order(place: Place, list: { { dish: Dish, n: number } }, total: number, cook: number, ride: string, perks: Perks?, instant: boolean?)
    local name, sex = pick_courier()
    local free = if perks ~= nil then perks.free else nil
    local o: Order = { place = place, list = list, perks = perks, total = total, name = name, status = "cook", t = 0 }
    order = o
    local things = {}
    for _, e in ipairs(list) do
        table.insert(things, string.format("%dx %s", e.n, e.dish.name))
    end
    if free ~= nil then
        table.insert(things, "1x " .. free.name .. " (free)")
    end
    local tip = math.max(2, math.ceil(total * TIP)) -- the one you want
    local function room(): number -- for a tip: all of it is paid from the wallet, or all of it from BuckMe
        return math.max(B.money()) - total
    end
    local function tip_now(): number
        return math.min(tip, room())
    end
    log("order from %s: %s, %s", place.name, table.concat(things, ", "), dollars(total))
    local job = {
        name = o.name, sex = sex, who = place.staff[sex], cook = cook, pizza = place.pizza, box = place.home, ride = ride,
        words = function(): string -- said when he stands there: the language may have changed since
            return if total > 0 then T("TAKE ORDER ({total})", { total = dollars(total) }) else T("TAKE ORDER")
        end,
        asks = function(): { string }
            local words, can = { if total > 0 then T("Take Order ({total})", { total = dollars(total) }) else T("Take Order") }, tip_now()
            if can >= 1 then
                table.insert(words, T("With a {tip} Tip ({total})", { tip = dollars(can), total = dollars(total + can) }))
            end
            return words
        end,
        tip_by = function(n: number): boolean
            local was, most = tip_now(), math.min(math.max(tip, 100), room())
            if most < 1 then
                return false
            end
            tip = math.clamp(was + n, 1, most)
            return tip ~= was
        end,
        tip_word = function(): string return T("Tip: {tip}", { tip = dollars(tip_now()) }) end,
        event = on_event,
        tag = function(): string return T("{name} (EatMe)", { name = name }) end,
        pay = function(tipped: boolean?): boolean
            local more = if tipped then tip_now() else 0
            local from, line = nil, false
            if more >= 1 then
                from, line = B.pay(total + more)
            end
            o.tip = if from ~= nil then more else nil
            if from == nil then
                from, line = B.pay(total) -- not enough for the tip: the order all the same
            end
            o.line = line
            if from == nil then
                return false
            end
            o.paid = from
            local function hand(dish: Dish, n: number)
                if place.home then
                    Crate.box:put(dish.item, n)
                else
                    put(dish.key, n)
                end
            end
            local kept = {}
            for _, e in ipairs(list) do
                hand(e.dish, e.n)
                table.insert(kept, { key = e.dish.key, n = e.n })
            end
            if free ~= nil then
                hand(free, 1)
            end
            if perks ~= nil then -- a real order, not a test
                if perks.deal then
                    Deals.used()
                end
                Whole.spared(perks.spared)
                History.add(place.name, kept, total, perks.spared)
            end
            log("delivered, paid %s from %s, tip %s", dollars(total), from, dollars(o.tip or 0))
            return true
        end,
    }
    if instant then
        o.status, o.pay = "instant", job.pay
    else
        courier:send(job)
    end
end

-- Instant: once the phone is away and your arms are free, it is paid and there. If the game can't give the bag or the box, what was
-- in it is on you all the same.
local function not_yet(o: Order, me: any): string?
    local why = Courier.not_now(me)
    if why ~= nil then
        return why
    elseif game("in_vehicle", me, true, false, false) ~= false then
        return "car"
    elseif phone_open() or Give.busy() or meal ~= nil or free_hands ~= nil then
        return "busy"
    end
    local parcel = if o.place.home then my_box else my_bag
    if parcel:held() then
        return nil -- it goes in the one you hold
    elseif my_bag:held() or my_box:held() then
        return "arms"
    end
    return if game("carrying", me) == true or game("running", me, false) ~= false then "busy" else nil
end
local WAITS = { car = L("Your order is ready. Get out of the car."), arms = L("Your order is ready. Put that down first.") }
local function tend_instant(dt: number)
    local o, me = order, player()
    if o == nil or o.pay == nil or me == nil then
        return
    end
    local why = not_yet(o, me)
    if why ~= nil then
        o.t = 0
        local words = WAITS[why] or HELD[why]
        if words ~= nil and o.told ~= why and not phone_open() then
            o.told = why
            log("instant: waits (%s)", why)
            notice(T(words))
        end
        return
    end
    o.t += dt
    if o.t < 0.8 then
        return
    end
    local parcel = if o.place.home then my_box else my_bag
    if not o.pay() then
        on_event("broke")
        return
    end
    if not parcel:held() then
        parcel:together()
        Give.start(parcel, me, function(took: number)
            log("instant: the %s is in your arms after %.1f s", parcel.kind.name, took)
        end, function(no: string)
            log("instant: no %s, %s: what was in it is on you", parcel.kind.name, no)
        end)
    end
    on_event("paid")
end

local function place_order()
    local place = basket.place
    if place == nil then
        return
    end
    local wish = Settings.get("rides")
    local ride = if place.home then "car" elseif wish ~= "any" then wish elseif place.pizza or math.random() < 0.5 then "scooter" else "car"
    local b = bill()
    local deal = b.deal
    send_order(place, basket_list(), b.total, cook_time(place, basket_count()), ride,
        { free = if deal ~= nil then deal.extra else nil, key = if deal ~= nil then deal.key else nil, deal = deal ~= nil and deal.on, spared = b.spared },
        Settings.get("delivery") == "instant")
    basket.place, basket.n = nil, {}
end


local function cancel_order(why: string)
    if order ~= nil or courier.stage ~= "idle" then
        courier:cancel(why)
        order = nil
        notice(T("Order cancelled. No charge."))
    end
end

-- For when a save that was loaded left things in a mess: no order, no bag, no box, and nothing in them. What is in the fridge stays.
local function clear_all(): boolean
    if game("mission") == true then
        return false
    end
    courier:cancel("all is cleared")
    order, free_hands = nil, nil
    Give.close()
    Grocer.clear()
    local _, food = bag_list()
    local things = food + Crate.count()
    local gone = my_bag:clear() + my_box:clear()
    table.clear(bag)
    if vise.storage.set("bag", bag) ~= true then
        log_once("the bag could not be kept")
    end
    Crate.box:clear()
    Crate.bag:clear()
    log("cleared: %d bags and boxes removed, %d things that were in them", gone, things)
    return true
end

-- The page ----------------------------------------------------------------------

local C = Look.now
local W, H = 512, 1024 -- the phone's screen, in its own points

local page = {
    open = false, view = "home", cat = 1, cat_x = 0, past = nil :: History.Past?, you_row = 1, place = nil :: Place?, row = 1, home_row = 1, menu_row = 1, dish = nil :: Dish?,
    scroll = 0, mark = 0, tall = 0, side = 0, wide = 0, slide = 0, fresh = true, releasing = false,
    sent = "", beat = 0, t = 0, copies = 0, told = false,
    word = nil :: string?, word_t = 0, -- a short message at the bottom
    last = 0, still = 0, held = 0, phone = nil :: number?, -- to know when to let go: see let_go_why
    sure = nil :: string?, jump = false, on_cats = false, -- you went up to the categories yourself
    wallet = 0, bank = 0, money_t = 0,
}
app_open = function(): boolean return page.open end

-- A button counts as let go only after a moment: once we have held it back from the phone, it reads as up until the game's next look at it.
local awake = 0 -- seconds the page has been read
local PADS = {
    up = { "DPAD_UP", "STICK_UP" }, down = { "DPAD_DOWN", "STICK_DOWN" }, left = { "DPAD_LEFT", "STICK_LEFT" }, right = { "DPAD_RIGHT", "STICK_RIGHT" },
    accept = { "A" }, back = { "B" }, alt = { "X" }, extra = { "Y" }, tab_left = { "LB" }, tab_right = { "RB" },
}
local function on_a_pad(action: string): boolean
    for _, name in ipairs(PADS[action] or {}) do
        if B.pad(name) then
            return true
        end
    end
    return false
end
do
    local use = Input.use_game_controls
    Input.use_game_controls = function(held, block)
        local slow = {}
        for action, down in pairs(held) do
            local last = -math.huge
            slow[action] = function(): boolean
                if down() or on_a_pad(action) then
                    last = awake
                end
                return awake - last < 0.06
            end
        end
        use(slow, block)
    end
end
G.install({ hooks = { blur = function() return true end } :: any, busy = function(): boolean return page.open end })
Input.bind("accept", { "RETURN", "SPACE" })
Input.bind("alt", {})
Input.bind("extra", {})
Input.bind("tab_left", {})
Input.bind("tab_right", {})

-- What the phone itself may read while our page covers it: held back each tick, after the page has read it. The game puts these actions
-- at zero for one frame only, then looks at the pad again: the page still sees each press.
local PHONE_NAV = {
    0x911CB09E, 0x4403F97F, 0xAD7FCC5B, 0x65F9EC5B, 0x43DBF61F, 0x308588E6,
    0x0DC15ADD, 0xB1DA5574, 0x1AF81D9E, 0x82A9B758, 0x37933367, 0x22A3B800,
    0xFBD7B3E6, 0xD596CFB0, 0x6319DB71, 0x05CA7C52, 0xA65EBAB4, 0xDEB34313, 0xC7B5340A, 0x156F7119, 0x3B24C470,
}
local function hold_phone_back()
    for _, h in ipairs(PHONE_NAV) do
        pcall(vise.native.call, "0xF863094301664992", "i32,u32,b->", 0, h, false)
    end
end

local TOKEN = 0x4541544D
local claimed = false
local function claim_phone(on: boolean)
    if on == claimed then
        return
    end
    local gui = vise.gameui
    if gui == nil or gui.phone == nil then
        return
    end
    local ok, done, why = pcall(gui.phone.overlay_set, TOKEN, on, "EatMe")
    if on and not (ok and done) then
        log_once("home screen not claimed: %s", tostring(if ok then why else done))
    end
    claimed = on
end

local function go(view: string, row: number) -- row 0: the one the view starts on
    page.view, page.row, page.on_cats = view, row, false
    page.fresh, page.slide, page.sure = true, 1, nil
end
local function say(words: string)
    page.word, page.word_t = words, 2.6
end

-- Which phone this is: another number each time the game fills its home screen. Nil when VISE does not say.
local function phone_number(): number?
    local ok, now = pcall(vise.gameui.phone.screen_state)
    return if ok and type(now) == "table" then now.home_fill_generation else nil
end

-- While the page is open it holds back buttons the game's menus use too, so it must never outlive the phone it is on. After a save is loaded
-- VISE still says the phone is out: what tells is that our page is no longer put on its screen.
local function let_go_why(dt: number): string?
    if not phone_open() then
        return "the phone was put away"
    elseif phone_number() ~= page.phone then
        return "it is another phone"
    end
    if screen.copies ~= page.last then
        page.last, page.still = screen.copies, 0
    else
        page.still += math.min(dt, 0.1) -- one long frame says nothing
    end
    if page.still > (if screen.copies ~= page.copies then 1.5 else 5) then
        return "the phone is not on the screen"
    end
    return nil
end

local function open_page(from: string)
    if not phone_open() then
        notice(T("Take your phone out first."))
        return
    end
    tell(1, "")
    if screen.version == 0 then
        notice(T("EatMe's screen plugin is missing."))
        log("eatme_screen.asi does not answer: is it in bin\\plugins?")
        return
    end
    waiting = nil
    sort_places()
    Doors.tell(PLACES)
    page.open, page.sent, page.beat, page.t, page.told, page.word = true, "", 0, 0, false, nil
    page.home_row, page.copies, page.cat, page.cat_x = 0, screen.copies, 1, 0
    go(if order ~= nil then "track" else "home", if order ~= nil then 1 else 0)
    page.slide = 0
    page.last, page.still, page.phone, page.held = screen.copies, 0, phone_number(), 0
    Input.settle()
    log("page opened (%s), screen plugin %d, state %d", from, screen.version, screen.state)
end

local function close_page(why: string)
    if not page.open then
        return
    end
    page.open, page.releasing, page.held = false, true, 0
    tell(3, "")
    claim_phone(false)
    log("page closed (%s) after %.1f s, copied %d times onto the phone, state %d", why, page.t, screen.copies - page.copies, screen.state)
end

-- Drawing: one line per piece, read by eatme_screen.asi --------------------------

local out: { string } = {}
local ox, oy, seen = 0, 0, 1 -- shift and opacity of what is drawn now

local function shade(color: number, alpha: number?): string
    return string.format("%06x%02x", color, math.floor(math.clamp((alpha or 1) * seen, 0, 1) * 255 + 0.5))
end
local function dark(color: number, k: number): number
    local r, g, b = color // 65536, color // 256 % 256, color % 256
    return math.floor(r * k) * 65536 + math.floor(g * k) * 256 + math.floor(b * k)
end
local function box(x: number, y: number, w: number, h: number, r: number, color: number, alpha: number?)
    table.insert(out, string.format("R\t%.1f\t%.1f\t%.1f\t%.1f\t%g\t%s", x + ox, y + oy, w, h, r, shade(color, alpha)))
end
local function ramp(x: number, y: number, w: number, h: number, r: number, top: number, low: number, a1: number?, a2: number?)
    table.insert(out, string.format("G\t%.1f\t%.1f\t%.1f\t%.1f\t%g\t%s\t%s", x + ox, y + oy, w, h, r, shade(top, a1), shade(low, a2)))
end
local function frame(x: number, y: number, w: number, h: number, r: number, thick: number, color: number)
    table.insert(out, string.format("O\t%.1f\t%.1f\t%.1f\t%.1f\t%g\t%g\t%s", x + ox, y + oy, w, h, r, thick, shade(color)))
end
local function disc(x: number, y: number, r: number, color: number, alpha: number?)
    table.insert(out, string.format("E\t%.1f\t%.1f\t%.1f\t%.1f\t%s", x + ox, y + oy, r, r, shade(color, alpha)))
end
local function stroke(x1: number, y1: number, x2: number, y2: number, thick: number, color: number)
    table.insert(out, string.format("L\t%.1f\t%.1f\t%.1f\t%.1f\t%g\t%s", x1 + ox, y1 + oy, x2 + ox, y2 + oy, thick, shade(color)))
end
local function text(words: string, x: number, y: number, size: number, weight: number, color: number, align: string?, max: number?, alpha: number?)
    table.insert(out, string.format("T\t%.1f\t%.1f\t%g\t%d\t%s\t%s\t%d\t%s", x + ox, y + oy, size, weight, align or "l",
        shade(color, alpha), max or 0, (string.gsub(words, "%c", " "))))
end
local function sheet(file: string, px: number, py: number, pw: number, ph: number, x: number, y: number, w: number, h: number, alpha: number?)
    table.insert(out, string.format("I\t" .. file .. "\t%.1f\t%.1f\t%.1f\t%.1f\t%.5f\t%.5f\t%.5f\t%.5f\t%.2f", x + ox, y + oy, w, h,
        px / 1024, py / 1024, (px + pw) / 1024, (py + ph) / 1024, (alpha or 1) * seen))
end
local function dish_art(n: number, x: number, y: number, size: number)
    if n > 200 then
        sheet("more.png", (n - 201) % 5 * 192 + 4, (n - 201) // 5 * 192 + 4, 184, 184, x, y, size, size)
    elseif n > 100 then
        sheet("food.png", (n - 101) % 5 * 192 + 4, (n - 101) // 5 * 192 + 4, 184, 184, x, y, size, size)
    else
        sheet("sheet.png", (n - 1) % 5 * 192 + 4, 272 + (n - 1) // 5 * 192 + 4, 184, 184, x, y, size, size)
    end
end
local function clip(x: number, y: number, w: number, h: number, r: number)
    table.insert(out, string.format("C\t%.1f\t%.1f\t%.1f\t%.1f\t%g", x + ox, y + oy, w, h, r))
end
local function unclip()
    table.insert(out, "P")
end

-- Every view is a list of lines you can pick; each draws itself and says what left and right do, if they do. The game shows A and B for its phone. ---

local SIDE = 22
local WIDE = W - SIDE * 2
type Row = {
    y: number, h: number, r: number, x: number?, w: number?, head: boolean?, draw: (number, boolean) -> (),
    enter: (() -> ())?, left: (() -> ())?, right: (() -> ())?,
}
type View = { rows: { Row }, start: number?, top: number, low: number, bottom: number, sides: { { string } }? }

local function thing(y: number, h: number, on: boolean, tint: number, art: number, name: string, about: string, wide: number)
    local side = h - 26
    box(SIDE, y, WIDE, h, 26, if on then C.card_on else C.card)
    box(SIDE + 14, y + 13, side, side, 22, tint)
    dish_art(art, SIDE + 14 + side * 0.08, y + 13 + side * 0.08, side * 0.84)
    text(name, SIDE + 32 + side, y + h / 2 - 34, if Words.long(name) > 19 then 22 else 25, 700, C.text, "l", wide)
    text(about, SIDE + 32 + side, y + h / 2 + 3, 19, 400, C.dim, "l", wide)
end

local function add(d: Dish)
    local place = page.place :: Place
    if place.home and not home_on() then
        say(T("Your home fridge is off. See Settings."))
        return
    end
    if not is_open(place) then
        say(why_closed(place))
        return
    end
    if basket.place ~= nil and basket.place ~= place and basket_count() > 0 then
        if page.sure ~= "swap" then
            page.sure = "swap"
            say(T("Your basket is {place}. Again to empty it.", { place = basket.place.name }))
            return
        end
        basket.n = {}
    end
    page.sure = nil
    local most = if place.home then MOST_BOX else MOST
    if basket_count() >= most then
        say(if place.home then T("The box is full. {n} things at most.", { n = most }) else T("One courier, two hands. {n} things at most.", { n = most }))
        return
    end
    page.word = nil
    basket.place = place
    basket.n[d.key] = (basket.n[d.key] or 0) + 1
end
local function less(d: Dish)
    local n = basket.n[d.key]
    if n ~= nil then
        basket.n[d.key] = if n > 1 then n - 1 else nil
    end
end
local function to_basket()
    if basket_count() > 0 then
        page.menu_row = if page.view == "menu" and page.place == basket.place then page.row else 1
        page.place = basket.place -- "back" goes to its menu, wherever you come from
        go("basket", #basket_list() + 1)
    else
        say(T("Your basket is empty. Like your stomach."))
    end
end

-- The commands of the page that are on the screen, by their words.
local sides: { [string]: Command.Command } = {}
local no_sides = false
-- The basket is one press away as soon as there is something in it.
local BASKET_FROM = { home = true, menu = true, you = true, bag = true, settings = true }
local function with_basket(): boolean
    return BASKET_FROM[page.view] == true and basket_count() > 0
end
local function basket_pressed(): boolean
    local c = sides[T("Basket")]
    return c ~= nil and Command.pressed(c)
end

local STATUS = {
    cook = { L("In the kitchen"), L("Somebody is washing their hands. Hopefully.") },
    hold = { L("On hold"), L("The kitchen waits until you are free.") },
    way = { L("On the way"), L("Running red lights for you.") },
    here = { L("At your door"), L("Look at your courier to take it.") },
    instant = { L("Ready"), L("Put your phone away, hands free.") },
}

local VIEWS: { [string]: () -> View } = {}

-- The round pictures of the categories; the picked one stays in sight.
local CAT_W, CAT_LIKED = 94, 2
local CAT_ROW = 2 -- the categories are the second line of the home page, after "You"
local RIDE = 40 -- seconds the courier is on the road, more or less
local function draw_cats(y: number)
    for i, c in ipairs(Menus.cats) do
        local x = SIDE + (i - 1) * CAT_W - page.cat_x
        if x > -CAT_W and x < W then
            local on = i == page.cat
            disc(x + 38, y + 38, 38, if on then C.mustard else C.card)
            if c[2] ~= nil then
                dish_art(c[2], x + 12, y + 12, 52)
            else
                text("♥", x + 38, y + 10, 42, 700, C.red, "c")
            end
            text(T(c[1]), x + 38, y + 82, 17, if on then 800 else 500, if on then C.text else C.dim, "c", CAT_W + 8)
        end
    end
end
local function turn_cat(by: number)
    page.cat = (page.cat - 1 + by) % #Menus.cats + 1
    page.row, page.sure = if page.on_cats then CAT_ROW else 0, nil -- on the categories, it stays there
    page.jump = true
end

local function deal_card(d: Deals.Deal, at: number, on: boolean)
    local head, small = Deals.words(d)
    ramp(SIDE, at, WIDE, 104, 26, if on then 0x38A655 else 0x2F9A48, 0x1B5B2B)
    dish_art(if d.kind == "off" then ART.percent else ART.gift, SIDE + 14, at + 12, 80)
    text(head, SIDE + 110, at + 10, 25, 800, C.on, "l", 345)
    text(if d.kind == "two" then T("{dish}, at {place}", { dish = small, place = d.place }) else d.place, SIDE + 110, at + 43, 19, 600, C.on, "l", 345, 0.9)
    local time = Clock.span(d.dies - Clock.now())
    text(if d.kind == "two" then T("{time} left", { time = time }) else T("{offer}, {time} left", { offer = small, time = time }), SIDE + 110, at + 69, 18, 400, C.on, "l", 345, 0.75)
end

function VIEWS.home(): View
    local rows: { Row } = {}
    if Settings.get("look") == "light" then
        sheet("logo_light.png", 0, 0, 1024, 1024, SIDE - 4, 66, 263, 72) -- the whole picture: the same, "Eat" in dark
    else
        sheet("sheet.png", 8, 16, 336, 92, SIDE - 4, 66, 263, 72)
    end
    text(T("Swallow your pride."), SIDE + 4, 140, 21, 400, C.dim)
    local whole = Whole.on()
    table.insert(rows, { y = 80, h = 50, r = 25, x = W - SIDE - 122, w = 122, draw = function(at, on)
        box(W - SIDE - 122, at, 122, 50, 25, if whole then C.mustard elseif on then C.card_on else C.card)
        dish_art(if whole then ART.whole else ART.receipt, W - SIDE - 112, at + 7, 36)
        text(T("You"), W - SIDE - 66, at + 10, 23, 800, if whole then C.ink else C.text)
    end,
    enter = function() go("you", 1) end })
    table.insert(rows, { y = 178, h = 88, r = 44, x = SIDE - 6 + (page.cat - 1) * CAT_W - page.cat_x, w = 88, head = true, draw = function(_, _) end,
        enter = function() page.row, page.on_cats = 0, false end }) -- around the picked one; "accept" goes down to the places
    draw_cats(184)
    local cat = Menus.cats[page.cat][1]
    local y = 308
    if order ~= nil then
        local o = order
        table.insert(rows, { y = y, h = 96, r = 26, draw = function(at, _)
            box(SIDE, at, WIDE, 96, 26, C.mustard)
            dish_art(if o.pay ~= nil then ART.bag elseif courier.ride == "car" then ART.car else ART.scooter, SIDE + 14, at + 6, 84)
            text(T(STATUS[o.status][1]), SIDE + 114, at + 15, 27, 800, C.ink, "l", 330)
            text(o.place.name, SIDE + 114, at + 52, 20, 600, C.ink, "l", 330, 0.75)
        end,
        enter = function() go("track", 1) end })
        y += 110
    end
    if page.cat == 1 then
        local function pile(name: string, about: string, n: number, enter: () -> ())
            if n <= 0 then
                return
            end
            table.insert(rows, { y = y, h = 84, r = 26, draw = function(at, on)
                box(SIDE, at, WIDE, 84, 26, if on then C.card_on else C.card)
                dish_art(ART.bag, SIDE + 14, at + 8, 68)
                text(name, SIDE + 98, at + 10, 26, 800, C.text)
                text(about, SIDE + 98, at + 45, 19, 400, C.dim)
                box(W - SIDE - 66, at + 22, 48, 40, 20, C.mustard)
                text(tostring(n), W - SIDE - 42, at + 26, 24, 800, C.ink, "c")
            end,
            enter = enter })
            y += 98
        end
        local _, all = bag_list()
        pile(T("Your bag"), T("Eat what you paid for."), all, function() go("bag", 1) end)
        pile(T("Your groceries"), T("They go in your fridge."), Crate.count(), function()
            say(if home_on() then T("Open your fridge: Put Away Groceries.") else T("Your home fridge is off. See Settings."))
        end)
        local deal = Deals.live()
        if deal ~= nil then
            table.insert(rows, { y = y, h = 104, r = 26, draw = function(at, on) deal_card(deal, at, on) end,
            enter = function()
                for _, p in ipairs(PLACES) do
                    if p.name == deal.place then
                        page.place, page.home_row = p, page.row
                        go("menu", 1)
                    end
                end
            end })
            y += 118
        end
    end
    local liked = page.cat == CAT_LIKED
    local part = nil :: boolean? -- which list: false near you, true farther away
    local function title(words: string)
        text(words, SIDE + 4, y - 4, 25, 700, C.text)
        y += 38
    end
    for _, p in ipairs(PLACES) do
        if page.cat ~= 1 and not (if liked then Favorites.has(p.name) else p.cats[cat]) then
            continue
        end
        local away = beyond(p) > 0
        if part ~= away then
            part = away
            title(if away then (if page.cat == 1 then T("Farther away") else T("{kind}, farther away", { kind = T(cat) }))
                elseif page.cat == 1 then T("Near you") elseif liked then T("Your favorites") else T("{kind} near you", { kind = T(cat) }))
        end
        local shut, fee = not is_open(p), delivery_fee(p) + far_fee(p)
        local wide = if shut then 110 elseif fee > 9 then 148 else 134
        table.insert(rows, { y = y, h = 142, r = 28, draw = function(at, _)
            ramp(SIDE, at, WIDE, 142, 28, p.tint, dark(p.tint, 0.55))
            clip(SIDE, at, WIDE, 142, 28)
            disc(W - 92, at + 74, 88, 0xFFFFFF, 0.07)
            dish_art(p.art, W - 158, at + 5, 132)
            unclip()
            text(p.name, SIDE + 22, at + (if #p.name > 17 then 17 else 14), if #p.name > 22 then 23 elseif #p.name > 17 then 26 else 30, 800, C.on, "l", 300)
            text(T(p.line), SIDE + 22, at + 53, 20, 400, C.on, "l", 285, 0.8)
            if shut then
                box(SIDE, at, WIDE, 142, 28, C.veil, 0.6)
                box(SIDE + 22, at + 92, wide, 34, 17, C.line)
                text(T("Closed"), SIDE + 22 + wide / 2, at + 94, 20, 700, C.text, "c", wide - 14)
            else
                box(SIDE + 22, at + 92, wide, 34, 17, if whole and fee == 0 then C.green else C.mustard)
                text(T("${fee} delivery", { fee = fee }), SIDE + 22 + wide / 2, at + 94, 20, 700, C.ink, "c")
            end
            local where = miles(p.far)
            if away and not shut and Settings.get("delivery") ~= "instant" then
                where ..= "  ·  " .. Clock.span(math.ceil((cook_time(p, 1) + RIDE) / 10) * 5) -- a second is half a minute of the game
            end
            text(where, SIDE + 36 + wide, at + 95, 19, 600, C.on, "l", if shut then 100 else 190, 0.8)
            if Favorites.has(p.name) then
                disc(W - SIDE - 32, at + 109, 18, C.bg, 0.6)
                text("♥", W - SIDE - 32, at + 93, 24, 700, C.red, "c")
            end
            if Deals.at(p.name) ~= nil then
                box(W - SIDE - 84, at + 12, 70, 30, 15, C.green)
                text(T("DEAL"), W - SIDE - 49, at + 15, 17, 900, C.ink, "c")
            end
        end,
        enter = function()
            page.place, page.home_row = p, page.row
            go("menu", 1)
        end })
        y += 156
    end
    if liked and part == nil then
        title(T("Your favorites"))
        text(T("None yet. It's not them, it's you."), SIDE + 4, y + 4, 21, 600, C.text, "l", 460)
        text(T("Open a place and press up: the heart."), SIDE + 4, y + 36, 20, 400, C.dim, "l", 460)
    end
    for _, w in ipairs(rows) do
        w.left, w.right = function() turn_cat(-1) end, function() turn_cat(1) end
    end
    return { rows = rows, start = CAT_ROW + 1, top = 66, low = 902, bottom = 940,
        sides = { { "← →", T("Category") } } }
end

function VIEWS.menu(): View
    local place = page.place :: Place
    local mine = basket.place == place
    ramp(-80, -80, W + 160, 390, 0, place.tint, dark(place.tint, 0.5))
    disc(W - 110, 176, 150, 0xFFFFFF, 0.07)
    dish_art(place.art, W - 232, 66, 214)
    -- A long name goes on two lines, cut at its last space.
    local first, last = string.match(place.name, "^(.+) (%S+)$")
    if #place.name > 11 and first ~= nil then
        local size = if #first > 13 then 32 else 40
        text(first, SIDE + 4, 88, size, 900, C.on, "l", 300)
        text(last :: string, SIDE + 4, 134, size, 900, C.on, "l", 300)
    else
        text(place.name, SIDE + 4, 132, 42, 900, C.on, "l", 300)
    end
    text(T(place.line), SIDE + 4, 190, 21, 400, C.on, "l", 280, 0.85)
    local tag = T(place.kind) .. "  ·  " .. miles(place.far)
    box(SIDE + 4, 232, 34 + Words.long(tag) * 9.4, 36, 18, 0x000000, 0.35)
    text(tag, SIDE + 21 + Words.long(tag) * 4.7, 235, 20, 700, C.on, "c")
    box(0, 290, W, 60, 30, C.bg)
    local rows: { Row } = {}
    local top, deal = 330, Deals.at(place.name)
    if not is_open(place) then
        box(SIDE, 316, WIDE, 52, 24, C.line)
        text(why_closed(place), W / 2, 328, 22, 700, C.text, "c", WIDE - 30)
        top = 392
    end
    if deal ~= nil then
        local y = top - 14
        local head, small = Deals.words(deal)
        box(SIDE, y, WIDE, 72, 24, 0x1F6B33)
        dish_art(if deal.kind == "off" then ART.percent else ART.gift, SIDE + 14, y + 8, 56)
        text(head, SIDE + 84, y + 5, 23, 800, C.on, "l", 370)
        text(small, SIDE + 84, y + 35, 19, 500, C.on, "l", 370, 0.85)
        top += 72
    end
    for i, d in ipairs(place.dishes) do
        table.insert(rows, { y = top + (i - 1) * 130, h = 116, r = 26, draw = function(at, on)
            thing(at, 116, on, place.tint, d.art, T(d.name), T(d.about), 262)
            text("$" .. d.price, W - SIDE - 20, at + 20, 28, 800, C.gold, "r")
            if deal ~= nil and deal.key == d.key and deal.kind ~= "off" then
                box(W - SIDE - 88, at + 64, 70, 30, 15, C.green)
                text(if deal.kind == "two" then T("2 for 1") else T("GIFT"), W - SIDE - 53, at + 67, 17, 800, C.ink, "c")
            end
            local n = if mine then basket.n[d.key] else nil
            if n then
                disc(SIDE + 100, at + 20, 17, C.mustard)
                text(tostring(n), SIDE + 100, at + 7, 21, 900, C.ink, "c")
            end
        end,
        enter = function() add(d) end,
        left = function()
            if mine then
                less(d)
            end
        end,
        right = to_basket })
    end
    -- The heart is up there, but the last of the lines: "up" from the first dish goes to it, and the dishes keep their numbers.
    table.insert(rows, { y = 208, h = 68, r = 34, x = W - SIDE - 68, w = 68, head = true, draw = function(at, _)
        local liked = Favorites.has(place.name)
        disc(W - SIDE - 34, at + 34, 34, C.bg, if liked then 0.9 else 0.6)
        text("♥", W - SIDE - 34, at + 7, 42, 700, if liked then C.red else C.dim, "c")
    end,
    enter = function()
        say(if Favorites.turn(place.name) then T("{place} is a favorite now.", { place = place.name }) else T("{place} is no longer a favorite.", { place = place.name }))
    end,
    right = to_basket })
    local picked = place.dishes[page.row]
    local take = mine and picked ~= nil and basket.n[picked.key] ~= nil
    return { rows = rows, top = 66, low = 856, bottom = 890,
        sides = if take then { { "←", T("Remove") } } else nil }
end

function VIEWS.basket(): View
    local place = basket.place
    local list, b = basket_list(), bill()
    text(T("Your basket"), SIDE + 4, 78, 42, 900, C.text)
    text(if place ~= nil then place.name else T("Nothing yet"), SIDE + 4, 130, 22, 400, C.dim)
    local rows: { Row } = {}
    local y = 178
    for _, e in ipairs(list) do
        table.insert(rows, { y = y, h = 92, r = 26, draw = function(at, on)
            thing(at, 92, on, (place :: Place).tint, e.dish.art, T(e.dish.name),
                if b.deal ~= nil and b.deal.key == e.dish.key then T("${price} each, 1 free", { price = e.dish.price }) else T("${price} each", { price = e.dish.price }), 230)
            text("-", W - SIDE - 118, at + 26, 30, 800, C.dim, "c")
            text(tostring(e.n), W - SIDE - 78, at + 27, 28, 800, C.text, "c")
            text("+", W - SIDE - 38, at + 26, 30, 800, C.dim, "c")
        end,
        enter = function() add(e.dish) end,
        right = function() add(e.dish) end,
        left = function() less(e.dish) end })
        y += 104
    end
    local deal = b.deal
    if deal ~= nil and deal.extra ~= nil then
        local gift = deal.extra
        box(SIDE, y, WIDE, 76, 26, 0x1F6B33)
        dish_art(gift.art, SIDE + 16, y + 8, 60)
        text(T(gift.name), SIDE + 92, y + 9, 23, 700, C.on, "l", 270)
        text(deal.word, SIDE + 92, y + 40, 18, 500, C.on, "l", 270, 0.85)
        text(T("FREE"), W - SIDE - 22, y + 21, 25, 900, C.on, "r")
        y += 88
    elseif deal ~= nil and deal.say ~= nil then
        box(SIDE, y, WIDE, 52, 26, 0x1F6B33)
        text(deal.say, W / 2, y + 13, 20, 700, C.on, "c", WIDE - 30)
        y += 64
    end
    local lines: { { any } } = { { T("Food"), b.food } }
    if deal ~= nil and deal.cut > 0 then
        table.insert(lines, { T("Deal, {offer}", { offer = deal.word }), -deal.cut })
    end
    local whole = Whole.on()
    table.insert(lines, { if whole then T("Delivery, EatMe Whole") else T("Delivery, {distance}", { distance = miles(if place ~= nil then place.far else 0) }), b.delivery })
    if b.far > 0 then
        table.insert(lines, { T("Long distance"), b.far })
    end
    table.insert(lines, { T("Service fee"), b.service })
    table.insert(lines, { T("Fee for the other fees"), b.fee })
    local deep = #lines * 34
    box(SIDE, y + 6, WIDE, deep + 100, 26, C.card)
    for i, l in ipairs(lines) do
        local at, n, good = y - 12 + i * 34, l[2] :: number, l[2] < 0 or whole and l[2] == 0
        text(l[1] :: string, SIDE + 22, at, 21, 400, if good then C.good else C.dim, "l", 340)
        text(if n < 0 then "-" .. dollars(-n) else dollars(n), W - SIDE - 22, at, 21, 600, if good then C.good else C.text, "r")
        if whole and n == 0 and b.spared > 0 then -- what it would have been
            local old = dollars(b.spared)
            text(old, W - SIDE - 62, at, 21, 400, C.dim, "r")
            stroke(W - SIDE - 62 - #old * 12, at + 15, W - SIDE - 60, at + 15, 2, C.dim)
        end
    end
    box(SIDE + 22, y + deep + 34, WIDE - 44, 2, 1, C.line)
    text(T("Total"), SIDE + 22, y + deep + 48, 28, 800, C.text)
    text(dollars(b.total), W - SIDE - 22, y + deep + 48, 28, 800, C.gold, "r")
    y += deep + 120
    local wallet = page.wallet >= b.total
    local can = wallet or page.bank >= b.total
    local shut = place ~= nil and not is_open(place)
    local money = { wallet = dollars(page.wallet), bank = dollars(page.bank) }
    text(if b.total == 0 then T("On the house. All of it.") elseif wallet then T("Pay at the door. Wallet: {wallet}", money)
        elseif can then T("Pay at the door. BuckMe: {bank}", money) else T("Wallet {wallet}, BuckMe {bank}", money), W / 2, y, 20, 400, C.dim, "c", 460)
    table.insert(rows, { y = y + 38, h = 76, r = 38, draw = function(at, _)
        box(SIDE, at, WIDE, 76, 38, if can and not shut then C.red else C.line)
        text(if shut then T("Closed") elseif can then T("Place order") else T("Card declined"), W / 2, at + 17, 29, 800, if can and not shut then C.on else C.text, "c")
    end,
    enter = function()
        if shut then
            say(why_closed(place :: Place))
        elseif not can then
            say(T("Money is also a side dish."))
        elseif order ~= nil then
            say(T("One order at a time."))
        elseif (place :: Place).home and not home_on() then
            say(T("Your home fridge is off. See Settings."))
        else
            place_order()
            go("track", 1)
        end
    end })
    return { rows = rows, top = 66, low = 916, bottom = 940,
        sides = if page.row <= #list then { { "←", T("Remove") } } else nil }
end

function VIEWS.track(): View
    local o = order
    local rows: { Row } = {}
    if o == nil then
        text(T("No order"), W / 2, 392, 44, 900, C.text, "c")
        text(T("Nobody is coming. Ever."), W / 2, 450, 22, 400, C.dim, "c", 460)
        return { rows = rows, top = 66, low = 902, bottom = 940 }
    end
    local s = STATUS[o.status]
    disc(W / 2, 216, 132, o.place.tint)
    dish_art(if o.status == "cook" or o.status == "hold" or o.pay ~= nil then o.place.art elseif courier.ride == "car" then ART.car else ART.scooter,
        W / 2 - 100, 116, 200)
    text(T(s[1]), W / 2, 366, 42, 900, C.text, "c")
    text(if o.status == "cook" and o.pay == nil and beyond(o.place) > 0 then T("It comes from far away. It takes longer.") else T(s[2]), W / 2, 420, 21, 400, C.dim, "c", 460)
    local step = if o.status == "here" or o.pay ~= nil then 3 elseif o.status == "way" then 2 else 1
    for i = 1, 3 do
        box(SIDE + (i - 1) * 159, 470, 150, 10, 5, if i <= step then C.gold else C.line)
    end
    box(SIDE, 506, WIDE, 84, 26, C.card)
    text(if o.pay ~= nil then T("Nobody") else o.name, SIDE + 22, 516, 26, 800, C.text)
    text(if o.pay ~= nil then T("Your courier. Very fast.") elseif courier.ride == "car" then T("Your courier, by car") else T("Your courier, by scooter"), SIDE + 22, 551, 19, 400, C.dim)
    text(if step > 1 and courier.distance ~= nil then miles(courier.distance) elseif o.pay ~= nil then miles(0) else "...", W - SIDE - 22, 528, 27, 800, C.gold, "r")
    box(SIDE, 604, WIDE, 176, 26, C.card)
    text(o.place.name, SIDE + 22, 616, 22, 700, C.text, "l", 420)
    local said = {}
    for _, e in ipairs(o.list) do
        local what = { n = e.n, dish = T(e.dish.name) }
        table.insert(said, if o.perks ~= nil and o.perks.key == e.dish.key then T("{n} x {dish}, 1 free", what) else T("{n} x {dish}", what))
    end
    if o.perks ~= nil and o.perks.free ~= nil then
        table.insert(said, 1, T("1 x {dish}, free", { dish = T(o.perks.free.name) }))
    end
    for i, words in ipairs(said) do
        local rest = i == 3 and #said > 3
        text(if rest then T("and {n} more", { n = #said - 2 }) else words, SIDE + 22, 648 + (i - 1) * 29, 20, 400, C.dim, "l", 420)
        if rest then
            break
        end
    end
    text(if o.total > 0 and o.pay ~= nil then T("Pay on arrival") elseif o.total > 0 then T("Pay at the door") else T("On the house"), SIDE + 22, 740, 21, 600, C.text)
    text(dollars(o.total), W - SIDE - 22, 736, 26, 800, C.gold, "r")
    table.insert(rows, { y = 800, h = 66, r = 33, draw = function(at, _)
        box(SIDE, at, WIDE, 66, 33, C.card)
        text(if page.sure == "cancel" then T("Sure? Press again") else T("Cancel order"), W / 2, at + 16, 24, 700, C.red, "c")
    end,
    enter = function()
        if page.sure == "cancel" then
            cancel_order("from the app")
            go("home", 0)
        else
            page.sure = "cancel"
        end
    end })
    return { rows = rows, top = 66, low = 902, bottom = 940 }
end

function VIEWS.bag(): View
    local list = bag_list()
    local rows: { Row } = {}
    text(T("Your bag"), SIDE + 4, 78, 42, 900, C.text)
    text(if #list > 0 then T("Pick one, then put your phone away.") else T("Nothing in here. Like your plans."), SIDE + 4, 130, 22, 400, C.dim, "l", 460)
    for i, e in ipairs(list) do
        table.insert(rows, { y = 184 + (i - 1) * 114, h = 102, r = 26, draw = function(at, on)
            thing(at, 102, on, C.line, e.dish.art, T(e.dish.name), T(e.dish.about), 270)
            text("x" .. e.n, W - SIDE - 20, at + 34, 27, 800, C.gold, "r")
        end,
        enter = function()
            page.dish = e.dish
            waiting = { dish = e.dish, away = 0, t = 0 }
            log("%s picked, waiting for the phone to be put away", e.dish.name)
            go("done", 1)
        end })
    end
    return { rows = rows, top = 66, low = 902, bottom = 940 }
end

function VIEWS.you(): View
    local rows: { Row } = {}
    local orders, spent = History.totals()
    text(T("You"), SIDE + 4, 78, 42, 900, C.text)
    text(if orders == 0 then T("No orders yet. Your fridge must be scary.")
        else N(orders, "{n} order. {total}, gone forever.", "{n} orders. {total}, gone forever.", { total = dollars(spent) }), SIDE + 4, 130, 22, 400, C.dim, "l", 460)
    local on = Whole.on()
    table.insert(rows, { y = 180, h = 214, r = 30, draw = function(at, _)
        ramp(SIDE, at, WIDE, 214, 30, 0xFFD45E, 0xE08A1B)
        dish_art(ART.whole, W - SIDE - 128, at + 8, 118)
        text("EatMe Whole", SIDE + 24, at + 16, 34, 900, C.ink, "l", 320)
        text(T("$0 delivery on every order."), SIDE + 24, at + 64, 21, 600, C.ink, "l", 320)
        text(T("The other fees stay. They're family."), SIDE + 24, at + 92, 19, 500, C.ink, "l", 330, 0.75)
        box(SIDE + 20, at + 138, WIDE - 40, 58, 29, if on then 0xFFF3D0 else C.red)
        local deal = { price = Whole.PRICE, days = Whole.DAYS, time = Whole.left(), total = dollars(Whole.saved()) }
        text(if on then (if Whole.saved() > 0 then T("On, {time} left. {total} saved.", deal) else T("On, {time} left.", deal))
            elseif page.sure == "whole" then T("Sure? Pay ${price} now", deal)
            else T("${price} for {days} days", deal), W / 2, at + 151, 23, 800, if on then C.ink else C.on, "c", WIDE - 60)
    end,
    enter = function()
        if on then
            say(T("Already on. {time} left.", { time = Whole.left() }))
        elseif all_free() then
            say(T("It's all free already. Keep your money."))
        elseif math.max(page.wallet, page.bank) < Whole.PRICE then
            say(T("Card declined. Stay half."))
        elseif page.sure ~= "whole" then
            page.sure = "whole"
        else
            page.sure = nil
            local from = Whole.buy()
            page.money_t = 0
            say(if from ~= nil then T("You are Whole now. ${price}, {from}.", { price = Whole.PRICE, from = T(from) }) else T("Card declined. Stay half."))
        end
    end })
    table.insert(rows, { y = 408, h = 80, r = 26, draw = function(at, lit)
        box(SIDE, at, WIDE, 80, 26, if lit then C.card_on else C.card)
        for i, k in ipairs({ 0.7, 0.3, 0.55 }) do
            local x, y = SIDE + 24, at + 6 + i * 17
            stroke(x, y, x + 44, y, 4, C.dim)
            disc(x + 44 * k, y, 7, C.gold)
        end
        text(T("Settings"), SIDE + 98, at + 9, 26, 800, C.text)
        text(T("Delivery, prices, deals, fridge."), SIDE + 98, at + 43, 19, 400, C.dim)
        text(">", W - SIDE - 26, at + 22, 28, 800, C.dim, "r")
    end,
    enter = function()
        page.you_row = 2
        go("settings", 1)
    end })
    text(T("Past orders"), SIDE + 4, 510, 25, 700, C.text)
    local list = History.list()
    if #list == 0 then
        text(T("They will show up here. They always do."), SIDE + 4, 550, 20, 400, C.dim, "l", 460)
    end
    for i, p in ipairs(list) do
        local place = nil :: Place?
        for _, q in ipairs(PLACES) do
            place = if q.name == p.place then q else place
        end
        local n = 0
        for _, e in ipairs(p.list) do
            n += e.n
        end
        table.insert(rows, { y = 552 + (i - 1) * 110, h = 98, r = 26, draw = function(at, lit)
            thing(at, 98, lit, if place ~= nil then place.tint else C.line, if place ~= nil then place.art else ART.bag, p.place,
                N(n, "{n} thing  ·  {when}", "{n} things  ·  {when}", { when = History.when(p) }), 260)
            text(dollars(p.total), W - SIDE - 20, at + 32, 26, 800, C.gold, "r")
        end,
        enter = function()
            page.past, page.you_row = p, page.row
            go("receipt", 1)
        end })
    end
    return { rows = rows, top = 66, low = 902, bottom = 940 }
end

-- Left and right change the one picked, at once. Enter too.
local ROW_1, ROW, ROW_H = 174, 90, 82
function VIEWS.settings(): View
    local rows: { Row } = {}
    text(T("Settings"), SIDE + 4, 78, 42, 900, C.text)
    text(T("Changed at once. No refunds on taste."), SIDE + 4, 130, 22, 400, C.dim, "l", 460)
    for i, s in ipairs(Settings.list) do
        local c = Settings.now(s)
        local about, idle = T(c.about), false
        if s.key == "rides" and Settings.get("delivery") == "instant" then
            about, idle = T("Nobody rides: delivery is instant."), true
        elseif s.key == "deals" and all_free() then
            about, idle = T("Nothing cheaper than free."), true
        elseif s.key == "shopping" and not home_on() then
            about, idle = T("Needs the home fridge."), true
        end
        table.insert(rows, { y = ROW_1 + (i - 1) * ROW, h = ROW_H, r = 24, draw = function(at, on)
            box(SIDE, at, WIDE, ROW_H, 24, if on then C.card_on else C.card)
            text(T(s.name), SIDE + 22, at + 8, 25, 700, C.text, "l", 215)
            local right = W - SIDE - 18
            text(">", right, at + 7, 26, 800, if on then C.text else C.dim, "r")
            text("<", right - 186, at + 7, 26, 800, if on then C.text else C.dim, "l")
            text(T(c.word), right - 93, at + 9, 23, 800, if idle then C.dim else C.gold, "c", 146)
            text(about, SIDE + 22, at + 45, 20, 400, C.dim, "l", 424)
        end,
        enter = function() Settings.turn(s, 1) end,
        left = function() Settings.turn(s, -1) end,
        right = function() Settings.turn(s, 1) end })
    end
    -- Two that throw things away: they ask first.
    local function throw(i: number, key: string, name: string, word: string, about: string, warns: string, act: () -> string)
        local sure = page.sure == key
        table.insert(rows, { y = ROW_1 + (#Settings.list + i - 1) * ROW, h = ROW_H, r = 24, draw = function(at, on)
            box(SIDE, at, WIDE, ROW_H, 24, if on then C.card_on else C.card)
            text(name, SIDE + 22, at + 8, 25, 700, C.text, "l", 215)
            box(W - SIDE - 166, at + 6, 148, 36, 18, if sure then C.red else C.line)
            text(if sure then T("Sure?") else word, W - SIDE - 92, at + 9, 22, 800, if sure then C.on else C.text, "c", 136)
            text(if sure then warns else about, SIDE + 22, at + 45, 20, 400, C.dim, "l", 424)
        end,
        enter = function()
            page.sure = if sure then nil else key
            if sure then
                say(act())
            end
        end })
    end
    throw(1, "clear", T("Bags and orders"), T("Clear all"), T("Stuck after a loaded save? Start clean."), T("Again: the food in them goes too."), function()
        return if clear_all() then T("All gone. Your fridge is untouched.") else T("Not during a mission.")
    end)
    throw(2, "empty", T("Fridge stock"), T("Clear fridge"), T("Throws out all you keep at home."), T("Again: all of it goes, no refunds."), Fridge.empty)
    return { rows = rows, top = 66, low = 902, bottom = 940,
        sides = if page.row > #Settings.list then nil else { { "← →", T("Change") } } }
end

-- Puts a past order back in the basket, at today's prices.
local function again(p: History.Past)
    for _, q in ipairs(PLACES) do
        if q.name == p.place then
            if not is_open(q) then
                say(why_closed(q))
                return
            end
            if basket_count() > 0 and page.sure ~= "again" then
                page.sure = "again"
                say(T("Your basket is not empty. Again to empty it."))
                return
            end
            local n, left = {}, if q.home then MOST_BOX else MOST
            for _, e in ipairs(p.list) do
                for _, d in ipairs(q.dishes) do
                    if (d.key == e.key or d.was == e.key) and left > 0 then
                        n[d.key] = math.min(e.n, left)
                        left -= n[d.key]
                    end
                end
            end
            if next(n) ~= nil then
                basket.place, basket.n = q, n
                page.place, page.menu_row, page.word = q, 1, nil
                go("basket", #basket_list() + 1)
                return
            end
        end
    end
    say(T("They don't make that any more."))
end

function VIEWS.receipt(): View
    local p = page.past :: History.Past
    local rows: { Row } = {}
    text(p.place, SIDE + 4, 78, if #p.place > 17 then 30 else 40, 900, C.text, "l", 460)
    text(T("Delivered. {when}.", { when = History.when(p) }), SIDE + 4, 130, 22, 400, C.dim)
    local deep = #p.list * 38 + (if p.spared > 0 then 38 else 0)
    box(SIDE, 184, WIDE, deep + 96, 26, C.card)
    local y = 200
    for _, e in ipairs(p.list) do
        local dish = BY_KEY[e.key]
        text(T("{n} x {dish}", { n = e.n, dish = if dish ~= nil then T(dish.name) else T("Something") }), SIDE + 22, y, 23, 500, C.text, "l", 420)
        y += 38
    end
    if p.spared > 0 then
        text(T("Delivery spared by EatMe Whole"), SIDE + 22, y, 20, 400, C.good, "l", 340)
        text(dollars(p.spared), W - SIDE - 22, y, 21, 600, C.good, "r")
        y += 38
    end
    box(SIDE + 22, y + 8, WIDE - 44, 2, 1, C.line)
    text(T("Total, with fees"), SIDE + 22, y + 24, 25, 800, C.text)
    text(dollars(p.total), W - SIDE - 22, y + 22, 28, 800, C.gold, "r")
    table.insert(rows, { y = y + 100, h = 76, r = 38, draw = function(at, _)
        box(SIDE, at, WIDE, 76, 38, C.red)
        text(T("Order again"), W / 2, at + 17, 29, 800, C.on, "c")
    end,
    enter = function() again(p) end })
    text(T("Today's prices. They only go one way."), W / 2, y + 190, 19, 400, C.dim, "c", 460)
    return { rows = rows, top = 66, low = 902, bottom = 940 }
end

function VIEWS.done(): View
    local dish = page.dish
    disc(W / 2, 330, 128, C.mustard)
    if dish ~= nil then
        dish_art(dish.art, W / 2 - 96, 234, 192)
        text(T(dish.name), W / 2, 490, 38, 900, C.text, "c", 470)
        text(T(dish.about), W / 2, 542, 22, 400, C.dim, "c", 460)
    end
    text(T("Put your phone away."), W / 2, 640, 28, 700, C.text, "c")
    text(T("Dinner is one second out."), W / 2, 682, 22, 400, C.dim, "c")
    return { rows = {}, top = 66, low = 902, bottom = 940 }
end

local BACK = { menu = "home", track = "home", bag = "home", you = "home", receipt = "you", settings = "you", basket = "menu" } -- not "done": see go_back
local function go_back()
    local to = BACK[page.view]
    if to == nil then
        close_page("back") -- a dish just picked stays picked: the key that puts the phone away is "back" too
    elseif to == "home" then
        go("home", if page.view == "menu" then page.home_row elseif page.view == "you" then 1 else 0)
    elseif to == "menu" then
        go("menu", page.menu_row)
    elseif to == "you" then
        go("you", page.you_row)
    end
end

-- The next line up or down. It stops at both ends. The heart of a menu is its last line, and is above the first.
local function step(v: View, row: number, by: number): number
    local n = #v.rows
    local up_there = n > 1 and v.rows[n].head == true
    if up_there and row == n then
        return if by > 0 then 1 else n
    elseif up_there and row == 1 and by < 0 then
        return n
    end
    return math.clamp(row + by, 1, if up_there then n - 1 else n)
end

local current = nil :: View?
local function drive_page()
    local v = current
    if v == nil or page.row < 1 then -- just opened: this page is not drawn yet, "current" is the one before
        return
    end
    local n = #v.rows
    if n > 0 then
        local by = (if Input.pressed("down") then 1 else 0) - (if Input.pressed("up") then 1 else 0)
        if by ~= 0 then
            page.sure = nil
        end
        page.row = step(v, math.clamp(page.row, 1, n), by)
        if by ~= 0 then
            page.on_cats = page.view == "home" and page.row == CAT_ROW
        end
        local row = v.rows[page.row]
        if Input.pressed("accept") then
            if row.enter ~= nil then
                row.enter()
            end
            return
        elseif Input.pressed("left") then
            if row.left ~= nil then
                row.left()
            end
        elseif Input.pressed("right") then
            if row.right ~= nil then
                row.right()
            end
        end
        if page.view == "basket" and basket_count() == 0 then
            go("menu", page.menu_row)
            return
        end
    end
    if with_basket() and (Input.pressed("extra") or basket_pressed()) then
        to_basket()
    elseif Input.pressed("back") then
        go_back()
    end
end

local function status_bar()
    local ink = if page.view == "menu" and page.scroll < 250 then C.on else C.text -- over the colors of the place
    local h, m = game("hours"), game("minutes")
    if type(h) == "number" and type(m) == "number" then
        text(Words.clock(h, m), SIDE + 12, 17, 23, 700, ink)
    end
    for i = 1, 4 do
        box(W - 112 + i * 9, 42 - i * 5, 6, i * 5, 2, ink)
    end
    frame(W - 64, 23, 34, 18, 6, 2, ink)
    box(W - 60, 27, 22, 10, 3, ink)
    box(W - 28, 29, 3, 7, 1.5, ink)
end

local function key_hint(key: string, word: string, x: number): number
    local wide, words = 20 + #string.gsub(key, "[\128-\191]", "") * 10, Words.long(word) * 10 + 6
    box(x, 966, wide, 32, 9, C.line)
    text(key, x + wide / 2, 969, 18, 700, C.text, "c")
    text(word, x + wide + 8, 969, 19, 400, C.dim)
    return x + wide + words + 16
end

-- What left, right and the basket button do, as the game's own commands. False when it makes none: the page then writes them itself.
local function drop_sides()
    for word, c in pairs(sides) do
        Command.remove(c)
        sides[word] = nil
    end
end
local function show_sides(list: { { string } }): boolean
    if no_sides then
        return false
    end
    local wanted = {}
    for _, k in ipairs(list) do
        wanted[k[2]] = true
    end
    for word, c in pairs(sides) do
        if not wanted[word] or not Command.exists(c) then
            Command.remove(c)
            sides[word] = nil
        end
    end
    for _, k in ipairs(list) do
        if sides[k[2]] == nil then
            local left, right = string.find(k[1], "←", 1, true) ~= nil, string.find(k[1], "→", 1, true) ~= nil
            local c, why = Command.show(k[2], if left then Command.LEFT else Command.Y, if left and right then Command.RIGHT else nil)
            if c == nil then
                log("page: no command (%s)", tostring(why))
                no_sides = true -- until the page is opened again
                drop_sides()
                return false
            end
            sides[k[2]] = c
        end
    end
    return true
end

local function glide(from: number, to: number, dt: number): number
    local v = from + (to - from) * (1 - math.exp(-dt * 17))
    return if math.abs(to - v) < 0.4 then to else v
end

local function draw_page(dt: number): string
    table.clear(out)
    table.insert(out, string.format("B\t%06xff", C.bg))
    page.money_t -= dt
    if page.money_t <= 0 then
        page.money_t = 1
        page.wallet, page.bank = B.money()
        Doors.forget()
    end
    page.slide = if page.slide > 0.01 then page.slide * math.exp(-dt * 13) else 0
    local fresh = page.fresh
    -- The view draws its top at once and gives its lines; the page keeps the picked line on screen.
    ox, oy, seen = page.slide * 70, if fresh then 0 else -page.scroll, 1 - page.slide * 0.9
    local v = VIEWS[page.view]()
    local hints = table.clone(v.sides or {})
    if with_basket() then
        table.insert(hints, { if Input.device() == "pad" then Input.name("extra") else "", T("Basket") })
    end
    local by_game = show_sides(hints)
    if by_game and page.view ~= "menu" then -- their room is for the list; the basket stays at the bottom of a menu
        v.low, v.bottom = v.low + 56, v.bottom + 56
    end
    local n = #v.rows
    if page.row < 1 then
        page.row = v.start or 1
    end
    page.row = math.clamp(page.row, 1, math.max(n, 1))
    local row = v.rows[page.row]
    local scroll, mark, tall, side, wide = 0, 0, 0, SIDE, WIDE
    if row ~= nil then
        mark, tall, side, wide = row.y, row.h, row.x or SIDE, row.w or WIDE
        scroll = if fresh or page.jump or row.head or page.row <= (v.start or 1) then 0 else page.scroll
        scroll = math.max(math.min(scroll, mark - v.top), mark + tall + 14 - v.low, 0)
    end
    if fresh then
        page.scroll, page.mark, page.tall, page.side, page.wide, page.fresh = scroll, mark, tall, side, wide, false
        if scroll > 0 then -- drawn too high: once more, at the right place
            table.clear(out)
            table.insert(out, string.format("B\t%06xff", C.bg))
            oy = -scroll
            local low, bottom = v.low, v.bottom
            v = VIEWS[page.view]()
            v.low, v.bottom = low, bottom
        end
    end
    for i, r in ipairs(v.rows) do
        if r.y + r.h + oy > 0 and r.y + oy < H then
            r.draw(r.y, i == page.row)
        end
    end
    page.jump = false
    if not fresh then
        page.scroll, page.mark, page.tall = glide(page.scroll, scroll, dt), glide(page.mark, mark, dt), glide(page.tall, tall, dt)
        page.side, page.wide = glide(page.side, side, dt), glide(page.wide, wide, dt)
    end
    local far_right = #Menus.cats * CAT_W - WIDE - (CAT_W - 76)
    page.cat_x = glide(page.cat_x, math.clamp((page.cat - 0.5) * CAT_W - WIDE / 2, 0, math.max(far_right, 0)), dt)
    if row ~= nil then
        local pale = row.r > 30 or page.view == "you" and page.row == 1 or page.view == "home" and (page.row <= CAT_ROW or order ~= nil and page.row == CAT_ROW + 1)
        frame(page.side, page.mark, page.wide, page.tall, math.min(row.r, page.tall / 2), 5, if pale then C.text else C.mark)
    end
    current = v
    ox, oy, seen = 0, 0, 1
    -- Over the list: the phone's top line, and the bottom with what left and right do.
    if page.view ~= "menu" then
        box(0, 0, W, 58, 0, C.bg)
        ramp(0, 58, W, 26, 0, C.bg, C.bg, if page.scroll > 1 then 1 else 0, 0)
    end
    status_bar()
    ramp(0, v.bottom - 60, W, 60, 0, C.bg, C.bg, 0, 1)
    box(0, v.bottom, W, H - v.bottom, 0, C.bg)
    if page.view == "menu" then
        local count = basket_count()
        local mine = count > 0 and basket.place == page.place
        box(SIDE, 874, WIDE, 70, 35, if count > 0 then C.red else C.card)
        if count > 0 then
            text(if mine then T("Basket") else T("Basket ({place})", { place = (basket.place :: Place).name }), SIDE + 34, 887, if mine then 28 else 22, 800, C.on, "l", 300)
            text(count .. "  ·  " .. dollars(bill().food), W - SIDE - 34, 887, 28, 800, C.on, "r")
        else
            text(T("Pick something. Anything."), W / 2, 891, 23, 600, C.dim, "c")
        end
    end
    if page.word ~= nil then
        page.word_t -= dt
        local a = math.clamp(page.word_t * 4, 0, 1)
        if page.word_t <= 0 then
            page.word = nil
        else
            box(SIDE, 874, WIDE, 70, 24, C.text, a)
            text(page.word, W / 2, 893, 20, 700, C.word, "c", WIDE - 24, a)
        end
    end
    if not by_game then
        local x = SIDE
        for _, k in ipairs(hints) do
            if k[1] ~= "" then -- no key of its own on a keyboard
                x = key_hint(k[1], k[2], x)
            end
        end
    end
    return table.concat(out, "\n") .. "\n"
end

-- Sends the page when it changed, and says "still here" twice a second (the plugin gives the screen back when we go silent).
local function show_page(dt: number)
    local words = draw_page(dt)
    page.t += dt
    page.beat += dt
    if words ~= page.sent then
        page.sent, page.beat = words, 0
        tell(2, words)
    elseif page.beat > 0.5 then
        page.beat = 0
        tell(1, "")
    end
    if not page.told and page.t > 3 then
        page.told = true
        log("after 3 s: copied %d times onto the phone, state %d", screen.copies - page.copies, screen.state)
        if screen.copies == page.copies then
            notice(T("EatMe can't find your phone's screen. (see eatme_screen.log)"))
        end
    end
end

-- The tile ----------------------------------------------------------------------

local tile = nil :: number?
local tile_wait = 0
local function tend_tile(dt: number)
    local gui = vise.gameui
    if gui == nil or gui.phone == nil or not gui.available() then
        return
    end
    if tile == nil then
        tile_wait -= dt
        if tile_wait > 0 then
            return
        end
        tile_wait = 1
        local ok, key, why = pcall(gui.picture_load, "eatme/icon.png", "eatme_icon")
        if not ok or type(key) ~= "string" then
            log_once("icon not loaded: %s", tostring(if ok then why else key))
            return
        end
        local ok2, id, why2 = pcall(gui.phone.app_add, "eatme", "EatMe", key)
        if ok2 and type(id) == "number" then
            tile = id
            log("tile added (id %d)", id)
        else
            log_once("tile not added yet: %s", tostring(if ok2 then why2 else id))
        end
        return
    end
    local ok, hit = pcall(gui.phone.app_poll, tile)
    if ok and hit == tile and not page.open then
        open_page("tile")
    end
end

-- Every frame -------------------------------------------------------------------

local function eat_next()
    if meal ~= nil then
        one_at_a_time()
        return
    elseif free_hands ~= nil then
        return -- on its way
    elseif phone_open() then
        notice(T("Put your phone away first."))
        return
    end
    local list = bag_list()
    if #list == 0 and (Crate.bag:count() > 0 or Grocer.open()) then
        notice(if Grocer.open() then T("Your bag is empty. The shelves are right there.") else T("Nothing to eat in there. It goes in your fridge first."))
    elseif #list == 0 then
        notice(T("Your bag is empty. Open EatMe on your phone."))
        bag_in_arms("empty")
    else
        serve(list[1].dish)
    end
end

-- A new deal says so once, like the real apps, but only when you are free to read it.
local deal_wait = 0
local function tend_deals(dt: number)
    deal_wait -= dt
    if deal_wait > 0 then
        return
    end
    deal_wait = 5
    if player() ~= nil and game("mission") ~= true and Deals.tick(PLACES) then
        notice(Deals.news(Deals.live() :: Deals.Deal))
    end
end

Grocer.busy = function(): boolean
    return meal ~= nil or free_hands ~= nil or page.open or phone_open()
end

-- Without the keyboard: the game's prompt, on the bag or on what you eat. Never while the same button is wanted for something else of ours.
local EAT, THROW = L("EAT"), L("THROW AWAY")
Hands.offer = function(): (string?, any, boolean?)
    local me, m = player(), meal
    local no = if me == nil or page.open or phone_open() then "phone" elseif Give.busy() then "courier" elseif free_hands ~= nil or waiting ~= nil then "next dish"
        elseif Grocer.in_store() or Fridge.stocking() then "store or fridge" elseif order ~= nil and order.status == "here" then "order here"
        elseif game("mission") == true then "mission" elseif game("is_dead", me) ~= false or game("in_water", me) == true then "dead or in water"
        elseif game("in_vehicle", me, true, false, false) ~= false then "in a vehicle" else nil
    if no ~= nil then
        if m ~= nil then
            log_once("hands: nothing offered while you eat (%s)", no)
        end
        return nil, nil
    elseif m ~= nil then
        if m.seen and m.stop == nil and m.t > 1 then
            local prop = game("meal_prop", me, 0)
            return T(THROW), if prop ~= nil and vise.native.handle_valid(prop) then prop else me, true -- some dishes have no prop
        end
    elseif #bag_list() > 0 and Crate.bag:count() == 0 and my_bag:place() == "arms" then -- with groceries in it, it goes to the fridge
        return T(EAT), my_bag.gift.it
    end
    return nil, nil
end
Hands.taken = function(what: string)
    if what == T(THROW) then
        throw_meal()
    else
        eat_next()
    end
end

local function tick(dt: number)
    G.next_tick()
    Words.tick(dt)
    Hands.tick(dt)
    Clock.tick(dt)
    tend_deals(dt)
    Give.tick(dt)
    Fridge.tick(dt)
    tend_fridge(dt)
    tend_tile(dt)

    if vise.input.just_pressed(KEY_EAT) and not vise.input.is_down("ALT") then -- Alt+F4 closes the game, it does not eat
        if not vise.input.is_down("SHIFT") then
            eat_next()
        elseif meal ~= nil then
            throw_meal()
        elseif not my_bag:down() and not my_box:down() then
            notice(T("No bag in your arms."))
        end
    end
    watch_meal(dt)
    courier:tick(dt)
    tend_instant(dt)
    Grocer.tick(dt)
    local free = free_hands
    if free ~= nil then
        free.t += dt
        if free.t > 0.7 then
            free_hands = nil
            serve(free.dish)
        end
    end

    -- A dish picked in the phone is served one second after it is put away.
    local wait = waiting
    if wait ~= nil then
        wait.t += dt
        wait.away = if phone_open() then 0 else wait.away + dt
        if wait.away > 1 then
            waiting = nil
            if bag[wait.dish.key] ~= nil then
                serve(wait.dish)
            end
        elseif wait.t > 60 then
            waiting = nil
            log("%s forgotten: the phone stayed out", wait.dish.name)
        end
    end

    if page.open or page.releasing then
        awake += dt
        B.read_pads()
        Input.poll(dt)
        local why = if page.open then let_go_why(dt) else nil
        if why ~= nil then
            close_page(why)
        end
    end
    if page.open then
        drive_page()
    end
    if page.open or page.releasing then
        hold_phone_back() -- also until the closing key is let go
    end
    if page.releasing then
        local down = false
        for _, a in ipairs({ "accept", "back", "up", "down", "left", "right" }) do
            down = down or Input.held(a)
        end
        page.held += dt
        page.releasing = down and page.held < 3 -- a button that never comes up is not one
    end
    claim_phone(page.open)
    if page.open then
        show_page(dt)
    else
        no_sides = false
        drop_sides()
    end
end

vise.on_tick(function(dt: number)
    if not vise.native.available() then
        return
    end
    local ok, err = pcall(tick, dt)
    if not ok then
        log_once("error: %s", tostring(err))
    end
end)

vise.on_unload(function(reason: string)
    if reason == "shutdown" then
        return
    end
    if page.open then
        pcall(tell, 3, "")
    end
    pcall(drop_sides)
    pcall(Clock.save)
    pcall(Grocer.close)
    pcall(Give.close)
    pcall(Hands.close)
    courier:close()
    pcall(Fridge.close)
    claim_phone(false)
    if tile ~= nil then
        pcall(vise.gameui.phone.app_remove, tile)
    end
end)

do
    local _, all = bag_list()
    log("EatMe 1.1.0 loaded: %d places, %d in the bag, %d in the box, %d in the fridge kept by the mod. %s eats",
        #PLACES, all, Crate.count(), Crate.cold:count(), KEY_EAT)
end
