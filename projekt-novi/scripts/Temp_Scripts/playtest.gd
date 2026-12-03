extends Node2D
## Playtest arena: runs the round.
##   - 5-minute timer (round_duration)
##   - spawns chaser enemies that get tougher over the round
##   - at 0:00 every normal enemy despawns and the boss appears
##   - boss HP bar shows bottom-center (HUD)
##
## Debug keys:  F1 = jump to the boss now     Esc = back to main menu

enum RoundState { PLAYING, BOSS, ENDED }

const ENEMY_SCENE := preload("res://scenes/TempScenes/enemy_npc.tscn")
const BOSS_SCENE := preload("res://scenes/TempScenes/acarion_repo_unit.tscn")
const GRUNT_PATH := "res://tempresources/grunt_stats.tres"
const FAST_PATH := "res://tempresources/fast_stats.tres"
const TANK_PATH := "res://tempresources/tank_stats.tres"
const BOSS_PATH := "res://tempresources/acarion_repo_stats.tres"

## Round length in seconds (600 = 10 minutes). Lower it while testing.
@export var round_duration: float = 600.0
@export var arena_size: Vector2 = Vector2(3200.0, 2200.0)
@export var max_enemies: int = 70
@export var enemy_spawning_enabled: bool = true
@export var boss_phase_enabled: bool = true
@export var round_timer_enabled: bool = true
## Optional: your own stats for the ranged Shooter enemy. Leave empty to use the built-in one.
## (If you make your own, remember to turn "Ranged" ON in it.)
@export var shooter_stats: EnemyStats
## How far from the player enemies appear (keep above half the screen size).
@export var spawn_distance: float = 700.0

var time_left: float = 600.0
var state: RoundState = RoundState.PLAYING
var arena_rect: Rect2

var _spawn_cd: float = 1.0
## Premium Shop coins: every minute survived pays a few.
const COINS_EVERY_SECONDS := 60.0
const COINS_MIN := 2
const COINS_MAX := 5
var _coin_clock: float = 0.0
var _grunt: EnemyStats
var _fast: EnemyStats
var _tank: EnemyStats
var _shooter: EnemyStats

@onready var player: PlaytestPlayer = $Player
@onready var hud: PlaytestHUD = $HUD


func _ready() -> void:
	arena_rect = Rect2(-arena_size * 0.5, arena_size)
	_grunt = _try_load(GRUNT_PATH) as EnemyStats
	if _grunt == null:
		_grunt = EnemyStats.new()
	_fast = _try_load(FAST_PATH) as EnemyStats
	_tank = _try_load(TANK_PATH) as EnemyStats
	_shooter = shooter_stats if shooter_stats != null else _default_shooter()
	time_left = round_duration
	RoundStats.reset()  # new round: currency, kills, survival time back to 0
	XpManager.reset()  # new round: level, XP and chosen damage bonuses reset
	player.set_arena(arena_rect)
	player.global_position = arena_rect.get_center()
	player.died.connect(_on_player_died)
	hud.bind_player(player)
	if round_timer_enabled:
		hud.set_timer(time_left)
	else:
		hud.set_timer_text("BOSS")
	var placed_boss := get_tree().get_first_node_in_group("boss") as BossNPC
	if placed_boss != null:
		hud.show_boss(placed_boss)
		_play_boss_music()
		placed_boss.died.connect(_on_boss_died)   # a boss placed in the level also ends the run in victory
	queue_redraw()


func _try_load(path: String) -> Resource:
	if ResourceLoader.exists("res://scripts/Temp_Scripts/EnemyStats.gd"):
		return load("res://scripts/Temp_Scripts/EnemyStats.gd")
	return null


func _draw() -> void:
	draw_rect(arena_rect, Color(0.12, 0.2, 0.13))
	var step := 128.0
	var x := arena_rect.position.x
	while x <= arena_rect.end.x:
		draw_line(Vector2(x, arena_rect.position.y), Vector2(x, arena_rect.end.y), Color(1, 1, 1, 0.05), 2.0)
		x += step
	var y := arena_rect.position.y
	while y <= arena_rect.end.y:
		draw_line(Vector2(arena_rect.position.x, y), Vector2(arena_rect.end.x, y), Color(1, 1, 1, 0.05), 2.0)
		y += step
	draw_rect(arena_rect, Color(0.85, 0.2, 0.2, 0.8), false, 6.0)


func _process(delta: float) -> void:
	if state != RoundState.ENDED:
		_tick_coins(delta)
	if state == RoundState.BOSS:
		# Countdown is stuck at 0 during the boss, but the player is still surviving.
		RoundStats.set_survival_time(RoundStats.survival_time + delta)
		return
	if state != RoundState.PLAYING:
		return

	if round_timer_enabled:
		time_left = maxf(time_left - delta, 0.0)
		hud.set_timer(time_left)
		RoundStats.set_survival_time(round_duration - time_left)
	else:
		# Boss-test levels have no countdown, but survival time still advances.
		RoundStats.set_survival_time(RoundStats.survival_time + delta)

	if enemy_spawning_enabled:
		_update_spawning(delta)

	if round_timer_enabled and boss_phase_enabled and time_left <= 0.0:
		_start_boss_phase()


