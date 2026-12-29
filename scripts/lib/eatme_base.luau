-- EatMe: what the other files share. The log, the game's natives, the messages to eatme_screen.asi, the money.

local B = {}

function B.log(fmt: string, ...)
    local ok, s = pcall(string.format, fmt, ...)
    vise.log(string.sub("[eatme] " .. (if ok then s else fmt), 1, 250))
end
local log = B.log

-- One line per different text: a tick that fails must not fill the log.
local told: { [string]: boolean } = {}
function B.log_once(fmt: string, ...)
    local ok, s = pcall(string.format, fmt, ...)
    local text = if ok then s else fmt
    if not told[text] then
        told[text] = true
        log("%s", text)
    end
end

-- The game's natives: hash and arguments. Hashes and number of arguments compared with rage.tools' list (vi-natives, 22/12/2026).
local N: { [string]: { string } } = {
    -- the player and the food
    player_ped = { "0x6471F11FF69D8A77", "->h" },
    is_dead = { "0x18AFB44582A4E077", "h->b" },
    exists = { "0xD1F0E9882BD42914", "h->b" },
    in_vehicle = { "0xE2DA35F466854298", "h,b,b,b->b" },
    in_water = { "0x53BB98DC221A3EDA", "h->b" },
    health = { "0x158C3F087DC97878", "h->i32" },
    drunk = { "0xB965429790489BBD", "h->f32" }, -- _HOW_DRUNK_IS_PED
    wanted = { "0xF6740262543ACD06", "h->i32" },
    in_combat = { "0x9959D871B7A60E03", "h,h->b" }, -- IS_PED_IN_COMBAT: nobody = with anybody
    in_melee = { "0xE152AEA6B1DF64D3", "h->b" }, -- IS_PED_IN_MELEE_COMBAT
    attackers = { "0xF54FF834CC94C2DF", "h,v3,f32,i32->i32" }, -- COUNT_PEDS_IN_COMBAT_WITH_TARGET_WITHIN_RADIUS
    item_valid = { "0x77CCC02E92A2AE4E", "u32,i32->b" },
    item_blocked = { "0x5244C93E0454924A", "u32->b" },
    item_info = { "0x4023EC4D016F5443", "u32,buf,i32->b" },
    item_tag = { "0xA52A97A900A04A9F", "u32,u32,i32->b" },
    variant = { "0x3675FB4DB9B0380F", "h,u32,u32->u32" }, -- _GET_AVAILABLE_ITEM_INTERACTION
    can_start = { "0x09D93418D2E643B2", "h,buf->b" },
    start = { "0xABA16E88DDC31078", "h,buf->b" },
    running = { "0x0742F4121381B7F0", "h,b->b" },
    state = { "0x390A1492955C235D", "h->u32" },
    held_item = { "0x442FF77C7FBBDA3B", "h,b->u32" },
    clear = { "0x32E3EBB80583BA39", "h,b,b,b->h" },
    meal_prop = { "0x58EB2497FA5FEFF1", "h,u32->h" }, -- _GET_ITEM_INTERACTION_PROP_ENTITY
    day = { "0x3ABB7F5A20D02869", "->i32" }, -- of the month
    hours = { "0x3D4E6E6637D30DF7", "->i32" },
    minutes = { "0x47DC2440B1E9DDCE", "->i32" },
    -- the game's record of its shops, see eatme_doors
    place_near = { "0x19AE747E17A5C889", "v3,f32,u32->u32" }, -- _FIND_CLOSEST_LOCATION_OF_TYPE
    place_at = { "0x46672075B8E14E2E", "u32->v3" }, -- _GET_DISCOVERABLE_LOCATION_ANCHOR_COORDS
    place_marks = { "0x9F423A432B425A7F", "u32->u32" }, -- _GET_STATE_FLAGS_OF_CONTENT_LOCATION
    language = { "LOCALIZATION::GET_CURRENT_LANGUAGE", "->i32" },
    print = { "0x5B0F1F5A271C2DD5", "buf->" }, -- _PRINTSTRING, heard by eatme_screen.asi
    phone_nav = { "0xF863094301664992", "i32,u32,b->" },
    -- places
    coords = { "0x6C660BB25792A0F9", "h,b->v3" },
    speed = { "0x5ACC207E04945AEF", "h->f32" },
    offset = { "0x4F1ED7B7E7660CD7", "h,v3->v3" },
    bone_named = { "0x3893EDB145357016", "h,u32->i32" },
    bone_at = { "0xCB97E35A7D305AF1", "h,i32->v3" },
    seen = { "0x05D67639D16BE4A0", "v3,f32->b" }, -- IS_SPHERE_VISIBLE
    on_screen = { "0x272487E09EC3EA2A", "h->b" },
    -- models
    model_valid = { "0xF848F103C6D37271", "u64->b" },
    model_ask = { "0x9DB903CF05D701C5", "u64->" },
    model_here = { "0x622A2E49ED7C4747", "u64->b" },
    model_free = { "0xD742B065B5269106", "u64->" },
    -- the courier's ride
    make_vehicle = { "VISE::_CREATE_VEHICLE", "u64,v3,f32->i32" },
    near_vehicle = { "0xC9BAE7E4AD0BA2FC", "v3,f32,u64,i32->h" },
    keep_entity = { "0xF7D1A79123E63D77", "h,b,b->" },
    on_ground = { "0xFE1F80AD8D9CCCDA", "h,b,i32,b->b" },
    engine = { "0x3465D18749B305EB", "h,b,b,b->" },
    add_part = { "0xF8D9720AB9633C40", "h,u32->" },
    has_part = { "0x2A3EF9B7C56C783A", "h,u32->b" },
    drivable = { "0xF09D8C864792D64E", "h,b,b->b" },
    free_vehicle = { "0xBE729DC69D64058B", "buf->" },
    -- the courier
    seat = { "0x61E3F9C208A4F29D", "h,h,i32->" },
    in_this = { "0xD86446245C11B5F8", "h,h,b,b,b->b" },
    say = { "0xD72BDB9D71FB0122", "h,buf->b" }, -- PLAY_PED_AMBIENT_SPEECH_NATIVE
    says = { "0x56C92433B5671DD7", "h->u32" }, -- _GET_PLAYING_SPEECH_CONTEXT
    last_said = { "0x897996699400483D", "h->u32" }, -- _GET_LAST_PLAYED_SPEECH_FOR_PED
    calm = { "0x9268240B607556B2", "h,b->" },
    -- carrying, as the game does it
    make_object = { "VISE::_CREATE_OBJECT", "u64,v3,b->i32" },
    near_object = { "OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h" },
    delete_object = { "OBJECT::DELETE_OBJECT", "buf->" },
    carry_flag = { "0x30B8EEA2E700CEEF", "h,i64,b->" },
    carry_flag_is = { "0x87A9219D7F7F889B", "h,i64->b" }, -- _GET_ENTITY_CARRYING_FLAG
    attached = { "0x40A63F48119529C5", "h->b" },
    at_slot = { "0x198C46E39DEC3567", "h,u32->h" }, -- _GET_ENTITY_ATTACHED_AT_SLOT
    model_of = { "0x6DEF2C9A2589560C", "h->u32" },
    item_written = { "0x24F3F576C9731D15", "buf->u32" }, -- _GET_OBJECT_ITEM_TYPE_HASH: what is really written on it
    item_of = { "0x5EBD4F93250CD485", "h->u32" }, -- _GET_OBJECT_ITEM_HASH
    free_object = { "0xA45A5C19C51DD214", "buf->" }, -- SET_OBJECT_AS_NO_LONGER_NEEDED
    carry_ask = { "0xB91E61D3008BA4FC", "u32,h->" },
    carry_here = { "0x7B5833A6470AD5C0", "u32,h->b" },
    carry = { "0x0CA3380A0F4B08A6", "h,u32,h,u32,i32->" },
    carrying = { "0xC422CF44DBFC497F", "h->b" },
    held_by = { "ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY", "h,h->b" },
    leave_state = { "0x12066AC5987D965F", "h,i32,i32->" }, -- _REQUEST_TASK_INTERACTION_STATE_TRANSITION: 0, 1 is how the game leaves a fridge
    hand_over = { "0x7446FD70077FF260", "h,buf->b" }, -- _TASK_HANDOVER
    -- fists: R is "put down" but also "punch", see Courier:fists
    punch_off = { "0x934298353F8068EE", "h,i32->" }, -- _SET_PED_MELEE_ACTION_DISABLE_FLAG
    punch_on = { "0x5117488EEC420EA9", "h,i32->" }, -- _CLEAR_PED_MELEE_ACTION_DISABLE_FLAG
    punch_is_off = { "0x184592ADA7D46AFB", "h,buf->b" }, -- _ARE_PED_MELEE_ACTION_DISABLE_FLAGS_SET
    punching = { "0x0667F0282335E6E2", "h,i32,u32->b" }, -- IS_PED_PERFORMING_MELEE_ACTION
    pressed = { "0xE224B6D0A7FBE8EF", "i32,u32->b" }, -- IS_CONTROL_JUST_PRESSED
    button_off = { "0xF863094301664992", "i32,u32,b->" }, -- DISABLE_CONTROL_ACTION, for one frame
    first_carried = { "0xB0D3D66927F932D5", "h->h" },
    carry_type = { "0xB40DF5812D83D419", "h->i32" },
    carry_state = { "0x3C9102249E6EBDF6", "h->i32" },
    put_down = { "0x7E308D8712FF28D0", "h,b,b->" },
    drop = { "0x3DDECB7038C26DBE", "h,buf->" }, -- _TASK_DROP_ENTITY
    carry_end = { "0x754907DB6142CB6A", "h->" }, -- _REMOVE_TASK_CARRIABLE
    idle_moves = { "0x66DA58F19C8C2ECB", "h,b->" },
    gestures = { "0xCDFA7FDB450DF3AB", "h,b,i32->" },
    blip_add = { "0x2591839EDC08B3D0", "u32,h,u32,i32,v3,b->i32" },
    blip_colour = { "MAP::_BLIP_OVERRIDE_COLOUR", "i32,b,u32->b" },
    interior = { "INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32" }, interior_valid = { "INTERIOR::IS_VALID_INTERIOR", "i32->b" },
    blip_name = { "MAP::_BLIP_SET_TEXT_BY_HASH", "i32,u32->" },
    blip_remove = { "MAP::REMOVE_BLIP", "buf->" },
    keep_task = { "0xF043FD1068E2C789", "h,b->" },
    clear_tasks = { "0xE9500D321E10C3ED", "h,b,b->" },
    drive_to = { "0x9A6288581D5D55D0", "h,h,v3,f32,i32,u64,i32,f32,f32->" },
    drive_off = { "0x62CC82FFB7FEBD6A", "h,h,f32,u32,b->" },
    get_out = { "0x5B6F41FD2C24319E", "h,h,i32,h,u64,i32->" },
    get_in = { "0xB92F63573DF1AF55", "h,h,i32,i32,f32,i32->" },
    walk_to = { "0x14F2E77D95F8EDBA", "h,h,i32,f32,f32->" },
    go_to = { "0x8705C177A43BB734", "h,v3,f32,h,b,u32,f32->" }, -- TASK_GO_TO_COORD_ANY_MEANS, no vehicle: on foot
    is_male = { "0x8B7745B99260A055", "h->b" },
    face = { "0xEEACAC53A52DC2BF", "h,h,i32,f32,f32,f32->" },
    mission = { "VISE::_IS_MISSION_ACTIVE", "->b" },
    -- what you keep at home
    inventory_of = { "0x5C09919CEC2DCB5D", "h->i32" },
    inventory_top = { "0xD3DDBD29249CD056", "i32,buf->" }, -- the inventory itself: the box of the home hangs there
    inventory_root = { "0x3A4F8A203A40DC55", "i32,buf->" }, -- the character in it
    inventory_find = { "0xE7A37576779202C1", "i32,buf,u32,u32,buf->b" }, -- inventory, parent, item, slot, answer
    inventory_count = { "0x60C53ABAFCC11B47", "i32,buf,u32->i32" }, -- how many things in a slot
    inventory_child = { "0x4DA0A53541FEDA8E", "i32,buf,u32,i32,buf->b" },
    -- what stands around
    set_visible = { "0x37B27ED0E86B4B03", "h,b->" },
    is_visible = { "0x805BFB3500369134", "h->b" },
    set_new = { "0xCCDFF9A55E50E9F7", "b->i32" },
    set_free = { "0xEFAB646D8ED43960", "i32->" },
    set_near = { "0xF9ACE1E1A64A83B4", "v3,f32,i32,i32->i32" }, -- _GET_ENTITIES_NEAR_POINT, 3: objects
    set_item = { "0xF05489EDD8A5D1D3", "i32,i32->i32" },
    set_entity = { "0x2B1050F111FB3F50", "i32->h" },
    -- a store's shelves
    shelf_mark = { "0xD2E2C85DC0E3A3EA", "h,i64,b->" }, -- _SET_ENTITY_INTERACTION_FLAGS
    shelf_move = { "0x8414D42F14B206A7", "h,i32,u32->" }, -- _SET_ENTITY_INTERACTION_END_ANIM: which of the game's moves is used on it
    shelf_move_off = { "0x71510E0E24F643D8", "h,i32->" }, -- _CLEAR_ENTITY_INTERACTION_SLOT_ANIM
    fill = { "0x95D8CC32BFAFCE0B", "h,u32,u32,f32->" }, -- _SET_OBJECT_EFFECT_PARAM_FLOAT
    -- money
    cash = { "VISE::_ADD_CASH", "u32,i64->i64" },
    bank_take = { "VISE::_BANK_DEBIT", "i64->i64" },
}

