class_name MatchRules
extends RefCounted
## Per-match settings, not part of the rollback state (Simulation.cs MatchRules, FighterTuning.cs,
## StageDefinition.cs). Treat as immutable once a match starts: both online players must use
## equal rules, which the online hello checks with fingerprint().

var stage: StageDefinition = StageDefinition.graybox()
var tuning: FighterTuning = FighterTuning.default_tuning()
var stocks := 3              # GDD B2: stocks default to 3
var respawn_frames := 60
var max_josh := 300
## Health (polish v1): above 0, every fighter has this much health, shown as health minus Josh, and
## one whose Josh reaches it is knocked out where they stand, as if they had left the blast zone. 0
## is off: only leaving the blast zone knocks out. STANDARD_HEALTH in play (with_health).
var health := 0
const STANDARD_HEALTH := 100
## With health, Guts comes at this much Josh (30 health left), not at guts_josh's 150.
const HEALTH_GUTS_JOSH := 70
## With health, Guts pays out after 2 s, not guts_delay_frames' 3 s (balance v1): in a crowd a
## fighter at 30 health rarely lived 3 s more.
const HEALTH_GUTS_DELAY_FRAMES := 120

## Guts (GDD B2): once per stock, a fighter whom a hit leaves at guts_josh or more, and who then
## keeps the stock for guts_delay_frames, gets guts_heal Josh back and guts_armor_frames of armor.
var guts := true
var guts_josh := 150
var guts_delay_frames := 180 # 3 s
var guts_heal := 30
var guts_armor_frames := 60

## Hit-stop range (4-10 frames, scaled by damage).
var min_hit_stop := 4
var max_hit_stop := 10

## Timed free-for-all (online rooms) when above 0: nobody is ever eliminated, a fighter who leaves
## the blast zone always respawns, KOs score, and the match ends after this many frames.
var time_limit_frames := 0
## A ring-out within this many frames of a fighter's last hit credits that attacker with the KO.
var ko_credit_frames := 300
## Comeback "rage": hits do up to rage_percent more damage and knockback, scaling with the
## attacker's own Josh up to rage_josh. 0 is off.
var rage_percent := 0
var rage_josh := 150
## Hidden second wind: after a respawn, this much incoming damage is absorbed. 0 is off.
var respawn_shield := 0
## The fist flurry: empty-handed, Light and Heavy pressed on the same frame start one of four
## combos at random, with equal odds (a jab; a neutral heavy; a jab then a neutral heavy; two
## neutral heavies). Off, both together are the heavy.
var flurry := false
## The stage's hazards run (StageDefinition.hazard_*). Off, they are scenery.
var hazards := false
## Prop Boxes drop weapons (Weapons). Off, the match is fists only.
var weapons := false
## Each fighter's own weapon, by fighter index (Weapons.signature_for): with it their hits do
## Weapons.SIGNATURE_PERCENT. Empty or shorter: no signature.
var signatures: PackedInt32Array = []
## Each fighter's special power, by fighter index (Powers.for_fighter): Powers.NONE, PRESS (Veer's
## flat throw) or HAMMER (Dewashish's high one). Empty, shorter or all 0: no powers, and the match
## plays as it did before them (docs/design/special-powers-v1.md).
var powers: PackedInt32Array = []

## Each fighter's team, by fighter index: 0 is no team. Fighters on the same team never hit each
## other (Simulation.allies). Empty or shorter: no teams. Part of the rules, not of the state: a
## fighter's team never changes during a match.
var teams: PackedInt32Array = []

## The ring (battle royale, docs/design/battle-royale-v1.md): it holds the whole level for
## ring_hold_frames, then closes for ring_close_frames to ring_min_half (Fix) either side of x = 0
## (Simulation.ring_half). A fighter outside it gains 1 Josh every ring_tick_frames and, at
## max_josh, is rung out. ring_close_frames 0: no ring. At ring_min_half it waits
## ring_end_hold_frames, then closes to nothing over ring_end_close_frames (0: it stays), which
## ends any match: with nowhere inside, everyone's Josh rises until one side is left.
var ring_hold_frames := 0
var ring_close_frames := 0
var ring_min_half := 6 * Fx.ONE
var ring_tick_frames := 6
var ring_end_hold_frames := 0
var ring_end_close_frames := 0

## Crates (royale loot, docs/design/battle-royale-v1.md section 5b). crate_deck: every crate weapon
## comes once before any comes again (GameState.crate_seen0..3). The first box after
## first_box_frames, then one every box_interval_min to box_interval_max (exclusive) frames;
## crate_cap_bonus more on the stage at once (Weapons.cap); crate_in_ring: boxes land only inside the
## ring; an untouched box or loose weapon vanishes after item_life_frames; and loot_wave boxes at
## once when the ring starts to close and when it reaches its smallest (0: none).
var crate_deck := false
var first_box_frames := Weapons.FIRST_BOX_FRAMES
var box_interval_min := Weapons.BOX_INTERVAL_MIN
var box_interval_max := Weapons.BOX_INTERVAL_MAX
var crate_cap_bonus := 0
var crate_in_ring := false
var item_life_frames := Weapons.ITEM_LIFE_FRAMES
var loot_wave := 0


