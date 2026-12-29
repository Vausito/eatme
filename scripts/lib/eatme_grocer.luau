-- EatMe: your own shopping. In a store, take a bag at the till; with it on your arm, the shelves say "in the bag" instead of "in the hand".
-- That is the game's own way: its shopping missions put one mark on the shelves and fridges that sell, and the buttons, the prices, the
-- money and the move into the bag are then the game's. Here: the same mark, only near you, only with your bag on your arm, and the count of
-- what went in it. A second mark is the one those missions' articles have: with it, the hand goes to the bag by itself, but only for some
-- articles. Open shelves are therefore told which move to use, the way the game's scripts do it. Behind a door the game keeps its own move,
-- which opens it; then, as for a pack, the hand that holds the article is brought to the bag (eatme_arm). (The store's own script does it for a condition only those two missions turn on: that condition is left alone.)

local B = require("eatme_base")
local Prompt = require("prompt_helpers")
local Crate = require("eatme_crate")
local Goods = require("eatme_goods")
local Arm = require("eatme_arm")
local Give = require("eatme_give")
local Words = require("eatme_words")
local T = Words.t
local game, log, notice = B.game, B.log, B.notice

local Grocer = {}

-- Said by the main file.
Grocer.parcel = nil :: any -- your bag
Grocer.busy = function(): boolean return false end -- eating, the page is open...
Grocer.count = function(): number return 0 end -- all that is in the bag
Grocer.on = function(): boolean return true end -- off: the stores are the game's
Grocer.food = function(_key: string) end -- hot food, to eat: it goes with what the couriers bring

local RIGHT_HAND = 0xE4B1CF68
local MARK = 2 ^ 45 -- "goes in the shopping bag" (the store's script, 0x52D15)
local STOW = 2 ^ 16 -- the hand puts it away once taken: the move 7CA6D458 both shopping missions wait for
local INTO_BAG, PICK_UP = 0x7CA6D458, 2 -- that move, and the use of a shelf it is for
local HOLD, SLOW = 0.3, 2 -- s in the hand once the game is done, or once the hand is quiet; s when neither ever comes
local QUIET, OUT = 0.03, 0.6 -- m in one step: a quiet hand; s: before that it may still be on the shelf
local RIM = 0.31 -- m: how tall the bag is, from its foot
local ABOVE, ABOVE_PACK = 0.08, 0.15 -- m: the hand over its opening; a pack hangs lower from the hand
local SURE = 2.5 -- s after the money and the shelf, with nothing in the hand: it went in the bag
local OBJECTS = 3
local LOOK, REACH, TILL = 4.5, 3.5, 3.5 -- m: looking for a store; shelves marked; a till that offers a bag
local STAY = 25 -- s after the last shelf seen, you are still in the store
local FILL_GROUP, FILL = 0x2DEEFADD, 0x6C041910 -- how full the bag looks, as in motelshoppinglist 0xEA7C
local FULL = { 0.3, 0.4, 0.5, 0.7, 0.8 }

local function low(name: string): number
    return tonumber(string.sub(tostring(vise.mm3_64(name)), -8), 16) :: number
end
local TILLS, SHELVES, CUPS = {} :: { [number]: string }, {} :: { [number]: boolean }, {} :: { [number]: boolean }
for _, name in { "till_01a", "till_01b", "till_02a", "till_02b", "till_03a", "till_04a", "self_service_till_01a" } do
    TILLS[low("prop_am_" .. name)] = name
end
for _, name in { "wall_fridge_combo_03a", "wall_fridge_combo_03b", "wall_fridge_combo_03c", "wall_fridge_combo_04a", "wall_fridge_combo_04a_door",
    "shelf_1m_grocery_01a", "shelf_1m_snacks_01a", "shelf_1m_gas_01a", "shelf_1m_cashier_01a", "shelf_1m_cashier_01b", "shelf_wireframe_fruit_01a",
    "conv_fridge_01a", "conv_fridge_01b", "conv_fridge_01c", "conv_fridge_01d", "conv_fridge_02a", "conv_fridge_02b", "chiller_drinks_01a",
    "chiller_snacks_01a", "shelf_2m_grocery_01a", "shelf_2m_grocery_01b", "shelf_2m_grocery_01c", "conv_crisps_rack_01a", "conv_crisps_rack_01b",
    "grocery_row_drinks_healthy_01a", "grocery_row_energycans_01a", "grocery_row_sodacans_01a", "grocery_row_sodabottle_01a",
    "grocery_row_01a", "bread_row_01a", "cereal_box_row_01a", "candy_disp_01a", "candy_disp_01b", "candy_disp_02a", "grocery_chips_display_01a",
    "grocery_chips_display_02a", "grocery_chips_display_02b", "grocery_chips_display_02c", "grocery_protein_bars_row_01a", "grocery_protein_bars_row_01b" } do
    SHELVES[low("prop_am_" .. name)] = true
end

-- A cup is for the hand, not for a bag: these keep the game's own way.
for _, name in { "coffee_machine_01a", "coffee_machine_02a", "coffee_machine_02b", "coffee_machine_03a", "vending_coffee_01a", "dispenser_juice_01a",
    "drink_dispenser_bigchug_01a", "drink_dispenser_slushsquatch_01a", "drink_slushy_bigchug_01a", "drinks_dispenser_01a", "drinks_dispenser_02a",
    "drinks_dispenser_03a", "drinks_dispenser_04a", "drinks_dispenser_247_01a", "drinks_dispenser_hotel_01b" } do
    CUPS[low("prop_am_" .. name)] = true
end

-- Open shelves (no door in the game's own move): the hand can go from there straight to the bag.
local OPEN = {} :: { [number]: boolean }
for _, name in { "shelf_fruit_02a", "shelf_wireframe_fruit_01a", "grocery_chips_display_02b", "grocery_chips_display_02c", "snack_chips_bocadillos_row_01a",
    "snack_candy_bar_box_candybox_01a", "crisp_row_01a", "proteinbar_egochaser_pack_01a", "candy_disp_01b", "candy_disp_02a", "snack_candy_bar_box_mrite_01a",
    "sweet_disp_01a", "conv_crisp_shelf_01a", "snacks_chips_quads_row_01a", "grocery_row_drinks_healthy_01a", "water_raine_row_01b",
    "grocery_row_energycans_01a", "grocery_row_energycans_01b", "grocery_row_energycans_02a", "grocery_protein_bars_row_01a", "grocery_protein_bars_row_01b",
    "grocery_row_sandwich_01a", "grocery_row_sandwich_01b", "grocery_row_sandwich_02a" } do
    OPEN[low("prop_am_" .. name)] = true
end

-- These have the second mark by themselves: it is left alone.
local MACHINES = {} :: { [number]: boolean }
for _, name in { "gym_vending_machine_01a", "vending_cigarettes_01a", "vending_fridge_01a", "vending_fridge_01b", "vending_snacks_01a",
    "vending_soda_01a", "vending_soda_02a", "vending_water_01a" } do
    MACHINES[low("prop_am_" .. name)] = true
end

type Near = { item: number?, seen: number, marked: boolean, cup: boolean, mark: number, open: boolean, model: number }
type Pick = { it: any, item: number, t: number, still: number, letting: number?, state: number, arm: boolean, seen: B.Spot? }
local now = {
    clock = 0, look = 0, scan = 0, hands = 0, store = -math.huge, till = nil :: any, prompt = nil :: number?, prompt_on = nil :: any,
    making = false, near = {} :: { [any]: Near }, pick = nil :: Pick?, gone = nil :: { item: number, at: number }?, late = nil :: { it: any, item: number, at: number }?, money = nil :: number?,
    spent = 0, spent_at = -math.huge, off = false, other = -math.huge, fresh = false, shopping = false, filled = -1, count = 0, told = false,
}

local function alive(e: any): boolean
    return e ~= nil and vise.native.handle_valid(e) and game("exists", e) == true
end

local function around(at: B.Spot, far: number, most: number, what: (any) -> ()): number
    local set = game("set_new", true)
    if type(set) ~= "number" or set == 0 then
        return 0
    end
    local n = game("set_near", at.x, at.y, at.z, far, set, OBJECTS)
    local all = if type(n) == "number" then n else 0
    for i = 0, math.min(all, most) - 1 do
        local thing = game("set_item", i, set)
        local entity = if type(thing) == "number" then game("set_entity", thing) else nil
        if entity ~= nil and vise.native.handle_valid(entity) then
            what(entity)
        end
    end
    game("set_free", set)
    return all
end

-- Which article of a store this object is, or nil.
local function article(entity: any): number?
    local item = game("item_of", entity)
    if type(item) == "number" and Goods.of[item] ~= nil then
        return item
    end
    return Goods.by_model[game("model_of", entity) or 0]
end

function Grocer.in_store(): boolean
    return now.clock - now.store < STAY
end
-- An empty bag is kept as long as you may still put something in it.
function Grocer.open(): boolean
    return now.making or (now.fresh and Grocer.in_store())
end

-- The store -------------------------------------------------------------------------

-- For the log: what stands around you, by model, so that a till this file does not know can be found in the log.
function Grocer.describe()
    local me = B.player()
    local at = if me ~= nil then B.where(me) else nil
    if at == nil then
        return
    end
    local models: { [number]: number } = {}
    local all = around(at, LOOK, 400, function(e)
        local m = game("model_of", e) or 0
        models[m] = (models[m] or 0) + 1
    end)
    local list = {}
    for m, n in models do
        table.insert(list, string.format("%08X%s%s", m, if TILLS[m] then "=till" elseif SHELVES[m] then "=shelf" elseif Goods.by_model[m] then "=goods" else "",
            if n > 1 then "x" .. n else ""))
    end
    table.sort(list)
    log("store: %d objects within %.1f m of %.0f, %.0f, %d models", all, LOOK, at.x, at.y, #list)
    for i = 1, math.min(#list, 96), 16 do
        log("store: %s", table.concat(list, " ", i, math.min(i + 15, #list)))
    end
end

local function look(at: B.Spot)
    local found, till, best, goods = false, nil, TILL, 0
    around(at, LOOK, 400, function(e)
        local m = game("model_of", e) or 0
        if SHELVES[m] then
            found = true
            goods += 1
        elseif TILLS[m] ~= nil then
            local it = B.where(e)
            local d = if it ~= nil then B.apart(at, it) else 99
            if d < best then
                till, best = e, d
            end
        end
    end)
    if found then
        if not Grocer.in_store() then
            log("store: you are in one (%d shelves near, till: %s)", goods, tostring(till ~= nil))
            Grocer.describe()
        end
        now.store = now.clock
    end
    now.till = till
end

-- The bag ---------------------------------------------------------------------------

-- Why no bag can be offered now, or nil.
local function not_now(me: any): string?
    return if Give.busy() then "a delivery" elseif Grocer.busy() then "you eat, or your phone is out" elseif game("mission") == true then "a mission"
        elseif game("is_dead", me) ~= false then "dead" elseif game("in_vehicle", me, true, false, false) ~= false then "in a vehicle"
        elseif game("in_water", me) == true then "in water" elseif game("carrying", me) == true then "you carry something"
        elseif game("running", me, false) ~= false then "you run" else nil
end
local function hands_free(me: any): boolean
    return not_now(me) == nil
end

-- For the log only: you hold something from a store, and this file sees no store, or offers no bag. A few times, not more.
local told_why: { [string]: boolean } = {}
local whys = 0
local function explain(me: any)
    local thing = if whys < 6 then game("first_carried", me) else nil
    if thing == nil or not alive(thing) or article(thing) == nil then
        return
    end
    local why = if not Grocer.on() then "turned off in the settings" elseif not Grocer.in_store() then "no shelf known here"
        elseif now.till == nil then "no till known near you" else nil
    local also = not_now(me)
    if also ~= nil then
        why = (if why ~= nil then why .. ", " else "") .. also
    end
    if why ~= nil and not told_why[why] then
        told_why[why] = true
        whys += 1
        log("store: you hold %08X from a store, no bag is offered (%s)", game("model_of", thing) or 0, why)
        Grocer.describe()
    end
end

local function drop_prompt()
    if now.prompt ~= nil then
        Prompt.remove(now.prompt)
        now.prompt, now.prompt_on = nil, nil
    end
end
local function offer(me: any)
    local till = now.till
    if till == nil or not alive(till) or not Grocer.in_store() or not hands_free(me) then
        drop_prompt()
        return
    end
    if now.prompt ~= nil and (now.prompt_on ~= till or not Prompt.exists(now.prompt)) then
        drop_prompt()
    end
    if now.prompt == nil then
        local id, why = Prompt.on(till, T("TAKE A BAG"), 0, 0, 0.3)
        if id == nil then
            B.log_once("store: no prompt at the till (%s)", tostring(why))
            return
        end
        now.prompt, now.prompt_on = id, till
        log("store: a bag is offered at the till")
    end
end

function Grocer.take(why: string): boolean
    local me = B.player()
    if me == nil or not hands_free(me) then
        notice(T("Your hands are full."))
        return false
    end
    local asked = Give.start(Grocer.parcel, me, function(took: number)
        log("store: the bag is on your arm after %.1f s", took)
        now.making, now.fresh, now.filled = false, Grocer.on(), -1
        notice(if Grocer.count() > 0 then T("Bag in hand, with what you had. Help yourself.") else T("Bag in hand. Help yourself, then pay like everyone else."))
    end, function(no: string)
        now.making = false
        log("store: no bag, %s", no)
        notice(T("Out of bags. Try again."))
    end)
    if asked then
        now.making = true
        log("store: a bag, please (%s)", why)
    end
    return asked
end

-- What goes in it --------------------------------------------------------------------

local function as_before(entity: any, near: Near)
    game("shelf_mark", entity, near.mark, false)
    if near.open then
        game("shelf_move_off", entity, PICK_UP)
    end
end

local function unmark(why: string)
    local n = 0
    if now.pick ~= nil and now.pick.arm then
        Arm.stop()
    end
    for entity, near in now.near do
        if near.marked and alive(entity) then
            as_before(entity, near)
            n += 1
        end
    end
    now.near = {}
    now.pick, now.gone, now.late, now.money, now.spent = nil, nil, nil, nil, 0
    if now.shopping then
        log("store: shopping stops (%s), %d things as before", why, n)
    end
    now.shopping, now.count, now.told = false, 0, false
end

-- For the log: the nearest thing around that sells it.
local function from_where(thing: any, item: number): string
    local at = B.where(thing)
    local best, d = nil :: Near?, 9
    for entity, near in now.near do
        if entity ~= thing and near.item == item and at ~= nil and alive(entity) then
            local it = B.where(entity)
            if it ~= nil and B.apart(at, it) < d then
                best, d = near, B.apart(at, it)
            end
        end
    end
    return if best == nil then "no shelf known for it" else string.format("from %08X at %.1f m%s", best.model, d, if best.open then ", open shelf" else "")
end

local function took(thing: any, item: number)
    if now.pick ~= nil then
        return
    end
    local me = B.player()
    now.pick = { it = thing, item = item, t = 0, still = 0, letting = nil, state = 0, arm = false }
    log("store: %s in your hand (item %08X, model %08X, right hand %s), %s", Goods.of[item].name, game("item_of", thing) or 0,
        game("model_of", thing) or 0, tostring(game("at_slot", me, RIGHT_HAND) == thing), from_where(thing, item))
end

local function mark(at: B.Spot, me: any)
    local bag = Grocer.parcel.gift.it
    around(at, REACH, 400, function(e)
        if e == bag then
            return
        end
        local near = now.near[e]
        if near == nil then
            local model = game("model_of", e) or 0
            near = { item = article(e), seen = 0, marked = false, cup = CUPS[model] == true, mark = if MACHINES[model] then MARK else MARK + STOW, open = OPEN[model] == true, model = model }
            now.near[e] = near
        end
        near.seen = now.clock
        if near.cup then
            return
        elseif game("held_by", e, me) ~= true then
            game("shelf_mark", e, near.mark, true) -- again each time: the store's script takes it off when it sets the shelf up
            if near.open then
                game("shelf_move", e, PICK_UP, INTO_BAG)
            end
            if not near.marked then
                near.marked = true
                now.count += 1
            end
        elseif near.item ~= nil then
            took(e, near.item) -- in another place than the right hand
        end
    end)
    if now.count > 0 and not now.told then
        now.told = true
        log("store: the shelves are marked (%d things near)", now.count)
    end
end

local function fill()
    local gift = Grocer.parcel.gift
    if gift == nil then
        return
    end
    local n = Grocer.count()
    if n ~= now.filled then
        now.filled = n
        game("fill", gift.it, FILL_GROUP, FILL, if n == 0 then 0 else FULL[n] or 1)
    end
end

local function into_bag(item: number, how: string)
    local good = Goods.of[item]
    if good.dish ~= nil then
        Grocer.food(good.dish)
    else
        Crate.bag:put(good.home, good.n)
    end
    log("store: %s in the bag (%s), $%d spent, %d things in it", good.name, how, now.spent, Grocer.count())
    if now.spent <= 0 then
        log("store: no money left your pocket for it")
    end
    notice(if good.dish ~= nil then T("{dish}: in the bag. It's for eating, not for the fridge.", { dish = T(good.name) })
        else T("{dish}: in the bag. {n} in it.", { dish = T(good.name), n = Grocer.count() }))
    now.pick, now.gone, now.late, now.spent, now.spent_at = nil, nil, nil, 0, -math.huge
    now.fresh = false
end

local function bag_top(above: number): B.Spot?
    local gift = Grocer.parcel.gift
    if gift == nil or not alive(gift.it) then
        return nil
    end
    local x, y, z = game("offset", gift.it, 0, 0, RIM) -- the bag leans on the arm: its opening is not right over its foot
    return if type(x) == "number" then { x = x, y = y, z = z + above } else nil
end

-- Out of the hand: the game ends its move, then the article goes (not at once: seen in game, it leaves its hand first).
local function let_go(me: any, pick: Pick)
    pick.letting = 0
    game("clear", me, false, false, false)
end
local function bring(me: any, pick: Pick): boolean
    local good = Goods.of[pick.item]
    local function top(): B.Spot?
        return bag_top(if good ~= nil and good.n > 1 then ABOVE_PACK else ABOVE)
    end
    return Arm.start(me, pick.it, top(), {
        at = top,
        done = function()
            if now.pick == pick and pick.letting == nil and alive(pick.it) then
                game("set_visible", pick.it, false) -- in the bag
                let_go(me, pick)
            end
        end,
    })
end

-- An article that left your hand before its money left your pocket (seen in a player's log: a sandwich, paid and lost). It is yours if you pay
-- within 3 s and nothing else explains the money; else you put it back.
local function settle(late: any)
    if alive(late.it) then
        game("keep_entity", late.it, true, true)
        game("delete_object", buffer.fromstring(late.it))
    end
    now.near[late.it] = nil
    into_bag(late.item, "paid just after")
end
local function follow_late()
    local late = now.late
    if late == nil then
        return
    elseif now.pick ~= nil or now.other > late.at or (now.gone ~= nil and now.gone.item ~= late.item) then
        now.late = nil
    elseif now.spent > 0 and now.spent_at - late.at < 3 then
        if now.clock - now.spent_at > SURE then
            settle(late)
        end
    elseif now.clock - late.at > 3 then
        now.late = nil
    end
end

-- What the right hand took from a shelf: gone into the bag by the game's own move, or still in the hand and then put in the bag here.
local function follow_hand(me: any, step: number)
    local pick = now.pick
    if pick == nil then
        local thing = game("at_slot", me, RIGHT_HAND)
        if thing == nil or not alive(thing) or thing == Grocer.parcel.gift.it then
            return
        end
        local item = article(thing)
        if item ~= nil then
            local late = now.late
            if late ~= nil and thing ~= late.it and now.spent > 0 and now.clock - now.spent_at > 1 then -- that money was for the one before
                settle(late)
            end
            took(thing, item)
        else
            now.other = now.clock
            B.log_once("store: something else in your hand (item %08X, model %08X)", game("item_of", thing) or 0, game("model_of", thing) or 0)
        end
        return
    end
    pick.t += step
    local state = game("state", me) or 0
    if state ~= pick.state then
        pick.state, pick.still = state, 0
        log("store: %s, %.1f s, move %08X", Goods.of[pick.item].name, pick.t, state)
    end
    if not alive(pick.it) then
        into_bag(pick.item, string.format(if pick.arm then "by the arm, %.1f s" elseif pick.letting then "put there by the script, %.1f s" else "by the game, %.1f s", pick.t))
    elseif pick.letting ~= nil then
        pick.letting += step
        if pick.letting > 0.5 then
            game("keep_entity", pick.it, true, true)
            if game("held_by", pick.it, me) == true then
                game("put_down", pick.it, false, false)
            end
            game("delete_object", buffer.fromstring(pick.it))
            if alive(pick.it) and pick.letting > 2 then
                log("store: %s would not leave your hand", Goods.of[pick.item].name)
                now.pick = nil
            end
        end
    elseif game("held_by", pick.it, me) ~= true then
        if pick.arm then
            Arm.stop()
        end
        log("store: %s left your hand after %.1f s, $%d spent", Goods.of[pick.item].name, pick.t, now.spent)
        if now.spent > 0 then -- paid: it is yours, whatever the hand did with it
            game("keep_entity", pick.it, true, true)
            game("delete_object", buffer.fromstring(pick.it))
            into_bag(pick.item, "paid, then let go")
        else
            now.pick, now.late = nil, { it = pick.it, item = pick.item, at = now.clock }
        end
    elseif pick.arm then
        if not Arm.busy() then -- it stopped on the way
            let_go(me, pick)
        end
    else
        -- No state while the game's hand is still at it, and never one for a pack (seen in game): a hand that no longer moves, seen from
        -- you, has it. The game's own move into the bag is never cut.
        local at = B.where(pick.it)
        local seen = if at ~= nil then Arm.seen_from(me, at) else nil
        local quiet = state == 0 and pick.t > OUT and seen ~= nil and pick.seen ~= nil and B.apart(seen, pick.seen) < QUIET
        pick.seen = seen
        pick.still = if state ~= INTO_BAG and (state ~= 0 or quiet) then pick.still + step else 0
        if pick.still > HOLD or pick.t > SLOW then
            log("store: %s stays in your hand (%.1f s, state %08X): the arm takes it to the bag", Goods.of[pick.item].name, pick.t, state)
            pick.arm = bring(me, pick)
            if not pick.arm then
                let_go(me, pick)
            end
        end
    end
end

-- An article that left its shelf without a stop in the hand, with money gone at the same moment, and nothing else to explain it.
local function follow_shelf(at: B.Spot)
    for entity, near in now.near do
        if not alive(entity) then
            now.near[entity] = nil
            if near.item ~= nil and now.clock - near.seen < 1 and now.pick == nil then
                now.gone = { item = near.item :: number, at = now.clock }
            end
        elseif now.clock - near.seen > 1.5 then -- behind you now
            if near.marked then
                as_before(entity, near)
            end
            now.near[entity] = nil
        end
    end
    local gone = now.gone
    if gone ~= nil and now.pick == nil then
        if now.spent > 0 and math.abs(now.spent_at - gone.at) < 3 and now.clock - now.other > 3 then
            -- not at once: what you paid may be on its way to your hand (seen in game: a burger, counted as the beers that went out of sight)
            if now.clock - math.max(now.spent_at, gone.at) > SURE then
                into_bag(gone.item, "straight from the shelf")
            end
        elseif now.clock - gone.at > 3 then
            now.gone = nil
        end
    end
end

local function follow_money()
    local wallet, bank = B.money()
    local all = wallet + bank
    if now.money ~= nil and all < now.money then
        now.spent += now.money - all
        now.spent_at = now.clock
        log("store: $%d paid", now.money - all)
    elseif now.money ~= nil and all > now.money and now.spent > 0 then
        log("store: $%d back", all - now.money)
        now.spent = math.max(0, now.spent - (all - now.money))
    end
    now.money = all
    if now.spent > 0 and now.pick == nil and now.gone == nil and now.clock - now.spent_at > 4 then
        log("store: $%d paid for something that is not in the bag", now.spent)
        now.spent = 0
    end
end

function Grocer.tick(dt: number)
    now.clock += dt
    if not Grocer.on() then
        if not now.off then
            now.off, now.fresh, now.till, now.store = true, false, nil, -math.huge
            drop_prompt()
            unmark("turned off")
        end
        now.look -= dt
        if now.look <= 0 then
            now.look = 1
            local me = B.player()
            if me ~= nil then
                explain(me)
            end
            if Grocer.parcel:place() ~= "arms" then
                return
            end
            -- still told when you are in a store: nothing is offered to eat there
            local at = if me ~= nil then B.where(me) else nil
            if at ~= nil then
                look(at)
                now.till = nil
            end
        end
        return
    end
    now.off = false
    if now.prompt ~= nil and Prompt.pressed(now.prompt) then
        drop_prompt()
        Grocer.take("at the till")
    end
    local me = B.player()
    local at = if me ~= nil then B.where(me) else nil
    if me == nil or at == nil then
        return
    end
    local held = Grocer.parcel:place() == "arms"
    local mission = game("mission") == true
    if held and not mission and now.pick == nil and not now.shopping and Grocer.in_store() then
        now.shopping = true
        log("store: shopping, the bag is on your arm")
    elseif now.shopping and (not held or mission or not Grocer.in_store()) then
        unmark(if mission then "a mission" elseif not held then "the bag is not on your arm" else "you left the store")
    end

    now.look -= dt
    if now.look <= 0 then
        now.look = if Grocer.in_store() then 0.6 else 1.5
        if mission or game("in_vehicle", me, true, false, false) ~= false then
            now.till = nil
        else
            look(at)
        end
        offer(me)
        if not held then
            explain(me)
        end
        if now.fresh and not Grocer.in_store() then
            now.fresh = false
        end
    end
    if not now.shopping then
        return
    end
    now.scan -= dt
    if now.scan <= 0 then
        now.scan = 0.3
        mark(at, me)
        fill()
    end
    now.hands -= dt
    if now.hands <= 0 then
        now.hands = 0.1
        follow_money()
        follow_hand(me, 0.1)
        follow_late()
        if now.shopping then
            follow_shelf(at)
        end
    end
end

-- As if you had never taken a bag.
function Grocer.clear()
    now.making, now.fresh, now.filled = false, false, -1
    drop_prompt()
    unmark("all is cleared")
end

function Grocer.close()
    pcall(drop_prompt)
    pcall(unmark, "the script stops")
end

return Grocer
