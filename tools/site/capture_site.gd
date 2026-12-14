## The screenshots for the store page in site/ (thenakedcat.games), from the
## real game. Run it with tools/site/make_site.sh
## (a 1080 x 1920 window under xvfb, a clean save, --uiscale=2.25: a phone's
## layout); see DEVELOPMENT.md, "Store page (site/)".
##
## Valvy plays a seeded run; its mechanical hand is hidden, so each shot shows
## what a player sees. Flow-freeze is pressed by this script, the way a player
## presses it. Nothing is drawn between shots, so it takes under a minute.
## Each shot is scaled to 720 x 1280 and saved as a JPG (quality 85). If a run
## ends before every shot is taken, the next run carries on.
## Env: SITE_OUT  the folder to write (default: the project's site/)
##      SITE_SEED the first run's seed (default 4)
extends SceneTree

const SHOT_SIZE := Vector2i(720, 1280)
const JPG_QUALITY := 0.85
const WARM := 24  ## Frames drawn before a shot (effects and the camera settle).

## The shots in the order they come up in a run: [how, file, lowest height,
## highest height]. Zones change every 25 rows: Sewer, Factory, Neon, Magma, Space.
const SHOTS := [
	["_start_shot", "02.jpg", 0, 0],       # The pump counting down; the first hatches open.
	["_freeze_shot", "03.jpg", 14, 24],    # Flow-freeze: every pipe iced over (Sewer).
	["_hold_shot", "01.jpg", 56, 74],      # The cover: a long route lit up, the gauge held (Neon).
	["_plain_shot", "04.jpg", 85, 99],     # Magma.
	["_plain_shot", "05.jpg", 108, 124],   # Space, with brass one-way pipes.
]

var game
var out := ""
var taken := {}


func _initialize() -> void:
	out = OS.get_environment("SITE_OUT")
	if out == "":
		out = ProjectSettings.globalize_path("res://site")
	DirAccess.make_dir_recursive_absolute(out + "/shots")
	var s := int(OS.get_environment("SITE_SEED")) if OS.get_environment("SITE_SEED") != "" else 4
	seed(s)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.rng.seed = s
	_run.call_deferred()


func _run() -> void:
	RenderingServer.render_loop_enabled = false
	for i in 30:
		await process_frame
	game.start_run(true)
	game.ai._layer.visible = false  # Valvy's hand: the shots show what a player sees.
	for shot in SHOTS:
		await call(shot[0], shot[1], Vector2i(shot[2], shot[3]))
	print("SITE DONE %d shots" % taken.size())
	quit(0 if taken.size() == SHOTS.size() else 1)


## One frame of play (a new run if this one is over).
func _step() -> void:
	game._slow_for = 0.0  # Never step quality down (drawing is slower than real time).
	await process_frame
	if game.state == game.State.GAMEOVER:
		print("run over at height %d; next run" % game.height)
		for i in 30:
			await process_frame
		game.start_run(true)


## Play, drawing nothing, until `cond` holds.
func _until(cond: Callable) -> void:
	while not cond.call():
		await _step()


## Draw a few frames, then save the screen as shots/<file>.
func _shoot(file: String, frames := WARM) -> void:
	RenderingServer.render_loop_enabled = true
	for i in frames:
		await _step()
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img.get_size() != Vector2i(1080, 1920):
		push_error("the window is %s, not 1080 x 1920 (see make_site.sh)" % img.get_size())
		quit(1)
	img.resize(SHOT_SIZE.x, SHOT_SIZE.y, Image.INTERPOLATE_LANCZOS)
	img.save_jpg(out + "/shots/" + file, JPG_QUALITY)
	taken[file] = true
	print("%s  zone=%s t=%.1f height=%d score=%d" % [file, Zones.theme_for_row(game.height)["name"],
			game.time, game.height, game.score])
	RenderingServer.render_loop_enabled = false


func _in(h: Vector2i) -> bool:
	return game.state == game.State.RUNNING and not game.paused and game.height >= h.x and game.height <= h.y


func _start_shot(file: String, _h: Vector2i) -> void:
	await _until(func(): return game.state == game.State.COUNTDOWN and game.countdown <= 3.0)
	await _shoot(file)


func _plain_shot(file: String, h: Vector2i) -> void:
	await _until(func(): return _in(h) and not game.speed_held())
	await _shoot(file)


## Pressed the moment there is one to press (before Valvy uses it), then the shot.
func _freeze_shot(file: String, h: Vector2i) -> void:
	while true:
		await _until(func(): return _in(h) and not game.speed_held() and game.freezes > 0)
		if game.use_freeze():
			break
		await _step()
	await _shoot(file, 40)


## While the gauge is held (the FAST banner up): held a second, and still held at the shot.
func _hold_shot(file: String, h: Vector2i) -> void:
	var since := [-1.0]
	while true:
		await _until(func():
			if not (_in(h) and game.speed_held()):
				since[0] = -1.0
				return false
			if since[0] < 0.0:
				since[0] = game.time
			return game.time - since[0] >= 1.0)
		RenderingServer.render_loop_enabled = true
		for i in 12:
			await _step()
		if _in(h) and game.speed_held():
			break
		RenderingServer.render_loop_enabled = false
		since[0] = -1.0
	await _shoot(file, 1)
