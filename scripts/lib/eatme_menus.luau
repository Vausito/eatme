-- EatMe: the restaurants and their menus. This file is only data: change a price, a word or a dish here, the app follows.
-- A dish: { name, joke, price in $ in the shop (the app adds its share, see markup), the game's item, its gesture(s), picture }.
-- spots: where the place stands in the game (x, y). Several spots: the closest one to you cooks.
-- Positions: "GTA VI Landmarks Data" (CC BY 4.0) by gtadb.org and contributors, https://map.gtadb.org (rounded).

-- The game's own eating and drinking gestures.
local HAND, SUB, SLICE, TACO, DOG = 0x9432A88B, 0x8514ACF0, 0xEEE076B4, 0xE035C879, 0x18C045A9
local DONUT, PASTRY, CHIPS, BAR, APPLE, CONE = 0xC79B41BF, 0x19C81959, 0xB8DE0169, 0x208050A0, 0x02EF44A1, 0x154D89E3
local CAN, CUP, BOTTLE, HOT, TAKEAWAY, TINY = 0x1B7B1428, 0xDD04D187, 0xBF00AE66, 0xCC0CB909, 0x26363A74, 0x13B4FEE7
local BEER, WINE, GLASS = 0x8F4C46D5, 0x9445D575, 0x285FAF60
local MARTINI, TALL, TUMBLER, SHOT, TEQUILA = 0xA0650EDA, 0x2762C3F1, 0xCBF6DE6C, 0x86A007DE, 0x6628B0D3

-- Pictures: 1-9 in eatme/sheet.png, 101 and up in eatme/food.png, 201 and up in eatme/more.png.
local P = {
    pepperoni = 1, margherita = 2, burger = 3, taco = 4, donut = 5, beer = 6, cola = 7, sprunk = 8, bag = 9,
    chicken = 101, dog = 102, sub = 103, empanada = 104, coffee = 105, shake = 106, green = 107, wine = 108, champagne = 109, chips = 110,
    bar = 111, apple = 112, water = 113, croissant = 114, cone = 115, waffle = 116, soda = 117, juice = 118, muffin = 119, vegan = 120,
    scooter = 121, car = 122, iced = 123, protein = 124, can = 125,
    cocktail = 201, martini = 202, roll = 203, steak = 204, tumbler = 205, gold = 206, gift = 207, whole = 208, percent = 209, all = 210, crab = 211,
    receipt = 212,
}

local M = { P = P }

M.markup = { app = 1.3, steep = 1.8, brutal = 3, game = 1, free = 0 } -- delivery apps cost more than the shop: the player says how much (see eatme_settings)

-- The categories, left and right on the first page. A place can be in several.
M.cats = {
    { "All", P.all }, { "Favorites" }, -- your own: no picture, the page draws a heart
    { "Fast food", P.burger }, { "Italian", P.margherita }, { "Mexican", P.taco }, { "Caribbean", P.empanada },
    { "Surf & turf", P.crab }, { "Breakfast", P.croissant }, { "Sweets", P.donut }, { "Healthy", P.apple }, { "Drinks", P.cocktail },
    { "Groceries", P.bag },
}

M.places = {
    {
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_restaurantstaffcasual_00" },
        name = "Pizza This", cats = { "Italian", "Fast food" }, kind = "Pizza", line = "No refunds, extra regret", art = P.pepperoni, tint = 0x8E2B1D, pizza = true,
        spots = { { 1752, 689 } },
        dishes = {
            { "Pepperoni Pizza", "One slice. No regrets.", 7, 0x9D3B8A1D, { SLICE }, P.pepperoni },
            { "Margherita Pizza", "For people who fear flavor.", 5, 0xA0A290F7, { SLICE }, P.margherita },
            { "Cuban Pizza", "Two cultures, both upset.", 8, 0x92D8F570, { SLICE }, P.pepperoni },
            { "Empanada", "A pizza with stage fright.", 5, 0x14EB6F31, { PASTRY }, P.empanada },
            { "eCola", "Deliciously infectious.", 2, 0x4990FB84, { CAN }, P.cola },
            { "Sprunk", "The essence of life. In a can.", 2, 0x65136655, { CAN }, P.sprunk },
            { "Barracho Beer", "Ice cold. Mostly foam.", 4, 0x49A19CB4, { BEER }, P.beer },
        },
    },
    {
        staff = { m = "s_m_x_aa_burgershotstaff_00", f = "s_f_x_aa_burgershotstaff_00" },
        name = "Burger Shot", cats = { "Fast food" }, kind = "Burgers", line = "Bleeder than ever", art = P.burger, tint = 0x99600F,
        spots = { { -2551, -3380 } },
        dishes = {
            { "Cheeseburger", "Real cheese. Allegedly.", 5, 0xD14F014F, { HAND }, P.burger },
            { "Double Cheeseburger", "Twice the paperwork.", 8, 0xFC4A19D5, { HAND }, P.burger },
            { "Regular Big Ball", "There is no small one.", 9, 0x79F84220, { HAND }, P.burger },
            { "Vegan Big Ball", "All ball, no bull.", 8, 0xF0B0863F, { HAND }, P.vegan },
            { "Rib Sandwich", "Boneless. Spineless too.", 8, 0xB91C1A16, { HAND }, P.burger },
            { "Milkshake", "Chew before you sip.", 4, 0x14F100E4, { CUP }, P.shake },
            { "Chocolate Shake", "Brown. That's the promise.", 5, 0xC0A2E2AB, { CUP }, P.shake },
            { "eCola, big cup", "Free refills of guilt.", 2, 0x8D5A713A, { CUP }, P.soda },
        },
    },
    {
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_restaurantstaffcasual_00" },
        name = "Cluckin' Bell", cats = { "Fast food" }, kind = "Chicken", line = "It died so you could dine", art = P.chicken, tint = 0xA8801B,
        spots = { { 1720, 1201 } },
        dishes = {
            { "Chicken Sandwich", "It crossed the wrong road.", 10, 0x9F8148BA, { HAND }, P.chicken },
            { "Rebel Rooster", "He had plans.", 9, 0x830B1D68, { HAND }, P.chicken },
            { "Reverse Chicken", "Bread inside. Don't ask.", 10, 0xE1AD7349, { HAND }, P.chicken },
            { "Elusive Chicken", "Took us weeks to catch.", 12, 0xDFD0351D, { HAND }, P.chicken },
            { "Cluckless Wonder", "No chicken was consulted.", 10, 0xA2DD9CF2, { HAND }, P.vegan },
            { "Lemonade", "When life gives you sugar.", 2, 0x1AF48C70, { CUP }, P.iced },
            { "Sprunk, big cup", "Green for a reason.", 2, 0x776EC55F, { CUP }, P.soda },
        },
    },
    {
        staff = { m = "s_m_x_aa_tacobomb_00", f = "s_f_x_aa_tacobomb_00" },
        name = "Taco Bomb", cats = { "Mexican", "Fast food" }, kind = "Tacos", line = "Handle with care", art = P.taco, tint = 0x33702F,
        spots = { { -5251, 3522 } },
        dishes = {
            { "Tacos", "Clear your schedule.", 9, 0x1282E3DB, { TACO }, P.taco },
            { "Taco Classico", "The original accident.", 9, 0xF7A4B231, { TACO }, P.taco },
            { "Plant Based Tacos", "Gentler. Not much.", 12, 0x0FBFDE55, { TACO }, P.taco },
            { "Torta Sandwich", "A taco that went to college.", 8, 0x5EC06554, { SUB, HAND }, P.sub },
            { "Slushie", "Brain freeze, no brain.", 4, 0x5E920DC3, { CUP }, P.shake },
            { "Pindayho Beer", "Puts out the fire. Briefly.", 6, 0x6F30B383, { BEER }, P.beer },
        },
    },
    {
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_baristacuban_00" },
        name = "Rosita's Cuban Cafe", cats = { "Caribbean" }, kind = "Cuban", line = "Like grandma, but it's $15", art = P.sub, tint = 0x1F6B72,
        spots = { { -1284, 394 } },
        dishes = {
            { "Cuban Sandwich", "Pressed, like charges.", 15, 0xF7FFC993, { SUB, HAND }, P.sub },
            { "Empanada", "Contents under pressure.", 5, 0x14EB6F31, { PASTRY }, P.empanada },
            { "Cuban Pizza", "Grandma said no.", 8, 0x92D8F570, { SLICE }, P.pepperoni },
            { "Griot Pork Sandwich", "The pig had it coming.", 15, 0x631CC8B4, { HAND }, P.sub },
            { "Cafecito", "Small cup. Big opinions.", 4, 0xF40AE860, { TINY }, P.coffee },
            { "Cafe Con Leche", "Milk for the brave.", 6, 0xD56562A8, { HOT }, P.coffee },
            { "Guarapo", "Sugar, squeezed for sugar.", 2, 0x9AD1C50D, { CUP }, P.green },
            { "Mango Juice", "One of your five a year.", 4, 0x2CD2D99F, { CUP }, P.juice },
        },
    },
    {
        staff = { m = "s_m_x_aa_baristahipstaff_00", f = "s_f_x_aa_baristahipstaff_00" },
        name = "Heavenly Holes", cats = { "Sweets", "Breakfast" }, kind = "Donuts", line = "Breakfast, technically", art = P.donut, tint = 0x96386A,
        spots = { { 1639, 869 }, { 1644, 982 } },
        dishes = {
            { "Glazed Donut", "The hole is free.", 3, 0x66BBE465, { DONUT }, P.donut },
            { "Candy Fish Donut", "Contains no fish. We hope.", 4, 0x31937DF3, { DONUT }, P.donut },
            { "Croissant", "Pronounced however you like.", 4, 0x42FBAF03, { PASTRY }, P.croissant },
            { "Breakfast Muffin", "Served until you give up.", 5, 0xD51DD931, { HAND }, P.muffin },
            { "Coffee", "Hot. Sue somebody else.", 3, 0x50DA89D7, { TAKEAWAY }, P.coffee },
            { "Cappuccino", "Coffee with a haircut.", 3, 0x4DE05583, { TAKEAWAY }, P.coffee },
            { "Iced Latte", "A dessert with a job.", 6, 0xCEABBA1B, { CUP }, P.iced },
        },
    },
    {
        staff = { m = "s_m_x_aa_delistaffhealthy_00", f = "s_f_x_aa_delistaffhealthy_00" },
        name = "Vivi's Vegan Deli", cats = { "Healthy" }, kind = "Vegan", line = "We will tell everyone", art = P.vegan, tint = 0x3E6B35,
        spots = { { -6887, 172 } },
        dishes = {
            { "Vegan Burger", "Tastes like being right.", 12, 0xBDCF6458, { HAND }, P.vegan },
            { "Plant Based Tacos", "Picked at a farm. Maybe.", 12, 0x0FBFDE55, { TACO }, P.taco },
            { "Cluckless Wonder", "The wonder is the price.", 10, 0xA2DD9CF2, { HAND }, P.vegan },
            { "Green Smoothie", "A lawn, but wet.", 8, 0x6E1ABAAE, { CUP }, P.green },
            { "Berry Smoothie", "Berries. Trust us.", 5, 0xB438459D, { CUP }, P.shake },
            { "Green Tea", "Hot water, high standards.", 2, 0x93E4D941, { HOT }, P.coffee },
            { "Apple", "An apple. We added a dollar.", 1, 0x810F012B, { APPLE }, P.apple },
        },
    },
    {
        staff = { m = "s_m_x_aa_hankswafflesstaff_00", f = "s_f_x_aa_hankswafflesstaff_00" },
        name = "Hank's Waffles", cats = { "Breakfast" }, kind = "Breakfast", line = "Open late, closed minded", art = P.waffle, tint = 0x8A5A1E,
        spots = { { -6188, 4527 } },
        dishes = {
            { "Chicken Waffle", "Lunch and breakfast, fighting.", 8, 0xCE64984F, { HAND }, P.waffle },
            { "Breakfast Waffle", "Egg in a syrup coat.", 8, 0xAF99A4B8, { HAND }, P.waffle },
            { "BLT Bagel", "The L is decorative.", 8, 0xBE016FFA, { HAND }, P.muffin },
            { "Prairie Sandwich", "Wide open. Falls apart.", 10, 0x75207F7A, { HAND }, P.sub },
            { "Orange Juice", "From concentrate and denial.", 4, 0x4E00D208, { CUP }, P.juice },
            { "Diner Coffee", "Been here since Tuesday.", 3, 0x6B4582D8, { HOT }, P.coffee },
        },
    },
    {
        staff = { m = "s_m_x_aa_foodtruckstaff_00", f = "s_f_x_aa_foodtruckstaff_00" },
        name = "Chihuahua Hotdogs", cats = { "Fast food" }, kind = "Hot dogs", line = "Small dog, big bark", art = P.dog, tint = 0x9A3412,
        spots = { { 1724, 846 } },
        dishes = {
            { "Hot Dog", "Don't read the label.", 4, 0xC592A013, { DOG }, P.dog },
            { "Swamp Dog", "Locally sourced. Sorry.", 4, 0xA6222DC2, { DOG }, P.dog },
            { "Boiled Peanuts", "Wet nuts, state treasure.", 4, 0x71000841, { 0xFC770FE7 }, P.chips },
            { "Gator Tail Sandwich", "It would have eaten you.", 8, 0xC8C5B969, { HAND }, P.sub },
            { "Mr Enigma Soda", "Nobody knows. Drink up.", 2, 0xB85AD916, { CAN }, P.can },
            { "Patriot Beer", "Tastes like a parade.", 5, 0x82FD0B7D, { BEER }, P.beer },
        },
    },
    {
        staff = { m = "s_m_x_aa_concessionstaff_00", f = "s_f_x_aa_restaurantstafficecream_00" },
        name = "Flamingo's Ice Cream", cats = { "Sweets" }, kind = "Ice cream", line = "It will melt on the way", art = P.cone, tint = 0xB24B78,
        spots = { { 1726, 868 } },
        dishes = {
            { "Vanilla Ice Cream", "The safe word of flavors.", 6, 0x6400F08F, { CONE }, P.cone },
            { "Strawberry Ice Cream", "Pink is a flavor.", 6, 0x49833B94, { CONE }, P.cone },
            { "Chocolate Chip", "Chips, minus the salt.", 6, 0x5AA9DDE1, { CONE }, P.cone },
            { "Strawberry Shake", "Ice cream that gave up.", 5, 0x05D43B8B, { CUP }, P.shake },
            { "Banana Shake", "Potassium, with a straw.", 5, 0x85921911, { CUP }, P.shake },
            { "Coconut Slushie", "Beach, minus the sand.", 4, 0x6A96BD85, { CUP }, P.shake },
        },
    },
    {
        staff = { m = "s_m_x_aa_baristafranchise_00", f = "s_f_x_aa_baristafranchise_00" },
        name = "Bean Machine", cats = { "Breakfast" }, kind = "Coffee", line = "Personality, $6 a cup", art = P.coffee, tint = 0x5A3B28,
        spots = { { 1633, 470 }, { 1885, 1352 }, { -411, 1640 } },
        dishes = {
            { "Coffee", "Black, like the mood.", 5, 0xE92E30F3, { HOT }, P.coffee },
            { "Candyshot Coffee", "Two bad ideas, one lid.", 6, 0x9088C936, { HOT }, P.coffee },
            { "Iced Latte", "Cold, wet and overpriced.", 6, 0xCEABBA1B, { CUP }, P.iced },
            { "Iced Tea", "Tea that missed its moment.", 4, 0x17169BF3, { CUP }, P.iced },
            { "Croissant", "Yesterday's. Artisanal.", 4, 0x42FBAF03, { PASTRY }, P.croissant },
            { "BLT Bagel", "Holey, but not sacred.", 8, 0xBE016FFA, { HAND }, P.muffin },
        },
    },
    {
        staff = { m = "s_m_x_aa_shopliquor_00", f = "s_f_x_aa_shopliquor_00" },
        name = "Uncle Jack's Liquor", cats = { "Drinks" }, kind = "Drinks", line = "The uncle you hide", art = P.wine, tint = 0x4B2A5C,
        spots = { { -400, 1255 } },
        dishes = {
            { "Pisswasser", "You get what you paid.", 3, 0xB95F78D2, { BEER }, P.beer },
            { "Barracho Beer", "Tomorrow is a rumor.", 4, 0x49A19CB4, { BEER }, P.beer },
            { "Logger Beer", "Chops you down slowly.", 5, 0x17DFA60F, { BEER }, P.beer },
            { "Pride Brew Lager", "Goes before the fall.", 5, 0x1F206A98, { BEER }, P.beer },
            { "Valley Chardonnay", "Notes of oak and divorce.", 10, 0xC06CA316, { WINE }, P.wine },
            { "Twisted Merlot", "Red. Pairs with regret.", 10, 0x8B8121A8, { WINE }, P.wine },
            { "Guzzelle Rose", "Pink, so it's lunch.", 10, 0x17ACB3C9, { WINE }, P.wine },
            { "Gros Poulet", "Champagne for chicken.", 16, 0x1232AB7D, { WINE }, P.champagne },
            { "La Nuit Etoilee", "You'll see stars.", 29, 0x18F783FC, { WINE }, P.champagne },
        },
    },
    {
        staff = { m = "s_m_x_aa_shopkeeperconveniencestorefranchise_00", f = "s_f_x_aa_shopkeeperconveniencestorefranchise_00" },
        name = "24/7 Supermarket", cats = { "Groceries" }, kind = "Snacks", line = "Never closed, never clean", art = P.bag, tint = 0x21588A, home = true,
        spots = { { -1993, -5345 }, { -428, 1636 } },
        -- The last number: the one sold here before, when it still came in a bag, ready to eat. Past orders and old bags have it.
        dishes = {
            { "Sub Sandwich", "Built Monday. Sold Friday.", 5, 0xB34B51F9, { SUB, HAND }, P.sub, 0xF0218820 },
            { "Bocadillos Chips", "Half air. Your air now.", 3, 0x590FF684, { CHIPS }, P.chips, 0x1E9FA0BA },
            { "Quads Chips", "Never skip bag day.", 3, 0xE4679774, { CHIPS }, P.chips, 0x703BDA1B },
            { "Candybox Chocolate", "For the hard feelings.", 1, 0x016F1802, { BAR }, P.bar, 0x63D38F18 },
            { "Throb Protein Bar", "Chalk, with ambition.", 3, 0xFB46C2FD, { BAR }, P.bar, 0x903BEE40 },
            { "Protein Shake", "Loud gym, quiet dreams.", 6, 0x559C7B9F, { BOTTLE }, P.protein, 0xE3993CA6 },
            { "Apple", "Doctor hates this one.", 1, 0x4406FED0, { APPLE }, P.apple, 0x810F012B },
            { "Raine Water", "It fell from the sky. $2.", 2, 0x69BC5388, { BOTTLE }, P.water, 0x54A26FAD },
            { "Coconut Water", "Sweat of the coconut.", 5, 0x0DB663CA, { GLASS }, P.juice },
            { "eCola", "Deliciously infectious.", 2, 0x74D97430, { CAN }, P.cola, 0x4990FB84 },
            { "Sprunk", "Now with more green.", 2, 0x3F9C09B6, { CAN }, P.sprunk, 0x65136655 },
            { "Lavazas Beer Can", "Dinner, in a hurry.", 4, 0xA8B4C17A, { CAN }, P.can, 0x8019DF14 },
        },
    },
    {
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_restaurantstaffcasual_00" },
        name = "Zoom Burger", cats = { "Fast food" }, kind = "Burgers", line = "Fast is not a flavor", art = P.burger, tint = 0x7A2E63,
        spots = { { 1723, 836 } },
        dishes = {
            { "Cheeseburger", "Made in nine seconds.", 5, 0xD14F014F, { HAND }, P.burger },
            { "Double Cheeseburger", "Eighteen seconds.", 8, 0xFC4A19D5, { HAND }, P.burger },
            { "Vegan Burger", "The slow one.", 12, 0xBDCF6458, { HAND }, P.vegan },
            { "Rib Sandwich", "No bones. No questions.", 8, 0xB91C1A16, { HAND }, P.burger },
            { "Milkshake", "Hold on to something.", 4, 0x38D67A2E, { CUP }, P.shake },
            { "Strawberry Shake", "Seen a strawberry once.", 5, 0x05D43B8B, { CUP }, P.shake },
            { "Fizzazz Soda", "Bubbles with a lawyer.", 2, 0x1A5650DC, { CAN }, P.can },
            { "Root Beer", "No beer. Some root.", 5, 0x8B9002AC, { CUP }, P.soda },
        },
    },
    {
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_restaurantstaffcasual_00" },
        name = "Al Dente's", cats = { "Italian" }, kind = "Italian", line = "Undercooked on purpose", art = P.margherita, tint = 0x2F6040,
        spots = { { 1646, 195 } },
        dishes = {
            { "Margherita Pizza", "Three colors, one flavor.", 5, 0xA0A290F7, { SLICE }, P.margherita },
            { "Pepperoni Pizza", "Not from Italy. Shh.", 7, 0x9D3B8A1D, { SLICE }, P.pepperoni },
            { "Twisted Merlot", "The waiter is judging you.", 10, 0x8B8121A8, { WINE }, P.wine },
            { "Vezelay Bordeaux", "French. We don't discuss it.", 18, 0x823BCD3C, { WINE }, P.wine },
            { "Tamarro Spritz", "Orange. Bitter. Tanned.", 16, 0x34AE4211, { GLASS }, P.cocktail },
            { "Espresso Martini", "Awake and wrong.", 9, 0x566012A9, { MARTINI }, P.martini },
            { "Cappuccino", "After 11? How dare you.", 3, 0x4DE05583, { TAKEAWAY }, P.coffee },
        },
    },
    {
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_restaurantstaffcasual_00" },
        name = "Homeslice", cats = { "Italian", "Fast food" }, kind = "Pizza", line = "Your slice or mine", art = P.pepperoni, tint = 0x7C3A12,
        spots = { { 1419, 1267 } },
        dishes = {
            { "Pepperoni Pizza", "Fold it like a pro.", 7, 0x9D3B8A1D, { SLICE }, P.pepperoni },
            { "Margherita Pizza", "Cheese, tomato, silence.", 5, 0xA0A290F7, { SLICE }, P.margherita },
            { "Cuban Pizza", "Extra cheese, extra debate.", 8, 0x92D8F570, { SLICE }, P.pepperoni },
            { "Root Beer", "For the designated eater.", 5, 0x8B9002AC, { CUP }, P.soda },
            { "eCola", "Goes with everything. Sadly.", 2, 0x4990FB84, { CAN }, P.cola },
            { "Lavazas Beer", "The cheap one.", 4, 0x71E14C35, { BEER }, P.beer },
            { "Steamboat Beer", "Slow, loud, full of gas.", 9, 0x54511C20, { GLASS }, P.beer },
        },
    },
    {
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_restaurantstaffcasual_00" },
        name = "Nery's Taqueria", cats = { "Mexican" }, kind = "Mexican", line = "Two napkins. Good luck.", art = P.taco, tint = 0xA04A17,
        spots = { { 1639, 859 } },
        dishes = {
            { "Tacos", "Three bites, one shirt.", 9, 0x1282E3DB, { TACO }, P.taco },
            { "Taco Classico", "Older than the city.", 9, 0xF7A4B231, { TACO }, P.taco },
            { "Torta Sandwich", "Bread with a mission.", 8, 0x5EC06554, { SUB, HAND }, P.sub },
            { "Plant Based Tacos", "Nery cried making these.", 12, 0x0FBFDE55, { TACO }, P.taco },
            { "Margarita", "Salt on every wound.", 12, 0xE390D3F5, { MARTINI }, P.martini },
            { "Tequila Sunrise", "You will see it.", 12, 0xD5D022E7, { MARTINI }, P.cocktail },
            { "Tequila Shot", "Small glass, long night.", 6, 0x2649913B, { TEQUILA }, P.tumbler },
            { "Pindayho Beer", "Lime not included.", 6, 0x82C50F74, { BEER }, P.beer },
        },
    },
    {
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_restaurantstaffcasual_00" },
        name = "Chez Lovelie", cats = { "Caribbean" }, kind = "Haitian", line = "Eat first. Talk later.", art = P.empanada, tint = 0x26508A,
        spots = { { -1264, 1173 } },
        dishes = {
            { "Griot Pork Sandwich", "Fried twice, loved once.", 15, 0x631CC8B4, { HAND }, P.sub },
            { "Jamaican Patty", "Lost, but welcome.", 5, 0x6D7F58CB, { PASTRY }, P.empanada },
            { "Red Snapper Sandwich", "It snapped first.", 16, 0xB63B38F6, { HAND }, P.roll },
            { "Mango Juice", "Sticky for days.", 4, 0x2CD2D99F, { CUP }, P.juice },
            { "Pineapple Juice", "It bites back.", 4, 0x8CD6ECFA, { CUP }, P.juice },
            { "Coconut Water", "Straight from the tree. Ish.", 5, 0x84E16624, { TUMBLER }, P.water },
            { "Rum Runner", "Nobody runs after two.", 14, 0xDE112231, { TALL }, P.cocktail },
        },
    },
    {
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_restaurantstaffcasual_00" },
        name = "Calypso's Crab House", cats = { "Surf & turf" }, kind = "Seafood", line = "Crabs. The good kind.", art = P.crab, tint = 0x1D5F7A,
        spots = { { -1047, 1603 } },
        dishes = {
            { "Shrimp Roll", "Small animal, big bill.", 16, 0x152A5231, { SUB, HAND }, P.roll },
            { "Crawfish Po-Boy", "Po, but not cheap.", 8, 0x4CDDC18F, { SUB, HAND }, P.roll },
            { "Red Snapper Sandwich", "Caught today. Which today?", 16, 0xB63B38F6, { HAND }, P.roll },
            { "Gator Tail Sandwich", "Technically seafood.", 8, 0xC8C5B969, { HAND }, P.sub },
            { "White Wine", "Goes with fish and guilt.", 8, 0xC0333875, { GLASS }, P.wine },
            { "Blue Lagoon", "Same blue as the pool.", 10, 0x6BD13AB5, { TALL }, P.cocktail },
            { "Dignity Lager", "Leave yours at the door.", 5, 0xE2066C90, { BEER }, P.beer },
        },
    },
    {
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_restaurantstaffcasual_00" },
        name = "Bull & Buck Steakhouse", cats = { "Surf & turf" }, kind = "Steakhouse", line = "Cows hate this place", art = P.steak, tint = 0x5B2222,
        spots = { { -844, -2070 } },
        dishes = {
            { "Steak Sub", "A cow, in a hurry.", 11, 0x5671B699, { SUB, HAND }, P.steak },
            { "Gold Leaf Burger", "You can't taste the gold.", 94, 0x58DD77E8, { HAND }, P.gold },
            { "Rib Sandwich", "Hands only. House rule.", 8, 0xB91C1A16, { HAND }, P.burger },
            { "Vezelay Bordeaux", "Swirl it. Say 'oak'.", 18, 0x823BCD3C, { WINE }, P.wine },
            { "Old Fashioned", "So is the owner.", 10, 0x12974411, { TUMBLER }, P.tumbler },
            { "Scotch, on ice", "The ice is extra. No, really.", 12, 0xF1F30F1F, { GLASS }, P.tumbler },
            { "Cognac", "For closing deals.", 21, 0x269DA594, { GLASS }, P.tumbler },
        },
    },
    {
        staff = { m = "s_m_x_aa_baristahipstaff_00", f = "s_f_x_aa_baristahipstaff_00" },
        name = "Colette French Bakery", cats = { "Breakfast", "Sweets" }, kind = "Bakery", line = "Rude, but fresh", art = P.croissant, tint = 0x4A5590,
        spots = { { 1735, 412 } },
        dishes = {
            { "Croissant", "She made it. Be grateful.", 4, 0x42FBAF03, { PASTRY }, P.croissant },
            { "Koppe Pan", "A bun on vacation.", 9, 0x27D2F782, { SUB, HAND }, P.sub },
            { "Breakfast Muffin", "She did not want to sell it.", 5, 0xD51DD931, { HAND }, P.muffin },
            { "French Coffee", "Same coffee. With contempt.", 8, 0xB722805D, { HOT }, P.coffee },
            { "Cappuccino", "Milk foam, no smile.", 3, 0x4DE05583, { TAKEAWAY }, P.coffee },
            { "Mimosa", "Juice with a secret.", 10, 0xED869C68, { WINE }, P.juice },
            { "Kunzite Rose", "Champagne for breakfast. Ok.", 30, 0x7B59C3A3, { WINE }, P.champagne },
        },
    },
    {
        staff = { m = "s_m_x_aa_delistaffhealthy_00", f = "s_f_x_aa_delistaffhealthy_00" },
        name = "Happy Juice", cats = { "Healthy", "Drinks" }, kind = "Juice bar", line = "Vitamins with an attitude", art = P.juice, tint = 0xA85A12,
        spots = { { 1770, 919 } },
        dishes = {
            { "Sawgrass Smoothie", "Mowed this morning.", 8, 0x4451671C, { CUP }, P.green },
            { "Blitz Green Smoothie", "Tastes like discipline.", 5, 0xF309C73B, { BOTTLE }, P.green },
            { "Blitz Berry Smoothie", "Stains everything.", 5, 0x0547EBB7, { BOTTLE }, P.shake },
            { "Blue Buddy Juice", "No fruit is this blue.", 5, 0x7D78B996, { CUP }, P.iced },
            { "Candyfish Juice", "Pulp or scales?", 5, 0x96FB4B5B, { CUP }, P.juice },
            { "Heart & Sole Juice", "Pressed with feeling.", 5, 0xC793DFAE, { CUP }, P.shake },
            { "Pineapple Juice", "Spiky outside. Like you.", 4, 0x8CD6ECFA, { CUP }, P.juice },
            { "Protein Shake", "For muscles you will get.", 6, 0xE3993CA6, { BOTTLE }, P.protein },
        },
    },
    {
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_restaurantstaffcasual_00" },
        name = "Laurie's Cocktail Lounge", cats = { "Drinks" }, kind = "Cocktails", line = "Bad ideas, well shaken", art = P.cocktail, tint = 0x6A2A6E,
        spots = { { 1627, 1368 } },
        dishes = {
            { "Mojito", "A salad, basically.", 10, 0x560BCF31, { GLASS }, P.cocktail },
            { "Pina Colada", "And getting caught.", 14, 0xCFC9952A, { TALL }, P.cocktail },
            { "Frozen Mango Daiquiri", "A slushie with a record.", 11, 0x1F0B266B, { TALL }, P.cocktail },
            { "Hurricane", "Category two. Per glass.", 10, 0x0110FAC4, { TALL }, P.cocktail },
            { "Bloody Mary", "Brunch, but violent.", 20, 0xA2DED0A5, { GLASS }, P.cocktail },
            { "Apple Martini", "One of your five a day.", 10, 0x6761F7F5, { MARTINI }, P.martini },
            { "Vodka Sprunk Fuel", "Up and down at once.", 12, 0x5B24B1B1, { GLASS }, P.cocktail },
            { "Whiskey Shot", "Just the one. Sure.", 6, 0x083521E6, { SHOT }, P.tumbler },
        },
    },
    {
        -- home: delivered in a box, for the fridge. Only products of eatme_goods (kept by the mod when the game has no place for them), or products the game shows in a fridge (tag C2973247), has a place for at home (slot
        -- D140C7B7) and takes out of your home when you drink them (no tag 11B4E26F).
        staff = { m = "s_m_x_aa_restaurantstaffcasual_00", f = "s_f_x_aa_restaurantstaffcasual_00" },
        name = "Mami's Grocery", cats = { "Groceries" }, kind = "Groceries", line = "Fill that sad fridge", art = P.bag, tint = 0x2F6B3A, home = true,
        spots = { { -1685, -2100 } },
        dishes = {
            { "Raine Water", "For the plants. Or you.", 1, 0x69BC5388, { BOTTLE }, P.water },
            { "Sprunk Fuel", "Sleep is for tomorrow.", 2, 0xF1141769, { CAN }, P.sprunk },
            { "Pindayho Beer", "The fridge light's friend.", 2, 0x644970A6, { BEER }, P.beer },
            { "Barracho Beer", "Foam to go.", 2, 0x9A004546, { BEER }, P.beer },
            { "Pisswasser Pilsner", "You read it right.", 2, 0xF6267653, { BEER }, P.beer },
            { "Stronzo Beer", "Italian for sorry.", 3, 0xBD76596E, { BEER }, P.beer },
            { "Dreich Pilsner", "Tastes like the weather.", 3, 0xA3E67035, { BEER }, P.beer },
        },
    },
}

-- Couriers, said while they are on the way.
M.couriers = {
    m = { "Dwayne", "Chuck", "Brayden", "Osvaldo", "Big Rick", "Hector", "Gus", "Andre", "Paulie", "Kyle" },
    f = { "Marisol", "Yoli", "Tammy", "Brandi", "Destiny", "Dolores", "Big Linda", "Kayla", "Janelle", "Rosa" },
}

return M
