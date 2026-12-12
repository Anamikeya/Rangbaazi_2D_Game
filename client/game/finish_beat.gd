class_name FinishBeat
extends RefCounted
## The beat between the blow that ends a match and its result panel (audit combat-feel-5,
## match-vfx-1, ui-ux-1): for HOLD_MSEC the fight view is left alone, so the last knock-out, its
## effects and the winner's celebration are seen, and only then does the panel come in. A tap or a
## key skips the rest of the wait, but not in the first SKIP_AFTER_MSEC: the press that landed the
## last blow must not also skip its show.
##
## Presentation only, and on the wall clock: a room's or a duel's state belongs to the server or
## the session, so nothing here waits on match frames. main.gd calls track() once a refresh.

const HOLD_MSEC := 1800
const SKIP_AFTER_MSEC := 350

## When the match on show was first seen over (msec), or -1 while it runs.
var over_msec := -1
var skipped := false
var revealed := false
## No wait at all (the scene smoke; a match that was already over when first seen).
var instant := false


## Call once per refresh with whether the match on show is over. True on the one call the match is
## first seen over, which is when the beat starts.
func track(over: bool, now: int) -> bool:
	if not over:
		over_msec = -1
		skipped = false
		revealed = false
		return false
	if over_msec >= 0:
		return false
	over_msec = now
	return true


## The match is over and the panel is still held back.
func held(now: int) -> bool:
	return over_msec >= 0 and not instant and not skipped and now - over_msec < HOLD_MSEC


## A tap, click, key or pad button during the hold: the panel comes now. True if that ended the
## wait (a press in the first SKIP_AFTER_MSEC, or with nothing held, does nothing).
func skip(now: int) -> bool:
	if not held(now) or now - over_msec < SKIP_AFTER_MSEC:
		return false
	skipped = true
	return true


## True once, on the first call after the hold ends: the moment to bring the panel in.
func take_reveal(now: int) -> bool:
	if over_msec < 0 or revealed or held(now):
		return false
	revealed = true
	return true


## The match's result is to be shown now: over, and the hold is done.
func showing(now: int) -> bool:
	return over_msec >= 0 and not held(now)
