extends SceneTree

## Run against the development relay, or pass a WebSocket URL after --.
const Session := preload("res://src/network/session.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Match := preload("res://src/simulation/match.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const DT := 1.0 / Session.Lockstep.RATE
const LOCAL := "ws://127.0.0.1:9090/rooms"

var host := Session.new()
var guest := Session.new()
var matches: Array[Match] = [null, null]
var joined := false
var completed := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var url := args[0] if args.size() else LOCAL
	if (
		host.open_room(url, "", Board.Format.QUICK, 7 | Session.Lockstep.Roster.RIGHT) != OK
		or not _play(url)
	):
		push_error("Room failed. Host %s, guest %s" % [host.status, guest.status])
		quit(1)
		return
	host.close()
	for i in 1000:
		guest.poll(DT)
		if guest.ended:
			print(
				"Online singles: matched profiles, score, two votes, rematch and disconnect passed."
			)
			quit(0)
			return
		OS.delay_msec(2)
	push_error("Guest missed disconnect")
	quit(1)


func _play(url: String) -> bool:
	for tick in 3600:
		if not joined and Session.valid_code(host.room_code):
			if (
				guest.open_room(
					url, host.room_code, Board.Format.CLASSIC, 3 | Session.Lockstep.Roster.RIGHT
				)
				!= OK
			):
				return false
			joined = true
		if not _tick(host) or (joined and not _tick(guest)):
			return false
		if host.round_id == 1 and guest.round_id == 1 and mini(host.frame, guest.frame) > 260:
			return (
				completed == 3
				and host.seed_value == guest.seed_value
				and matches[0].score == matches[1].score
				and not host.voted
				and not guest.voted
				and not guest.offered
			)
		OS.delay_usec(8333)
	return false


func _tick(link: Session) -> bool:
	var round_before := link.round_id
	link.poll(DT)
	if not link.ready:
		return not link.ended
	if (
		(
			link.profiles
			!= PackedInt32Array(
				[7 | Session.Lockstep.Roster.RIGHT, 3 | Session.Lockstep.Roster.RIGHT]
			)
		)
		or link.mode != Board.Format.QUICK
	):
		return false
	var side := link.side
	if not matches[side] or link.round_id != round_before:
		matches[side] = link.create_match()
		# Begin the first game at match point.
		if link.round_id == 0:
			matches[side].score[0] = 10
	var game := matches[side]
	var command := Command.new()
	command.fine = link.frame < 24
	if game.board.winner == 0 and game.pause == 0:
		completed |= 1 << side
		if side == 0 or link.offered:
			link.request_rematch()
			link.request_rematch()
	elif link.frame == 5 and side == 0:
		command.action = &"serve"
	if link.tick(DT, game, command):
		link.catch_up_tick(DT, game)
	return not link.ended
