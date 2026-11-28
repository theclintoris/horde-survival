extends SceneTree

## The visual gate: stages every shipped spell against one dummy body and saves
## a pose still plus a peak-effort still for each, and one extra still for the
## falling-rock phase where a recipe has one. Needs a window.
##
##   godot --path game --script res://tests/shot_spells.gd
##
## The peak time is the recipe's own brightest moment: the effect's alpha
## envelope is sin(PI * age / life), so a beat is invisible at both ends. The
## brief's literal `max(delay + life) + 0.10` lands after SpellFx has already
## retired the effect (SpellFx's duration is exactly that max), which would
## score zero; this samples the summed envelope instead and keeps the latest
## beat bright. Same beats, same cast, only the sampling moment differs.
##
## The cast carries `at = foe.position`, because an aimed cast in play resolves
## on the point its emission names (`ability.gd:79-80`); staging at INF put the
## zone and the recipe on the caster, which the sheet then judged.

const OUT_DIR := "D:/Deepseek Workspaces/horde survival/builds/shots/spells"
const ENEMY_SCENE := "res://combat/enemy.tscn"
const POSE_TIME := 0.10
const SAMPLE_STEP := 1.0 / 120.0

func _initialize() -> void:
	_probe.call_deferred()

func _probe() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var rows: Array = []
	for class_id in ["wizard", "cleric"]:
		for row in ClassKit.rows_for(class_id):
			if row is Dictionary:
				rows.append({"class": class_id, "row": row})
	var ok := 0
	var skipped := 0
	var missing: Array[String] = []
	for entry in rows:
		var cls := str(entry["class"])
		var row: Dictionary = entry["row"]
		var id := str(row.get("id", ""))
		if not SpellRecipes.has(id):
			skipped += 1
			missing.append(id)
			print("SPELLS id=%s class=%s skipped=no_recipe" % [id, cls])
			continue
		var status := change_scene_to_file("res://scenes/arena.tscn")
		if status != OK:
			printerr("SPELLS arena failed: %s" % error_string(status))
			quit(1)
			return
		await scene_changed
		var arena = current_scene
		arena._on_hero_chosen(cls)
		# The draft opener auto-casts on its own cadence; park its cooldown so
		# only the one deliberate cast below is in the frame.
		var who: Ability = arena.abilities[0]
		who._cooldown = 999.0
		await process_frame
		var player: Node3D = arena.player
		# One dummy: clear whatever the opener auto-cast spawned, keep the cap at
		# one body, and stand the target three metres down the camera's forward.
		arena.spawner.alive_cap = 1
		for child in arena.spawner.get_children():
			if child is Enemy:
				arena.spawner.remove_child(child)
				child.queue_free()
		var foe: Enemy = load(ENEMY_SCENE).instantiate() as Enemy
		foe.position = player.position + Vector3(0.0, 0.0, -3.0)
		arena.spawner.add_child(foe)
		foe.max_health = 1000000.0
		foe.health = 1000000.0
		foe.set_physics_process(false)
		if foe.has_method("set_targets"):
			var roster: Array[Node3D] = [player]
			foe.set_targets(roster)
		arena.spell_fx.clear()
		await process_frame

		var aim := foe.position - player.position
		aim.y = 0.0
		aim = aim.normalized() if not aim.is_zero_approx() else Vector3.FORWARD
		var ctx := {
			"origin": player.position,
			"aim": aim,
			"target": foe.position,
			"radius": float(row.get("radius", 2.5)),
			"reach": float(row.get("range", 14.0)),
			"duration": float(row.get("duration", 0.0)),
			"delay": float(row.get("delay", 0.0)),
			"element": "",
			"base_tint": SpellRecipes.CLASS_TINTS.get(cls,
					SpellRecipes.CLASS_TINTS["wizard"]),
		}
		var beats := SpellRecipes.build(id, ctx)
		var peak := _peak_of(beats)
		var rock := _rock_time(beats)
		who.definition = ClassKit.definition_for(cls, id)
		arena.kit_row = row
		arena._push_ability_line()
		var start_frame := Engine.get_physics_frames()
		# An aimed cast resolves on the point it named, exactly as `ability.cast`
		# emits it; INF would stage the payload and the picture on the caster.
		var at := foe.position
		arena.resolve_cast(player.position, foe.position,
				float(row.get("base", 10.0)), 0, at)
		var pose_path := "%s/%s_pose.png" % [OUT_DIR, id]
		var peak_path := "%s/%s.png" % [OUT_DIR, id]
		var rock_path := ""
		var shot: Dictionary
		# Whichever moment comes first is captured first; both are stills of the
		# same cast and the pose window outlives any peak shorter than it.
		if peak <= POSE_TIME:
			await _wait_until(start_frame, peak)
			shot = await _capture(peak_path)
			# A spell this short is already retired by the pose window, and the
			# readback above costs more than the gap; replay the same cast so its
			# pose still is the effect, not an empty stage.
			arena.spell_fx.clear()
			start_frame = Engine.get_physics_frames()
			arena.resolve_cast(player.position, foe.position,
					float(row.get("base", 10.0)), 0, at)
			await _wait_until(start_frame, POSE_TIME)
			await _capture(pose_path)
		else:
			await _wait_until(start_frame, POSE_TIME)
			await _capture(pose_path)
			# Meteor's signature rock is falling before the impact peak, so a
			# peak still alone never shows it. One extra still at mid-fall.
			if rock > POSE_TIME and rock < peak:
				await _wait_until(start_frame, rock)
				rock_path = "%s/%s_rock.png" % [OUT_DIR, id]
				await _capture(rock_path)
			await _wait_until(start_frame, peak)
			shot = await _capture(peak_path)
		var effects := int(shot.get("effects", 0))
		var live := int(shot.get("live", 0))
		if effects > 0 and live > 0:
			ok += 1
		else:
			push_error("SPELLS %s drew nothing at peak %.2fs" % [id, peak])
		var line := "SPELLS id=%s class=%s beats=%d effects=%d pose=%s" % [
				id, cls, beats.size(), effects, pose_path]
		if rock_path != "":
			line += " rock=%s" % rock_path
		line += " peak=%s" % peak_path
		print(line)
		arena.spell_fx.clear()
	var missing_text := ",".join(missing) if not missing.is_empty() else "none"
	print("SPELLS ok=%d skipped=%d missing=%s" % [ok, skipped, missing_text])
	quit(0 if ok == 19 and skipped == 0 else 1)

