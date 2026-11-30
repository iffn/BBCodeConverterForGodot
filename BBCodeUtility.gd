class_name BBCodeUtility
extends RefCounted

## Utility class providing stateless BBCode string manipulation and tag logic.


static func strip_color_tags(full_text: String) -> String:
	var result: String = ""
	var in_noparse: bool = false
	var index: int = 0
	while index < full_text.length():
		if (
			full_text[index] == "\\"
			and index + 1 < full_text.length()
			and full_text[index + 1] in ["[", "]"]
		):
			result += full_text.substr(index, 2)
			index += 2
			continue
		if full_text[index] != "[":
			result += full_text[index]
			index += 1
			continue

		var tag_end: int = _find_tag_end(full_text, index + 1)
		if tag_end == -1:
			result += full_text[index]
			index += 1
			continue
		var raw_tag: String = full_text.substr(index, tag_end - index + 1)
		var tag_info: Dictionary = _get_tag_info(raw_tag)
		var tag_name: String = str(tag_info.get("name", ""))
		var is_closing: bool = bool(tag_info.get("is_closing", false))
		if tag_name == "color" and not in_noparse:
			index = tag_end + 1
			continue

		result += raw_tag
		if tag_name == "noparse":
			in_noparse = not is_closing
		index = tag_end + 1
	return result


static func _find_tag_end(full_text: String, start_index: int) -> int:
	var index: int = start_index
	while index < full_text.length():
		if (
			full_text[index] == "\\"
			and index + 1 < full_text.length()
			and full_text[index + 1] in ["[", "]"]
		):
			index += 2
			continue
		if full_text[index] == "]":
			return index
		index += 1
	return -1



## Toggles a tag on a raw text string given a selection range.
## Returns a Dictionary with keys: "new_text", "selection_start", "selection_end".
static func toggle_tag(
	full_text: String,
	has_selection: bool,
	sel_start: int,
	selected_length: int,
	encase: String
) -> Dictionary:
	var open_tag: String = "[" + encase + "]"
	var target_info: Dictionary = _get_tag_info(open_tag)
	var close_tag: String = "[/" + str(target_info.get("name", encase)) + "]"

	# If the raw selection length accidentally swallowed a trailing closing tag, trim it
	var selected_text: String = full_text.substr(sel_start, selected_length)
	if has_selection and selected_text.ends_with(close_tag) and not selected_text.begins_with(open_tag):
		selected_length -= close_tag.length()
		selected_text = full_text.substr(sel_start, selected_length)

	var sel_end: int = sel_start + selected_length

	var result: Dictionary

	if not has_selection:
		result = _toggle_tag_at_caret(full_text, sel_start, open_tag, close_tag)
	else:
		result = _toggle_selection_by_plain_state(full_text, sel_start, sel_end, open_tag)

	return result


## Wraps or unwraps selected line ranges in [ul] list tags.
## Returns a Dictionary with keys: "new_text", "selection_start", "selection_end".
static func add_list_layer(
	full_text: String,
	has_selection: bool,
	sel_start: int,
	sel_end: int
) -> Dictionary:
	var open_tag: String = "[ul]"
	var close_tag: String = "[/ul]"

	if not has_selection:
		var line_start: int = full_text.rfind("\n", max(0, sel_start - 1))
		line_start = 0 if line_start == -1 else line_start + 1
		var line_end: int = full_text.find("\n", sel_start)
		line_end = full_text.length() if line_end == -1 else line_end
		sel_start = line_start
		sel_end = line_end
	else:
		var line_start: int = full_text.rfind("\n", max(0, sel_start - 1))
		sel_start = 0 if line_start == -1 else line_start + 1

		var line_end: int = full_text.find("\n", sel_end)
		sel_end = full_text.length() if line_end == -1 else line_end

	# Check if already wrapped in [ul] adjacent to expanding line bounds
	var has_open_before: bool = (
		sel_start >= open_tag.length() + 1
		and full_text.substr(sel_start - open_tag.length() - 1, open_tag.length() + 1) == open_tag + "\n"
	)
	var has_close_after: bool = (
		sel_end + close_tag.length() + 1 <= full_text.length()
		and full_text.substr(sel_end, close_tag.length() + 1) == "\n" + close_tag
	)

	if has_open_before and has_close_after:
		var new_text: String = full_text.erase(sel_end, close_tag.length() + 1)
		new_text = new_text.erase(sel_start - open_tag.length() - 1, open_tag.length() + 1)
		var new_start: int = sel_start - open_tag.length() - 1
		return {
			"new_text": new_text,
			"selection_start": new_start,
			"selection_end": new_start + (sel_end - sel_start)
		}

	# Insert list wrapper around target range
	var result: String = full_text.insert(sel_end, "\n" + close_tag)
	result = result.insert(sel_start, open_tag + "\n")
	var new_sel_start: int = sel_start + open_tag.length() + 1

	return {
		"new_text": result,
		"selection_start": new_sel_start,
		"selection_end": new_sel_start + (sel_end - sel_start)
	}


