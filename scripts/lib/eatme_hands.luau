--!strict
-- EatMe: what you hold, without a keyboard. Stand still for a moment with the bag in your arms and the game offers to eat; it then offers
-- to throw away what you are eating, for the whole meal, standing or walking. The button is the one the game uses for its doors and cars:
-- so nothing is offered near a vehicle, and an offer nobody takes goes away until you have moved.
-- Also here: which device you play with.

local B = require("eatme_base")
local Command = require("eatme_prompt")
local Prompt = require("prompt_helpers")

local Hands = {}

local STILL = 1 -- seconds without moving before something is offered
local SHOWN = 8 -- and how long the offer stays
local CAR_NEAR = 5 -- metres

local KEYS = { 0x57, 0x41, 0x53, 0x44, 0x5A, 0x51, 0x20, 0x01, 0x02, 0x25, 0x26, 0x27, 0x28, 0x0D, 0x08 } -- W A S D Z Q, space, the mouse, arrows, Enter, Backspace
local KEY_GRACE = 0.3 -- some tools turn keys into a controller: its buttons right after a key are not one
local BUTTONS = { "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "DPAD_UP", "DPAD_DOWN", "DPAD_LEFT", "DPAD_RIGHT" }
local AXES = { "LX", "LY", "RX", "RY" }

-- What can be offered now: its words and the thing it hangs on when the game makes no command for the bottom right. The main file says it.
Hands.offer = function(): (string?, any, boolean?) return nil, nil, nil end -- the third: it stays, even when you walk
Hands.taken = function(_words: string) end

local now = { pad = false, key = math.huge, still = 0, shown = 0, look = 0, cmd = nil :: Command.Command?, id = nil :: number?, words = nil :: string?, }

local function any(ask: any, list: { any }): boolean
    for _, name in ipairs(list) do
        local ok, v = pcall(ask, name)
        if ok and (v == true or (type(v) == "number" and math.abs(v) > 0.4)) then
            return true
        end
    end
    return false
end

-- The controller was the last thing touched.
function Hands.pad(): boolean
    return now.pad
end

local function drop()
    if now.cmd ~= nil then
        Command.remove(now.cmd)
        now.cmd = nil
    end
    if now.id ~= nil then
        Prompt.remove(now.id)
        now.id = nil
    end
end

local function shown(): boolean
    return (now.cmd ~= nil and Command.exists(now.cmd)) or (now.id ~= nil and Prompt.exists(now.id))
end
-- While you eat, the game shows the command but does not hear the controller's button (seen in game): it is then read here as well.
local function pressed(): boolean
    if (now.cmd ~= nil and Command.pressed(now.cmd)) or (now.id ~= nil and Prompt.pressed(now.id)) then
        return true
    end
    local ok, yes = pcall(vise.input.pad_just_pressed, "Y")
    if ((ok and yes == true) or B.pad_new("Y")) and shown() then
        B.log("hands: heard from the controller, not from the game")
        return true
    end
    return false
end

local function look(dt: number)
    local me = B.player()
    local at = if me ~= nil then B.where(me) else nil
    local words, on, stays = nil, nil, nil
    if at ~= nil then
        words, on, stays = Hands.offer()
    end
    if at == nil or (not stays and (B.game("speed", me) or 99) > 0.2) then
        now.still, now.shown, now.words = 0, 0, nil
        drop()
        return
    end
    now.still += dt
    if words ~= now.words then
        now.words, now.shown = words, 0
        drop()
    end
    if words == nil or (not stays and now.still < STILL) then
        return
    end
    now.shown += dt
    local car = B.game("near_vehicle", at.x, at.y, at.z, CAR_NEAR, 0, 127)
    local near = car ~= nil and vise.native.handle_valid(car)
    if near or (not stays and now.shown > SHOWN) then
        if near then
            B.log_once("hands: %s not offered, a vehicle is near", words)
        end
        drop()
    elseif not shown() then
        drop()
        local cmd, no = Command.show(words)
        now.cmd = cmd
        if cmd == nil then
            B.log_once("hands: no command (%s)", tostring(no))
            local id, why = Prompt.on(on, words, 0, 0, 0.2)
            now.id = id
            if id == nil then
                B.log_once("hands: no prompt (%s)", tostring(why))
            end
        end
    end
end

function Hands.tick(dt: number)
    now.key += dt
    if any(vise.input.is_down, KEYS) then
        now.pad, now.key = false, 0
    elseif now.key > KEY_GRACE and (B.any_pad() or any(vise.input.pad_is_down, BUTTONS) or any(vise.input.pad_axis, AXES)) then
        now.pad = true
    end
    local words = now.words
    if words ~= nil and pressed() then
        drop()
        now.words, now.still = nil, 0
        B.log("hands: %s pressed", words)
        Hands.taken(words)
        return
    end
    now.look -= dt
    if now.look <= 0 then
        look(0.2 - now.look)
        now.look = 0.2
    end
end

function Hands.close()
    pcall(drop)
end

return Hands
