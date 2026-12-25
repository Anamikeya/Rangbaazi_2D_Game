class_name PlanWarmer
extends RefCounted
## Works out the fighters' drawing plans (FighterPainter._fast_plan) on a worker thread before they
## are needed. The first time a fighter is drawn on a frame of a clip, its plan costs a tenth of a
## millisecond or more, and a crowd of 15 met several new ones on every frame of a match's first
## seconds. Presentation only.
##
## One task at a time, a round of clips for one character: a painter of its own (never one that
## draws) gets its clips and pictures on the main thread, then only the worker touches it until the
## task is done, and step() hands what it made to the painters that draw. A plan that isn't there yet
## is still worked out when it is drawn, as it is where there are no threads (some browsers).

## The clips a brawl shows most, the commonest first. A round goes over the whole cast before the
## next one starts. Together about 600 frames a fighter (130 more for a strongman).
const ROUNDS := [
	["idle", "run_start", "run_loop", "skid_stop", "ground_jump", "rising", "apex", "falling_loop", "land_soft"],
	["side_heavy", "jab", "neutral_heavy", "launch_tumble", "react_pop", "react_pop_back"],
	["react_slam", "air_jump", "dodge_spot", "react_slam_back", "land_hard", "dodge_dash", "turn_around"],
	# The special power: the strongmen's four clips (skipped for a fighter whose moves have none),
	# and held and thrown for anyone they catch.
	["special_grab", "special_lift", "special_carry", "special_throw", "held", "thrown"],
]

var _jobs: Array = []           # [character id, clips]
var _painters: Array = []       # the painters that draw
var _makers: Dictionary = {}    # character id -> the worker's painter
var _task := -1
var _maker: FighterPainter      # the one the task is using


## A new cast: `painters` draw it.
func start(painters: Array) -> void:
	stop()
	if not ArtLibrary.threaded():
		return
	_painters = painters.duplicate()
	for clips: Array in ROUNDS:
		var named := {}
		for p: FighterPainter in _painters:
			if p.is_ready() and not named.has(p.character_id):
				named[p.character_id] = true
				_jobs.append([p.character_id, clips])


## Ends the work in hand (at most one plan is still finished) and forgets the rest.
func stop() -> void:
	if _task >= 0:
		_maker.stop_ahead = true
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_maker = null
	_makers.clear()
	_jobs.clear()
	_painters.clear()


func busy() -> bool:
	return _task >= 0 or not _jobs.is_empty()


## Once a drawn frame: hands over a finished round, or starts the next.
func step() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task) # frees it
		_task = -1
		for p: FighterPainter in _painters:
			if p.character_id == _maker.character_id:
				p.take_ahead(_maker)
		_maker.forget_ahead()
		_maker = null
		if _jobs.is_empty():
			_makers.clear()
			_painters.clear()
		return
	if _jobs.is_empty() or ArtLibrary.defer:
		return
	var id: String = _jobs[0][0]
	if ArtLibrary.pending(ArtLibrary.fighter_paths(id)) > 0:
		return # its pictures are still being decoded
	var clips: Array = _jobs.pop_front()[1]
	if not _makers.has(id):
		_makers[id] = FighterPainter.new(id)
	_maker = _makers[id]
	_maker.ready_ahead(clips)
	_task = WorkerThreadPool.add_task(_maker.build_ahead.bind(clips), false, "fighter plans")


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# The worker must not outlive its painter. (Members only: nothing can be called on itself here.)
		if _task >= 0:
			_maker.stop_ahead = true
			WorkerThreadPool.wait_for_task_completion(_task)