-- What the native answers, or nil when the call failed (the reason is logged once).
function B.game(name: string, ...): (any, any, any)
    local n = N[name]
    local ok, a, b, c = pcall(vise.native.call, n[1], n[2], ...)
    if not ok then
        B.log_once("%s failed: %s", name, tostring(a))
        return nil
    end
    return a, b, c
end
local game = B.game

-- title: who says it. EatMe itself when nobody does.
function B.notice(text: string, title: string?)
    local gui = vise.gameui
    if gui ~= nil and gui.available() then
        local ok, id, why = pcall(gui.notice, "tip", title or "EatMe", text, nil, 7)
        if ok and id then
            return
        end
        B.log_once("notice refused: %s", tostring(if ok then why else id))
    end
    log("notice: %s: %s", title or "EatMe", text)
end

function B.player(): any
    local ped = game("player_ped")
    if ped == nil or not vise.native.handle_valid(ped) then
        return nil
    end
    return ped
end

export type Spot = { x: number, y: number, z: number }
function B.where(entity: any): Spot?
    local x, y, z = game("coords", entity, false)
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" or (x == 0 and y == 0) then
        return nil
    end
    return { x = x, y = y, z = z }
end
function B.flat(a: Spot, b: Spot): number
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end
function B.apart(a: Spot, b: Spot): number
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2)
end

