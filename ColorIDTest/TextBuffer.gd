class_name TextBuffer
extends RefCounted

## ============================================================================
## * Stores the current state of the text
## * Provides the text with and without formatting tags
## * Provides functions for text editing
## * Optimized for fast read, slow write
## ============================================================================

signal text_changed

# Raw text including invisible BBCode tags
var raw_text: String = ""

# Stripped plain text displayed on screen
var plain_text: String = ""

# Parallel array to plain_text: plain_text_ids[i] stores the flat integer ID for plain_text[i]
var plain_text_ids: Array[int] = []

# Map: flat_id -> plain_text_index
var flat_id_to_plain_index: Dictionary = {}

# Parallel mapping: plain_index -> raw_index
var plain_to_raw_map: Array[int] = []


func _init(initial_text: String = "") -> void:
	if not initial_text.is_empty():
		set_raw_text(initial_text)


## Sets new raw text and performs a full chunk allocation pass
func set_raw_text(new_raw: String) -> void:
	raw_text = new_raw
	rebuild_id_mappings()


## Re-indexes the text buffer using sector chunks
func rebuild_id_mappings() -> void:
	plain_text = ""
	plain_text_ids.clear()
	flat_id_to_plain_index.clear()
	plain_to_raw_map.clear()

	var in_tag: bool = false
	var raw_len: int = raw_text.length()
	var plain_idx: int = 0
	var i: int = 0

	while i < raw_len:
		var ch: String = raw_text[i]

		# Handle escaped brackets (e.g., \[ or \])
		if ch == "\\" and i + 1 < raw_len and raw_text[i + 1] in ["[", "]"]:
			if not in_tag:
				plain_text += raw_text[i + 1]
				_append_index_mapping(plain_idx, i + 1)
				plain_idx += 1
			i += 2
			continue

		if ch == "[":
			in_tag = true
			i += 1
			continue
		elif ch == "]":
			in_tag = false
			i += 1
			continue

		if not in_tag:
			plain_text += ch
			_append_index_mapping(plain_idx, i)
			plain_idx += 1

		i += 1

	text_changed.emit()


func _append_index_mapping(plain_idx: int, raw_idx: int) -> void:
	var flat_id: int = plain_idx

	plain_text_ids.append(flat_id)
	flat_id_to_plain_index[flat_id] = plain_idx
	plain_to_raw_map.append(raw_idx)


## Safely translates a plain-text index to its raw-text index counterpart
func plain_to_raw_index(plain_idx: int) -> int:
	if plain_idx <= 0:
		return 0
	if plain_idx >= plain_text.length():
		return raw_text.length()
	return plain_to_raw_map[plain_idx]


## Safely translates a raw-text index to a plain-text index
func raw_to_plain_index(raw_idx: int) -> int:
	if raw_idx <= 0:
		return 0
	for i in range(plain_to_raw_map.size()):
		if plain_to_raw_map[i] >= raw_idx:
			return i
	return plain_text.length()


## Returns a balanced BBCode fragment for a plain-text selection.
func get_bbcode_for_plain_range(start_plain: int, end_plain: int) -> String:
	if start_plain < 0 or end_plain > plain_text.length() or start_plain >= end_plain:
		return ""

	var parsed: Dictionary = BBCodeUtility._parse_bbcode_units(raw_text)
	var plain_units: Array[Dictionary] = parsed["units"]
	if end_plain > plain_units.size():
		return ""

	var result: String = ""
	var active_stack: Array[Dictionary] = []

	for plain_idx in range(start_plain, end_plain):
		var unit: Dictionary = plain_units[plain_idx]
		var desired_stack: Array[Dictionary] = unit["stack"].duplicate()
		var common_count: int = 0
		while (
			common_count < active_stack.size()
			and common_count < desired_stack.size()
			and active_stack[common_count]["id"] == desired_stack[common_count]["id"]
		):
			common_count += 1

		for tag_idx in range(active_stack.size() - 1, common_count - 1, -1):
			result += str(active_stack[tag_idx]["close_tag"])
		for tag_idx in range(common_count, desired_stack.size()):
			result += str(desired_stack[tag_idx]["open_tag"])

		active_stack = desired_stack
		result += str(unit["prefix_markup"])
		result += str(unit["raw_text"])

	for tag_idx in range(active_stack.size() - 1, -1, -1):
		result += str(active_stack[tag_idx]["close_tag"])
	return result


