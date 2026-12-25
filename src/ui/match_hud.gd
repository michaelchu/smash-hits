extends "res://src/ui/canvas.gd"

const Seats := preload("res://src/simulation/seats.gd")
const Card := preload("res://src/ui/room_card.gd")
const Roster := preload("res://src/players/roster.gd")
const Training := preload("res://src/progression/training.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const METRIC := preload("res://src/simulation/match_stats.gd").Metric
const FORMATS := ["Classic 21", "Fifteen", "Quick 11"]

var frame: Frame
var touch := OS.has_feature("web") and DisplayServer.is_touchscreen_available()
var opponent := "CPU"
var replay_progress := -1.0
var slow := false
var frozen := false
var angle := ""
var review_point := Vector2.INF
var charge_point := Vector2.INF
var show_contact := false
var stalled := false
var local_at := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var you_at := Vector2.ZERO
var call_at := Vector2.ZERO


func sync(current: Frame) -> void:
	frame = current
	queue_redraw()


func _draw() -> void:
	if not frame:
		return
	var panel_y := 152.0
	if frame.drill >= 0:
		_drill()
		panel_y = 136.0
	elif frame.rally_practice:
		_practice()
	else:
		panel_y = _score() + 8.0
	if replay_progress >= 0.0:
		if review_point.is_finite():
			_marker()
		_shot()
		_replay()
		if not frame.live and not frame.hint.is_empty():
			var width := measure(frame.hint, 18, bold) + 40
			block((size.x - width) * 0.5, 24, width, 46, PANEL)
			center(frame.hint, size.x * 0.5, 54, 18, MINT, bold)
		return
	if not frame.game_over and frame.summary.is_empty():
		panel_y = _stamina(panel_y)
	if frame.local_second >= 0 and not frame.game_over:
		for i in 2:
			var seat := 0 if i == 0 else frame.local_second
			var at := local_at[i]
			var tint: Color = Card.COLORS[seat]
			block(at.x - 17, at.y - 12, 34, 22, PANEL)
			center("P%d" % (i + 1), at.x, at.y + 5, 14, tint, bold)
	if frame.network_seat >= 0:
		_four_overlay(panel_y)
	if frame.game_over:
		_result()
	elif frame.drill < 0 or frame.live:
		_shot()
	if stalled:
		block(size.x * 0.5 - 134, 360, 268, 60, PANEL)
		center(
			"Waiting for connection" if frame.network_seat >= 0 else "Waiting for the other player",
			size.x * 0.5,
			397,
			17,
			PAPER,
			bold
		)
		return
	if frame.live and (frame.jump_available or frame.jump_queued):
		_jump_cue()
	if frame.charging:
		_charge_cue()
		return
	if frame.live and frame.jump_queued:
		return
	if frame.summary.is_empty() and not frame.hint.is_empty() and frame.hint != frame.result:
		_hint()


func _stamina(y: float) -> float:
	if frame.local_second >= 0 or (frame.versus and frame.network_side < 0):
		_energy_bar(y, 0, "P1  STAMINA")
		y += 74
		_energy_bar(y, maxi(1, frame.local_second), "P2  STAMINA")
	else:
		var seat := frame.network_seat if frame.network_seat >= 0 else maxi(0, frame.network_side)
		_energy_bar(y, seat, "STAMINA")
	return y + 74


func _energy_bar(y: float, seat: int, title: String) -> void:
	var x := 24.0
	var energy := frame.energy(seat)
	var tired := energy < frame.fatigue_threshold
	var tint := Color("ff8975") if tired else MINT
	block(x, y, 252, 66, PANEL)
	label(title, x + 16, y + 26, 14, PAPER, bold)
	if tired:
		label("TIRED", x + 132, y + 26, 13, tint, bold)
	var percent := "%d%%" % floori(energy * 100.0 + 0.00001)
	label(percent, x + 236 - measure(percent, 17, bold), y + 26, 17, tint, bold)
	block(x + 16, y + 39, 220, 10, LINE)
	block(x + 16, y + 39, roundf(energy * 220), 10, tint)
	var mark := x + 16 + roundf(frame.fatigue_threshold * 220)
	block(mark - 2, y + 37, 4, 14, INK)
	block(mark - 1, y + 36, 2, 16, PAPER)


func _four_overlay(y: float) -> void:
	var seat := frame.network_seat
	var tint: Color = Card.COLORS[seat]
	block(24, y, 252, 32, PANEL)
	label("YOU   /   " + Card.PLAYERS[seat].to_upper(), 38, y + 21, 14, tint, bold)
	var width := measure(frame.quality, 14, bold)
	label(frame.quality, 262 - width, y + 21, 14, SOFT, bold)
	if frame.game_over:
		return
	var triangle := PackedVector2Array(
		[you_at + Vector2(-9, -11), you_at + Vector2(9, -11), you_at]
	)
	draw_colored_polygon(triangle, tint)
	triangle.append(triangle[0])
	draw_polyline(triangle, INK, 2, true)
	if frame.call_id >= 0 and Seats.team_of(frame.call_id) == frame.network_side:
		var text := "Mine!" if frame.call_action == &"mine" else "Yours!"
		block(call_at.x - 41, call_at.y - 49, 82, 32, Card.COLORS[frame.call_id])
		center(text, call_at.x, call_at.y - 27, 17, INK, bold)


func _jump_cue() -> void:
	# Stay with the shot stats so aiming and release cues remain visible.
	var x := size.x - 256
	var y := 112.0
	var tint := MINT if frame.jump_queued else GOLD
	block(x, y, 232, 40, PANEL)
	if frame.jump_queued:
		block(x + 8, y + 6, 30, 28, tint)
		var point := Vector2(x + 21, y + 25)
		var tick := PackedVector2Array([point + Vector2(-5, -5), point, point + Vector2(9, -10)])
		draw_polyline(tick, INK, 3.0, true)
	label("JUMP SMASH", x + (52 if frame.jump_queued else 16), y + 26, 16, tint, italic)
	for offset: int in [12, 21]:
		var peak := Vector2(x + 207, y + offset)
		var chevron := PackedVector2Array([peak + Vector2(-8, 7), peak, peak + Vector2(8, 7)])
		draw_polyline(chevron, tint, 3.0, true)


func _charge_cue() -> void:
	var tint := MINT if frame.charge_ready else GOLD
	# A screen-space outline keeps the estimate visible over white lines,
	# through the net and at either end of the court.
	if charge_point.is_finite():
		draw_circle(charge_point, 15, INK, false, 6, true)
		draw_circle(charge_point, 15, tint, false, 3, true)
		draw_circle(charge_point, 5, INK, true, -1, true)
		draw_circle(charge_point, 3, tint, true, -1, true)
	var cue := "RELEASE" if frame.charge_ready else "CHARGING"
	if not charge_point.is_finite() and not frame.charge_ready:
		cue = "OUT OF REACH"
	var x := roundf(size.x * 0.5)
	var y := size.y - 38
	if frame.aiming_serve:
		var message := "High serve" if frame.charge >= 1.0 else "Short serve"
		if frame.flick_serve:
			message = "Flick serve"
		if not frame.charge_ready:
			message = "Adjust aim"
		var width := measure(message, 16, bold) + 44
		block(x - width / 2, y - 20, width, 40, PANEL)
		center(message, x, y + 6, 16, tint, bold)
		if frame.flick_serve:
			block(x - width / 2, y + 17, width * frame.charge, 3, tint)
		return
	block(x - 140, y - 20, 280, 40, PANEL)
	block(x - 134, y - 14, 144, 28, tint if frame.charge_ready else NAVY)
	center(cue, x - 62, y + 5, 15, INK if frame.charge_ready else tint, bold)
	block(x + 22, y - 4, 106, 8, LINE)
	block(x + 22, y - 4, roundf(106 * clampf(frame.charge, 0, 1)), 8, tint)


func _drill() -> void:
	block(24, 24, 265, 104, PANEL)
	label("TRAINING   /   " + Training.LABELS[frame.drill].to_upper(), 42, 53, 15, MINT, bold)
	if frame.practice_speed < 1.0:
		label("%d%%" % roundi(frame.practice_speed * 100), 238, 53, 13, GOLD, bold)
	var count := "1 target" if frame.targets == 1 else "%d targets" % frame.targets
	if frame.drill == Training.Drill.DIVE:
		count = "1 save" if frame.targets == 1 else "%d saves" % frame.targets
	label(count, 42, 89, 23, PAPER, bold)
	label("%d / %d" % [frame.attempts, Training.TOTAL], 202, 88, 18, SOFT, bold)
	for i in Training.TOTAL:
		block(42 + i * 29, 106, 25, 6, GOLD if i < frame.attempts else LINE)
	if frame.meter.x >= 0 and replay_progress < 0:
		_meter()
	if not frame.summary.is_empty():
		var x := size.x * 0.5
		block(x - 270, 300, 540, 184 if replay_progress < 0 else 132, PANEL)
		center("Set complete", x, 355, 34, MINT, italic)
		center(frame.summary, x, 401, 19, PAPER)
		if replay_progress < 0:
			block(x - 245, 425, 490, 1, LINE)
			center("Space to continue     •     Esc to go back", x, 461, 19, MINT, bold)


func _meter() -> void:
	var width := 284.0
	var x := (size.x - width) * 0.5
	var y := size.y - 74
	var meter := frame.meter
	block(x - 5, y - 5, width + 10, 18, PANEL)
	block(x, y, width, 8, LINE)
	block(x + width * meter.y, y, width * (meter.z - meter.y), 8, MINT)
	var cursor := x + roundf(meter.x * width)
	block(cursor - 4, y - 5, 8, 18, INK)
	block(cursor - 2, y - 4, 4, 16, PAPER)


func _score_name(side: int) -> String:
	var pose := frame.near_pose if side == 0 else frame.far_pose
	var first := Roster.player(pose.profile_id).title.get_slice(" ", 0).to_upper()
	if frame.doubles:
		var partner := frame.ally_pose if side == 0 else frame.rival_pose
		if not pose.profile_id and not partner.profile_id:
			return "YOUR PAIR" if side == 0 else "CPU PAIR"
		if not pose.profile_id:
			first = "YOU" if side == 0 else "CPU"
		var other := (
			Roster.player(partner.profile_id).title.get_slice(" ", 0).to_upper()
			if partner.profile_id
			else "CPU"
		)
		return first + " / " + other
	if frame.versus:
		if not pose.profile_id:
			first = Card.PLAYERS[side].to_upper()
		return first + (" · YOU" if frame.network_side == side else "")
	if pose.profile_id:
		return first if side == 1 else "YOU · " + first
	return "YOU" if side == 0 else opponent.to_upper()


func _practice() -> void:
	block(24, 24, 252, 120, PANEL)
	block(24, 24, 252, 32, NAVY)
	emblem(42, 39, 0.68)
	label("PRACTICE RALLY", 61, 45, 13, PAPER, bold)
	center("SHOTS", 87, 79, 13, SOFT, bold)
	center("BEST", 213, 79, 13, SOFT, bold)
	block(150, 69, 1, 59, LINE)
	center(str(frame.strokes), 87, 119, 32, PAPER, bold)
	center(str(frame.best_rally), 213, 119, 32, MINT, bold)


func _score() -> float:
	var x := 24.0
	var y := 24.0
	block(x, y, 252, 120, PANEL)
	block(x, y, 252, 32, NAVY)
	emblem(x + 18, y + 15, 0.68)
	label("GAME %d" % frame.game_number, x + 37, y + 21, 13, PAPER, bold)
	label(FORMATS[frame.format].to_upper(), x + 115, y + 21, 13, SOFT, bold)
	var serving := frame.server
	for side in 2:
		var top := y + 33 + 41 * side
		var tint := MINT if side == 0 else GOLD
		var name_text := _score_name(side)
		block(x, top, 4, 41, tint)
		if frame.local_second >= 0:
			center("A" if side == 0 else "B", x + 17, top + 25, 13, tint, bold)
		elif side == serving:
			draw_circle(Vector2(x + 18, top + 21), 4.0, tint, true, -1.0, true)
		if frame.network_seat >= 0 or frame.local_second >= 0:
			_pair_score(side, x + 30, top)
		else:
			var font_size := 16 if measure(name_text, 19, bold) > 130 else 19
			label(
				name_text,
				x + 32,
				top + 28,
				font_size,
				PAPER,
				bold,
				HORIZONTAL_ALIGNMENT_LEFT,
				130.0
			)
		if frame.versus:
			var energy := frame.energy(side)
			var bar := tint if energy >= frame.fatigue_threshold else Color("ff8366")
			block(x + 32, top + 33, 130, 4, LINE)
			block(x + 32, top + 33, roundf(energy * 130), 4, bar)
		for game in frame.games[side]:
			block(x + 173 + game * 9, top + 15, 5, 12, tint)
		block(x + 198, top, 54, 41, tint if side == serving else NAVY)
		center(
			str(frame.score[side]), x + 225, top + 30, 26, INK if side == serving else PAPER, bold
		)
	block(x + 4, y + 73, 194, 1, LINE)
	var target: int = [21, 15, 11][frame.format]
	var lead := maxi(frame.score.x, frame.score.y)
	if not frame.game_over and lead >= target - 1:
		var text := "DEUCE"
		if frame.score.x != frame.score.y:
			text = "GAME POINT"
			var side := 0 if frame.score.x > frame.score.y else 1
			if frame.games[side] == 1 or frame.format == 2:
				text = "MATCH POINT"
		block(x, y + 120, 252, 26, MINT)
		center(text, x + 126, y + 139, 13, INK, bold)
		return y + 146
	return y + 120


func _pair_score(team: int, x: float, y: float) -> void:
	var poses := [frame.near_pose, frame.far_pose, frame.ally_pose, frame.rival_pose]
	for i in 2:
		var id := team + 2 * i
		var pose: Frame.Pose = poses[id]
		var tint: Color = Card.COLORS[id]
		var text: String = Card.PLAYERS[id]
		if pose.profile_id:
			text = Roster.player(pose.profile_id).title.get_slice(" ", 0)
		if id == frame.network_seat:
			text = "You"
		if not frame.active_seats & (1 << id):
			text = "CPU"
		if frame.local_second >= 0:
			text = "Player 1" if id == 0 else ("Player 2" if id == frame.local_second else "CPU")
		label(text, x, y + 23, 14, tint, bold, HORIZONTAL_ALIGNMENT_LEFT, 65)
		block(x, y + 30, 60, 3, LINE)
		block(x, y + 30, pose.energy * 60, 3, tint)
		x += 70


func _division_name() -> String:
	if frame.mixed:
		return "MIXED DOUBLES"
	if frame.division == Roster.Pair.OPEN:
		return "OPEN DOUBLES"
	return Roster.LINEUPS[frame.division].to_upper()


func _shot() -> void:
	# Reserve the top-right corner for the touch menu, including in replays.
	if touch:
		return
	var x := size.x - 256
	if frame.ready:
		block(x, 24, 232, 118, PANEL)
		wordmark(x + 16, 52, 21)
		if frame.local_second >= 0:
			label(_division_name(), x + 18, 82, 15, SOFT, bold)
			label(
				"TOGETHER" if frame.local_second == 2 else "VERSUS", x + 18, 116, 18, PAPER, italic
			)
			return
		if frame.network_seat >= 0:
			label(_division_name(), x + 18, 82, 15, SOFT, bold)
			label(
				(Card.PLAYERS[frame.server_id] + " serves").to_upper(),
				x + 18,
				116,
				18,
				Card.COLORS[frame.server_id],
				italic
			)
			return
		if frame.versus:
			var mode := (
				"TWO KEYBOARDS"
				if frame.dual
				else "SHARED KEYBOARD" if frame.network_side == -1 else "NETWORK"
			)
			label(mode, x + 18, 82, 15, SOFT, bold)
			label("PLAYER 1   /   PLAYER 2", x + 18, 116, 16, PAPER, italic)
			return
		label(Tactics.STYLES[frame.style], x + 18, 78, 15, PAPER)
		label(Tactics.LEVELS[frame.difficulty], x + 18, 102, 15, PAPER)
		if frame.mixed:
			label(
				"MIXED    /    PLAYER %d" % (3 if frame.human_blue else 1),
				x + 18,
				126,
				13,
				SOFT,
				bold
			)
		else:
			var mode := _division_name() if frame.doubles else "COURT 01      /      SINGLES"
			label(mode, x + 18, 126, 13, SOFT, bold)
		return
	if frame.strokes == 0:
		return
	var player := frame.receiver == 1
	var pose := frame.hitter_pose()
	var color := MINT if player else GOLD
	block(x, 24, 232, 82, PANEL)
	block(x, 24, 232, 3, color)
	var kind := String(pose.stroke).replace("_", " ").to_upper()
	label(kind, x + 16, 53, 14 if measure(kind, 16, bold) > 120 else 16, color, bold)
	label("RALLY  %02d" % frame.strokes, x + 144, 52, 13, SOFT, bold)
	label("%d" % frame.speed, x + 15, 93, 33, PAPER, italic)
	label("km/h", x + 86, 91, 16, SOFT)
	if frame.strokes > 1:
		var quality := (
			"CLEAN" if pose.quality >= 0.88 else ("RUSHED" if pose.quality < 0.68 else "SOLID")
		)
		label(quality, x + 144, 89, 14, PAPER, bold)


func _hint() -> void:
	var x := 0.5 * size.x
	var y := size.y - 38
	var width := measure(frame.hint, 18, bold) + 42
	var side := frame.hint_side()
	var tint := MINT if side == 0 else GOLD
	if frame.local_second >= 0 and side >= 0:
		tint = Card.COLORS[frame.assigned]
	block(x - width * 0.5, y - 20, width, 40, tint if side >= 0 else PANEL)
	center(frame.hint, x, y + 7, 18, INK if side >= 0 else PAPER, bold)


func _result_size(text: String) -> int:
	var px := 24
	while px > 16 and measure(text, px, italic) > 420:
		px -= 1
	return px


func _result() -> void:
	var x := 0.5 * size.x
	block(x - 238, 156, 476, 462, PANEL)
	block(x - 238, 156, 476, 4, MINT if frame.server == 0 else GOLD)
	center(
		"GAME %d    /    %s" % [frame.game_number, FORMATS[frame.format].to_upper()],
		x,
		194,
		15,
		SOFT,
		bold
	)
	center(frame.result, x, 239, _result_size(frame.result), PAPER, italic)
	var scores := PackedStringArray()
	for points in frame.history:
		scores.append("%d – %d" % [points.x, points.y])
	center("      ".join(scores), x, 280, 26, MINT, bold)
	if frame.totals.is_empty():
		return
	block(x - 204, 300, 408, 1, LINE)
	label("MATCH TOTALS", x - 194, 332, 14, SOFT, bold)
	center("TEAM A" if frame.doubles else "PLAYER 1", x + 87, 332, 13, MINT, bold)
	center("TEAM B" if frame.doubles else "PLAYER 2", x + 165, 332, 13, GOLD, bold)
	var rows := {
		METRIC.WINNERS: "Winners",
		METRIC.FORCED: "Forced errors",
		METRIC.UNFORCED: "Unforced errors",
		METRIC.WIDE: "Wide",
		METRIC.LONG: "Long",
		METRIC.NET: "Into net",
		METRIC.MISREAD: "AI line misreads",
		METRIC.FAULTS: "Service / receiver faults"
	}
	var y := 370
	for row: int in rows:
		var total := frame.totals[row]
		label(rows[row], x - 194, y, 16, PAPER)
		center(str(total.x), x + 87, y, 16, MINT, bold)
		center(str(total.y), x + 165, y, 16, GOLD, bold)
		y += 31


func _marker() -> void:
	# A hollow marker keeps the actual cork visible against a bright line.
	var tint := MINT if frame.live else GOLD
	for i in 4:
		var start := i * PI * 0.5 + 0.16
		var end := start + PI * 0.5 - 0.32
		draw_arc(review_point, 17.0, start, end, 16, INK, 6.0, true)
		draw_arc(review_point, 17.0, start, end, 16, tint, 3.0, true)


func _replay() -> void:
	var y := size.y - 67
	block(0, y, size.x, 67, PANEL)
	block(0, y, size.x, 3, LINE)
	block(0, y, size.x * replay_progress, 3, MINT)
	label("REPLAY", 30, y + 45, 22, MINT, italic)
	label("Paused" if frozen else ("0.5×" if slow else "1×"), 138, y + 44, 18, PAPER, bold)
	label(angle, 260, y + 44, 17, MINT, bold)
