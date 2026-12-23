extends SceneTree

## Exercise the real sequencer. Pass -- wss://<site>/doubles for a hosted check.
const Room := preload("res://src/network/four_session.gd")
const Match := preload("res://src/simulation/match.gd")
const Command := preload("res://src/simulation/player_command.gd")
const DT := 1.0 / Room.Lockstep.RATE
var peers: Array[Room] = []
var games: Array[Match] = []
var url := "ws://127.0.0.1:9090/doubles"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size():
		url = args[0]
	for count in [2, 3, 4]:
		var passed := _join(count) and _arrange(count) and _play(count)
		for peer in peers:
			if not passed:
				push_error(
					(
						"Seat %d, frame %d, round %d: %s"
						% [peer.side, peer.frame, peer.round_id, peer.status]
					)
				)
			peer.close()
		if not passed:
			quit(1)
			return
		print("Doubles with %d humans passed." % count)
		peers.clear()
		games.clear()
	quit(0)


func _wait(done: Callable) -> bool:
	for i in 1500:
		for peer in peers:
			peer.poll(DT)
			if peer.ended:
				return false
		if done.call():
			return true
		OS.delay_msec(5)
	return false


func _join(count: int) -> bool:
	for i in count:
		var peer := Room.new()
		var code := "" if i == 0 else peers[0].room_code
		peers.append(peer)
		if peer.open_room(url, code, 2, Room.Lockstep.Roster.LEFT if i == 0 else 0) != OK:
			return false
		if not _wait(func() -> bool: return peer.host_seat >= 0 and peers[0].humans == peer.humans):
			return false
	return true


func _seats(count: int) -> bool:
	var host := peers[0]
	var guest := peers[1]
	if count == 2:
		guest.switch_seat(2)
		if not _wait(func() -> bool: return host.humans == 5):
			return false
		host.toggle_cpu(3)
		if not _wait(func() -> bool: return guest.cpu == 8):
			return false
	elif count == 4:
		guest.switch_seat(2)
		if not _wait(func() -> bool: return peers[2].swaps[1] == 2):
			return false
		peers[2].switch_seat(1)
		if not _wait(func() -> bool: return guest.side == 2):
			return false
		host.set_lineup(Match.Lineup.Pair.MIXED_MAN)
		if not _wait(func() -> bool: return guest.division == Match.Lineup.Pair.MIXED_MAN):
			return false
	return true


func _arrange(count: int) -> bool:
	var host := peers[0]
	var guest := peers[1]
	if count == 3:
		for pair: Match.Lineup.Pair in [Match.Lineup.Pair.OPEN, Match.Lineup.Pair.WOMEN]:
			host.set_lineup(pair)
			if not _wait(func() -> bool: return guest.division == pair):
				return false
	if not _seats(count):
		return false
	for peer in peers:
		peer.toggle_ready()
	if not _wait(func() -> bool: return host.ready_mask == host.humans):
		return false
	host.begin()
	return _wait(func() -> bool: return peers.all(func(peer: Room) -> bool: return peer.ready))


func _play(count: int) -> bool:
	for peer in peers:
		games.append(peer.create_match())
		if not games.back().human_feet.stats.left:
			return false
		# A decisive serve tests the vote flow without playing eleven rallies.
		if count == 4:
			games.back().score[0] = 10
	var dropped := false
	var covered := false
	var returned := false
	for tick in 2400:
		if not _advance():
			return false
		var host := peers[0]
		if count < 4 and peers.all(func(peer: Room) -> bool: return peer.frame > 280):
			return true
		if count == 4:
			if not dropped and host.frame > 45:
				dropped = true
				host._web.close()
				if host.wants_input or host.tick(DT, games[0], null) != 0:
					return false
			covered = covered or (dropped and not peers[1].active_humans & 1)
			returned = (
				returned or (covered and host.active_humans == 15 and not host.waiting_to_play)
			)
			if returned and host.round_id == 1 and games[0].board.winner == 0:
				for peer in peers:
					if not peer.voted and peer.round_id == 1:
						peer.request_rematch()
			if (
				returned
				and peers.all(
					func(peer: Room) -> bool: return peer.round_id == 2 and peer.frame > 260
				)
			):
				return host.host_seat != 0
		OS.delay_usec(8333)
	return false


func _advance() -> bool:
	for i in peers.size():
		var peer := peers[i]
		var before := peer.round_id
		peer.poll(DT)
		if peer.ended:
			return false
		if before != peer.round_id:
			games[i] = peer.create_match()
		var command := Command.new()
		command.fine = peer.frame < 24
		if peer.side == 0 and peer.frame == 5:
			command.action = &"serve"
		elif peer.side == 2 and peer.frame == 35:
			command.action = &"yours"
		peer.tick(DT, games[i], command)
	return true
