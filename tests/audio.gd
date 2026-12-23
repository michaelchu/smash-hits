extends RefCounted

const MatchAudio := preload("res://src/presentation/audio/match_audio.gd")
const Bank := preload("res://src/presentation/audio/sound_bank.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const Match := preload("res://src/simulation/match.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Training := preload("res://src/progression/training.gd")
const DT := 1.0 / 120.0


class ImpactLog:
	extends "res://src/presentation/audio/court_audio.gd"
	var events: Array[StringName] = []
	var landings := PackedVector3Array()

	func floor_hit(point: Vector3) -> void:
		landings.append(point)

	func impact(kind: StringName, _speed: float, _point: Vector3) -> void:
		events.append(kind)


func run(check: Callable, root: Window) -> bool:
	var bus_count := AudioServer.bus_count
	var master_mute := AudioServer.is_bus_mute(0)
	var audio := MatchAudio.new()
	audio.set_enabled(false)
	root.add_child(audio)
	audio.ui(true)
	check.call(audio._bank == null and _silent(audio), "Muted startup skips synthesis")
	audio.set_enabled(true)
	var bank := audio._bank

	var left := Vector3(-2, 1, 4)
	var right := Vector3(2, 1, -4)
	var a := audio.get_node("HIT_A") as AudioStreamPlayer
	var b := audio.get_node("HIT_B") as AudioStreamPlayer
	audio.impact(&"net", 5.0, left)
	var first_pitch := a.pitch_scale
	var first_gain := a.volume_linear
	audio.impact(&"jump_smash", 90.0, right)
	check.call(
		(
			a.playing
			and b.playing
			and a.stream == audio._bank.stream(&"touch", -1)
			and b.stream == audio._bank.stream(&"smash", 1)
		),
		"Near and far racket tails overlap"
	)
	check.call(b.volume_linear > 2.0 * first_gain, "Smash is stronger than a net touch")
	audio.stop_all()
	audio.impact(&"net", 5.0, left)
	check.call(
		a.pitch_scale == first_pitch and a.volume_linear == first_gain and not b.playing,
		"Restart resets voice selection and cue variation"
	)

	var contact := audio.get_node("CONTACT") as AudioStreamPlayer
	audio.net(left)
	check.call(contact.stream.resource_name == "cord", "Tape contact rattles the net")
	audio.floor_hit(right)
	check.call(contact.stream.resource_name == "floor", "Cork landing has a separate timbre")
	var crowd := audio.get_node("CROWD") as AudioStreamPlayer
	audio.point_won(false, false, false, 1)
	var quiet := crowd.volume_linear
	var short_duration := crowd.stream.get_length()
	audio.point_won(true, false, false, 14)
	check.call(crowd.volume_linear > quiet * 2.0, "Long rallies earn more applause")
	audio.point_won(true, true, true, 2)
	check.call(crowd.stream.get_length() > short_duration, "Match point gets a longer reaction")

	for i in 32:
		audio.step_at(left, true)
		audio.step_at(right, false)
		audio.ui(i % 2 == 0)
		audio.impact(&"smash", 120.0, left)
	var gain := 0.0
	for player: AudioStreamPlayer in audio.get_children():
		gain += player.volume_linear
	check.call(
		audio.get_child_count() == 7 and gain * Bank.PEAK < 0.9,
		"Repeated events use bounded voices with mix headroom"
	)
	audio.set_enabled(false)
	audio.impact(&"clear", 30.0, left)
	audio.ui(true)
	check.call(_silent(audio), "Mute stops active sounds and suppresses new cues")
	audio.free()
	# Let the mixer retire stopped voices while we compare PCM buffers.
	_test_samples(bank, check)
	check.call(
		AudioServer.bus_count == bus_count and AudioServer.is_bus_mute(0) == master_mute,
		"Match audio leaves the global bus layout and mute state alone"
	)
	return _impact_events(check)


func _impact_events(check: Callable) -> bool:
	var audio := ImpactLog.new()
	audio.set_enabled(false)
	var frame := Frame.new()
	var game := Match.new()
	var coach := Training.new(game)
	for tick in 30 * 120:
		coach.step(DT, Vector2.ZERO, 0, &"serve" if tick == 0 else &"")
		frame.capture(game, "")
		audio.sync(frame, DT)
		if coach.complete:
			break
	check.call(
		(
			coach.complete
			and audio.events.size() == Training.TOTAL
			and audio.events.count(&"lift") == Training.TOTAL
		),
		"Every missed practice feed has one impact"
	)

	check.call(
		audio.landings.size() == Training.TOTAL, "Exactly one floor tap per feed despite rebounds"
	)
	audio.reset()
	audio.events.clear()
	game = Match.new(11, null, Match.Board.Format.QUICK, 1, 0, Match.Kind.VERSUS)
	for tick in 10 * 120:
		var near := Command.new()
		var far := Command.new()
		if game.waiting and game.pause == 0:
			var server := near if game.server == 0 else far
			server.action = &"serve"
		elif game.serving and game.receiver == 1 and game.reachable(game.cpu):
			far.action = &"clear"
		game.step_pair(DT, near, far)
		frame.capture(game, "")
		audio.sync(frame, DT)
		audio.sync(frame, 0.0)
		if game.score[1] == 2:
			break
	check.call(
		game.score == [0, 2] and audio.events == [&"serve", &"clear", &"serve"],
		"Service, return and the next serve each sound once across repeated frames"
	)
	audio.free()
	return true


func _silent(audio: MatchAudio) -> bool:
	for player: AudioStreamPlayer in audio.get_children():
		if player.playing:
			return false
	return true


func _test_samples(bank: Bank, check: Callable) -> void:
	var other := Bank.new()
	for key: StringName in bank._sounds:
		var wav := bank.stream(key)
		var pcm := wav.data
		check.call(
			(
				wav.stereo
				and wav.format == AudioStreamWAV.FORMAT_16_BITS
				and wav.mix_rate == Bank.RATE
				and other.stream(key).data == pcm
			),
			"%s produces repeatable stereo PCM" % key
		)
		var peak := 0
		for i in range(0, pcm.size(), 2):
			peak = maxi(peak, absi(pcm.decode_s16(i)))
		check.call(
			(
				pcm.decode_u32(0) == 0
				and pcm.decode_u32(pcm.size() - 4) == 0
				and peak > 0
				and peak <= roundi(Bank.PEAK * 32767.0)
			),
			"%s has audible samples, bounded peaks and quiet endpoints" % key
		)
	for key: StringName in Bank.TAKES:
		var count: int = Bank.TAKES[key]
		for take in range(1, count):
			check.call(
				bank.stream(key, 0, take).data != bank.stream(key).data,
				"%s has distinct takes" % key
			)
		check.call(bank.stream(key, 0, count) == bank.stream(key), "%s takes wrap" % key)
	var left := bank.stream(&"clear", -1).data
	var right := bank.stream(&"clear", 1).data
	var mirrored := true
	for i in range(0, left.size(), 4):
		mirrored = mirrored and left.decode_s16(i) == right.decode_s16(i + 2)
	check.call(mirrored and left != right, "Lateral court positions mirror the stereo balance")
