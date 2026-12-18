extends Node
## Central tuning sheet. Every gameplay number that a designer might want to
## tweak lives here (see README "Balance").

const CELL := 16

# --- Player movement (pixels, seconds) ---
const RUN_SPEED := 152.0
const GROUND_ACCEL := 2000.0
const AIR_ACCEL := 1350.0
const GROUND_FRICTION := 2200.0
const GRAVITY := 960.0
const MAX_FALL := 430.0
const JUMP_VELOCITY := 318.0        # ~3.3 cells
const JUMP_CUT := 0.45              # velocity kept when jump released early
const JET_VELOCITY := 250.0         # air burst (one per airtime)
const COYOTE_TIME := 0.1
const JUMP_BUFFER := 0.12
const WALL_SLIDE_SPEED := 70.0
const WALL_JUMP_PUSH := 150.0
const WALL_JUMP_VELOCITY := 285.0
const WALL_JUMP_LOCK := 0.13
const LADDER_SPEED := 125.0
const PLATFORM_DROP_TIME := 0.35
const PLATFORM_DROP_SPEED := 60.0
const PLATFORM_DEPTH := 6.0
const TOUCH_LADDER_AXIS_RATIO := 0.8
const TOUCH_STICK_VERTICAL_MIN := 0.55
const TOUCH_STICK_VERTICAL_RATIO := 0.8
const INVULN_TIME := 1.0
const FALL_DAMAGE_SPEED := 9999.0   # no fall damage: we want digging down to feel free

# --- Drill ---
const DRILL_TICK := 0.085           # seconds between impact ticks
const DRILL_POWER := [4.2, 5.8, 7.8, 10.5]   # hp per second by drill level
const DRILL_ENEMY_DPS := 75.0
const DRILL_HITSTUN := 0.3          # enemies hit by the drill can't attack for this long
const DRILL_KNOCKBACK := true
# Diagonal drilling (aim up and forward, or the touch DIAG button): cuts a
# step ahead of you, the room above it and the headroom over you, then hops
# you up onto the step. Holding it climbs a staircase.
const DIAG_HOP := 215.0              # px/s upward: just over one cell
const DIAG_HOP_PUSH := 0.35          # s of forward push that carries you onto the step
const HEAT_CAPACITY := [100.0, 145.0, 200.0, 270.0]
const HEAT_PER_SEC := 8.5          # while drilling soft material
const HEAT_COOL_PER_SEC := [30.0, 36.0, 44.0, 55.0]
const HEAT_COOL_DELAY := 0.35
const HEAT_RECOVER_FRACTION := 0.35 # overheated drill unlocks below this

# --- Materials: hp, required drill tier, heat multiplier ---
# Keys are Cell.* ids (see src/terrain/cell.gd)
const MATERIAL := {
	1: {"name": "Sediment", "hp": 1.0, "tier": 0, "heat": 1.0},
	2: {"name": "Basalt", "hp": 4.0, "tier": 0, "heat": 1.6},
	3: {"name": "Loose rubble", "hp": 0.55, "tier": 0, "heat": 0.6},
	4: {"name": "Ruin alloy", "hp": 12.0, "tier": 3, "heat": 2.4},
	5: {"name": "Bedrock", "hp": 9999.0, "tier": 99, "heat": 0.0},
	6: {"name": "Gas sac", "hp": 0.8, "tier": 0, "heat": 0.5},
	7: {"name": "Cracked wall", "hp": 1.6, "tier": 0, "heat": 1.0},
}

