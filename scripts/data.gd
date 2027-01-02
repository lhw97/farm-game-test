extends RefCounted
# All balancing lives here: times are in seconds, prices in coins.

const GRID = 16

# Raised when an update adds things that older versions of the game cannot show.
const VERSION = 5

# New fields per level, and the faster rate after this level.
const FIELDS = {"start": 6, "each": 3, "boost_level": 15, "boost": 5}

# Land grows by 2 tiles on the two far sides with each purchase.
const LAND = [200, 800, 1800, 3200, 5000]

# Building upgrades: how many times each one can be bought with points.
# "luck" opens once the others are full: +5% chance each to double what is made.
const UPS = {"par": 4, "out": 4, "spd": 10, "luck": 10}

# Helpers work every few seconds while the game is open on at least one device.
const HELPERS = {"gap": 3.0, "fields": 6}

# Assistants are paid for a number of minutes. Coins per minute; a building's price is its cost + 50, divided by 10.
const SHIFTS = [5, 10, 15, 30]
const PAY = {"farmer": 40, "clerk": 50}

# The sales assistant: unlock level and hiring cost.
const CLERK = {"l": 25, "c": 4000}

# Cost of the 7th to 12th place at the farm stand.
const MORE_STAND = [300, 900, 1800, 3000, 4500, 6500]

# Amounts to pick quickly at the farm stand. Above the first one they need this level.
const BULK = {"l": 25, "sizes": [10, 20, 30, 40, 50]}

# Space added by each storage upgrade. Later ones add as much as the last.
const SPACE = [50, 100, 200, 300, 400, 500]

# Farm stand prices: name, share of the full price, seconds to sell.
const SALE = [["Quick", 0.8, 8.0], ["Fair", 1.0, 25.0], ["High", 1.4, 80.0]]

# Orders 7 to 12 ask for this many times more and pay that much more too.
const BIG_ORDER = 5

# Orders 13 to 18 ask for 4 items, this many times a normal amount and up to a limit of each.
const BULK_ORDER = {"times": 10, "max": 100, "kinds": 4}

# Cost of the 7th to 18th order.
const MORE_ORDERS = [150, 600, 1350, 2400, 3750, 5400, 7350, 9600, 12150, 15000, 18150, 21600]

# The three sizes of orders, also used for the three special orders.
const TIERS = ["Normal", "Big", "Bulk"]

# A fruit tree gives fruit this many times before it must be planted again.
const PICKS = 3

# Each flower bed this close to a hive makes honey 10% faster, up to 5 beds.
const BEE_RANGE = 3

# Special orders: unlock level, time limits in minutes for each size, pay per base price (7.25 is 5x a normal order), rest time.
const SPECIAL = {"l": 3, "mins": [[5, 8], [8, 12], [12, 15]], "coins": 7.25, "xp": 3.0, "rest": 600, "retry": 300}

# Cost of the 2nd and 3rd special order, and of each 10% cut in the wait between them.
const MORE_SPECIALS = [1500, 5000]
const FASTER_SPECIALS = [400, 900, 1600, 2500, 3600]

