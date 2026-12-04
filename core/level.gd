class_name Level
extends RefCounted


static func levels_file_names() -> PackedStringArray:
	var level_name_array = PackedStringArray()
	var dir = DirAccess.open("res://levels/")
	if dir:
		dir.list_dir_begin()
		var file_name = dir.get_next()
		while file_name != "":
			if not dir.current_is_dir():
				if file_name.ends_with(".txt"):
					level_name_array.append("res://levels/" + file_name)
			file_name = dir.get_next()
	else:
		push_error("Error: levels_file_names(): could not access path")
	level_name_array.sort()
	return level_name_array


static func level_layouts() -> Array:
	var levels = []
	var level_files = levels_file_names()
	for file_name in level_files:
		var level = PackedStringArray()
		var file = FileAccess.open(file_name, FileAccess.READ)
		if file == null:
			push_error("Error: level_layouts(): failed to open %s" % file_name)
		else:
			var row = file.get_line()
			while row != "":
				level.append(row)
				row = file.get_line()
		levels.append(level)
	return levels