# --- Ore & loot ---
# id -> name, value, colour (hex), units dropped
const ORE := {
	1: {"name": "Copper", "value": 6, "color": "ffab5e", "drops": 2},
	2: {"name": "Cobalt", "value": 15, "color": "5fc0ff", "drops": 2},
	3: {"name": "Aetherite", "value": 38, "color": "e070ff", "drops": 2},
	4: {"name": "Fossil", "value": 22, "color": "efe5c4", "drops": 1},
	5: {"name": "Scrap", "value": 4, "color": "b8c4d4", "drops": 1},
}
const CARGO_CAPACITY := [60, 90, 130, 180]
# Ore grade: the same ore is worth more the deeper the zone it came from.
# Indexed by stratum (zone id). A cargo key packs ore id + 16 * grade.
const ORE_GRADE_MULT := [1.0, 1.3, 2.3, 1.7, 1.7, 3.5]
const ORE_KEY_STRIDE := 16
const SWAP_DROP_IGNORE := 1.5      # s a swapped-out unit ignores the magnet
# --- Orders (short-term goals per dive) ---
const ORDER_COUNT := 3
const ORDER_ORE_SHARE := 0.22        # an ore order asks for this share of the map's units
const ORDER_VALUE_SHARE := 0.1       # a value order asks for this share of the map's ore value
const ORDER_VALUE_PER_SLOT := 14     # ...capped at this many CR per starting rack slot
# --- Pressure (the mine wakes up) ---
# per-zone, indexed by stratum: Dustworks, Spore, Engine, Aqueducts, Hollows, First Civ
const PRESSURE_RATE := [0.02, 0.06, 0.14, 0.1, 0.1, 0.15]      # per second spent there
const PRESSURE_NOISE_MULT := [0.4, 0.7, 1.2, 1.0, 1.0, 1.2]
const PRESSURE_ZONE_RANK := [0, 1, 3, 2, 2, 4]                  # how deep each zone counts
const PRESSURE_DRILL := 0.008        # per drill impact that hits something
const PRESSURE_BLAST := 2.5          # per explosion
const PRESSURE_RETREAT := 0.25       # per second while above your deepest zone
const PRESSURE_TIERS := [30.0, 60.0, 85.0]
const PRESSURE_NAMES := ["", "RUMBLING", "UNSTABLE", "COLLAPSING"]
const PRESSURE_WARN := ["", "The mine is stirring. Events will start.", "The rock is unstable. Events come faster.", "The mine is collapsing. Get out soon!"]
const PRESSURE_INTERVAL := [42.0, 26.0, 15.0]  # s between events per tier
const PRESSURE_FIRST_EVENT := 8.0
const PRESSURE_EVENT_RADIUS := 10
const PRESSURE_TREMOR_CELLS := [3, 5, 8]
const PRESSURE_TREMOR_SAFE := 1      # below the top tier, never within this many columns of you
const PRESSURE_TREMOR_WARN := 1.4    # s of dust before a tremor ceiling falls
const PRESSURE_SWARM_SIZE := [1, 2, 3]
const PRESSURE_SWARM_MAX := 5        # crawlers alive from pressure at once
const PRESSURE_DESCENT_KEEP := 0.5   # share of pressure carried into the deep stage
# --- Dive modifiers: chosen on the contract board, up to MODIFIER_MAX ---
# Multipliers stack onto the contract; "bonus" is extra pay on ore credits.
const MODIFIER_MAX := 2
const MODIFIERS := [
	{"id": "flooded", "name": "FLOODED", "desc": "Twice the groundwater.", "water": 2.0, "bonus": 0.2},
	{"id": "brittle", "name": "BRITTLE", "desc": "The mine wakes 60% faster.", "pressure": 1.6, "bonus": 0.25},
	{"id": "swarm", "name": "SWARM", "desc": "80% more crawlers.", "crawlers": 1.8, "bonus": 0.3},
	{"id": "gassy", "name": "GASSY", "desc": "Twice the gas pockets.", "gas": 2.0, "bonus": 0.2},
	{"id": "blackout", "name": "BLACKOUT", "desc": "Darker caves; lamps matter.", "dark": 0.55, "bonus": 0.3},
	{"id": "deep_veins", "name": "DEEP VEINS", "desc": "+40% ore, but the mine wakes 30% faster.", "ore": 1.4, "pressure": 1.3, "bonus": 0.0},
	{"id": "rotten", "name": "ROTTEN ROCK", "desc": "Three times the loose ceilings. Watch your head.", "loose": 3.0, "bonus": 0.3},
	{"id": "restless", "name": "RESTLESS", "desc": "The mine never settles: always at least RUMBLING.", "pressure_floor": 32.0, "bonus": 0.35},
	# "extreme": big pay, drawn in red on the contract board
	{"id": "pitch", "name": "PITCH BLACK", "desc": "No lamps in the mine and almost no light. Only your own lamp.", "dark": 0.22, "no_lamps": true, "bonus": 0.6, "extreme": true},
	{"id": "glass", "name": "GLASS HULL", "desc": "Any hit at all wrecks the digger.", "one_hit": true, "bonus": 1.0, "extreme": true},
	{"id": "no_scaffold", "name": "NO SCAFFOLD", "desc": "No rubble ladders: dig steps or use the mine's own ladders to climb.", "no_scaffold": true, "bonus": 0.5, "extreme": true},
	{"id": "rising", "name": "RISING WATER", "desc": "After a minute, cracks near you start pouring water, more and more often.", "rising": true, "bonus": 0.6, "extreme": true},
]
const MODIFIER_KEYS := ["ore", "crawlers", "gas", "water", "pressure", "loose"]
const MODIFIER_FLAGS := ["no_lamps", "one_hit", "no_scaffold", "rising"]
# --- Deep-zone hazard events (ZoneEvents) ---
const SLUICES_PER_MAP := 4           # outlets beside the route in the Drowned Aqueducts
const SLUICE_REACH := 7              # cells from a route cell to the wall it sits in
const SLUICE_SPACING := 14.0         # cells between outlets
const SLUICE_WAKE := 26              # cells: an outlet only cycles with you this close
const SLUICE_IDLE := [9.0, 16.0]     # s quiet between gushes
const SLUICE_WARN := 2.2             # s of flashing lamp before it opens
const SLUICE_GUSH := 3.5             # s of water
const SLUICE_RATE := 380.0           # water units per second while open
const SLUICE_SPEED := 190.0          # px/s jet speed
const SLUICE_CAP := 14000            # water units one outlet pours per stage at most
const RESONANCE_DRILL := 0.06        # hum per point of drill damage in the Crystal Hollows
const RESONANCE_BLAST := 45.0        # hum per blast there
const RESONANCE_DECAY := 9.0         # hum lost per second
const RESONANCE_WARN := 60.0         # hum at which you are warned
const RESONANCE_RADIUS := 7          # cells around you the ceiling can shake loose
const RESONANCE_CELLS := 5
const RESONANCE_WARN_T := 1.6        # s from loosening to falling
# RISING WATER: leaks open near the player and pour for a while
const RISING_GRACE := 60.0          # s before the first leak
const RISING_INTERVAL := [34.0, 14.0]   # s between leaks: at the start, and after RISING_RAMP
const RISING_RAMP := 600.0          # s for the interval to shrink to its minimum
const RISING_POUR := 14.0           # s a leak pours
const RISING_RATE := 96.0           # water units per second per leak (WATER_MAX is one full cell)
const RISING_DIST := [6, 22]        # cells from the player a leak opens
const RISING_CAP := 48000           # water units added per stage at most
# --- Run relics: rare finds that change the current run (lost when it ends) ---
const RUN_RELICS := [
	{"id": "muffled", "name": "Muffled Treads", "desc": "Crawlers hear your drilling at half range.", "color": "9ad0ff"},
	{"id": "charm", "name": "Prospector's Charm", "desc": "Every ore seam drops one extra unit.", "color": "ffd36b"},
	{"id": "ember", "name": "Ember Heart", "desc": "Lava and steam burn you at half strength.", "color": "ff7a3a"},
	{"id": "calm", "name": "Calm Stone", "desc": "The mine wakes 35% slower.", "color": "8affc4"},
	{"id": "spine", "name": "Iron Spine", "desc": "+40 hull for the rest of the run, repaired now.", "color": "c8c8d8"},
	{"id": "coil", "name": "Quick Coil", "desc": "Gadgets recharge twice as fast.", "color": "7fe8ff"},
	{"id": "echo", "name": "Echo Drill", "desc": "Every fifth block you drill breaks the one behind it too.", "color": "ffe08a"},
	{"id": "overdrive", "name": "Overdrive", "desc": "An overheated drill keeps cutting at half power.", "color": "ff9a5c"},
	{"id": "hardhat", "name": "Hard Hat", "desc": "Falling rock, rubble and boulders can't hurt you.", "color": "f2c94c"},
	{"id": "bargain", "name": "Blood Bargain", "desc": "Ore pays extra for missing hull when you extract, up to double.", "color": "e05a5a"},
	{"id": "glutton", "name": "Glutton's Sack", "desc": "+30 rack slots, but your ore rattles and draws crawlers.", "color": "c79a5b"},
	{"id": "spares", "name": "Spare Parts", "desc": "A free charge (or lure) the first time you reach each zone.", "color": "9fb6c8"},
	{"id": "faultline", "name": "Fault Line", "desc": "Your charges crack the ceiling above them; it falls a moment later.", "color": "d9a066"},
	{"id": "valve", "name": "Pressure Valve", "desc": "At high pressure the mine vents: the meter drops and nearby foes are stunned.", "color": "7ad7ff"},
	{"id": "dustcloak", "name": "Dust Cloak", "desc": "Running on sand or drilling sediment raises dust: foes over 3 cells away lose sight of you.", "color": "d8c49a"},
	{"id": "dowsing", "name": "Dowsing Rod", "desc": "Water within 20 cells shows on your map, even through rock.", "color": "6fc8ff"},
	{"id": "greedy", "name": "Greedy Lamp", "desc": "Arrows point to unseen ore; your lamp shrinks and the mine wakes faster.", "color": "ffcf6b"},
	{"id": "cartographer", "name": "Cartographer's Eye", "desc": "Every zone you visit is fully drawn on your map.", "color": "e8d9b0"},
	# "deep": only ever offered in The First Civilization
	{"id": "slag", "name": "Slag Heart", "desc": "Lava doesn't burn you; it crusts into rock around you.", "color": "ff5a2a", "deep": true},
]
const RUN_RELICS_MAIN := 2            # per main-mine map
const RUN_RELICS_DEEP := 1            # per First Civilization map
const RUN_RELIC_SEP := 30             # cells between relics
const SPINE_HULL := 40.0
const CALM_MULT := 0.65
const ECHO_EVERY := 5                # Echo Drill: every Nth block broken by the drill also breaks the one behind
const OVERDRIVE_MULT := 0.5          # Overdrive: drill power while overheated
const BARGAIN_MAX := 1.0             # Blood Bargain: extra ore pay at zero hull (+100%)
const GLUTTON_SLOTS := 30
const GLUTTON_RATTLE := 2.5          # s between rattles while you move with ore aboard
const GLUTTON_NOISE := [3.0, 10.0]   # rattle radius in cells, empty rack .. full rack
const SPARE_LURES_MAX := 5           # Spare Parts gives a lure only while you hold fewer
const FAULT_SCAN := 8                # Fault Line: rows above a charge searched for the ceiling
const FAULT_HALF := 2                # ...cells either side of the blast column that crack
const FAULT_WARN := 0.9              # s of dust before the cracked ceiling falls
const VALVE_AT := 80.0               # Pressure Valve: vents when the meter reaches this
const VALVE_DROP := 40.0             # ...and takes this much off it
const VALVE_RADIUS := 9.0            # cells: foes this close are stunned
const VALVE_STUN := 4.0
const VALVE_COOLDOWN := 45.0
const SLAG_RADIUS := 1.6             # Slag Heart: lava within this many cells of you crusts
const SLAG_TICK := 0.3
const DUST_CLOAK_TIME := 3.0         # Dust Cloak: s you stay hidden after raising dust
const DUST_CLOAK_NEAR := 3.0         # cells: foes closer than this still see you
const DUST_CLOAK_FORGET := 0.6       # s a chasing foe keeps hunting once you vanish
const DUST_CLOAK_RUN := 60.0         # px/s: running this fast over sand raises dust
const DOWSE_RADIUS := 20             # Dowsing Rod: cells around you searched for water
const DOWSE_TICK := 1.0              # s between searches
const DOWSE_COLOR := Color(0.45, 0.8, 1.0, 0.6)   # "sensed" water on the map (seen water is solid blue)
const GREEDY_RADIUS := 30            # Greedy Lamp: cells around you searched for ore
const GREEDY_TICK := 0.4
const GREEDY_ARROWS := 4             # at most this many arrows at once
const GREEDY_SEP_DEG := 25.0         # arrows closer together than this merge into one
const GREEDY_RING := 34.0            # px from the digger the arrows float at
const GREEDY_LIGHT := 0.72           # lamp size kept with the relic
const GREEDY_PRESSURE := 1.25        # the mine wakes this much faster
# --- Gadgets: one active (GADGET button, on a cooldown) + one passive ---
const GADGETS := {
	"sonar": {"name": "SONAR", "kind": "active", "cooldown": 22.0, "desc": "Ping: reveals the map nearby and marks ore, gas and loose rock."},
	"cryo": {"name": "CRYO", "kind": "active", "cooldown": 28.0, "desc": "Throw a canister: crusts lava, clears steam, freezes foes, vents your heat."},
	"magnet": {"name": "MAGNET", "kind": "passive", "desc": "Ore is pulled in from three times as far."},
	"plating": {"name": "PLATING", "kind": "passive", "desc": "Falling rock and rubble do half damage."},
	"coolant": {"name": "COOLANT", "kind": "passive", "desc": "Drilling builds 30% less heat."},
}
const GADGET_DEFAULT := {"active": "sonar", "passive": "magnet"}
const SONAR_RADIUS := 24             # cells revealed and scanned
const SONAR_SHOW := 7.0              # seconds the marks stay up
const SONAR_MAX_MARKS := 160
const CRYO_RADIUS := 3.5             # cells
const CRYO_STUN := 5.0
const CRYO_THROW := Vector2(160, -170)
const MAGNET_MULT := 3.0
const PLATING_MULT := 0.5
const COOLANT_MULT := 0.7
# --- Shear charge: cuts supports, drops what rested on them ---
const SHEARS_PER_RUN := 2
const SHEAR_FUSE := 1.6
const SHEAR_RADIUS := 1.6            # cells cut around the charge
const SHEAR_ENTITY_DAMAGE := 15.0    # only a nudge: the falling rock does the work
const SHEAR_REACH := Vector2i(5, 8)  # how far sideways / up ground is checked for support
const SHEAR_DROP_WARN := 0.5         # s of dust before the cut ground falls
# --- Anchor bolts: pin rock so collapses cannot take it ---
const BOLTS_PER_RUN := 4
const BOLT_RANGE := 4                # cells to the rock you bolt into
const BOLT_RADIUS := 1.6             # cells held around the bolt
const BOLT_TIME := 75.0              # s before a bolt works loose
# --- Breaker: an enemy that gnaws the roof above you ---
const BREAKER_HP := 70.0
const BREAKER_RANGE := 9             # cells: how close it must be to start gnawing
const BREAKER_GNAW := 3.0            # s of gnawing (dust rains above you) before the roof drops
const BREAKER_COOLDOWN := 8.0
const BREAKER_DROP_WARN := 0.4
const BREAKER_GNAW_MULT := 2.0       # damage it takes while it is busy gnawing
const BREAKER_EVERY := 3             # one in N crawlers in its zones is a breaker
const BREAKER_ZONES := [2, 3]        # Forgotten Engine, Drowned Aqueducts
# --- Lure (throwable noise maker; USE with nothing nearby) ---
const LURES_PER_RUN := 3
const LURE_TIME := 9.0               # seconds it keeps pinging once it lands
const LURE_PING := 0.7               # seconds between pings
const LURE_RADIUS := 18.0            # cells: crawlers this close go to it, even mid-chase
const LURE_THROW := Vector2(170, -150)
const STEAM_ENEMY_DAMAGE := 8.0      # per scald tick to an enemy in dense steam
const ORDER_REWARD := {"ore": 60, "value": 120, "depth": 90, "keepsake": 80, "terrain": 110, "relic": 70}
const PICKUP_MAGNET_RADIUS := 34.0
const RELIC_BONUS := 260
const CARGO_SCROLL_SPEED := 240.0
const KEEPSAKES := [
	{"name": "Miner's Token", "value": 35, "color": "ffb347", "desc": "A brass shift token from the first Dustworks crews."},
	{"name": "Glowspore Sample", "value": 50, "color": "6ff3d0", "desc": "A sealed vial of living spores, still glowing in the dark."},
	{"name": "Engine Cog", "value": 90, "color": "bc8cff", "desc": "A tiny alloy gear that turns without a visible axle."},
	{"name": "Aqueduct Seal", "value": 70, "color": "5fc0ff", "desc": "A stamped valve seal from the old drowned waterworks."},
	{"name": "Crystal Bloom", "value": 80, "color": "ef9aff", "desc": "A rare cluster of crystals shaped like an unfolding flower."},
	# found only in The First Civilization (one per deep map, in the lower transit level)
	{"name": "First Light", "value": 250, "color": "ffb070", "desc": "A palm-sized lens of the first civilization. It still holds a warm light, older than any record."},
]

# --- Hull ---
const HULL := [100.0, 130.0, 165.0, 210.0]