# --- Premium coins ----------------------------------------------------------

func _tick_coins(delta: float) -> void:
	_coin_clock += delta
	if _coin_clock < COINS_EVERY_SECONDS:
		return
	_coin_clock -= COINS_EVERY_SECONDS
	var n := randi_range(COINS_MIN, COINS_MAX)
	RoundStats.earn_coins(n)
	_coin_popup(n)


## "+3 COINS" under the timer, rising and fading.
func _coin_popup(n: int) -> void:
	var l := Label.new()
	l.text = "+%d COINS" % n
	l.add_theme_font_size_override("font_size", 34)
	l.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	l.offset_left = -200.0
	l.offset_right = 200.0
	l.offset_top = 90.0
	hud.add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "offset_top", 50.0, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(1.0)
	tw.chain().tween_callback(l.queue_free)


# --- Spawning -------------------------------------------------------------

func _progress() -> float:
	return clampf(1.0 - time_left / maxf(round_duration, 0.001), 0.0, 1.0)


func _update_spawning(delta: float) -> void:
	_spawn_cd -= delta
	if _spawn_cd > 0.0:
		return
	var p := _progress()
	_spawn_cd = lerpf(1.2, 0.35, p)
	if get_tree().get_nodes_in_group("enemies").size() >= max_enemies:
		return
	_spawn_enemy(p)

## The ranged Shooter, built in code so it needs no extra file.
func _default_shooter() -> EnemyStats:
	var s := EnemyStats.new()
	s.enemy_name = "Shooter"
	s.max_hp = 16.0                       # takes about two slashes
	s.damage = 4.0                        # contact damage
	s.speed = 85.0                        # same as your Robot
	s.contact_cooldown = 1.0
	s.body_scale = 0.7
	s.tint = Color(1.0, 0.6, 0.6)         # reddish, so you can tell them apart
	s.ranged = true
	s.preferred_distance = 300.0
	s.too_close_distance = 150.0
	s.attack_range = 520.0
	s.attack_cooldown = 2.2
	s.projectile_speed = 400.0
	s.projectile_damage = 8.0
	return s

func _pick_stats(p: float) -> EnemyStats:
	if _shooter != null and p > 0.05 and randf() < 0.15:   # about 1 in 7 spawns, after the first 30 seconds
		return _shooter
	var r := randf()
	if _tank != null and p > 0.25 and r < 0.15:
		return _tank
	if _fast != null and p > 0.10 and r < 0.40:
		return _fast
	return _grunt


func _spawn_enemy(p: float) -> void:
	var enemy := ENEMY_SCENE.instantiate() as EnemyNPC
	enemy.stats = _pick_stats(p)
	var angle := randf() * TAU
	var pos := player.global_position + Vector2.RIGHT.rotated(angle) * spawn_distance
	enemy.global_position = pos.clamp(arena_rect.position + Vector2(50, 50), arena_rect.end - Vector2(50, 50))
	add_child(enemy)
	enemy.scale_stats(1.0 + p * 2.0, 1.0 + p * 0.5)


# --- Boss -----------------------------------------------------------------

func _start_boss_phase() -> void:
	state = RoundState.BOSS
	hud.set_timer_text("BOSS")
	# Everything except the boss goes away.
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	var boss := BOSS_SCENE.instantiate() as BossNPC
	var bs := _try_load(BOSS_PATH) as BossStats
	if bs != null:
		boss.stats = bs
	add_child(boss)
	boss.global_position = (player.global_position + Vector2(0, -450.0)).clamp(
		arena_rect.position + Vector2(100, 100), arena_rect.end - Vector2(100, 100))
	boss.died.connect(_on_boss_died)
	hud.show_boss(boss)
	_play_boss_music()


const VICTORY_SCREEN := "res://scenes/EndScreens/victory_screen.tscn"
const DEFEAT_SCREEN := "res://scenes/EndScreens/defeat_screen.tscn"


func _on_boss_died(_b: EnemyNPC) -> void:
	if state == RoundState.ENDED:
		return
	state = RoundState.ENDED
	_end_run(true)


func _on_player_died() -> void:
	if state == RoundState.ENDED:
		return
	state = RoundState.ENDED
	_end_run(false)


## Saves the run's results, waits a moment so the player sees the final hit,
## then opens the Victory or Defeat screen.
func _end_run(won: bool) -> void:
	RoundStats.finish_run(won, scene_file_path)
	if not won:
		get_tree().paused = true   # freeze the action on the killing blow
	# A real-time timer: keeps ticking while paused and ignores slow-motion.
	await get_tree().create_timer(1.2, true, false, true).timeout
	if not is_inside_tree():
		return
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(VICTORY_SCREEN if won else DEFEAT_SCREEN)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F2 and state == RoundState.PLAYING and OS.is_debug_build():
			# Debug build only: instantly earn exactly enough XP to test the selection popup.
			XpManager.add_xp(XpManager.xp_to_next - XpManager.current_xp)
		elif event.keycode == KEY_F1 and state == RoundState.PLAYING and boss_phase_enabled:
			time_left = 0.0


func _play_boss_music() -> void:
	var music := get_node_or_null("AudioStreamPlayer")
	if music != null and music.has_method("play_boss"):
		music.call("play_boss")