func signature_of(fighter: int) -> int:
	return signatures[fighter] if fighter >= 0 and fighter < signatures.size() else Weapons.NONE


func power_of(fighter: int) -> int:
	if fighter < 0 or fighter >= powers.size():
		return Powers.NONE
	var power := powers[fighter]
	return power if power > Powers.NONE and power < Powers.COUNT else Powers.NONE # a number that is no power is none


## Some fighter has a power: only then does Simulation run the grab pass.
func has_powers() -> bool:
	for power in powers:
		if power != Powers.NONE:
			return true
	return false


func team_of(fighter: int) -> int:
	return teams[fighter] if fighter >= 0 and fighter < teams.size() else 0


## A team match: some fighter has a team. Then a timed match is won by a team
## (Simulation.timed_team_winner).
func has_teams() -> bool:
	for team in teams:
		if team != 0:
			return true
	return false


## These rules with STANDARD_HEALTH (MatchRules.WithHealth): a fighter knocked out at 0 health,
## Guts at HEALTH_GUTS_JOSH after HEALTH_GUTS_DELAY_FRAMES and rage full at 0 health. Changes and
## returns these rules.
func with_health() -> MatchRules:
	health = STANDARD_HEALTH
	guts_josh = HEALTH_GUTS_JOSH
	guts_delay_frames = HEALTH_GUTS_DELAY_FRAMES
	rage_josh = STANDARD_HEALTH
	return self


## The Josh at which a fighter is knocked out where they stand: health, else max_josh (the ring's).
func ko_josh() -> int:
	return health if health > 0 else max_josh


## A room match (MatchRules.Room): the timed free-for-all with weapons, rage and the hidden
## second wind.
static func room(stage_def: StageDefinition, minutes: int, signature_list := PackedInt32Array(), team_list := PackedInt32Array(),
		power_list := PackedInt32Array()) -> MatchRules:
	var r := MatchRules.new()
	r.stage = stage_def
	r.time_limit_frames = minutes * 60 * Simulation.TICKS_PER_SECOND
	r.with_health()
	r.rage_percent = 50
	r.respawn_shield = 20
	r.weapons = true
	r.hazards = true
	r.flurry = true
	r.signatures = signature_list
	r.teams = team_list
	r.powers = power_list
	return r


## A battle royale (MatchRules.BattleRoyale): a stock match of `lives` each, the last fighter or
## team standing wins, with the ring and the room match's rage, second wind, weapons and hazards.
static func battle_royale(stage_def: StageDefinition, lives: int, signature_list := PackedInt32Array(), team_list := PackedInt32Array(),
		power_list := PackedInt32Array()) -> MatchRules:
	var r := MatchRules.new()
	r.stage = stage_def
	r.stocks = lives
	r.ring_hold_frames = 45 * Simulation.TICKS_PER_SECOND
	r.ring_close_frames = 135 * Simulation.TICKS_PER_SECOND
	r.ring_end_hold_frames = 20 * Simulation.TICKS_PER_SECOND
	r.ring_end_close_frames = 20 * Simulation.TICKS_PER_SECOND
	r.crate_deck = true
	r.first_box_frames = 45
	r.box_interval_min = 75
	r.box_interval_max = 135
	r.crate_cap_bonus = 4
	r.crate_in_ring = true
	r.item_life_frames = 480
	r.loot_wave = 3
	r.with_health()
	r.rage_percent = 50
	r.respawn_shield = 20
	r.weapons = true
	r.hazards = true
	r.flurry = true
	r.signatures = signature_list
	r.teams = team_list
	r.powers = power_list
	return r


## A summary of every setting that affects the match, for the online hello: peers with different
## rules (or a different build of the sim) must not play each other.
func fingerprint() -> int:
	var h := StateHasher.new()
	h.add_int(Simulation.SIM_VERSION)
	for v in [stocks, respawn_frames, max_josh, health, guts, guts_josh, guts_delay_frames, guts_heal,
			guts_armor_frames, min_hit_stop, max_hit_stop, time_limit_frames, ko_credit_frames,
			rage_percent, rage_josh, respawn_shield, weapons, flurry, hazards,
			ring_hold_frames, ring_close_frames, ring_min_half, ring_tick_frames,
			ring_end_hold_frames, ring_end_close_frames, crate_deck, first_box_frames,
			box_interval_min, box_interval_max, crate_cap_bonus, crate_in_ring, item_life_frames,
			loot_wave]:
		h.add_u64(int(v))
	h.add_int(signatures.size())
	for w in signatures:
		h.add_int(w)
	h.add_int(teams.size())
	for team in teams:
		h.add_int(team)
	h.add_int(powers.size())
	for power in powers:
		h.add_int(power)
	tuning.add_to(h)
	stage.add_to(h)
	return h.value()