# --- Upgrades: cost per next level (index = current level) ---
const UPGRADES := {
	"drill": {"name": "DRILL HEAD", "costs": [120, 280, 560],
		"desc": ["Mk.I tungsten bit", "Mk.II +38% bore speed", "Mk.III +86% bore speed", "Mk.IV cuts ruin alloy"]},
	"heat": {"name": "HEAT SINK", "costs": [100, 240, 480],
		"desc": ["Stock radiator", "+45% heat capacity", "+100% capacity, faster cooling", "+170% capacity, cryo vents"]},
	"cargo": {"name": "CARGO RACK", "costs": [90, 220, 450],
		"desc": ["60 ore units", "90 ore units", "130 ore units", "180 ore units"]},
	"hull": {"name": "HULL PLATING", "costs": [110, 260, 520],
		"desc": ["100 hull", "130 hull", "165 hull", "210 hull"]},
	"scaffold": {"name": "SCAFFOLD HOPPER", "costs": [90, 210, 430],
		"desc": ["40 ladder energy", "70 ladder energy", "110 ladder energy", "160 ladder energy"]},
}
# --- Rubble Ladder (scaffold) ---
# Broken rock packs into scaffold energy; spending it materialises a ladder
# from the player's feet up to the first solid cell.
const SCAFFOLD_CAPACITY := [40, 70, 110, 160]
const SCAFFOLD_GAIN := {1: 1, 2: 2, 3: 1, 7: 1}   # per broken cell by material (soft, hard, loose, cracked)
const SCAFFOLD_ORE_BONUS := 1
const SCAFFOLD_ACTIVATE_COST := 2
const SCAFFOLD_CELL_COST := 1
const SCAFFOLD_MAX_LEN := 120
const SCAFFOLD_BUILD_RATE := 60.0   # cells per second
# --- Sand piles (SandSim) ---
const SAND_MAX := 16                 # pixels of sand a cell holds (one full cell)
const SAND_REPOSE := 8               # px a pile may stand above its neighbour (~27 degrees)
# "Sand physics" setting: 0 Off (old rubble blocks, no new sand), 1 Low, 2 Normal, 3 High
const SAND_LEVELS := [{"tick": 0.1, "budget": 0}, {"tick": 0.1, "budget": 80}, {"tick": 0.05, "budget": 160}, {"tick": 0.033, "budget": 320}]
const SAND_MAX_MOVING := 400         # beyond this many active cells, the rest settles at once
const SAND_STEP_MAX_US := 1500       # a step slower than this halves the next budget
const SAND_COLLISION_HZ := 10.0      # collision rebuilds for changed sand, at most
const SAND_DRILL_EVERY := 3          # one in N sediment cells drilled drops sand
const SAND_DRILL_AMOUNT := 8
const SAND_BLAST_EVERY := 4
const SAND_BLAST_AMOUNT := 8
const SAND_RUBBLE_AMOUNT := 16       # a fallen ceiling block lands as a full cell of rubble
const SAND_GRAINS_MAX := 160         # flying dirt grains at once (SandDrops)
const WATER_TINT := 3                # WaterRenderer.COLORS row used for all water
const ZONE_ENTRY_ROWS := 3          # rows past a zone border before you count as inside it
const FOOT_SINK_MAX := 5             # px the sprite may sink onto rough ground
# Ground contact: the top GROUND_LIP px of every exposed floor are drawn again
# in front of characters and buildings, and everything standing on the ground
# is drawn GROUND_SINK px lower, so feet tuck behind the rough edge instead of
# hovering over its dips.
const GROUND_LIP := 6
const GROUND_SINK := 4
const GROUND_LIP_Z := 3               # above entities (0), below fx (4)

## Outpost station labels fade in as the digger walks up (pixels from the station).
## Frames the water/lava renderers draw while loading to compile shaders early.
const FLUID_WARM_FRAMES := 4
const OUTPOST_LABEL_FAR := 70.0
const OUTPOST_LABEL_FADE := 30.0
const CAMERA_LOOK_AHEAD := 0.11     # fraction of the visible width

# --- Game feel (presentation only; nothing here changes play) ----------------
## Game Feel Intensity, by level (Off, Subtle, Normal, Strong). Only the
## additions of the 0.21.0 polish pass read this; older effects stay as they
## were. Screen Shake (Settings) still scales every camera shake, and 0 there
## is no shake at all. Reduced Flashing caps "flash" at 1; Low Effects zeroes
## "decor".
##   recoil  px the drill arm is knocked back by a hit (hard rock gets more)
##   squash  how much the body squashes on a heavy landing
##   decor   extra cosmetic particles (0 none .. 1 full)
##   impact  share of the new camera impulses (landings, rockfalls, breaches)
##   flash   extra brightness on big flashes
const FEEL := [
	{"recoil": 0.0, "squash": 0.0, "decor": 0.0, "impact": 0.0, "flash": 1.0},
	{"recoil": 1.0, "squash": 0.06, "decor": 0.5, "impact": 0.5, "flash": 1.0},
	{"recoil": 1.6, "squash": 0.10, "decor": 1.0, "impact": 1.0, "flash": 1.0},
	{"recoil": 2.2, "squash": 0.14, "decor": 1.0, "impact": 1.4, "flash": 1.25},
]
const FEEL_NAMES := ["Off", "Subtle", "Normal", "Strong"]
const RECOIL_SOFT := 0.45            # share of "recoil" a sediment hit gives
const RECOIL_BLOCKED := 1.2          # rock the drill can't cut pushes back hardest
const RECOIL_BREAK := 0.8            # the snap when a cell gives way
const RECOIL_MAX := 3.0              # px: never more than this, whatever piles up
const RECOIL_SPRING := 900.0         # stiffness; critically damped, so no overshoot past rest
const SQUASH_TIME := 0.16            # s for a landing squash to recover
const SHAKE_NEAR := 8.0              # cells: a shake source this close counts in full
const SHAKE_FAR := 30.0              # cells: ... and fades to nothing by this far
const KEEPSAKE_SELF_LIGHT := 0.7    # how strongly a keepsake lights its own sprite
const HAPTIC_MIN_SHAKE := 0.1        # shakes smaller than this don't buzz
const HAPTIC_MS := Vector2(25, 140)   # buzz length (ms) for a shake of 0 .. 1
const HAPTIC_AMP := Vector2(0.3, 1.0) # buzz strength for a shake of 0 .. 1 (x Vibration)
const HAPTIC_TICK_MS := 12            # the drill breaking a rock cell
const HAPTIC_TICK_AMP := 0.25
const HAPTIC_GAP_MS := 30             # quiet time after a buzz before a weaker one may start
const SHAKE_MAX_PX := 7.0            # most the camera moves at full trauma (x Screen Shake)
const SHAKE_FREQ := 22.0             # how fast the shake wobbles (smooth noise, not white noise)
const LAND_SHAKE_SPEED := 420.0      # px/s: landings faster than this nudge the camera
const LAND_SHAKE := 0.12
const ROCKFALL_SHAKE := 0.14         # per frame in which falling rock lands near you (once per frame)
const BREACH_SHAKE := 0.18           # a strong water breach near you
const BREACH_COOLDOWN := 1.5         # s between breach accents
const FX_DECOR_PER_FRAME := 6        # decorative emitters started per frame, at most
const FX_MARGIN := 48.0              # px beyond the screen edge still counted as on screen

# --- Explosives (bought and upgraded at the Demolitions counter) ---
# You pack two slots per dive (main + backup); each slot has its own button.
# "free": units the main slot gets with every contract. "carry": most you can
# hold, by BIGGER RACK level.
const EXPLOSIVES := {
	"charge": {"name": "DEMO CHARGE", "short": "CHRG", "price": 25, "free": 2, "carry": [6, 8, 10, 12], "desc": "Bounces and rolls, then blows."},
	"sticky": {"name": "STICKY CHARGE", "short": "STKY", "price": 35, "free": 1, "carry": [4, 6, 8, 10], "desc": "Sticks to rock, ceilings and foes, then blows."},
	"rocket": {"name": "DRILL ROCKET", "short": "RCKT", "price": 45, "free": 1, "carry": [3, 4, 5, 6], "desc": "Bores straight through rock the way you aim, then blows."},
	"remote": {"name": "REMOTE CHARGE", "short": "REMT", "price": 40, "free": 1, "carry": [3, 4, 5, 6], "desc": "Throw it, then press again to set it off."},
	"mine": {"name": "PROXIMITY MINE", "short": "MINE", "price": 35, "free": 1, "carry": [3, 4, 5, 6], "desc": "Laid at your feet. Arms once you step away; the next thing to come near sets it off."},
}
const EXPLOSIVE_ORDER := ["charge", "sticky", "rocket", "remote", "mine"]
const EXPLOSIVE_DEFAULT := ["charge", ""]      # main slot, backup slot ("" = empty)
const CACHE_OVERFILL := 2            # a supply cache may take you this far past your carry limit
const ROCKET_LIFE := 1.6             # s before a drill rocket blows on its own
const ROCKET_SPEED := 170.0          # px/s in open air
const ROCKET_BORE_SPEED := 100.0     # px/s while cutting rock
const ROCKET_REGROW := 0.5           # s for a new drill to grow out of the arm after you fire yours
const REMOTE_MAX_OUT := 1            # remote charges out at once; pressing again sets them off
const REMOTE_DELAY := 0.15           # s between the press and the blast
const MINE_ARM := 1.0                # s before a proximity mine can arm
const MINE_TRIGGER := 1.3            # cells: a foe or the digger this close sets it off
const MINE_DELAY := 0.35             # s of warning beep before it blows
# capped upgrades sold at the Demolitions counter (cost per next level)
const DEMO_TRACKS := ["capacity", "power", "radius", "fuse", "bore", "sensor", "shield"]
const DEMO_UPGRADES := {
	"capacity": {"name": "BIGGER RACK", "costs": [140, 300, 560], "desc": "Carry more of every explosive."},
	"power": {"name": "BLAST POWER", "costs": [180, 380], "mult": [1.0, 1.25, 1.5], "desc": "Explosions hit rock and foes harder."},
	"radius": {"name": "BLAST RADIUS", "costs": [200, 420], "mult": [1.0, 1.15, 1.3], "desc": "Explosions reach further."},
	# "levels": what you have at each level (shown as now -> next)
	"fuse": {"name": "QUICK FUSE", "costs": [120, 260], "mult": [1.0, 0.8, 0.6], "desc": "Demo and sticky charges go off sooner.",
		"levels": ["2.2 s fuse", "1.8 s fuse", "1.3 s fuse"]},
	"bore": {"name": "ROCKET DRIVE", "costs": [160, 340], "mult": [1.0, 1.3, 1.6], "desc": "Drill rockets bore further before they blow.",
		"levels": ["1.6 s of boring", "2.1 s of boring", "2.6 s of boring"]},
	"sensor": {"name": "MINE SENSOR", "costs": [150, 320], "mult": [1.0, 1.4, 1.4], "desc": "Proximity mines sense foes from further off.",
		"levels": ["Standard sensor", "Senses 40% further", "40% further, and ignores you"]},
	"shield": {"name": "BLAST SHIELDING", "costs": [170, 360], "mult": [1.0, 0.7, 0.4], "desc": "Your own explosives hurt you less.",
		"levels": ["Full self-damage", "30% less self-damage", "60% less self-damage"]},
}
const MINE_FRIENDLY_LEVEL := 2       # MINE SENSOR level at which mines stop reacting to the digger
const STICKY_REFUND := 240           # old saves: the retired STICKY CHARGES upgrade is paid back