# name, storage, price, xp
const ITEMS = {
	"wheat": {"n": "Wheat", "s": "silo", "p": 3, "xp": 1},
	"corn": {"n": "Corn", "s": "silo", "p": 6, "xp": 1},
	"carrot": {"n": "Carrot", "s": "silo", "p": 9, "xp": 2},
	"cane": {"n": "Sugarcane", "s": "silo", "p": 12, "xp": 2},
	"potato": {"n": "Potato", "s": "silo", "p": 15, "xp": 3},
	"pumpkin": {"n": "Pumpkin", "s": "silo", "p": 20, "xp": 4},
	"strawberry": {"n": "Strawberry", "s": "silo", "p": 26, "xp": 5},
	"blueberry": {"n": "Blueberry", "s": "silo", "p": 30, "xp": 5},
	"raspberry": {"n": "Raspberry", "s": "silo", "p": 36, "xp": 6},
	"grape": {"n": "Grape", "s": "silo", "p": 44, "xp": 7},
	"apple": {"n": "Apple", "s": "silo", "p": 32, "xp": 4},
	"orange": {"n": "Orange", "s": "silo", "p": 42, "xp": 5},
	"cherry": {"n": "Cherry", "s": "silo", "p": 54, "xp": 6},
	"feed_chicken": {"n": "Chicken feed", "s": "barn", "p": 5, "xp": 1},
	"feed_cow": {"n": "Cow feed", "s": "barn", "p": 8, "xp": 1},
	"feed_sheep": {"n": "Sheep feed", "s": "barn", "p": 13, "xp": 2},
	"egg": {"n": "Egg", "s": "barn", "p": 14, "xp": 2},
	"milk": {"n": "Milk", "s": "barn", "p": 24, "xp": 3},
	"wool": {"n": "Wool", "s": "barn", "p": 40, "xp": 5},
	"bread": {"n": "Bread", "s": "barn", "p": 20, "xp": 3},
	"cornbread": {"n": "Corn bread", "s": "barn", "p": 55, "xp": 7},
	"muffin": {"n": "Carrot muffin", "s": "barn", "p": 62, "xp": 8},
	"sugar": {"n": "Sugar", "s": "barn", "p": 40, "xp": 5},
	"syrup": {"n": "Syrup", "s": "barn", "p": 72, "xp": 9},
	"cream": {"n": "Cream", "s": "barn", "p": 40, "xp": 5},
	"butter": {"n": "Butter", "s": "barn", "p": 75, "xp": 9},
	"cheese": {"n": "Cheese", "s": "barn", "p": 110, "xp": 13},
	"fries": {"n": "Fries", "s": "barn", "p": 70, "xp": 9},
	"pie": {"n": "Pumpkin pie", "s": "barn", "p": 150, "xp": 18},
	"cake": {"n": "Berry cake", "s": "barn", "p": 230, "xp": 26},
	"scarf": {"n": "Scarf", "s": "barn", "p": 130, "xp": 16},
	"hat": {"n": "Woolly hat", "s": "barn", "p": 190, "xp": 22},
	"honey": {"n": "Honey", "s": "barn", "p": 60, "xp": 7},
	"flour": {"n": "Flour", "s": "barn", "p": 16, "xp": 2},
	"muffin_blue": {"n": "Blueberry muffin", "s": "barn", "p": 165, "xp": 19},
	"yogurt": {"n": "Raspberry yogurt", "s": "barn", "p": 205, "xp": 23},
	"juice_grape": {"n": "Grape juice", "s": "barn", "p": 200, "xp": 22},
	"juice_orange": {"n": "Orange juice", "s": "barn", "p": 195, "xp": 22},
	"pancake": {"n": "Honey pancakes", "s": "barn", "p": 225, "xp": 25},
	"sweater": {"n": "Sweater", "s": "barn", "p": 290, "xp": 32},
	"blanket": {"n": "Blanket", "s": "barn", "p": 370, "xp": 40},
	"jam_blue": {"n": "Blueberry jam", "s": "barn", "p": 210, "xp": 24},
	"jam_rasp": {"n": "Raspberry jam", "s": "barn", "p": 235, "xp": 26},
	"jam_apple": {"n": "Apple jam", "s": "barn", "p": 225, "xp": 25},
	"jam_cherry": {"n": "Cherry jam", "s": "barn", "p": 360, "xp": 38},
}

const CROPS = {
	"wheat": {"l": 1, "t": 15, "c": 0},
	"corn": {"l": 2, "t": 40, "c": 2},
	"carrot": {"l": 3, "t": 75, "c": 3},
	"cane": {"l": 5, "t": 120, "c": 4},
	"potato": {"l": 6, "t": 180, "c": 5},
	"pumpkin": {"l": 7, "t": 300, "c": 7},
	"strawberry": {"l": 8, "t": 480, "c": 9},
	"blueberry": {"l": 20, "t": 360, "c": 10},
	"raspberry": {"l": 25, "t": 540, "c": 12},
	"grape": {"l": 30, "t": 720, "c": 14},
}