## Inserts text at a specific plain-text index and updates chunk mappings
func insert_text_at_plain_index(plain_index: int, new_text: String) -> void:
	if plain_index < 0 or plain_index > plain_text.length():
		return

	var target_raw_index: int = plain_to_raw_index(plain_index)
	raw_text = raw_text.insert(target_raw_index, new_text)
	rebuild_id_mappings()


## Deletes a range of characters specified by plain-text indices
func delete_plain_range(start_plain: int, end_plain: int) -> void:
	if start_plain < 0 or end_plain > plain_text.length() or start_plain >= end_plain:
		return

	var start_raw: int = plain_to_raw_index(start_plain)
	var end_raw: int = plain_to_raw_index(end_plain)

	raw_text = raw_text.erase(start_raw, end_raw - start_raw)
	rebuild_id_mappings()


## Applies or removes a BBCode tag over a given plain-text index range.
## Returns a Vector2i containing the updated plain-text selection bounds (start, end).
func toggle_tag_on_range(start_plain: int, end_plain: int, tag: String) -> Vector2i:
	var start_raw: int = plain_to_raw_index(start_plain)
	var end_raw: int = plain_to_raw_index(end_plain)
	var has_selection: bool = start_plain != end_plain
	var selected_length: int = end_raw - start_raw

	var result: Dictionary = BBCodeUtility.toggle_tag(
		raw_text,
		has_selection,
		start_raw,
		selected_length,
		tag
	)

	raw_text = result["new_text"]
	rebuild_id_mappings()

	var new_start_plain: int = raw_to_plain_index(result["selection_start"])
	var new_end_plain: int = raw_to_plain_index(result["selection_end"])
	return Vector2i(new_start_plain, new_end_plain)


## Wraps or unwraps selected lines in [ul] tags.
## Returns a Vector2i containing the updated plain-text selection bounds (start, end).
func add_list_layer(start_plain: int, end_plain: int) -> Vector2i:
	var start_raw: int = plain_to_raw_index(start_plain)
	var end_raw: int = plain_to_raw_index(end_plain)
	var has_selection: bool = start_plain != end_plain

	var result: Dictionary = BBCodeUtility.add_list_layer(
		raw_text,
		has_selection,
		start_raw,
		end_raw
	)

	raw_text = result["new_text"]
	rebuild_id_mappings()

	var new_start_plain: int = raw_to_plain_index(result["selection_start"])
	var new_end_plain: int = raw_to_plain_index(result["selection_end"])
	return Vector2i(new_start_plain, new_end_plain)


## Returns a list of active BBCode tag names enclosing the specified plain-text index
func get_active_tags_at_index(plain_idx: int) -> Array[String]:
	var active_tags: Array[String] = []
	if plain_idx < 0 or plain_idx > plain_text.length():
		return active_tags

	var raw_idx: int = plain_to_raw_index(plain_idx)
	var tag_stack: Array[String] = []

	var regex := RegEx.new()
	regex.compile("\\[(/?)([a_zA-Z0-9_]+)(?:=[^\\]]+)?\\]")

	for result in regex.search_all(raw_text.substr(0, raw_idx)):
		var is_close: bool = result.get_string(1) == "/"
		var tag_name: String = result.get_string(2)

		if not is_close:
			tag_stack.append(tag_name)
		else:
			var last_idx: int = tag_stack.rfind(tag_name)
			if last_idx != -1:
				tag_stack.remove_at(last_idx)

	for tag_item in tag_stack:
		if not active_tags.has(tag_item):
			active_tags.append(tag_item)

	return active_tags