# --- Demolition charge ---
const CHARGE_FUSE := 2.2
const CHARGE_RADIUS_CELLS := 3.2
const CHARGE_TILE_DAMAGE := 7.0     # at centre; linear falloff to 45% at edge
const CHARGE_ENTITY_DAMAGE := 70.0
const CHARGE_SELF_DAMAGE := 26.0    # max to the player (reduced self-damage)
const CHARGE_THROW := Vector2(150, -165)

# --- Gas ---
const GAS_TELEGRAPH := 1.3
const GAS_CLOUD_TIME := 9.0
const GAS_CLOUD_RADIUS := 44.0
const GAS_DPS := 9.0
const GAS_IGNITE_RADIUS := 78.0
const GAS_IGNITE_DAMAGE := 55.0
const GAS_IGNITE_TILE_DAMAGE := 3.5

# --- Collapse ---
const COLLAPSE_TELEGRAPH := 0.75
const COLLAPSE_MAX_FALLING := 28
const COLLAPSE_MAX_CASCADE := 18
const RUBBLE_PLAYER_DAMAGE := 14.0
const RUBBLE_ENEMY_DAMAGE := 34.0
const RUBBLE_SENTRY_DAMAGE := 80.0
const RUBBLE_STUN := 3.0

# --- Water (cellular, levels 0..WATER_MAX per cell) ---
const WATER_MAX := 64              # fine resolution so lakes level out flat
const WATER_TICK := 0.06            # simulation step
const WATER_BUDGET := 2400          # max cell updates per step
const WATER_GRAVITY := 0.35         # gravity multiplier while submerged
const WATER_MAX_FALL := 90.0
const WATER_SPEED := 0.72           # run speed multiplier while submerged
const WATER_SWIM := 175.0           # upward stroke on jump while submerged
const WATER_COOLING := 2.5          # drill cools this much faster in water
const WATER_CRAWLER_DPS := 7.0      # crawlers hate water
const WATER_DROP_UNITS := 3         # volume carried by one falling droplet
const WATER_EMIT_PER_TICK := 24     # max units a free-falling cell sheds per tick
const WATER_MAX_DROPS := 900        # beyond this, falling water moves cell-to-cell
const WATER_DROP_GRAVITY := 820.0
const WATER_DROP_MAX_FALL := 420.0

# --- Moving water: shared momentum and bounded head approximation ---
const WATER_FLOW_MEMORY := 0.16
const WATER_FLOW_CELL_CAP := 4096
const WATER_FLOW_MAX := 300.0
const WATER_PRESSURE_BUDGET := 512
const WATER_PRESSURE_REGION := 256
const WATER_PRESSURE_MIN_FILL := 48
const WATER_PRESSURE_FREE_HEAD := 1.25  # shallow spills have no pressure jet
const WATER_JET_HEAD_SPEED := 88.0
const WATER_JET_MAX_SPEED := 360.0
const WATER_JET_DISCHARGE := 28
const WATER_DEPOSIT_BUDGET := 24
const WATER_DROP_SWEEP := 4.0          # max travel per collision sample (px)

const WATER_PLAYER_DRIFT_GAIN := 0.65
const WATER_PLAYER_DRIFT_MAX := 120.0
const WATER_PLAYER_SMOOTH := 7.0
const WATER_GROUND_RESISTANCE := 0.45
const WATER_GRIP_RESISTANCE := 0.2
const WATER_CRAWLER_THRESHOLD := 80.0
const WATER_CRAWLER_DRAG := 0.4

# --- Bounded drilling debris and meaningful physics props ---
const DEBRIS_FRAGMENT_CAP := 96
const DEBRIS_PROP_CAP := 24
const DEBRIS_GENERATED_CAP := 12
const DEBRIS_LIFETIME := 90.0
const DEBRIS_FADE := 5.0
const DEBRIS_CHANCE := {1: 0.28, 2: 0.46, 3: 0.55, 4: 0.18, 7: 0.38}
const DEBRIS_LARGE_CHANCE := 0.12
const DEBRIS_SCATTER := 48.0
const DEBRIS_HOP := 65.0
const DEBRIS_LIGHT_DRAG := 240.0
const DEBRIS_STONE_DRAG := 80.0
const DEBRIS_WET_GRAVITY := 0.14
const DEBRIS_BOUNCE := 0.2
const DEBRIS_FRICTION := 160.0
const PROP_AIR_DAMP := 0.25
const PROP_SPIN_DAMP := 2.0
const PROP_FRICTION := 0.65
const PROP_BOUNCE := 0.12
const PROP_MAX_SPEED := 380.0
const PROP_MAX_SPIN := 8.0
const PROP_WAKE_ACCEL := 12.0
const PROP_HIT_SPEED := 100.0
const PROP_MAX_DAMAGE := 12.0
const PROP_DAMAGE_SCALE := 0.025
const PROP_HIT_GRACE := 0.65
const PROP_BLAST_IMPULSE := 240.0
const WATER_PROPS := {
	"crate": {"mass": 0.7, "buoyancy": 1.65, "drag": 4.0, "hp": 2.0, "half": Vector2(6, 6)},
	"canister": {"mass": 0.9, "buoyancy": 1.35, "drag": 3.0, "hp": 3.0, "half": Vector2(4, 6)},
	"stone": {"mass": 4.0, "buoyancy": 0.18, "drag": 0.9, "hp": 4.0, "half": Vector2(5, 4)},
	"scrap": {"mass": 3.0, "buoyancy": 0.08, "drag": 0.7, "hp": 3.0, "half": Vector2(5, 3)},
}

# --- Sustained exposed-face erosion ---
const EROSION_TICK := 0.12
const EROSION_SCAN_BUDGET := 384
const EROSION_FACE_CAP := 512
const EROSION_EDIT_BUDGET := 4
const EROSION_FLOW_THRESHOLD := 32.0
const EROSION_FLOW_SCALE := 100.0
const EROSION_MAX_STRENGTH := 2.0
const EROSION_WARMUP := 1.8
const EROSION_RECOVERY := 0.25
const EROSION_DPS := 0.3
const EROSION_MATERIAL := {1: 1.0, 3: 1.7, 7: 0.55}
const WATER_FX_TICK := 0.18
const WATER_FX_MIN_FLOW := 60.0
const WATER_FX_RADIUS := 360.0
const WATER_FX_BUDGET := 3

# --- Unsupported basalt ---
const BOULDER_MAX_CELLS := 36       # bigger basalt masses are treated as bedded in
const BOULDER_TELEGRAPH := 0.7
const BOULDER_PLAYER_DAMAGE := 28.0
const BOULDER_ENEMY_DAMAGE := 90.0

# --- Burrow Crawler ---
const CRAWLER_HP := 38.0
const CRAWLER_SPEED_PATROL := 1.6   # cells / s
const CRAWLER_SPEED_CHASE := 3.4
const CRAWLER_SIGHT := 9            # cells
const CRAWLER_HEARING := 8          # drill noise radius in cells
const CRAWLER_FORGET := 4.0         # s without sight/noise before giving up
const CRAWLER_DAMAGE := 12.0
const CRAWLER_WINDUP := 0.4         # visible rear-up before every bite
const CRAWLER_ATTACK_COOLDOWN := 1.1
const CRAWLER_REPATH := 0.45
const CRAWLER_TUNNEL_TIME := 1.6    # s to chew one sediment cell
const CRAWLER_PATH_RADIUS := 22
const CRAWLER_CAP := 20
const CRAWLER_FALL_STEP := 0.05      # s per cell while falling
const CRAWLER_FALL_SAFE := 3         # a drop shorter than this many cells does no harm
const CRAWLER_FALL_DAMAGE := 8.0     # per cell from there on (a long fall can kill)
# One ecosystem per live mine. All schedules use simulation ticks, never wall time.
const ECO_SEARCHES := 3              # BFS starts per physics tick, including escapes
const ECO_ROUTES := 96
const ECO_RAYS := 128
const ECO_HISTORY := 32             # material edits retained for local invalidation
const ECO_ROUTE_TICKS := 48
const ECO_DYNAMIC_TICKS := 6        # swimming and burrowing depend on fluids
const ECO_SENSOR_TICKS := 6
const ECO_IDLE_TICKS := 30
const ECO_ESCAPE_NODES := 40
const ECO_ESCAPE_ROOF := 6
const ECO_ESCAPE_RETRY := 12
const ECO_NEST_RADIUS := 4
const ECO_OPENINGS := 16
const ECO_OPEN_TICKS := 720
const ECO_MIGRATE_RANGE := 9
const ECO_MIGRATE_REST := 900
const ECO_HUNT_RANGE := 7
const ECO_FEED_TICKS := 24
const ECO_FED_TICKS := 1200
const ECO_FEED_DAMAGE := 6.0
const ECO_FLEE_TICKS := 90
const ECO_CHEW_REST := 3.0


# --- Shielded Brute: a big, slow walker behind a front plate ---
const BRUTE_HP := 180.0
const BRUTE_PLATE := 0.15            # share of drill and blast damage that gets through the plate
const BRUTE_SPEED := 38.0            # px/s walking
const BRUTE_CHARGE_SPEED := 150.0
const BRUTE_SIGHT := 12              # cells
const BRUTE_FORGET := 5.0            # s without sight or noise before it stops hunting
const BRUTE_TURN := 0.55             # s to turn around (its back is exposed meanwhile)
const BRUTE_DAMAGE := 24.0           # shove with the plate
const BRUTE_WINDUP := 0.45
const BRUTE_ATTACK_COOLDOWN := 1.4
const BRUTE_REACH := 14.0            # px in front of the plate
const BRUTE_CHARGE_RANGE := [4, 9]   # cells: it charges when you are this far ahead on its level
const BRUTE_BRACE := 0.7             # s of bracing before a charge (the warning)
const BRUTE_CHARGE_TIME := 1.6
const BRUTE_CHARGE_DAMAGE := 30.0
const BRUTE_CHARGE_COOLDOWN := 5.0
const BRUTE_CHARGE_AIR := 0.12       # s off the ground that ends a charge (it ran off an edge)
const BRUTE_SLAM_STUN := 2.5         # s stunned after charging into rock it cannot break
const BRUTE_SMASH := 0.7             # s to break through sediment, rubble or cracked rock in its way
const BRUTE_RUBBLE_DAMAGE := 55.0    # falling rock ignores the plate
const BRUTE_STUN_MIN := 2.0          # stuns shorter than this (a blast's shock) do not stagger it
# brutes per zone (runtime placement, fixed per seed): none in the Dustworks
const BRUTES_PER_ZONE := [0, 1, 1, 1, 1]
const DEEP_BRUTES := 2
const BRUTE_MIN_SPAWN_DIST := 30     # cells from where you start
# --- Flier: a rare moth-drone that crosses open air ---
const FLIER_HP := 18.0
const FLIER_SPEED_PATROL := 2.2      # cells / s
const FLIER_SPEED_CHASE := 4.6
const FLIER_SIGHT := 11
const FLIER_DAMAGE := 8.0
const FLIERS_PER_MAP := 2            # rare: this many in the whole main mine
const FLIER_ZONES := [1, 2, 3, 4]
const DEEP_FLIERS := 1