-- Talking to the plugin: a block with our mark, given to a print function of the game nobody uses. The plugin takes it there
-- and answers in the same block.
B.screen = { version = 0, copies = 0, state = 0 }
local function send(what: number, size: number, fill: (buffer) -> ()): buffer
    local b = buffer.create(0x30 + size + 1)
    buffer.writestring(b, 0, "EATMESC1")
    buffer.writeu32(b, 8, what) -- 1 hello, 2 page, 3 close, 4 road, 5 item, 6 storage, 7 at home, 8 putting back, 9 the controllers
    buffer.writeu32(b, 12, size)
    fill(b)
    game("print", b)
    B.screen.version, B.screen.copies, B.screen.state = buffer.readu32(b, 0x18), buffer.readu32(b, 0x1C), buffer.readu32(b, 0x20)
    return b
end
function B.tell(what: number, words: string): buffer
    return send(what, #words, function(b)
        if #words > 0 then
            buffer.writestring(b, 0x30, words)
        end
    end)
end

-- The buttons of every controller Windows sees. VISE reads one of them only, and it can be the wrong one: tools that make a controller
-- sometimes leave one behind that nobody holds. Read once per tick while the page is open.
local PAD: { [string]: number } = {
    DPAD_UP = 0x1, DPAD_DOWN = 0x2, DPAD_LEFT = 0x4, DPAD_RIGHT = 0x8, LB = 0x100, RB = 0x200, A = 0x1000, B = 0x2000, X = 0x4000, Y = 0x8000,
    LT = 0x10000, RT = 0x20000, STICK_UP = 0x40000, STICK_DOWN = 0x80000, STICK_LEFT = 0x100000, STICK_RIGHT = 0x200000, RIGHT_STICK = 0x400000,
}
local pads = 0
function B.read_pads()
    local b = send(9, 4, function() end)
    pads = if B.screen.version >= 27 then buffer.readu32(b, 0x30) else 0
