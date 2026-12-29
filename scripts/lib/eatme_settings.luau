-- EatMe: the settings page. Each one is a short list of choices, the first is what you get without touching anything. Kept between two sessions.

local B = require("eatme_base")
local Words = require("eatme_words")

local KEY = "settings"

export type Choice = { id: string, word: string, about: string }
export type Setting = { key: string, name: string, choices: { Choice } }
local Settings = {}

Settings.list = {
    { key = "delivery", name = "Delivery", choices = {
        { id = "courier", word = "Courier", about = "Somebody rides it to your door." },
        { id = "instant", word = "Instant", about = "It lands in your arms. Don't ask how." },
    } },
    { key = "prices", name = "Prices", choices = {
        { id = "app", word = "App +30%", about = "Like the real ones, sadly." },
        { id = "steep", word = "App +80%", about = "Convenience has a price. This one." },
        { id = "brutal", word = "App +200%", about = "Three times the shop. Learn to cook." },
        { id = "game", word = "Game", about = "What the shop charges. Fees stay." },
        { id = "free", word = "Free", about = "Food and fees. Somebody will be fired." },
    } },
    { key = "rides", name = "Courier rides", choices = {
        { id = "any", word = "Surprise me", about = "A scooter or a car." },
        { id = "scooter", word = "Scooter", about = "Groceries still come by car." },
        { id = "car", word = "Car", about = "Stuck in traffic, but dry." },
    } },
    { key = "deals", name = "Deals", choices = {
        { id = "on", word = "On", about = "One comes now and then." },
        { id = "off", word = "Off", about = "Full price. Like a grown-up." },
    } },
    { key = "closings", name = "Closed places", choices = {
        { id = "off", word = "Off", about = "Every place always delivers." },
        { id = "on", word = "On", about = "Closed in the game, closed here." },
    } },
    { key = "distance", name = "Long distance", choices = {
        { id = "off", word = "Off", about = "Far or near, same delivery." },
        { id = "on", word = "On", about = "Longer, pricier, in their own list." },
    } },
    { key = "fridge", name = "Home fridge", choices = {
        { id = "on", word = "On", about = "It shows what you have at home." },
        { id = "off", word = "Off", about = "The game's own. Your food waits." },
    } },
    { key = "shopping", name = "Grocery shopping", choices = {
        { id = "on", word = "On", about = "Take a bag at the till." },
        { id = "off", word = "Off", about = "Stores work like before." },
    } },
    { key = "look", name = "Theme", choices = {
        { id = "dark", word = "Dark", about = "Like your kitchen at 3 a.m." },
        { id = "light", word = "Light", about = "Like the fridge you just opened." },
    } },
} :: { Setting }
do -- one choice for each language there is
    local choices = { { id = "auto", word = "The game's", about = "EatMe speaks what the game speaks." } }
    for _, l in ipairs(Words.languages) do
        table.insert(choices, { id = l.id, word = l.name, about = "Whatever the game speaks." })
    end
    table.insert(Settings.list, { key = "language", name = "Language", choices = choices })
end

Settings.changed = function(_key: string) end -- said by the main file

local at: { [string]: number } = {} -- which choice, by key
do
    local kept = vise.storage.get(KEY)
    for _, s in ipairs(Settings.list) do
        at[s.key] = 1
        for i, c in ipairs(s.choices) do
            if type(kept) == "table" and kept[s.key] == c.id then
                at[s.key] = i
            end
        end
    end
end

function Settings.now(s: Setting): Choice
    return s.choices[at[s.key]]
end
function Settings.get(key: string): string
    for _, s in ipairs(Settings.list) do
        if s.key == key then
            return Settings.now(s).id
        end
    end
    error("no such setting: " .. key)
end
function Settings.turn(s: Setting, by: number)
    at[s.key] = (at[s.key] - 1 + by) % #s.choices + 1
    local kept = {}
    for _, q in ipairs(Settings.list) do
        kept[q.key] = Settings.now(q).id
    end
    if vise.storage.set(KEY, kept) ~= true then
        B.log_once("the settings could not be kept")
    end
    B.log("settings: %s is %s", s.key, Settings.now(s).id)
    Settings.changed(s.key)
end

return Settings