# --- Burrower: blind, digs through rock toward noise ---
const BURROWER_HP := 60.0
const BURROWER_SPEED_PATROL := 1.2   # cells / s in the open
const BURROWER_SPEED_CHASE := 2.6
const BURROWER_DAMAGE := 16.0
const BURROWER_HEARING := 2.0        # it hears drilling and blasts this many times further than a crawler
const BURROWER_SENSE := 4            # cells: this close it feels you through rock (it has no eyes)
const BURROWER_DIG := {1: 0.35, 2: 0.9, 3: 0.25, 7: 0.4}   # s to chew one cell, by material (sediment, basalt, rubble, cracked)
const BURROWERS_PER_ZONE := [0, 1, 0, 1, 2]    # Spore Veins, Aqueducts, Crystal Hollows (hard rock is no shelter there)
const DEEP_BURROWERS := 2
# --- Bomb-eater: a rare scavenger that swallows your planted explosives ---
const EATER_HP := 30.0
const EATER_DAMAGE := 6.0
const EATER_SENSE := 14              # cells: it smells an explosive you placed this far off
const EATER_GULP := 26.0             # px: it swallows a bomb from the next cell over
const EATER_LIT_MIN := 0.3           # s: a lit charge with less fuse than this is left alone
const EATER_CALM := 1.0              # s after swallowing before the countdown starts (looks normal)
const EATER_COUNTDOWN := 7.0         # s of pulsing red; then it blows, wherever it is
const EATER_RUSH := 5.4              # cells / s during the countdown (you run ~9.5)
const EATER_BLAST_CELLS := 4.5       # fixed blast radius, no Demolitions upgrades (a charge is 3.2)
const EATER_LADDER_SPEED := 0.6      # share of its speed while climbing a ladder
const EATERS_PER_MAP := 1
const EATER_ZONES := [1, 2, 3, 4]
const DEEP_EATERS := 1
# --- Spore pod: drifts at you and bursts into gas (Spore Veins) ---
const SPORE_HP := 12.0
const SPORE_SPEED_PATROL := 0.8
const SPORE_SPEED_CHASE := 1.5
const SPORE_SIGHT := 9
const SPORE_REACH := 30.0            # px: this close it starts to swell
const SPORE_SWELL := 0.9             # s of swelling before it bursts
const SPORE_GAS := 3                 # size of the gas cloud it leaves (as gas sacs)
const SPORES_PER_MAP := 5
const SPORE_ZONE := 1

# --- Eel: at home in water, helpless out of it (Drowned Aqueducts) ---
const EEL_HP := 45.0
const EEL_SPEED_WET := [2.4, 5.2]    # cells / s in water: patrol, chase
const EEL_SPEED_DRY := [0.7, 1.1]    # ...and flopping on dry ground
const EEL_DAMAGE_WET := 18.0
const EEL_DAMAGE_DRY := 6.0
const EEL_SIGHT := 10
const EEL_DRY_LIMIT := 4.0           # s out of water before it turns back and starts to dry out
const EEL_DRY_DPS := 6.0             # damage per second once it is past that limit
const EEL_DRY_VULN := 2.0            # damage it takes out of water
const EELS_PER_MAP := 3              # in the Drowned Aqueducts' pools
const EELS_ELSEWHERE := 1            # in any other zone's water
const DEEP_EELS := 2
# --- Slag salamander: lives in lava; water or cryo turns it to stone (deep stage) ---
const SLAG_HP := 50.0
const SLAG_SPEED_WET := [1.8, 3.6]   # in lava
const SLAG_SPEED_DRY := [1.4, 3.0]   # on rock, while it is still hot
const SLAG_SPEED_COLD := [0.8, 1.5]  # on rock, once it has cooled
const SLAG_DAMAGE := 16.0
const SLAG_SIGHT := 10
const SLAG_COOL := 8.0               # s out of lava before it cools, slows and heads back
const SLAG_QUENCH_WATER := 16        # water in its cell that turns it to stone (a quarter cell)
const DEEP_SLAGS := 4

# --- Ruin Sentry ---
const SENTRY_HP := 55.0
const SENTRY_RANGE := 11            # cells
const SENTRY_WARN := 0.9
const SENTRY_REWARN := 0.5
const SENTRY_BURST := 3
const SENTRY_BURST_GAP := 0.18
const SENTRY_COOLDOWN := 1.5
const SENTRY_FORGET := 2.0
const SENTRY_BOLT_SPEED := 150.0
const SENTRY_BOLT_DAMAGE := 12.0
const POWER_MODULE_HP := 14.0

# --- World generation ---
# World shape (0.5): the Dustworks and Spore Veins sit in a central column.
# Under them a bedrock shelf is open only at its far ends; each end drops into
# a wing with its own biome, and both wings meet in the Forgotten Engine vault.
#
#            +---- core: 0 Dustworks ----+
#            |         1 Spore Veins     |
#   +--------+==== bedrock shelf ========+--------+
#   | 3 Drowned Aqueducts  ||  4 Crystal Hollows  |
#   +----------- 2 Forgotten Engine (vault) ------+
const MAP_W := 128
const MAP_H := 336
const CORE_X0 := 28                 # central column spans CORE_X0 .. CORE_X1-1
const CORE_X1 := 100
const STRATUM_ROWS := [2, 102, 202]  # Dustworks top, Spore Veins top, shelf top
const SHELF_Y1 := 210               # shelf rows STRATUM_ROWS[2] .. SHELF_Y1-1
const VAULT_Y0 := 290               # wings span SHELF_Y1 .. VAULT_Y0-1
const DIVIDER_X0 := 62              # bedrock wall between the wings
const DIVIDER_X1 := 66
# zone id == stratum id stored in the grid (tiles, light, music, generation)
const Z_DUST := 0
const Z_SPORE := 1
const Z_ENGINE := 2
const Z_AQUEDUCT := 3
const Z_CRYSTAL := 4
const ZONE_COUNT := 5
const STRATUM_NAMES := ["DUSTWORKS", "SPORE VEINS", "FORGOTTEN ENGINE", "DROWNED AQUEDUCTS", "CRYSTAL HOLLOWS", "THE FIRST CIVILIZATION"]
const ZONE_COLORS := [Color("e0a060"), Color("6ff3d0"), Color("b48cff"), Color("5fb4ff"), Color("ff7ad9"), Color("ffb070")]
# Biome identities (tiles, light, music, backdrop). ZONE_COUNT is the number of
# zones in the main mine; the sixth identity belongs to the separate deep stage.
const BIOME_COUNT := 6
const Z_FIRST := 5

# Settlements. V6 carves one neutral workshop (SETTLEMENT_SIZES[0], TRIES).
# V7 carves one or two faction villages in different zones, each a row of
# seeded building plots. Rooms keep a solid floor row and a rock ceiling row, so the clear
# height is size.y - 2. Never forced: a site that fails every trial is skipped.
const SETTLEMENT_ZONES := [Z_DUST, Z_SPORE, Z_AQUEDUCT, Z_CRYSTAL]
const SETTLEMENT_SIZES := [Vector2i(12, 7), Vector2i(18, 10)]
const SETTLEMENT_TRIES := 4
const SETTLEMENT_REACH := 6
const SETTLEMENT_GAP := 12
const SETTLEMENT_TWO_CHANCE := 0.5
# V8: chance a dive holds a village site in a deep wing right after the route,
# before landmarks, geodes and pockets fill it. That zone gets the first village.
const SETTLEMENT_DEEP_CHANCE := 0.4
const SETTLEMENT_DEEP_ZONES := [Z_AQUEDUCT, Z_CRYSTAL]
const SETTLEMENT_FACTIONS := ["molefolk", "lizardfolk", "raiders"]
# V7 rooms: one height per faction (floor and ceiling rows included), and a
# width chosen per site. The pass rolls a target width and takes the widest
# safe room no wider than it, so village sizes vary between runs.
const SETTLEMENT_HEIGHTS := {"molefolk": 7, "lizardfolk": 8, "raiders": 7}
const SETTLEMENT_WIDTHS := [14, 18, 22, 26, 30, 34]   # 14 is a fallback, never a target
const SETTLEMENT_JAIL_W := 4         # raiders: inner-end bay reserved for chunk G
const SETTLEMENT_GATE_W := 2         # open ground kept clear at the entrance
const SETTLEMENT_SLOT_TRIES := 6     # carve trials per site in V7
# Plot widths in cells, and how often each optional building is picked.
# `need` buildings always come first; `once` kinds appear at most one time.
const SETTLEMENT_PLOTS := {
	"molefolk": {"need": ["house", "house"], "once": ["workshop", "tavern", "pump", "lift"],
		"w": {"house": 4, "workshop": 6, "store": 4, "farm": 5, "tavern": 6, "pump": 2, "lift": 2},
		"odds": {"house": 3, "workshop": 2, "store": 2, "farm": 2, "tavern": 2, "pump": 1, "lift": 1}},
	"lizardfolk": {"need": ["terrace"], "once": ["shrine"],
		"w": {"terrace": 5, "shrine": 4, "hatchery": 5, "sunstone": 4, "totem": 2},
		"odds": {"terrace": 3, "shrine": 2, "hatchery": 2, "sunstone": 2, "totem": 1}},
	"raiders": {"need": ["shack"], "once": ["forge", "tower"],
		"w": {"shack": 4, "tower": 3, "loot": 3, "forge": 4},
		"odds": {"shack": 3, "tower": 2, "loot": 2, "forge": 2}},
}
# Molefolk residents (chunk E). Peaceful; cannot die yet. Distances in cells.
const MOLEFOLK_RESIDENTS_MAX := 3    # one per house, at most this many per village
const MOLEFOLK_SPEED := 22.0         # px/s strolling
const MOLEFOLK_FLEE_SPEED := 70.0    # px/s running home
const MOLEFOLK_AWAKE := 30.0         # residents farther than this from the player keep still
const MOLEFOLK_GREET := 3.5          # greet the player within this distance
const MOLEFOLK_GREET_CD := 25.0      # s between greetings from one resident
const MOLEFOLK_PERSONAL := 1.2       # wait when the player stands this close ahead
const MOLEFOLK_HIDE_TIME := 12.0     # s indoors after being hurt
const MOLEFOLK_BURROW_TIME := 4.0    # s underground before resurfacing at home
const MOLEFOLK_ALARM_AT := 3.0       # grievances that send the whole village indoors
const MOLEFOLK_FORGIVE_S := 45.0     # s for one grievance to fade
const MOLEFOLK_THREAT_MARGIN := 3     # cells around a village that count as "in it"
const MOLEFOLK_THREAT_SCAN := 0.25    # seconds between creature checks

