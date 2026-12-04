extends Node
func _ready() -> void:
	var r := RuleSet.builtin("MEME PARTY")
	var layer := MemeLayer.new()
	layer.auto_clock = false
	layer.clock = 0.0
	var av := [0, 1, 2, 3, 4, 5, 6, 7]
	layer.configure(r, av, Rect2(4, 40, 600, 300))
	add_child(layer)
	var evs := MemeDirector.EVENTS
	for round_ in 3:
		var before := int(Performance.get_monitor(Performance.OBJECT_COUNT))
		var res0 := int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
		for i in 200:
			layer.event(evs[i % evs.size()], 1 + i % 8)
			layer.advance(3.0)
		await get_tree().create_timer(1.0).timeout
		print("LEAK round %d: objects %d -> %d, resources %d -> %d, voice cache cleared? shown=%d" % [round_, before, int(Performance.get_monitor(Performance.OBJECT_COUNT)), res0, int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), layer.shown_count])
	get_tree().quit()
