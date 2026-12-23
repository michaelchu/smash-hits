extends SceneTree

## Opt-in loopback exercise. Both endpoints are local, on an ephemeral port.
const Session := preload("res://src/network/session.gd")
const Lockstep := preload("res://src/network/lockstep.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Match := preload("res://src/simulation/match.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const DT := 1.0 / Lockstep.RATE


class Player:
	var link := Session.new()
	var game: Match
	var history := PackedInt64Array()
	var preparing := false
	var released := false
	var serves := 0
	var returns := 0
	var stalls := 0
	var extra := 0
	var result := Vector2i.ZERO
	var rematch := false


var host := Player.new()
var guest := Player.new()


func _initialize() -> void:
	quit(1)
	if not _connect_pair() or not _play():
		push_error(
			"Loopback match failed. Host %s, guest %s" % [host.link.status, guest.link.status]
		)
		return
	host.link.close()
	if not _closed(guest.link):
		push_error("Guest did not observe host disconnect")
		return
	if not _connect_pair() or not _desync():
		push_error("Peers did not stop after a state mismatch")
		return
	if not _connect_pair():
		return
	host.link.poll(Session.TIMEOUT + DT)
	if not host.link.ended or not host.link.status.contains("timed out") or not _closed(guest.link):
		push_error("Silent connection did not time out")
		return
	if not _split_records():
		push_error("Stream framing failed")
		return
	print("Loopback disconnect, divergence, timeout and stream framing checks passed.")
	quit(0)


func _connect_pair() -> bool:
	host = Player.new()
	guest = Player.new()
	if host.link.host(72, Board.Format.QUICK, 0, Session.LOCAL, 7) != OK:
		return false
	if guest.link.join(Session.LOCAL, host.link.port, 3) != OK:
		return false
	for i in 400:
		host.link.poll(DT)
		guest.link.poll(DT)
		if host.link.ready and guest.link.ready:
			for peer: Player in [host, guest]:
				var link := peer.link
				if link.seed_value != 72 or link.mode != Board.Format.QUICK:
					return false
				if link.profiles != PackedInt32Array([7, 3]):
					return false
				peer.game = Match.new(
					link.seed_value,
					null,
					link.mode,
					1,
					0,
					Match.Kind.VERSUS,
					Match.Lineup.Pair.OPEN,
					link.profiles
				)
			return host.link.side == 0 and guest.link.side == 1
		OS.delay_msec(1)
	return false


func _play() -> bool:
	for tick in 10000:
		# Vary polling cadence. Two longer pauses exhaust both input leads.
		if tick % 97 != 12 and (tick < 1250 or tick > 1275):
			_tick(host)
		if tick % 89 != 5 and (tick < 80 or tick > 112):
			_tick(guest)
		if host.link.ended or guest.link.ended:
			return false
		if host.rematch and guest.rematch:
			break
	var frames := mini(host.history.size(), guest.history.size())
	for index in frames:
		if host.history[index] != guest.history[index]:
			push_error("Playback disagreement at frame %d" % index)
			return false
	for player: Player in [host, guest]:
		if player.serves != 3 or player.returns != 3 or player.stalls == 0 or player.extra == 0:
			return false
	print(
		(
			"%d identical frames, score %d–%d, rematch %s, stalled polls %d/%d, catch-up ticks %d/%d"
			% [
				frames,
				host.result.x,
				host.result.y,
				host.rematch and guest.rematch,
				host.stalls,
				guest.stalls,
				host.extra,
				guest.extra
			]
		)
	)
	return host.rematch and guest.rematch and host.result == guest.result


func _tick(player: Player) -> void:
	var link := player.link
	link.poll(DT)
	var sample := _input(player) if link.wants_input else null
	if link.advance(sample, player.game):
		_play_frame(player)
		if link.catch_up(player.game):
			player.extra += 1
			_play_frame(player)
	elif link.stalled:
		player.stalls += 1


func _input(player: Player) -> Command:
	var game := player.game
	var link := player.link
	var command := Command.new()
	if game.waiting:
		player.preparing = false
		player.released = false
		var starter := 1 if game.board.game_over else game.server
		if game.pause == 0 and link.side == starter and link.frame % 15 == 0:
			command.action = &"serve"
	# Return each of the opening two serves, then let the server finish.
	elif game.score[0] + game.score[1] < 2 and game.strokes == 1 and game.receiver == link.side:
		var body := game.human if link.side == 0 else game.cpu
		if absf(body.z) < 4.4:
			command.movement = Vector2.DOWN if link.side == 0 else Vector2.UP
		if game.velocity.y < 0 and not player.released:
			# Aim diagonally through contact on both screens, even on
			# frames without a new shot request.
			command.movement = (
				Vector2(1, -1).normalized() if link.side == 0 else Vector2(-1, 1).normalized()
			)
			command.aim = signf(command.movement.x)
			if not player.preparing:
				player.preparing = true
				command.action = &"charge_clear" if link.side == 1 else &"serve"
			elif game.bird.y < 3.3:
				player.released = true
				command.action = &"release"
			else:
				command.action = &"hold"
	return command


func _play_frame(player: Player) -> void:
	var game := player.game
	var link := player.link
	var over := game.board.game_over
	game.step_pair(DT, link.near, link.far)
	if game.serving:
		player.serves |= 1 << game.server
	if game.strokes >= 2:
		player.returns |= 1 << game.hitter
	if game.board.game_over:
		player.result = Vector2i(game.score[0], game.score[1])
	elif over:
		player.rematch = true
	player.history.append(
		hash(
			[
				link.near.action,
				link.far.action,
				link.near.movement,
				link.far.movement,
				link.near.aim,
				link.far.aim,
				game.human,
				game.cpu,
				game.bird,
				game.velocity,
				game.human_feet.charge_time,
				game.cpu_feet.charge_time,
				game.receiver,
				game.score,
				game.strokes,
				game.outcome,
				game.pause
			]
		)
	)


func _closed(link: Session) -> bool:
	for i in 100:
		link.poll(DT)
		if link.ended:
			return not link.ready and not link.wants_input
		OS.delay_msec(1)
	return false


func _desync() -> bool:
	# Disturb only the guest's idle court before the first state comparison.
	guest.game.bird.x += 0.25
	for tick in Lockstep.CHECK_PERIOD * 2:
		for player: Player in [host, guest]:
			var link := player.link
			link.poll(DT)
			if link.advance(Command.new() if link.wants_input else null, player.game):
				player.game.step_pair(DT, link.near, link.far)
			if link.status.contains("desynchronised"):
				var other := host if player == guest else guest
				return (
					link.ended
					and link.frame == Lockstep.CHECK_PERIOD + Lockstep.LEAD
					and _closed(other.link)
				)
	return false


func _split_records() -> bool:
	var server := Session.new()
	var client := StreamPeerTCP.new()
	if server.host(72, Board.Format.QUICK, 0, Session.LOCAL) != OK:
		return false
	if client.connect_to_host(Session.LOCAL, server.port) != OK:
		return false
	for i in 100:
		server.poll(DT)
		client.poll()
		if client.get_available_bytes() >= Lockstep.SIZE:
			break
		OS.delay_msec(1)
	if client.get_available_bytes() < Lockstep.SIZE:
		return false
	return _send_split_hello(server, client)


func _send_split_hello(server: Session, client: StreamPeerTCP) -> bool:
	var hello: PackedByteArray = client.get_data(Lockstep.SIZE)[1]
	# Split a handshake across polls, then send its tail and an input together.
	if client.put_data(hello.slice(0, 7)) != OK:
		return false
	server.poll(DT)
	if server.ended or server.ready:
		return false
	var first := Lockstep.new(1).submit(Command.new())
	if client.put_data(hello.slice(7) + first) != OK:
		return false
	for i in 100:
		server.poll(DT)
		if server.ready:
			break
		OS.delay_msec(1)
	if not server.ready or client.put_data(first) != OK:
		return false
	return _closed(server) and server.status.contains("out-of-order")