# "b" is the building that makes it, "o" the amount produced
const RECIPES = {
	"feed_chicken": {"b": "mill", "l": 2, "t": 30, "o": 3, "in": {"wheat": 2, "corn": 1}},
	"feed_cow": {"b": "mill", "l": 4, "t": 80, "o": 3, "in": {"corn": 2, "carrot": 1}},
	"feed_sheep": {"b": "mill", "l": 6, "t": 120, "o": 3, "in": {"carrot": 2, "potato": 1}},
	"bread": {"b": "bakery", "l": 2, "t": 60, "o": 1, "in": {"wheat": 3}},
	"cornbread": {"b": "bakery", "l": 2, "t": 120, "o": 1, "in": {"corn": 2, "egg": 2}},
	"muffin": {"b": "bakery", "l": 3, "t": 180, "o": 1, "in": {"carrot": 2, "wheat": 2, "egg": 1}},
	"cream": {"b": "dairy", "l": 4, "t": 120, "o": 1, "in": {"milk": 1}},
	"butter": {"b": "dairy", "l": 5, "t": 240, "o": 1, "in": {"milk": 2}},
	"cheese": {"b": "dairy", "l": 6, "t": 360, "o": 1, "in": {"milk": 3}},
	"sugar": {"b": "press", "l": 5, "t": 120, "o": 1, "in": {"cane": 2}},
	"syrup": {"b": "press", "l": 6, "t": 240, "o": 1, "in": {"cane": 4}},
	"fries": {"b": "kitchen", "l": 7, "t": 180, "o": 1, "in": {"potato": 3}},
	"pie": {"b": "kitchen", "l": 7, "t": 360, "o": 1, "in": {"pumpkin": 2, "egg": 2, "sugar": 1}},
	"cake": {"b": "kitchen", "l": 8, "t": 480, "o": 1, "in": {"strawberry": 3, "cream": 1, "sugar": 1}},
	"scarf": {"b": "weaver", "l": 8, "t": 480, "o": 1, "in": {"wool": 2}},
	"hat": {"b": "weaver", "l": 9, "t": 720, "o": 1, "in": {"wool": 3}},
	"flour": {"b": "mill", "l": 14, "t": 80, "o": 1, "in": {"wheat": 3}},
	"muffin_blue": {"b": "bakery", "l": 21, "t": 300, "o": 1, "in": {"blueberry": 2, "flour": 1, "egg": 1}},
	"yogurt": {"b": "dairy", "l": 26, "t": 400, "o": 1, "in": {"milk": 2, "raspberry": 2}},
	"juice_grape": {"b": "press", "l": 30, "t": 300, "o": 1, "in": {"grape": 3}},
	"juice_orange": {"b": "press", "l": 28, "t": 300, "o": 1, "in": {"orange": 3}},
	"pancake": {"b": "kitchen", "l": 15, "t": 420, "o": 1, "in": {"flour": 2, "egg": 2, "honey": 1}},
	"sweater": {"b": "weaver", "l": 11, "t": 840, "o": 1, "in": {"wool": 4}},
	"blanket": {"b": "weaver", "l": 13, "t": 1080, "o": 1, "in": {"wool": 5}},
	"jam_blue": {"b": "jam", "l": 20, "t": 480, "o": 1, "in": {"blueberry": 3, "sugar": 1}},
	"jam_rasp": {"b": "jam", "l": 25, "t": 540, "o": 1, "in": {"raspberry": 3, "sugar": 1}},
	"jam_apple": {"b": "jam", "l": 25, "t": 480, "o": 1, "in": {"apple": 3, "sugar": 1}},
	"jam_cherry": {"b": "jam", "l": 30, "t": 600, "o": 1, "in": {"cherry": 3, "honey": 1}},
}

