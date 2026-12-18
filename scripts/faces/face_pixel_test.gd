extends Control
## Renders the 128 test recipes in data/faces/test_genomes.json and compares every pixel with the
## Python reference images in data/faces/expected/.  Run this scene (F6) after changing the renderer.

const GENOMES_PATH := "res://data/faces/test_genomes.json"
const EXPECTED_DIR := "res://data/faces/expected/"

@onready var _status: Label = $VBox/Status
@onready var _grid: GridContainer = $VBox/Scroll/Grid


func _ready() -> void:
	_status.text = "Rendering..."
	await get_tree().process_frame
	_run()


func _run() -> void:
	var file := FileAccess.open(GENOMES_PATH, FileAccess.READ)
	var genomes: Array = JSON.parse_string(file.get_as_text())
	var passed := 0
	var failed: Array[String] = []
	var t0 := Time.get_ticks_msec()
	for i in range(genomes.size()):
		var gn: Dictionary = genomes[i]
		var img := FaceRenderer.render_small(gn)
		var expected := Image.load_from_file(EXPECTED_DIR + "face_%03d.png" % i)
		var diff := _count_diff(img, expected)
		if diff == 0:
			passed += 1
		else:
			failed.append("#%d %s/%s (%d px)" % [i, gn["hair"], gn["beard"], diff])
		var big := FaceRenderer.render_image(gn)
		var rect := TextureRect.new()
		rect.texture = ImageTexture.create_from_image(big)
		rect.custom_minimum_size = Vector2(78, 100)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.modulate = Color.WHITE if diff == 0 else Color(1, 0.4, 0.4)
		_grid.add_child(rect)
	var ms := Time.get_ticks_msec() - t0
	var summary := "Face pixel test: %d / %d match the Python reference  (%d ms total, %.1f ms per face)" % [
		passed, genomes.size(), ms, float(ms) / genomes.size()]
	if not failed.is_empty():
		summary += "\nMismatches: " + ", ".join(failed.slice(0, 12))
	_status.text = summary
	print(summary)


func _count_diff(a: Image, b: Image) -> int:
	if b == null:
		return -1
	var diff := 0
	for y in range(a.get_height()):
		for x in range(a.get_width()):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if ca.a8 == 0 and cb.a8 == 0:
				continue
			if ca.r8 != cb.r8 or ca.g8 != cb.g8 or ca.b8 != cb.b8 or ca.a8 != cb.a8:
				diff += 1
	return diff
