-- EatMe: the places you like, by name. Kept as text, one name per line.

local B = require("eatme_base")

local KEY = "favorites"

local Favorites = {}
local mine: { [string]: boolean } = {}
do
    local kept = vise.storage.get(KEY)
    if type(kept) == "string" then
        for name in string.gmatch(kept, "[^\n]+") do
            mine[name] = true
        end
    end
end

function Favorites.has(place: string): boolean
    return mine[place] == true
end
-- In, or out if it was in. True when it is one now.
function Favorites.turn(place: string): boolean
    mine[place] = if mine[place] then nil else true
    local names = {}
    for name in pairs(mine) do
        table.insert(names, name)
    end
    table.sort(names)
    if vise.storage.set(KEY, table.concat(names, "\n")) ~= true then
        B.log_once("the favorites could not be kept")
    end
    return mine[place] == true
end

return Favorites