func get_font_size_at_plain_index(plain_idx: int, default_font_size: int) -> int:
	if plain_idx < 0 or plain_idx >= plain_text.length():
		return default_font_size

	var raw_idx: int = plain_to_raw_map[plain_idx]
	var font_size_stack: Array[int] = []
	var index: int = 0
	while index < raw_idx:
		if (
			raw_text[index] == "\\"
			and index + 1 < raw_idx
			and raw_text[index + 1] in ["[", "]"]
		):
			index += 2
			continue
		if raw_text[index] != "[":
			index += 1
			continue

		var tag_end: int = raw_text.find("]", index + 1)
		if tag_end == -1 or tag_end >= raw_idx:
			break
		var tag_content: String = raw_text.substr(index + 1, tag_end - index - 1).strip_edges()
		var is_closing: bool = tag_content.begins_with("/")
		if is_closing:
			tag_content = tag_content.substr(1).strip_edges()
		var separator: int = tag_content.find("=")
		var tag_name: String = (
			tag_content.substr(0, separator if separator != -1 else tag_content.length())
			.strip_edges()
			.to_lower()
		)
		if tag_name == "font_size":
			if is_closing:
				if not font_size_stack.is_empty():
					font_size_stack.pop_back()
			elif separator != -1:
				var size_text: String = tag_content.substr(separator + 1).strip_edges()
				if size_text.is_valid_int():
					font_size_stack.append(int(size_text))
		index = tag_end + 1

	if font_size_stack.is_empty():
		return default_font_size
	return font_size_stack.back()


func get_font_size_for_range(start_plain: int, end_plain: int, default_font_size: int) -> int:
	if start_plain < 0 or end_plain > plain_text.length() or start_plain >= end_plain:
		return -1

	var font_size_stack: Array[int] = []
	var plain_idx: int = 0
	var raw_idx: int = 0
	var in_tag: bool = false
	var tag_content: String = ""
	var range_font_size: int = -1
	while raw_idx < raw_text.length() and plain_idx < end_plain:
		if (
			raw_text[raw_idx] == "\\"
			and raw_idx + 1 < raw_text.length()
			and raw_text[raw_idx + 1] in ["[", "]"]
		):
			if not in_tag and plain_idx >= start_plain:
				var current_size: int = _get_active_font_size(font_size_stack, default_font_size)
				if range_font_size == -1:
					range_font_size = current_size
				elif current_size != range_font_size:
					return -1
			if not in_tag:
				plain_idx += 1
			raw_idx += 2
			continue

		if raw_text[raw_idx] == "[":
			in_tag = true
			tag_content = ""
		elif raw_text[raw_idx] == "]":
			if in_tag:
				_update_font_size_stack(tag_content, font_size_stack)
			in_tag = false
		elif in_tag:
			tag_content += raw_text[raw_idx]
		else:
			if plain_idx >= start_plain:
				var current_size: int = _get_active_font_size(font_size_stack, default_font_size)
				if range_font_size == -1:
					range_font_size = current_size
				elif current_size != range_font_size:
					return -1
			plain_idx += 1
		raw_idx += 1
	return range_font_size


func _get_active_font_size(font_size_stack: Array[int], default_font_size: int) -> int:
	if font_size_stack.is_empty():
		return default_font_size
	return font_size_stack.back()


func _update_font_size_stack(tag_content: String, font_size_stack: Array[int]) -> void:
	var content: String = tag_content.strip_edges()
	var is_closing: bool = content.begins_with("/")
	if is_closing:
		content = content.substr(1).strip_edges()
	var separator: int = content.find("=")
	var tag_name: String = (
		content.substr(0, separator if separator != -1 else content.length())
		.strip_edges()
		.to_lower()
	)
	if tag_name != "font_size":
		return
	if is_closing:
		if not font_size_stack.is_empty():
			font_size_stack.pop_back()
	elif separator != -1:
		var size_text: String = content.substr(separator + 1).strip_edges()
		if size_text.is_valid_int():
			font_size_stack.append(int(size_text))


## Translates a flat character ID directly into its plain-text index
func get_plain_index_from_flat_id(flat_id: int) -> int:
	if flat_id_to_plain_index.has(flat_id):
		return flat_id_to_plain_index[flat_id]
	return -1