# Factions (chunk F). Who attacks whom. Wildlife is not a faction: it hunts the
# player on its own rules. Molefolk residents hide from anything hostile.
const FACTION_HOSTILE := {
	"lizardfolk": ["player"],
	"raiders": ["player"],
	"molefolk": [],
}
# Lizardfolk guards (F1): territorial spear-carriers in terrace villages.
const LIZARD_GUARDS_MIN := 2
const LIZARD_GUARDS_MAX := 3
const LIZARD_HP := 70.0
const LIZARD_SPEED := 30.0          # px/s pacing at a post or walking home
const LIZARD_CHASE_SPEED := 64.0    # px/s (you run at 152)
const LIZARD_RETURN_SPEED := 44.0   # px/s walking back to its post
const LIZARD_FORGET := 3.0          # s out of sight before it stops and holds its ground
const LIZARD_DAMAGE := 14.0         # one spear jab
const LIZARD_REACH := 20.0          # px in front of the body
const LIZARD_WINDUP := 0.45         # s spear drawn back: the warning before every jab
const LIZARD_RECOVER := 0.35        # s spear out after a jab
const LIZARD_COOLDOWN := 1.1        # s between jabs
const LIZARD_WARN := 5              # cells outside the village where they hiss at you
const LIZARD_LEASH := 10            # cells past the village they will chase you
const LIZARD_LEASH_Y := 6           # rows above or below the village they still count
const LIZARD_CALM := 3.0            # s you must stay beyond the leash for them to calm down
const LIZARD_SAFE_R := 8            # cells around arrival, lifts and relay they never enter
const LIZARD_GATE_CLEAR := 3        # cells inside the entrance kept free of posts
const LIZARD_AWAKE := 34            # cells: farther guards keep still (and reset home if calm)
const LIZARD_SIGHT := 12            # cells
const LIZARD_HISS_CD := 6.0         # s between hiss warnings
const LIZARD_STUN_MIN := 0.6        # shorter stuns (a blast's shock) still stagger them
const LIZARD_DROPS := [5, 5, 1]     # ore ids dropped on death: two scrap and a copper
# Mole raiders (F2): camp crews. More aggressive than lizardfolk: one raider
# spotting you rouses the camp, they chase further and tunnel through soft
# ground to reach you. Arrival, lifts and relay stay sanctuary (LIZARD_SAFE_R).
const RAIDER_CREW_MIN := 3
const RAIDER_CREW_MAX := 4
const RAIDER_HP := 55.0
const RAIDER_SPEED := 34.0
const RAIDER_CHASE_SPEED := 74.0
const RAIDER_RETURN_SPEED := 50.0
const RAIDER_FORGET := 4.0
const RAIDER_DAMAGE := 10.0         # one club swing
const RAIDER_REACH := 14.0
const RAIDER_WINDUP := 0.38         # club raised: the warning before every swing
const RAIDER_RECOVER := 0.3
const RAIDER_COOLDOWN := 0.9
const RAIDER_WATCH := 7             # cells outside the camp where a raider that sees you raises the alarm
const RAIDER_LEASH := 18
const RAIDER_LEASH_Y := 10
const RAIDER_CALM := 4.0
const RAIDER_AWAKE := 40
const RAIDER_SIGHT := 14
const RAIDER_DIG := {1: 0.7, 3: 0.45}   # s to dig one cell: sediment, rubble. Never basalt or harder.
const RAIDER_DROPS := [5, 5, 5, 2]   # three scrap and a cobalt

## Per-faction guard tuning, read by Lizardfolk/Raider and Garrisons.
const GUARD_TUNING := {
	"lizardfolk": {
		"crew_min": LIZARD_GUARDS_MIN, "crew_max": LIZARD_GUARDS_MAX, "hp": LIZARD_HP,
		"speed": LIZARD_SPEED, "chase": LIZARD_CHASE_SPEED, "ret": LIZARD_RETURN_SPEED,
		"forget": LIZARD_FORGET, "damage": LIZARD_DAMAGE, "reach": LIZARD_REACH,
		"windup": LIZARD_WINDUP, "recover": LIZARD_RECOVER, "cooldown": LIZARD_COOLDOWN,
		"warn": LIZARD_WARN, "leash": LIZARD_LEASH, "leash_y": LIZARD_LEASH_Y, "calm": LIZARD_CALM,
		"awake": LIZARD_AWAKE, "sight": LIZARD_SIGHT, "drops": LIZARD_DROPS,
		"alarm_on_sight": false, "dig": {},
	},
	"raiders": {
		"crew_min": RAIDER_CREW_MIN, "crew_max": RAIDER_CREW_MAX, "hp": RAIDER_HP,
		"speed": RAIDER_SPEED, "chase": RAIDER_CHASE_SPEED, "ret": RAIDER_RETURN_SPEED,
		"forget": RAIDER_FORGET, "damage": RAIDER_DAMAGE, "reach": RAIDER_REACH,
		"windup": RAIDER_WINDUP, "recover": RAIDER_RECOVER, "cooldown": RAIDER_COOLDOWN,
		"warn": RAIDER_WATCH, "leash": RAIDER_LEASH, "leash_y": RAIDER_LEASH_Y, "calm": RAIDER_CALM,
		"awake": RAIDER_AWAKE, "sight": RAIDER_SIGHT, "drops": RAIDER_DROPS,
		"alarm_on_sight": true, "dig": RAIDER_DIG,
	},
}

# --- Jail rescues (chunk G). Rewards are provisional. ---
const RESCUE_CHANCE := 0.6            # share of raider camps with a captive in the jail bay
const RESCUE_LOCK_HP := 120.0         # drill damage to break the padlock (about 1.6 s of drilling)
const RESCUE_REWARD := [2, 2, 3]      # ore ids the freed captive leaves you: two cobalt and an aetherite
const RESCUE_WALK_SPEED := 46.0       # px/s, walking out of the camp
const RESCUE_STUCK := 2.5             # s without progress before a freed captive burrows out instead
const RESCUE_CALL_R := 9              # cells: a captive calls for help when you are this close
const RESCUE_CALL_CD := 7.0
# Captives come back: a freed mole visits the outpost yard after a later dive
# and hands over a one-off thank-you (credits or explosives). Not a permanent bonus.
const RESCUE_RETURN_DIVES := 1        # dives that end before it turns up (1 = after the next one)
const RESCUE_RETURN_MAX := 4          # visitors waiting at most; older ones are kept, new ones dropped
const RESCUE_RETURN_CREDITS := [120, 260]
const RESCUE_RETURN_EXPLOSIVE := 0.5  # chance the gift is explosives instead of credits
const RESCUE_RETURN_UNITS := {"charge": 3, "sticky": 2, "rocket": 2, "remote": 2, "mine": 2}

const SETTLEMENT_NAMES := {
	"": "WORKSHOP", "molefolk": "MOLEFOLK VILLAGE",
	"lizardfolk": "LIZARDFOLK TERRACES", "raiders": "RAIDER CAMP",
}