# k: kind, z: footprint in tiles, l: unlock level, c: cost, m: max owned, cat: shop tab
const THINGS = {
	"field": {"n": "Field", "k": "field", "z": 1, "l": 1, "c": 15, "m": 150, "cat": "farm"},
	"coop": {"n": "Chicken coop", "k": "pen", "z": 2, "l": 2, "c": 50, "m": 2, "cat": "farm", "a": "chicken", "feed": "feed_chicken", "give": "egg", "t": 60, "cap": 5, "ac": 20},
	"pasture": {"n": "Cow pasture", "k": "pen", "z": 3, "l": 4, "c": 180, "m": 2, "cat": "farm", "a": "cow", "feed": "feed_cow", "give": "milk", "t": 180, "cap": 4, "ac": 60},
	"sheepfold": {"n": "Sheep fold", "k": "pen", "z": 3, "l": 6, "c": 400, "m": 2, "cat": "farm", "a": "sheep", "feed": "feed_sheep", "give": "wool", "t": 360, "cap": 4, "ac": 120},
	"mill": {"n": "Feed mill", "k": "make", "z": 2, "l": 2, "c": 40, "m": 1, "cat": "build"},
	"bakery": {"n": "Bakery", "k": "make", "z": 2, "l": 2, "c": 70, "m": 1, "cat": "build"},
	"dairy": {"n": "Dairy", "k": "make", "z": 2, "l": 4, "c": 220, "m": 1, "cat": "build"},
	"press": {"n": "Sugar press", "k": "make", "z": 2, "l": 5, "c": 350, "m": 1, "cat": "build"},
	"kitchen": {"n": "Kitchen", "k": "make", "z": 2, "l": 7, "c": 700, "m": 1, "cat": "build"},
	"weaver": {"n": "Weaver", "k": "make", "z": 2, "l": 8, "c": 1000, "m": 1, "cat": "build"},
	"jam": {"n": "Jam maker", "k": "make", "z": 2, "l": 20, "c": 1800, "m": 1, "cat": "build"},
	"hut": {"n": "Farmer's hut", "k": "hut", "z": 2, "l": 20, "c": 3000, "m": 1, "cat": "build"},
	"tree_apple": {"n": "Apple tree", "k": "tree", "z": 1, "l": 25, "c": 120, "m": 8, "cat": "orchard", "give": "apple", "t": 480, "y": 3},
	"tree_orange": {"n": "Orange tree", "k": "tree", "z": 1, "l": 28, "c": 180, "m": 8, "cat": "orchard", "give": "orange", "t": 720, "y": 3},
	"tree_cherry": {"n": "Cherry tree", "k": "tree", "z": 1, "l": 30, "c": 260, "m": 8, "cat": "orchard", "give": "cherry", "t": 960, "y": 3},
	"hive": {"n": "Beehive", "k": "hive", "z": 1, "l": 15, "c": 500, "m": 6, "cat": "orchard", "give": "honey", "t": 600, "y": 1},
	"flowers": {"n": "Flower bed", "k": "deco", "z": 1, "l": 1, "c": 20, "m": 30, "cat": "deco"},
	"hay": {"n": "Hay bale", "k": "deco", "z": 1, "l": 2, "c": 30, "m": 30, "cat": "deco"},
	"bush": {"n": "Bush", "k": "deco", "z": 1, "l": 2, "c": 25, "m": 30, "cat": "deco"},
	"lantern": {"n": "Lantern", "k": "deco", "z": 1, "l": 3, "c": 60, "m": 30, "cat": "deco"},
	"appletree": {"n": "Blossom tree", "k": "deco", "z": 1, "l": 4, "c": 90, "m": 30, "cat": "deco"},
	"pond": {"n": "Pond", "k": "deco", "z": 2, "l": 5, "c": 250, "m": 5, "cat": "deco"},
	"house": {"n": "Farmhouse", "k": "deco", "z": 2, "l": 1, "c": 0, "m": 1, "cat": ""},
	"barn": {"n": "Barn", "k": "barn", "z": 2, "l": 1, "c": 0, "m": 1, "cat": ""},
	"silo": {"n": "Silo", "k": "silo", "z": 2, "l": 1, "c": 0, "m": 1, "cat": ""},
	"board": {"n": "Orders", "k": "board", "z": 2, "l": 1, "c": 0, "m": 1, "cat": ""},
	"stand": {"n": "Farm stand", "k": "stand", "z": 2, "l": 1, "c": 0, "m": 1, "cat": ""},
}

# text, stat, target, coin reward
const GOALS = [
	["Tap wheat, or hold and swipe", "harvest", 4, 10],
	["Plant wheat in 6 fields", "plant", 6, 10],
	["Fill an order at the board", "order", 1, 15],
	["Reach level 2", "level", 2, 40],
	["Build the Feed mill", "mill", 1, 30],
	["Build the Chicken coop", "coop", 1, 30],
	["Make chicken feed", "feed_chicken", 1, 15],
	["Collect 2 eggs", "egg", 2, 25],
	["Build the Bakery", "bakery", 1, 30],
	["Bake 3 loaves of bread", "bread", 3, 40],
	["Sell 2 things at the stand", "sell", 2, 40],
	["Reach level 4", "level", 4, 80],
	["Build the Cow pasture", "pasture", 1, 60],
	["Collect 4 milk", "milk", 4, 60],
	["Build the Dairy", "dairy", 1, 80],
	["Fill 15 orders", "order", 15, 120],
	["Build the Sugar press", "press", 1, 120],
	["Harvest 150 crops", "harvest", 150, 150],
	["Build the Kitchen", "kitchen", 1, 200],
	["Bake a pumpkin pie", "pie", 1, 200],
	["Collect 6 wool", "wool", 6, 250],
	["Build the Weaver", "weaver", 1, 300],
	["Fill 50 orders", "order", 50, 500],
	["Reach level 12", "level", 12, 1000],
	["Fill 100 orders", "order", 100, 1500],
	["Reach level 15", "level", 15, 2500],
	["Collect 5 honey", "honey", 5, 700],
	["Make 3 honey pancakes", "pancake", 3, 800],
	["Reach level 20", "level", 20, 5000],
	["Build the Farmer's hut", "hut", 1, 1000],
	["Build the Jam maker", "jam", 1, 600],
	["Make 3 jars of blueberry jam", "jam_blue", 3, 600],
	["Reach level 25", "level", 25, 7000],
	["Plant 2 apple trees", "tree_apple", 2, 500],
	["Reach level 30", "level", 30, 10000],
	["Make 5 jars of cherry jam", "jam_cherry", 5, 2000],
]
