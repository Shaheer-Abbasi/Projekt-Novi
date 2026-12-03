extends AudioStreamPlayer

@export_enum("Menu", "Selection", "Gameplay")
var soundtrack_mode: int = 2

@export_range(1, 3)
var boss_track: int = 1

const TRACKS := {
	"menu": preload("res://assets/Music/OST/mainmenu.mp3"),
	"gameplay": preload("res://assets/Music/OST/gameplay.mp3"),
	"vow": preload("res://assets/Music/OST/vow.mp3"),
	"reaper": preload("res://assets/Music/OST/reaper.mp3"),
	"gunslinger": preload("res://assets/Music/OST/gunslinger.mp3"),
	"boss1": preload("res://assets/Music/OST/boss.mp3"),
	"boss2": preload("res://assets/Music/OST/boss2.mp3"),
	"boss3": preload("res://assets/Music/OST/boss3.mp3")
}

var _normal_db: float
var _fade: Tween
var _target_key: String = ""


func _ready() -> void:
	_normal_db = volume_db
	bus = &"Music"
	pitch_scale = 1.0

	match soundtrack_mode:
		0:
			play_track("menu")
		1:
			pass
		2:
			var level_path := get_parent().scene_file_path.to_lower()

			# Generic gameplay music is exclusive to the tutorial.
			if level_path in [
				"res://scenes/tutorial_mission.tscn",
				"res://scenes/levels/0.tscn"
			]:
				play_track("gameplay")
			else:
				# Use the character actually loaded into the level.
				var player := get_parent().get_node_or_null("Player") as PlaytestPlayer

				if player != null:
					play_character(player.character_name)
				else:
					var picked := CharacterSelectScreen.selected_character as CharacterData
					if picked != null:
						play_character(picked.character_name)
					else:
						play_character("Vow")


func play_character(character_name: String) -> void:
	var key := character_name.to_lower().strip_edges()

	if "vow" in key:
		play_track("vow")
	elif "reaper" in key:
		play_track("reaper")
	elif "gunslinger" in key:
		play_track("gunslinger")
	else:
		if _fade != null and _fade.is_valid():
			_fade.kill()
		stop()
		_target_key = ""


func play_boss() -> void:
	play_track("boss" + str(boss_track))


func play_track(key: String) -> void:
	var next_stream := TRACKS.get(key) as AudioStreamMP3
	if next_stream == null:
		return

	if key == _target_key:
		if playing or (_fade != null and _fade.is_valid()):
			return

	_target_key = key

	if _fade != null and _fade.is_valid():
		_fade.kill()

	_fade = create_tween()

	if playing and stream == next_stream:
		_fade.tween_property(self, "volume_db", _normal_db, 0.3)
		return

	if playing:
		_fade.tween_property(self, "volume_db", -60.0, 0.25)
		_fade.tween_callback(_start_stream.bind(next_stream))
	else:
		_start_stream(next_stream)

	_fade.tween_property(self, "volume_db", _normal_db, 0.35)


func _start_stream(next_stream: AudioStreamMP3) -> void:
	stop()
	next_stream.loop = true
	stream = next_stream
	volume_db = -60.0
	play()