# --- The First Civilization (separate one-way stage under the Engine) --------
# Its own generated map; nothing here resizes or touches the five-zone mine.
const DEEP_W := 200
const DEEP_H := 120
const DEEP_BAND_PLANT := 40          # row where the thermal plant region begins
const DEEP_BAND_TRANSIT := 82        # row where the lower transit region begins
const DEEP_REGION_NAMES := ["ARRIVAL STRUCTURES", "INDUSTRIAL LEVEL", "LOWER TRANSIT"]
# --- First Civilization city plans (all distances in cells) ---
const CITY_SHAFT_INSET := [56, 61]
const CITY_HIGH_FLOOR := [32, 35]
const CITY_PLANT_FLOOR := [57, 61]
const CITY_LOW_FLOOR := [89, 93]
const CITY_BAY_WIDTH := [30, 37]
const CITY_BAY_HEIGHT := [12, 15]
const CITY_RUNG_GAP := 3
const CITY_HOT_SPAN := 5
const CITY_WET_SPAN := 7
const CITY_CACHE_REPAIR := 28
const CITY_CACHE_CHARGES := 1
const DEEP_MONOLITHS := [7, 11]      # buried blocks of ancient composite
const DEEP_CAVE_THRESH := 0.46
const DEEP_HARD_THRESH := 0.05
const DEEP_ORE_VEINS := 46
const DEEP_CRAWLERS := 9
const DEEP_SENTRIES := 3
const DEEP_WATER_POCKETS := [4, 7]
const DEEP_DIG_BUDGET := 260.0       # DigCheck seconds, arrival -> Transit Gate
const DEEP_EXIT_BONUS := 450         # credits for leaving through the Transit Gate
const DEEP_DESCENT_SECONDS := 2.4    # length of the descent sequence
# --- Lava, steam and the water/lava reaction (deep stage) ---------------------
# Lava is a second, much more viscous fluid stored beside water. Where the two
# touch they are both consumed: the lava crusts into drillable rock and the
# water flashes to steam. Nothing is created: totals only ever go down.
const LAVA_MAX := 64                 # units per cell (same scale as water)
const LAVA_TICK := 0.24              # seconds per lava step (water: 0.06)
const LAVA_REACT_TICK := 0.06        # contact reactions run as often as water moves
const LAVA_BUDGET := 700             # active cells processed per step
const LAVA_FALL := 16                # units a cell can drop per step
const LAVA_SIDE := 5                 # units a cell can push sideways per step
const LAVA_SPREAD_MIN := 10          # level difference needed before it creeps sideways
const LAVA_REACT_UNITS := 16         # water boiled per contact per step
const LAVA_SOLIDIFY_AT := 64         # water a lava cell boils before it crusts over (one full cell of water)
const CRUST_MAX_SPAN := 7            # a crust run this wide or less, wedged between rock, holds as a bridge
const CRUST_CANTILEVER := 3          # a crust run this wide or less, attached to rock on one side, holds
const CRUST_SINK_BUDGET := 80        # crust cells that may sink per lava step
const LAVA_ROCK_MIN := 40           # less lava than this hardens as slag; a full cell of slag in one spot becomes rock
const LAVA_SINK_MIN := 24           # lava this thick sinks through, and spreads under, water
const LAVA_SWAP_WATER := 8          # water a cell needs before lava will trade places with it
const LAVA_BURN_MIN := 6             # lava level that burns
const LAVA_BURN_DAMAGE := 9.0
const LAVA_BURN_INTERVAL := 0.45     # seconds between burns (never instant death)
const LAVA_ENEMY_DAMAGE := 30.0
const LAVA_SLOW := 0.55              # horizontal speed kept while wading in lava
const LAVA_WARN_CELLS := 3           # heat warning distance
const STEAM_TICK := 0.1
const STEAM_PER_UNIT := 0.16         # steam density made per unit of water boiled
const STEAM_DECAY := 0.006           # flat density lost per step
const STEAM_KEEP := 0.975            # share of density kept per step (proportional decay)
const STEAM_MIN := 0.04
const STEAM_MAX_CELLS := 700         # hard cap on live steam cells
const STEAM_MAX_DENSITY := 3.0
const STEAM_VENT_SCAN := 16          # cells steam looks along a ceiling for a way up
const STEAM_SCALD := 1.1             # density that starts to hurt
const STEAM_DAMAGE := 3.0
const STEAM_INTERVAL := 0.7
const STEAM_LIFT := 55.0             # upward shove from dense steam (px/s)
const DEEP_LAVA_POCKETS := [6, 10]
const DEEP_QUENCH_PAIRS := [3, 5]    # water pocket sealed above a lava pocket
const DEEP_SLUICE_PAIRS := [2, 4]    # lava pocket sealed above a water pool (watch it pour down)
# --- Thermal plant: the power that wakes the Transit Gate ---------------------
const PLANT_W := 36                  # hall interior (see FirstCivGenerator._thermal_plant)
const PLANT_H := 12
const PLANT_HEAT_NEED := 384         # lava units in the heat basin (6 cells)
const PLANT_COOL_NEED := 384         # water units in the coolant basin (6 cells)
const PLANT_CHECK := 0.25            # seconds between engine state checks
const PLANT_SPINUP := 2.0            # seconds both inputs must hold before power flows
const DESCENT_ROOM := Vector2i(11, 7)   # Ancient Descent Platform room in the Engine vault
const DESCENT_ROOM_SMALL := Vector2i(9, 6)   # used when the vault is crowded
const DESCENT_APPROACH := 14            # cells of approach corridor carved from its door
const DESCENT_TRIES := 2500             # placement attempts per room size (cheap rejection sampling)
const ZONE_RECTS := [
	Rect2i(CORE_X0, STRATUM_ROWS[0], CORE_X1 - CORE_X0, STRATUM_ROWS[1] - STRATUM_ROWS[0]),
	Rect2i(CORE_X0, STRATUM_ROWS[1], CORE_X1 - CORE_X0, STRATUM_ROWS[2] - STRATUM_ROWS[1]),
	Rect2i(2, VAULT_Y0, MAP_W - 4, MAP_H - 6 - VAULT_Y0),
	Rect2i(2, SHELF_Y1, DIVIDER_X0 - 2, VAULT_Y0 - SHELF_Y1),
	Rect2i(DIVIDER_X1, SHELF_Y1, MAP_W - 2 - DIVIDER_X1, VAULT_Y0 - SHELF_Y1),
]
# Seed replays through V4 retain their original spatial and chamber budgets.
const COMPACT_RECTS := [
	Rect2i(28, 2, 72, 70),      # Dustworks
	Rect2i(28, 72, 72, 70),     # Spore Veins
	Rect2i(2, 206, 124, 24),    # Forgotten Engine vault
	Rect2i(2, 150, 60, 56),     # Drowned Aqueducts (left wing)
	Rect2i(66, 150, 60, 56),    # Crystal Hollows (right wing)
]
const METERS_PER_CELL := 2.0
const JUMP_STATION_RADIUS := 5   # keep playtest arrivals on the entrance deck

# --- generation v2 -----------------------------------------------------------
# chamber archetype weights per stratum (LayoutPlanner); used archetypes are
# down-weighted x3 so a mine rarely repeats one shape
const GEN_LADDER_MIN_RUN := 3
const GEN_LANDING_MAX_RUN := 3
const GEN_LANDING_WIDTH := 2
const GEN_ARCH_WEIGHTS := {
	0: [["works", 3], ["hall", 3], ["terraces", 2], ["fissure", 1]],
	1: [["terraces", 3], ["hall", 2], ["fissure", 2]],
	2: [["ruin", 1]],
	3: [["terraces", 3], ["hall", 4]],                    # aqueducts: wide, wet, level
	4: [["fissure", 3], ["hall", 2], ["terraces", 1]],   # crystal: tall cracks and vaults
}
# per-zone generation budgets, indexed by zone id
#                       dust spore engine aqueduct crystal
const COMPACT_CHAMBERS := [3,   4,    3,     3,       3]
const GEN_CHAMBERS :=     [4,   5,    4,     4,       4]
const GEN_CAVE_THRESH :=  [0.4, 0.36, 0.56,  0.5,     0.44]
const GEN_HARD_THRESH :=  [0.28, 0.12, -0.02, 0.2,    0.0]
const GEN_LOOSE :=        [14,  10,   5,     5,       26]
const GEN_BOULDERS :=     [5,   4,    2,     1,       5]
const GEN_POCKETS :=      [[1, 2], [2, 3], [0, 1], [3, 5], [0, 1]]
const GEN_ORE_VEINS :=    [24,  21,   10,    13,      16]
const GEN_GAS :=          [2,   7,    2,     1,       3]
const GEN_CRAWLERS :=     [3,   5,    2,     3,       3]
# V9 encounter pockets: optional side chambers made into small set pieces
const GEN_ENCOUNTERS :=   [1,   2,    1,     2,       2]
const ENCOUNTER_SPAWN_DIST := 30     # manhattan cells from spawn (and 12 from the relay)
const ENCOUNTER_CACHE_CHARGES := 3   # the cache a bomb-eater sits by
const ENCOUNTER_POOL_MIN := 24       # water cells for an eel pool
const ENCOUNTER_VEIN := {"den": 4, "vein_guard": 6, "nest": 5, "eel_pool": 4, "spores": 5, "gas_room": 5}
const ENCOUNTER_SPORES := 3          # pods choking the tunnel into a spore chamber
const ENCOUNTER_GAS := 12            # gas sacs in a gas room's walls
const ENCOUNTER_GAS_MIN := 8         # wall cells needed to make one
const GEN_GEODES :=       [0,   [1, 2], [0, 1], [0, 1], [3, 5]]
const GEN_AQUEDUCT_CHANNELS := [2, 3]
# primary ore per zone for fault veins (Cell.ORE_* ids: 1 copper, 2 cobalt, 3 aetherite, 4 fossil)
const GEN_ZONE_ORE :=     [1,   2,    3,     2,       3]
const GEN_CATHEDRAL_CHANCE := 0.55
# base odds of each optional landmark (contracts adjust them in MineGenerator)
const GEN_LANDMARK_ODDS := {"survey_post": 0.6, "hanging_gallery": 0.7, "flooded_machinery": 0.65, "cistern": 0.45, "vent_cluster": 0.3, "floodgate": 0.55}
const GEN_MIN_LANDMARKS := 2
# a basin's flood may reach this many cells beyond the body before it counts as leaking
const GEN_BASIN_LEAK_SLACK := 12
# --- dig-first routes (below the Dustworks the player cuts their own way) ---
# how a vertical route section is built, by stratum: [ladder, ledges, open, plug]
#   ladder - old 2-wide shaft with a full ladder (authored, tutorial zone)
#   ledges - open shaft with plank scaffolds one jump apart
#   open   - bare drop: jump down, come back with a Rubble Ladder or by digging
#   plug   - cracked rock left in place: drill down, ladder back up your own bore
const GEN_SHAFT_STYLE := {
	0: [1.0, 0.0, 0.0, 0.0],
	1: [0.05, 0.2, 0.25, 0.5],
	2: [0.0, 0.15, 0.25, 0.6],
	3: [0.0, 0.2, 0.2, 0.6],
	4: [0.0, 0.1, 0.35, 0.55],
}
const GEN_CORRIDOR_PLUG_CHANCE := 0.9   # per plug opportunity below the Dustworks
const GEN_CORRIDOR_PLUG_LEN := [3, 7]
const GEN_CORRIDOR_PLUG_SPACING := 9   # corridor cells per plug opportunity
# fairness budget (DigCheck seconds with the Mk.I drill, no ladder energy)
const FAIR_DIG_BUDGET_DOWN := 150.0
const FAIR_DIG_BUDGET_UP := 200.0     # way out, using Rubble Ladders

# --- Missions: fixed maps with their own goal, picked at the outpost's
# MISSIONS terminal. They are free, separate from contracts, and the same
# every time (a fixed seed). "needs": what unlocks one: other missions
# ("after"), the deepest you have ever been in metres ("depth"), and upgrade
# levels bought in total ("upgrades").
#   water   scales the number of pools, pockets and puddles
#   target  share of the lake bed that must be filled (0..1)
#   pressure  false: the mine does not wake during this mission
const MISSIONS := [
	{"id": "lake", "name": "THE SUNKEN LAKE", "short": "LAKE", "map": "lake", "seed": 4107, "reward": 300,
		"desc": "A dry lake bed lies under a cavern full of trapped water. Drill and blast channels so the water runs down into the bed. Fill it to the top and the lift beside it powers up.",
		"goal": "Fill the lake bed to the top", "target": 1.0, "water": 0.5, "lakes": 2, "bed_depth": 14, "eels": 2, "pressure": false, "needs": {}},
	{"id": "dock", "name": "THE DRY DOCK", "map": "dock", "seed": 5531, "reward": 400, "fill": "sand", "full": 0.9, "short": "DOCK",
		"desc": "An old dockyard with a pit cut through its floor and the lift on the far side. Sand hoppers sit above the dock: open their plugs from the service tunnel and the sand runs down into the pit. Fill it and walk across.",
		"goal": "Fill the dock pit with sand", "target": 1.0, "crawlers": 4, "pressure": false,
		"done_banner": "DOCK FILLED", "done_toast": "THE PIT IS FULL - walk across, the lift is online. Ride it out for +%d CR",
		"locked_toast": "NO POWER - fill the dock pit with sand first (now %d%%)", "needs": {"after": ["lake"]}},
	{"id": "lake2", "name": "THE SUNKEN LAKE: HIGH WATER", "short": "HIGH WATER", "map": "lake", "seed": 9263, "reward": 650,
		"desc": "A different cavern over a deeper bed, with less water to spare and more eels in it. This time the mine wakes while you work.",
		"goal": "Fill the deep lake bed to the top", "target": 1.0, "water": 0.6, "lakes": 2, "bed_depth": 18, "eels": 4, "pressure": true,
		"needs": {"after": ["lake"], "depth": 130}},
	{"id": "vault", "name": "BULL IN A CHINA SHOP", "map": "vault", "seed": 7193, "reward": 450, "short": "VAULT", "crawlers": 2,
		"desc": "A sealed vault at the end of a long basalt hall. Nothing you carry dents its door, but the Shielded Brute kept in the pens at the far end can. Wake it, lead it down the hall, stand in front of the door and climb the ladder there when it braces to charge.",
		"goal": "Get the brute to break the vault door", "target": 1.0, "pressure": false,
		"done_banner": "VAULT OPEN", "done_toast": "THE VAULT IS OPEN - its lift is online. Ride it out for +%d CR",
		"locked_toast": "NO POWER - the lift is inside the vault (door %d%% down)", "needs": {"after": ["dock"]}},
	{"id": "fuse", "name": "THE LONG FUSE", "map": "fuse", "seed": 3881, "reward": 450, "short": "FUSE", "crawlers": 2,
		"desc": "Five alloy seals shut the corridor to the lift, and only a blast opens them. Above them runs the old fuse line: dormant mines, one over each seal. Two links are missing and one is a gas pocket. You get two charges and two mines, too few to blast the seals one by one. Fill the gaps, then light the line from its west end.",
		"goal": "Blow all five seals", "target": 1.0, "pressure": false, "mines_friendly": true,
		"loadout": {"slots": ["charge", "mine"], "charges": 2, "charges2": 2},
		"done_banner": "SEALS BLOWN", "done_toast": "ALL FIVE SEALS ARE DOWN - the lift is online. Ride it out for +%d CR",
		"locked_toast": "NO POWER - blow the seals first (%d%% down)", "needs": {"after": ["dock"]}},
]
const MISSION_BRUTE_BACK := 6.0     # s before a killed mission brute is replaced from its pen
const MISSION_FILL_TICK := 0.25      # s between measurements of the lake bed
const MISSION_FULL := 0.98           # share of a lake bed that counts as full (the top row never lies quite level); a mission's "full" overrides it
const SAND_MISSION_LEVEL := 1        # missions built on sand keep Sand physics at least this high