end
function B.pad(name: string): boolean
    return bit32.btest(pads, PAD[name] or 0)
end

-- What is at home, for the rows of the fridge, and what is in hand and can go back. How many times one was set up (nil without the
-- plugin), how many times our row was picked in its list, and whether that list is open. Our row is "Put Back" for what is in hand; with
-- nothing in hand it says these words, if any. Then: which of the things the mod keeps was picked (0: our last row). Last: the fridge is one
-- of Homestead that keeps its own list, so no row of ours is in it.
function B.at_home(words: string, hand: number?, row: string?): (number?, number, boolean, number, boolean)
    local ours = if hand ~= nil then string.format("=%08X", hand) elseif row ~= nil then "+" .. row else nil
    if ours ~= nil then
        words ..= (if words == "" then "" else "\n") .. ours
    end
    local b = B.tell(7, words)
    if B.screen.version < 5 then
        return nil, 0, false, 0, false
    end
    local picked = if B.screen.version >= 7 then buffer.readu32(b, 0x2C) else 0
    local which = if B.screen.version >= 14 and #words >= 4 then buffer.readu32(b, 0x30) else 0
    local opened = buffer.readu32(b, 0x28)
    return opened % 0x80000000, picked % 0x80000000, picked >= 0x80000000, which, opened >= 0x80000000
