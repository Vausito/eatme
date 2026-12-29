-- EatMe: the colors of the page, dark or light. Look.now is what the page draws with: changed in place, so the next drawing has them.
-- "on" is for words over a colored card, the same in both. "gold" and "good" are mustard and green made to be read as words, "mark" the frame around what is picked.

type Colors = { [string]: number }
local LOOKS: { [string]: Colors } = {
    dark = {
        bg = 0x15100F, card = 0x251C1A, card_on = 0x33231F, line = 0x3F302C, text = 0xFFF6EE, dim = 0xB9A69C,
        red = 0xFF4433, gold = 0xFFC531, good = 0x57C46A, word = 0x221600, mark = 0xFFC531,
    },
    light = { -- words much darker than they need to be here: in the sun, the game makes the whole screen a lot lighter (seen in game)
        bg = 0xE6D8C9, card = 0xFFFAF4, card_on = 0xF7D9B8, line = 0xCDB7A3, text = 0x1A0E08, dim = 0x45322A,
        red = 0xC4221A, gold = 0x6B3A00, good = 0x0F4D1E, word = 0xFFF6EE, mark = 0x1A0E08,
    },
}

local Look = {
    now = { on = 0xFFF6EE, mustard = 0xFFC531, ink = 0x221600, green = 0x57C46A, veil = 0x15100F } :: any,
}
function Look.use(id: string)
    for name, color in LOOKS[id] or LOOKS.dark do
        Look.now[name] = color
    end
end
Look.use("dark")

return Look