## Checks whether index character position falls inside an unclosed tag.
## Ignores escaped brackets (\x5b and \x5d).
static func within_tag(index: int, text: String, element: String) -> bool:
	var open_tag: String = "[" + element + "]"
	var close_tag: String = "[/" + element + "]"

	var i: int = index - 1
	while i >= 0:
		if text[i] == "]" and (i == 0 or text[i - 1] != "\\"):
			var close_start: int = i - close_tag.length() + 1
			if close_start >= 0 and text.substr(close_start, close_tag.length()) == close_tag:
				return false

			var open_start: int = i - open_tag.length() + 1
			if open_start >= 0 and text.substr(open_start, open_tag.length()) == open_tag:
				return true
		i -= 1

	return false


static func _toggle_tag_at_caret(
	full_text: String,
	caret_pos: int,
	open_tag: String,
	close_tag: String
) -> Dictionary:
	var parsed: Dictionary = _parse_bbcode_units(full_text)
	var units: Array[Dictionary] = parsed["units"]
	var current_stack: Array[Dictionary] = _get_stack_at_raw_index(caret_pos, units, parsed["final_stack"])
	var is_within: bool = false
	for tag in current_stack:
		if tag["open_tag"] == open_tag:
			is_within = true
			break

	var insert_text: String = ""
	var caret_offset: int = 0
	if is_within:
		var retained_stack: Array[Dictionary] = []
		for tag in current_stack:
			if tag["open_tag"] != open_tag:
				retained_stack.append(tag)

		for tag_index in range(current_stack.size() - 1, -1, -1):
			insert_text += str(current_stack[tag_index]["close_tag"])
		for tag in retained_stack:
			insert_text += str(tag["open_tag"])
		caret_offset = insert_text.length()
		for tag_index in range(retained_stack.size() - 1, -1, -1):
			insert_text += str(retained_stack[tag_index]["close_tag"])
		for tag in current_stack:
			insert_text += str(tag["open_tag"])
	else:
		insert_text = open_tag
		caret_offset = open_tag.length()
		insert_text += close_tag

	var new_text: String = full_text.insert(caret_pos, insert_text)
	var caret: int = caret_pos + caret_offset

	return {
		"new_text": new_text,
		"selection_start": caret,
		"selection_end": caret
	}


static func _toggle_selection_by_plain_state(
	full_text: String,
	raw_start: int,
	raw_end: int,
	open_tag: String
) -> Dictionary:
	var parsed: Dictionary = _parse_bbcode_units(full_text)
	var plain_units: Array[Dictionary] = parsed["units"]
	var plain_start: int = _raw_index_to_plain_index(raw_start, plain_units)
	var plain_end: int = _raw_index_to_plain_index(raw_end, plain_units)
	plain_start = clampi(plain_start, 0, plain_units.size())
	plain_end = clampi(plain_end, plain_start, plain_units.size())

	var target_info: Dictionary = _get_tag_info(open_tag)
	var target_name: String = str(target_info.get("name", ""))
	var remove_tag: bool = plain_end > plain_start
	for plain_idx in range(plain_start, plain_end):
		var found_target: bool = false
		for tag in plain_units[plain_idx]["stack"]:
			if tag["open_tag"] == open_tag:
				found_target = true
				break
		if not found_target:
			remove_tag = false
			break

	var next_tag_id: int = int(parsed["next_tag_id"])
	var synthetic_tag: Dictionary = {
		"id": next_tag_id,
		"name": target_name,
		"open_tag": open_tag,
		"close_tag": "[/" + target_name + "]"
	}
	var result_text: String = ""
	var active_stack: Array[Dictionary] = []
	var selection_start: int = 0
	var selection_end: int = 0

	for plain_idx in range(plain_units.size()):
		var unit: Dictionary = plain_units[plain_idx]
		var desired_stack: Array[Dictionary] = unit["stack"].duplicate()
		if plain_idx >= plain_start and plain_idx < plain_end:
			if remove_tag:
				for tag_idx in range(desired_stack.size() - 1, -1, -1):
					if desired_stack[tag_idx]["open_tag"] == open_tag:
						desired_stack.remove_at(tag_idx)
			elif target_name == "font_size":
				# A size change replaces active sizes rather than nesting overrides.
				for tag_idx in range(desired_stack.size() - 1, -1, -1):
					if desired_stack[tag_idx]["name"] == target_name:
						desired_stack.remove_at(tag_idx)
				desired_stack.append(synthetic_tag)
			else:
				var has_target: bool = false
				for tag in desired_stack:
					if tag["open_tag"] == open_tag:
						has_target = true
						break
				if not has_target:
					desired_stack.append(synthetic_tag)

		var common_count: int = 0
		while (
			common_count < active_stack.size()
			and common_count < desired_stack.size()
			and active_stack[common_count]["id"] == desired_stack[common_count]["id"]
		):
			common_count += 1

		for tag_idx in range(active_stack.size() - 1, common_count - 1, -1):
			result_text += str(active_stack[tag_idx]["close_tag"])
		for tag_idx in range(common_count, desired_stack.size()):
			result_text += str(desired_stack[tag_idx]["open_tag"])

		active_stack = desired_stack
		result_text += str(unit["prefix_markup"])
		if plain_idx == plain_start:
			selection_start = result_text.length()
		result_text += str(unit["raw_text"])
		if plain_idx == plain_end - 1:
			selection_end = result_text.length()

	result_text += str(parsed["trailing_markup"])
	for tag_idx in range(active_stack.size() - 1, -1, -1):
		result_text += str(active_stack[tag_idx]["close_tag"])

	return {
		"new_text": result_text,
		"selection_start": selection_start,
		"selection_end": selection_end
	}


