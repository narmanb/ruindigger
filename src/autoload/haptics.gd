class_name Haptics
extends RefCounted
## Phone vibration (Android/iOS handhelds only). Everything that shakes the
## camera also buzzes, scaled by the Vibration setting (0 is off); breaking
## rock with the drill gives a short tick. Pulses are rate-limited: a new one
## only starts once the last has run out, unless it is clearly stronger.

static var _until_ms := 0
static var _last_amp := 0.0
static var sent: Array = []        # [ms, amplitude] of recent pulses, for tests
static var force := false          # tests: record pulses off-device too


static func enabled() -> bool:
	return float(Settings.get_value("vibration")) > 0.0 and (force or OS.has_feature("mobile"))


## A buzz for a shake of `amount` (camera trauma, 0..1).
static func rumble(amount: float) -> void:
	if amount < Balance.HAPTIC_MIN_SHAKE:
		return
	var a := clampf(amount, 0.0, 1.0)
	pulse(int(lerpf(Balance.HAPTIC_MS.x, Balance.HAPTIC_MS.y, a)), lerpf(Balance.HAPTIC_AMP.x, Balance.HAPTIC_AMP.y, a))


## The drill broke a cell: a tick, firmer for hard rock.
static func tick(hard: bool) -> void:
	pulse(Balance.HAPTIC_TICK_MS, Balance.HAPTIC_TICK_AMP * (1.6 if hard else 1.0))


static func pulse(ms: int, amp: float) -> void:
	if not enabled() or ms <= 0:
		return
	var now := Time.get_ticks_msec()
	amp = clampf(amp * float(Settings.get_value("vibration")), 0.05, 1.0)
	if now < _until_ms and amp < _last_amp * 1.5:
		return
	_until_ms = now + ms + Balance.HAPTIC_GAP_MS
	_last_amp = amp
	if force:
		sent.append([ms, amp])
		if sent.size() > 64:
			sent.pop_front()
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms, amp)


static func reset() -> void:
	_until_ms = 0
	_last_amp = 0.0
	sent.clear()