## The mid-fall moment of a `rock` beat, or -1 when the recipe has none. A
## meteor's rock falls 22 m in the last 0.45 s; at the halfway point it is still
## 11 m up, which the 18.5 m orthographic camera clips above the frame, so this
## samples the last quarter of the fall where the rock is actually in shot.
func _rock_time(beats: Array) -> float:
	var best := -1.0
	for beat in beats:
		if not beat is Dictionary:
			continue
		if str(beat.get("shape", "")) != "rock":
			continue
		var delay: float = maxf(float(beat.get("delay", 0.0)), 0.0)
		var life: float = maxf(float(beat.get("life", 0.35)), 0.0001)
		best = maxf(best, delay + life * 0.75)
	return best

## The recipe's brightest frame: sample the summed alpha envelope. This is the
## recipe's own data, not a constant; the last wave of a multi-wave spell is
## still bright when the earlier ones have retired.
func _peak_of(beats: Array) -> float:
	var end := 0.0
	for beat in beats:
		if not beat is Dictionary:
			continue
		end = maxf(end, float(beat.get("delay", 0.0)) + float(beat.get("life", 0.35)))
	if beats.is_empty() or end <= 0.0:
		return 0.4
	var best := 0.0
	var best_score := -1.0
	var t := 0.0
	var limit := minf(1.8, end)
	while t <= limit:
		var score := 0.0
		for beat in beats:
			if not beat is Dictionary:
				continue
			var delay: float = maxf(float(beat.get("delay", 0.0)), 0.0)
			var life: float = maxf(float(beat.get("life", 0.35)), 0.0001)
			var age := t - delay
			if age < 0.0 or age >= life:
				continue
			score += maxf(float(beat.get("alpha", 1.0)), 0.0) * sin(PI * age / life)
		if score > best_score:
			best_score = score
			best = t
		t += SAMPLE_STEP
	return clampf(best, 0.0, 1.8)

## Waits until the simulation has advanced `seconds` past the cast. Wall-clock
## timers drift here: saving a still blocks the main thread, so the effect's
## age falls behind the wall clock and a long-delay peak lands early. Physics
## frames are the clock SpellFx is actually ticked on, so count those instead.
func _wait_until(start_frame: int, seconds: float) -> void:
	var rate := maxi(Engine.physics_ticks_per_second, 1)
	var target := start_frame + int(round(maxf(seconds, 0.0) * float(rate)))
	while Engine.get_physics_frames() < target:
		await physics_frame

## Saves the frame that was just drawn and reports what SpellFx had live in it.
func _capture(path: String) -> Dictionary:
	await RenderingServer.frame_post_draw
	var effects := 0
	var live := 0
	var arena = current_scene
	if arena != null and arena.spell_fx != null:
		effects = arena.spell_fx.active_effects()
		live = arena.spell_fx.live_beats()
	var image := get_root().get_texture().get_image()
	var status := image.save_png(path)
	if status != OK:
		printerr("SPELLS cannot save %s: %s" % [path, error_string(status)])
	return {"effects": effects, "live": live}