end

-- What the plugin does with the body: how far forward and to the left the back turns (radians), how far on its way the arm is (0 to 1), which
-- arm (1 right, 2 left), where to, in the world and seen from the ped. front: where the ped faces, told when the place is the bag on the
-- other arm (the hand then goes round in front of the chest). Told every frame, or the body is as the game has it.
export type Lean = { fore: number, side: number, k: number, arm: number, world: Spot, seen: Spot, front: Spot? }
local function putting(what: number, me: any, lean: Lean?): buffer?
    if B.screen.version < 17 then
        return nil
    end
    return send(8, 0x50, function(b)
        buffer.writeu32(b, 0x30, what)
        if me ~= nil then
            buffer.writestring(b, 0x40, me, 16)
        end
        if lean ~= nil then
            buffer.writef32(b, 0x34, lean.fore)
            buffer.writef32(b, 0x38, lean.side)
            buffer.writef32(b, 0x3C, lean.k)
            buffer.writeu32(b, 0x58, lean.arm)
            for i, v in { lean.world.x, lean.world.y, lean.world.z, lean.seen.x, lean.seen.y, lean.seen.z } do
                buffer.writef32(b, 0x58 + i * 4, v)
            end
            if lean.front ~= nil then
                buffer.writef32(b, 0x78, lean.front.x)
                buffer.writef32(b, 0x7C, lean.front.y)
            end
        end
    end)
end
-- False: not possible here. Then how many times the body was moved, and what is left between the hand and the place (m).
function B.lean(me: any, lean: Lean): (boolean, number, number)
    local b = putting(1, me, lean)
    if b == nil then
        return false, 0, 9
    end
    return buffer.readu32(b, 0x50) == 1, buffer.readu32(b, 0x54), buffer.readf32(b, 0x74)
end
-- After "Put Back" was picked the game's script still waits in front of the open fridge: this tells it to leave. 0 it does not wait,
-- 1 told, ask again, 2 it shuts the fridge, 3 it does not listen.
function B.leave_fridge(): number
    local b = putting(2, nil, nil)
    return if b ~= nil then buffer.readu32(b, 0x50) else 0
end

-- The road nearest a place (or the 2nd, the 3rd...): a car's spot on it looking toward another place, and the side of the road.
export type Road = { node: number, x: number, y: number, z: number, heading: number, side: Spot }
function B.road(near: Spot, toward: Spot, which: number?): Road?
    local b = send(4, 0x50, function(b)
        for i, v in { near.x, near.y, near.z } do
            buffer.writef32(b, 0x2C + i * 4, v)
        end
        buffer.writei32(b, 0x3C, which or 1)
        for i, v in { toward.x, toward.y, toward.z } do
            buffer.writef32(b, 0x3C + i * 4, v)
        end
    end)
    if buffer.readu32(b, 0x50) == 0 then
        return nil
    end
    local function at(o: number): number
        return buffer.readf32(b, o)
    end
    return { node = buffer.readi32(b, 0x54), x = at(0x58), y = at(0x5C), z = at(0x60), heading = at(0x64),
        side = { x = at(0x68), y = at(0x6C), z = at(0x70) } }
