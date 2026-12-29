-- EatMe: is the place really open? The game keeps a record of its shops, food trucks and counters, the one its map uses. This finds the
-- record of each of our places, then reads there whether it is closed at that moment: robbed, trouble around, or shut by the game.
-- Read only, and it works from any distance. A place without a record is always open.
local B = require("eatme_base")
local game = B.game

export type Door = { id: number, away: number } -- the game's record, and how far it is from the spot we have
local Doors = {}

local KINDS = { "deli", "fastfood", "foodtruck", "fastfooddrivethru", "drivethru", "convenience", "counter", "kiosk", "juicebar", "liquor", "bar", "restaurant" }
local REACH = 20 -- metres between our spot and the game's
local TROUBLE, SHUT = 0x2000, 0x21000 -- its marks 13, then 12 and 17: with any of the three the game itself does not count the place as open

local doors: { [any]: Door } = {} -- by spot
local looked = false

-- Once it has answered: the records do not move. Each one goes to the closest of our spots, two of them can be a few steps apart.
function Doors.look(places: { any })
    if looked then
        return
    end
    local found = {}
    for _, p in ipairs(places) do
        for _, s in ipairs(p.spots) do
            for _, kind in ipairs(KINDS) do
                local id = game("place_near", s[1], s[2], 5, 10000, vise.joaat(kind))
                if type(id) == "number" and id ~= 0 then
                    local x, y = game("place_at", id)
                    local away = if type(x) == "number" and type(y) == "number" then math.sqrt((x - s[1]) ^ 2 + (y - s[2]) ^ 2) else math.huge
                    if away <= REACH then
                        table.insert(found, { id = id, away = away, spot = s, name = p.name, kind = kind })
                    end
                end
            end
        end
    end
    if #found == 0 then
        B.log_once("doors: the game gives no record, every place stays open")
        return -- asked again next time
    end
    looked = true
    table.sort(found, function(a, b)
        return a.away < b.away
    end)
    local taken = {}
    for _, f in ipairs(found) do
        if doors[f.spot] == nil and not taken[f.id] then
            taken[f.id] = true
            doors[f.spot] = { id = f.id, away = f.away }
            B.log("doors: %s is %08X, %s, %.0f m from our spot", f.name, f.id, f.kind, f.away)
        end
    end
    for _, p in ipairs(places) do
        for _, s in ipairs(p.spots) do
            if doors[s] == nil then
                B.log("doors: %s at %d, %d: no record, always open", p.name, s[1], s[2])
            end
        end
    end
end

-- What the game says of a spot now: nil when open, "trouble" or "closed".
local answers: { [any]: string } = {}
function Doors.state(spot: any): string?
    local door = doors[spot]
    if door == nil then
        return nil
    end
    local known = answers[spot]
    if known == nil then
        local marks = game("place_marks", door.id)
        if type(marks) ~= "number" then
            known = "open"
        else
            known = if bit32.band(marks, TROUBLE) ~= 0 then "trouble" elseif bit32.band(marks, SHUT) ~= 0 then "closed" else "open"
        end
        answers[spot] = known
    end
    return if known == "open" then nil else known
end

-- Asks the game again next time.
function Doors.forget()
    table.clear(answers)
end

-- One line in the log each time the app is opened, with the option on or off.
function Doors.tell(places: { any })
    local shut = {}
    for _, p in ipairs(places) do
        for _, s in ipairs(p.spots) do
            local state, door = Doors.state(s), doors[s]
            if state ~= nil and door ~= nil then
                table.insert(shut, string.format("%s %s (%08X)", p.name, state, game("place_marks", door.id) or 0))
            end
        end
    end
    B.log("doors: %s", if #shut == 0 then "all open" else table.concat(shut, ", "))
end

return Doors
