extends Control
class_name Hud

signal restart_requested

@onready var clock_label: Label = $Top/Clock
@onready var level_label: Label = $Stats/Content/Level
@onready var ability_label: Label = $Stats/Content/Ability
@onready var health_bar: ProgressBar = $Stats/Content/Health
@onready var health_value: Label = $Stats/Content/Health/Value
@onready var xp_bar: ProgressBar = $Stats/Content/Xp
@onready var frames_label: Label = $Frames
@onready var result: Control = $Result
@onready var result_title: Label = $Result/Panel/Content/Title
@onready var result_detail: Label = $Result/Panel/Content/Detail
@onready var restart: Button = $Result/Panel/Content/Restart

var clock: RunClock
var xp: XpPool
var player: Wizard
var build: BuildState
var boss_name := ""
var boss_fraction := 0.0

func bind(new_clock: RunClock, new_xp: XpPool, new_player: Wizard, new_build: BuildState) -> void:
	clock = new_clock
	xp = new_xp
	player = new_player
	build = new_build

func _process(_delta: float) -> void:
	if clock == null:
		return
	var seconds := int(clock.time)
	clock_label.text = "%d:%02d" % [floori(seconds / 60.0), seconds % 60]
	level_label.text = "Level %d" % xp.level
	var element := "" if build.imbue.is_empty() else "  /  " + build.imbue
	ability_label.text = "Arcane Bolt %d%s" % [build.ability_level, element]
	health_bar.max_value = player.max_health
	health_bar.value = player.health
	health_value.text = "HP  %d / %d" % [ceili(player.health), ceili(player.max_health)]
	xp_bar.max_value = xp.next_threshold()
	xp_bar.value = xp.experience
	frames_label.visible = OS.is_debug_build()
	if frames_label.visible:
		frames_label.text = "%d fps" % Engine.get_frames_per_second()

func show_result(survived: bool, kills: int) -> void:
	_process(0.0)
	result_title.text = "Run complete" if survived else "Wizard defeated"
	result_detail.text = "%s survived  ·  %d enemies defeated" % [clock_label.text, kills]
	result.show()
	restart.grab_focus()

func show_boss(new_name: String, fraction: float) -> void:
	boss_name = new_name
	boss_fraction = fraction
	var boss := get_node_or_null("Top/Boss") as Label
	if boss != null:
		boss.text = new_name
		boss.show()
	var bar := get_node_or_null("Top/BossBar") as ProgressBar
	if bar != null:
		bar.value = fraction
		bar.show()

func hide_boss() -> void:
	boss_name = ""
	boss_fraction = 0.0
	var boss := get_node_or_null("Top/Boss") as Label
	if boss != null:
		boss.text = ""
		boss.hide()
	var bar := get_node_or_null("Top/BossBar") as ProgressBar
	if bar != null:
		bar.hide()

func _on_restart_pressed() -> void:
	restart_requested.emit()