end

-- An object made by the game's item factory: a true item, unlike what a script can make. It appears a moment later at that place.
-- False when it can't (no plugin, other version of the game).
function B.make_item(item: number, x: number, y: number, z: number): boolean
    local b = send(5, 0x14, function(b)
        buffer.writeu32(b, 0x30, item)
        buffer.writef32(b, 0x34, x)
        buffer.writef32(b, 0x38, y)
        buffer.writef32(b, 0x3C, z)
    end)
    return buffer.readu32(b, 0x40) == 1
end

-- The storage at home: what 1 puts n things in it (guid: its box), 2 uses n of a thing (guid: the thing). What the game answered.
function B.store(what: number, inv: number, item: number, slot: number, guid: buffer, n: number): (boolean, number)
    local b = send(6, 0x2C, function(b)
        buffer.writeu32(b, 0x30, what)
        buffer.writei32(b, 0x34, inv)
        buffer.writeu32(b, 0x38, item)
        buffer.writeu32(b, 0x3C, slot)
        buffer.copy(b, 0x40, guid, 0, 16)
        buffer.writei32(b, 0x50, n)
    end)
    return buffer.readu32(b, 0x54) == 1, buffer.readi32(b, 0x58)
end

-- The money -----------------------------------------------------------------------

local WALLET, BUCKME = 0x96F2DE61, 0x545AA73A

function B.money(): (number, number)
    local wallet, bank = game("cash", WALLET, 0), game("cash", BUCKME, 0)
    return if type(wallet) == "number" then math.max(wallet, 0) else 0, if type(bank) == "number" then math.max(bank, 0) else 0
end

function B.dollars(n: number): string
    local s = tostring(math.floor(n))
    while true do
        local t, k = string.gsub(s, "^(%d+)(%d%d%d)", "%1,%2")
        s = t
        if k == 0 then
            return "$" .. s
        end
    end
end

-- The game's own line for what you spend, at the right of the screen: a minus, the sum, the sign of the wallet. "toast" is VISE's name for
-- that list of lines. False when the game takes none. From BuckMe the game writes it by itself: ours would be a second one (seen in game).
local SPENT = { wallet = "~COLOR_METER_FILL_VEHICLE_LOW~- %s ~BLIP_STYLE_CASH_TYPE_PCKT_NEG~" }
local function spent_line(price: number, from: string): boolean
    if from == "BuckMe" then
        log("spent: %s from BuckMe, the game shows it", B.dollars(price))
        return true
    end
    local gui, words = vise.gameui, SPENT[from]
    if words == nil or gui == nil or not gui.available() then
        return false
    end
    local ok, id, why = pcall(gui.notice, "toast", nil, string.format(words, B.dollars(price)), nil, 4)
    local shown = ok and id and true or false
    log("spent: %s from %s, the game's line: %s", B.dollars(price), from, if shown then "message " .. tostring(id) else tostring(if ok then why else id))
    return shown
end

-- Takes the whole price from the wallet, else the whole price from BuckMe, else nothing. Says where it came from, and whether the
-- game's line showed it.
local take: (number) -> string?
function B.pay(price: number): (string?, boolean)
    local from = take(price)
    return from, from ~= nil and from ~= "free" and spent_line(price, from)
end
function take(price: number): string?
    if price <= 0 then
        return "free"
    end
    local before = game("cash", WALLET, 0)
    if type(before) == "number" and before >= price then
        local after = game("cash", WALLET, -price)
        if type(after) == "number" and before - after == price then
            return "wallet"
        end
        if type(after) == "number" and before > after then
            game("cash", WALLET, before - after) -- not the whole price: given back
        end
        log("the wallet did not pay: $%s, then $%s, for $%d", tostring(before), tostring(after), price)
    end
    -- BuckMe only through the game's own transaction: all of it, or 0.
    return if game("bank_take", price) == price then "BuckMe" else nil
end

return B
