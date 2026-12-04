## Store trailer capture (run by tools/trailer/make_trailer.sh): the menu,
## then Valvy plays a run (the mechanical finger and its taps show), then the
## AI lets go and holds the speed gauge so the water rushes to the end of the
## pipe and leaks, and the game-over panel shows. Run with --fixed-fps 60 and
## --write-movie. Env:
##   TRAILER_SEED  board + AI seed      MENU_S  seconds on the menu
##   RUN_S         seconds of play      END_S   seconds after the leak
##   FONT_OUT      also write the game's font (Open Sans) here, for the overlays
extends SceneTree

var game
var fps := 60


func _initialize() -> void:
	var font_out := OS.get_environment("FONT_OUT")
	if font_out != "":
		var fa := FileAccess.open(font_out, FileAccess.WRITE)
		fa.store_buffer((ThemeDB.fallback_font as FontFile).data)
		fa.close()
	var s := int(OS.get_environment("TRAILER_SEED") if OS.get_environment("TRAILER_SEED") != "" else "1")
	seed(s)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.rng.seed = s
	_run.call_deferred()


func _env(k: String, d: float) -> float:
	var v := OS.get_environment(k)
	return float(v) if v != "" else d


func _tick(tag: String, i: int) -> void:
	game._slow_for = 0.0  # Recording is slower than real time; never step quality down.
	if i % fps == 0:
		print("%s t=%5.1f state=%s row=%d height=%d score=%d speed=%.2f hold=%s actions=%d" % [tag, game.time,
				game.State.keys()[game.state], game.flow.row, game.height, game.score, game.effective_speed(),
				str(game.speed_held()), game.ai.actions])


func _run() -> void:
	for i in int(_env("MENU_S", 3.0) * fps):
		_tick("menu", i)
		await process_frame
	game.start_run(true)
	var n := int(_env("RUN_S", 40.0) * fps)
	var i := 0
	while i < n and game.state != game.State.GAMEOVER:
		if i < fps * 2:
			game.ui.toast.modulate.a = 0.0  # No "VALVY IS PLAYING".
		_tick("play", i)
		await process_frame
		i += 1
	print("LEAK at t=%.1f" % game.time)
	game.ai.set_enabled(false)
	game.on_gauge(true)  # Rush the water to the end of the pipe.
	i = 0
	while game.state != game.State.GAMEOVER and i < fps * 40:
		_tick("leak", i)
		await process_frame
		i += 1
	print("GAMEOVER at t=%.1f height=%d score=%d" % [game.time, game.height, game.score])
	for j in int(_env("END_S", 4.0) * fps):
		_tick("over", j)
		await process_frame
	quit()