# The separate catalogue keeps saved fixed missions and replay ordering intact.
const WORKS := [
	{"id": "split", "map": "works", "name": "TWIN SLUICES", "short": "TANKS", "seed": 4317, "reward": 160,
		"desc": "Route three tanks into two basins. Meet both minimum marks. A tank aimed at a SPILL chute wastes its water.",
		"goal": "Fill both basins", "target": 1.0, "done_banner": "BASINS FULL"},
	{"id": "weigh", "map": "works", "name": "SAND SCALES", "short": "SAND", "seed": 6721, "reward": 180, "fill": "sand",
		"desc": "Select a combination of sand bins that adds up to the exact load. The scale trips if you drop too much.",
		"goal": "Match the sand load", "target": 1.0, "done_banner": "SCALES BALANCED"},
	{"id": "cast", "map": "works", "name": "BASALT FOUNDRY", "short": "CAST", "seed": 8371, "reward": 200,
		"desc": "Cool every lava tray into a solid slab. Each wheel flips the coolant shutters marked on its plate. Get all three flowing together.",
		"goal": "Cast all three slabs", "target": 1.0, "done_banner": "SLABS CAST"},
]
const WORKS_ATTEMPTS := 4
const WORKS_TICKS := 420             # 7 seconds at the standard physics rate
const WORKS_HOLD := 18               # stable result before powering the lift
const WORKS_BONUS := 65
const WORKS_DROP_TICKS := 150
const WORKS_SEED_MAX := 999999
const WORKS_SAND_LEVEL := 1

# --- Contextual hints and the codex ------------------------------------------------
const HINT_SHOW := 5.0               # s a hint stays up
const HINT_GAP := 15.0               # s between hints
const NOTICE_GAP := 2.5              # s after a codex notice
const HINT_CALM := 3.0               # s since you were last hurt before a hint shows
const HINT_TOP := 112.0              # px from the top: under the toasts and the orders panel
const HINT_LOW := 30.0               # px above the bottom when the player is in the way up top
const HINT_WIDTH := 236.0              # px: fits between the status panel and the right-hand panels
const HINT_SCAN := 6                 # cells around you checked for water, lava and sand
const HINT_HEAT := 0.7               # heat share for the "running hot" hint
const SUMMARY_RECENT := 10.0         # s before a death the run summary looks at

const CONTRACTS := [
	{"id": "survey", "name": "STANDARD SURVEY", "desc": "Recover the relic. Balanced seams and threats.",
		"ore": 1.0, "crawlers": 1.0, "gas": 1.0, "bonus": 1.0},
	{"id": "rich", "name": "RICH SEAMS", "desc": "+40% ore, but the burrows are restless.",
		"ore": 1.4, "crawlers": 1.5, "gas": 1.0, "bonus": 1.1},
	{"id": "gas", "name": "GAS FIELD", "desc": "Volatile pockets everywhere. Bring charges.",
		"ore": 1.15, "crawlers": 0.8, "gas": 2.2, "bonus": 1.25},
	{"id": "quiet", "name": "QUIET DIG", "desc": "Few crawlers, thinner veins, smaller bonus.",
		"ore": 0.8, "crawlers": 0.45, "gas": 0.8, "bonus": 0.75},
]


func drill_power(level: int) -> float:
	return DRILL_POWER[clampi(level, 0, DRILL_POWER.size() - 1)]


func heat_capacity(level: int) -> float:
	return HEAT_CAPACITY[clampi(level, 0, HEAT_CAPACITY.size() - 1)]


func heat_cooling(level: int) -> float:
	return HEAT_COOL_PER_SEC[clampi(level, 0, HEAT_COOL_PER_SEC.size() - 1)]


func scaffold_capacity(level: int) -> int:
	return SCAFFOLD_CAPACITY[clampi(level, 0, SCAFFOLD_CAPACITY.size() - 1)]


## Explosives: how many of a type you can carry at a BIGGER RACK level.
func explosive_carry(kind: String, level: int) -> int:
	if not EXPLOSIVES.has(kind):
		return 0
	var c: Array = EXPLOSIVES[kind]["carry"]
	return int(c[clampi(level, 0, c.size() - 1)])


## Explosives: blast multiplier for a Demolitions upgrade ("power" / "radius").
func demo_mult(track: String, level: int) -> float:
	if not DEMO_UPGRADES.has(track) or not DEMO_UPGRADES[track].has("mult"):
		return 1.0
	var m: Array = DEMO_UPGRADES[track]["mult"]
	return float(m[clampi(level, 0, m.size() - 1)])


func cargo_capacity(level: int) -> int:
	return CARGO_CAPACITY[clampi(level, 0, CARGO_CAPACITY.size() - 1)]


func hull(level: int) -> float:
	return HULL[clampi(level, 0, HULL.size() - 1)]


func mission(id: String) -> Dictionary:
	for m: Dictionary in MISSIONS + WORKS:
		if m["id"] == id:
			return m
	return {}


func modifier(id: String) -> Dictionary:
	for m: Dictionary in MODIFIERS:
		if m["id"] == id:
			return m
	return {}


func ore_color(id: int) -> Color:
	var base := id % ORE_KEY_STRIDE
	if ORE.has(base):
		return Color(ORE[base]["color"])
	return Color.WHITE


## Cargo key for an ore picked up in a zone. Grade 0 keys equal the plain ore
## id, so old cargo dictionaries and tests keep working.
func ore_key(ore: int, zone: int) -> int:
	return ore + ORE_KEY_STRIDE * clampi(zone, 0, ORE_GRADE_MULT.size() - 1)


func ore_base(key: int) -> int:
	return key % ORE_KEY_STRIDE


func ore_grade(key: int) -> int:
	return clampi(key / ORE_KEY_STRIDE, 0, ORE_GRADE_MULT.size() - 1)


func ore_value(key: int) -> int:
	var base := ore_base(key)
	if not ORE.has(base):
		return 0
	return int(round(float(ORE[base]["value"]) * float(ORE_GRADE_MULT[ore_grade(key)])))


func ore_label(key: int) -> String:
	var base := ore_base(key)
	var n: String = ORE[base]["name"] if ORE.has(base) else "?"
	var m: float = ORE_GRADE_MULT[ore_grade(key)]
	return n if is_equal_approx(m, 1.0) else "%s x%s" % [n, String.num(m, 1)]


## Zone at a cell, or -1 for the solid bedrock outside every zone.
static func zone_of(x: int, y: int, regions: Array = ZONE_RECTS) -> int:
	for z in ZONE_COUNT:
		if (regions[z] as Rect2i).has_point(Vector2i(x, y)):
			return z
	return -1


## Legacy helper (rows only): prefer TerrainGrid.get_stratum / zone_of.
func stratum_of_row(row: int) -> int:
	if row >= VAULT_Y0:
		return Z_ENGINE
	if row >= STRATUM_ROWS[1]:
		return Z_SPORE
	return Z_DUST

# World envelopes. Minimum wing 54 x 80. Leave 14 columns inboard of
# each gate for the station, its clearance and the divider wall.
const GEN_DIVIDER_SHIFT := 6
const GEN_GATE_INSET := 9
const COMPACT_CROSSINGS := [17, 39]
const GEN_CROSSING_ROWS := [24, 56]
const GEN_FIELD_SAMPLES := 4
const GEN_FAULT_SPACING := 29.0
const GEN_FOLD_AMPLITUDE := 4.2
const GEN_FAULT_WIDTH := 3.4
const GEN_EROSION_BIAS := 0.29
const GEN_HARDNESS_BIAS := 0.27
const GEN_SPILLWAY_SIZE := Vector2i(14, 11)
const GEN_SPILLWAY_TRIES := 48
const GEN_BONANZA_GRADE := 0.85

# --- Local structural stress (Classic, Lite, Full) ---
# Distances are cells. Weights and bending capacities use the same scale.
const STRESS_RADIUS := 6
const STRESS_QUEUE := 96
const STRESS_JOBS := [0, 3, 8]
const STRESS_WARNINGS := [0, 6, 12]
const STRESS_DROPS := [0, 1, 2]
const STRESS_MAX_DEPTH := 3
const STRESS_TELEGRAPH := 1.55
const STRESS_STAGGER := 0.12
const STRESS_CUE_RADIUS := 15
const STRESS_CUE_COOLDOWN := 1.2
const STRESS_STRENGTH := {Cell.SOFT: 42, Cell.CRACKED: 25, Cell.HARD: 78}
const STRESS_WEIGHT := {Cell.SOFT: 10, Cell.CRACKED: 9, Cell.HARD: 13}
const STRESS_COVER := 6
const STRESS_FLUID := 5
const STRESS_NEUTRAL := 128
const STRESS_HARDNESS := 45.0
const STRESS_FRACTURE := 48.0
const STRESS_START_ROW := 16
const BOULDER_CHECKS_PER_TICK := 24
const BOULDER_MAX_ACTIVE := 8
const BOULDER_QUEUE := 192
const STRESS_DAMAGE_THRESHOLD := 0.5