static func _parse_bbcode_units(full_text: String) -> Dictionary:
	var units: Array[Dictionary] = []
	var tag_stack: Array[Dictionary] = []
	var pending_markup: String = ""
	var next_tag_id: int = 0
	var i: int = 0

	while i < full_text.length():
		var ch: String = full_text[i]
		if ch == "\\" and i + 1 < full_text.length() and full_text[i + 1] in ["[", "]"]:
			units.append({
				"raw_index": i + 1,
				"raw_text": full_text.substr(i, 2),
				"prefix_markup": pending_markup,
				"stack": tag_stack.duplicate()
			})
			pending_markup = ""
			i += 2
			continue

		if ch == "[":
			var tag_end: int = full_text.find("]", i + 1)
			if tag_end != -1:
				var raw_tag: String = full_text.substr(i, tag_end - i + 1)
				var tag_info: Dictionary = _get_tag_info(raw_tag)
				if not tag_info.is_empty():
					var tag_name: String = str(tag_info["name"])
					if bool(tag_info["is_closing"]):
						var matching_index: int = -1
						for tag_idx in range(tag_stack.size() - 1, -1, -1):
							if tag_stack[tag_idx]["name"] == tag_name:
								matching_index = tag_idx
								break
						if matching_index != -1:
							tag_stack.remove_at(matching_index)
					elif tag_name in ["br", "hr", "lb", "rb"]:
						pending_markup += raw_tag
					else:
						tag_stack.append({
							"id": next_tag_id,
							"name": tag_name,
							"open_tag": raw_tag,
							"close_tag": "[/" + tag_name + "]"
						})
						next_tag_id += 1
					i = tag_end + 1
					continue
				pending_markup += raw_tag
				i = tag_end + 1
				continue

		units.append({
			"raw_index": i,
			"raw_text": ch,
			"prefix_markup": pending_markup,
			"stack": tag_stack.duplicate()
		})
		pending_markup = ""
		i += 1

	return {
		"units": units,
		"final_stack": tag_stack,
		"trailing_markup": pending_markup,
		"next_tag_id": next_tag_id
	}


static func _get_tag_info(raw_tag: String) -> Dictionary:
	if raw_tag.length() < 3 or not raw_tag.begins_with("[") or not raw_tag.ends_with("]"):
		return {}

	var body: String = raw_tag.substr(1, raw_tag.length() - 2)
	var is_closing: bool = body.begins_with("/")
	if is_closing:
		body = body.substr(1)

	var name_end: int = body.length()
	for delimiter in ["=", " ", "\t", "\n"]:
		var delimiter_index: int = body.find(delimiter)
		if delimiter_index != -1:
			name_end = min(name_end, delimiter_index)

	var tag_name: String = body.substr(0, name_end)
	if tag_name.is_empty():
		return {}
	var attributes: String = body.substr(name_end)
	if is_closing and not attributes.is_empty():
		return {}
	if not is_closing and not attributes.is_empty() and not attributes.contains("="):
		return {}

	for char_idx in range(tag_name.length()):
		var code: int = tag_name.unicode_at(char_idx)
		var valid_char: bool = (
			(code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
			or (code >= 48 and code <= 57)
			or code == 95
			or code == 45
		)
		if not valid_char:
			return {}

	return {
		"name": tag_name.to_lower(),
		"is_closing": is_closing
	}


static func _get_stack_at_raw_index(
	raw_idx: int,
	units: Array[Dictionary],
	final_stack: Array[Dictionary]
) -> Array[Dictionary]:
	for unit in units:
		if int(unit["raw_index"]) >= raw_idx:
			return unit["stack"].duplicate()
	return final_stack.duplicate()


static func _raw_index_to_plain_index(raw_idx: int, plain_units: Array[Dictionary]) -> int:
	var plain_idx: int = 0
	for unit in plain_units:
		if int(unit["raw_index"]) >= raw_idx:
			break
		plain_idx += 1
	return plain_idx
