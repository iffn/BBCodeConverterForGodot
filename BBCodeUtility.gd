class_name BBCodeUtility
extends RefCounted

## Utility class providing stateless BBCode string manipulation and tag logic.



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
	var close_tag: String = "[/" + encase + "]"

	# If the raw selection length accidentally swallowed a trailing closing tag, trim it
	var selected_text: String = full_text.substr(sel_start, selected_length)
	if has_selection and selected_text.ends_with(close_tag) and not selected_text.begins_with(open_tag):
		selected_length -= close_tag.length()
		selected_text = full_text.substr(sel_start, selected_length)

	var sel_end: int = sel_start + selected_length

	var result: Dictionary

	if not has_selection:
		result = _toggle_tag_at_caret(full_text, sel_start, encase, open_tag, close_tag)
	else:
		result = _toggle_selection_by_plain_state(full_text, sel_start, sel_end, open_tag, close_tag)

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
	encase: String,
	open_tag: String,
	close_tag: String
) -> Dictionary:
	var is_within: bool = within_tag(caret_pos, full_text, encase)
	var insert_text: String = close_tag + open_tag if is_within else open_tag + close_tag
	var new_text: String = full_text.insert(caret_pos, insert_text)
	var first_tag: String = close_tag if is_within else open_tag
	var caret: int = caret_pos + first_tag.length()

	return {
		"new_text": new_text,
		"selection_start": caret,
		"selection_end": caret
	}


static func _toggle_selection_by_plain_state(
	full_text: String,
	raw_start: int,
	raw_end: int,
	open_tag: String,
	close_tag: String
) -> Dictionary:
	var plain_units: Array = []
	var original_active: Array = []
	var tag_active: bool = false
	var i: int = 0

	while i < full_text.length():
		var ch: String = full_text[i]

		if ch == "\\" and i + 1 < full_text.length() and full_text[i + 1] in ["[", "]"]:
			plain_units.append({
				"raw_index": i,
				"raw_text": full_text.substr(i, 2)
			})
			original_active.append(tag_active)
			i += 2
			continue

		if ch == "[":
			var tag_end: int = full_text.find("]", i + 1)
			if tag_end != -1:
				var raw_tag: String = full_text.substr(i, tag_end - i + 1)
				if raw_tag == open_tag:
					tag_active = true
				elif raw_tag == close_tag:
					tag_active = false
				i = tag_end + 1
				continue

		plain_units.append({
			"raw_index": i,
			"raw_text": ch
		})
		original_active.append(tag_active)
		i += 1

	var plain_start: int = _raw_index_to_plain_index(raw_start, plain_units)
	var plain_end: int = _raw_index_to_plain_index(raw_end, plain_units)
	plain_start = clampi(plain_start, 0, plain_units.size())
	plain_end = clampi(plain_end, plain_start, plain_units.size())

	var remove_tag: bool = plain_end > plain_start
	if remove_tag:
		for plain_idx in range(plain_start, plain_end):
			if not original_active[plain_idx]:
				remove_tag = false
				break

	var desired_active: Array = []
	for plain_idx in range(plain_units.size()):
		var desired: bool = bool(original_active[plain_idx])
		if plain_idx >= plain_start and plain_idx < plain_end:
			desired = not remove_tag
		desired_active.append(desired)

	var result_text: String = ""
	var target_active: bool = false
	var plain_idx: int = 0
	var selection_start: int = plain_start
	var selection_end: int = plain_end
	var found_selection_start: bool = false
	var found_selection_end: bool = false
	i = 0

	while i < full_text.length():
		var ch: String = full_text[i]

		if ch == "\\" and i + 1 < full_text.length() and full_text[i + 1] in ["[", "]"]:
			if plain_idx < plain_units.size():
				while target_active != bool(desired_active[plain_idx]):
					if bool(desired_active[plain_idx]):
						result_text += open_tag
						target_active = true
					else:
						result_text += close_tag
						target_active = false

			if plain_idx == plain_start:
				selection_start = result_text.length()
				found_selection_start = true

			result_text += full_text.substr(i, 2)
			plain_idx += 1

			if plain_idx == plain_end:
				selection_end = result_text.length()
				found_selection_end = true
			i += 2
			continue

		if ch == "[":
			var tag_end: int = full_text.find("]", i + 1)
			if tag_end != -1:
				var raw_tag: String = full_text.substr(i, tag_end - i + 1)
				if raw_tag == open_tag or raw_tag == close_tag:
					i = tag_end + 1
					continue
				result_text += raw_tag
				i = tag_end + 1
				continue

		if plain_idx < plain_units.size():
			while target_active != bool(desired_active[plain_idx]):
				if bool(desired_active[plain_idx]):
					result_text += open_tag
					target_active = true
				else:
					result_text += close_tag
					target_active = false

			if plain_idx == plain_start:
				selection_start = result_text.length()
				found_selection_start = true

			result_text += ch
			plain_idx += 1

			if plain_idx == plain_end:
				selection_end = result_text.length()
				found_selection_end = true
		i += 1

	if target_active:
		result_text += close_tag

	if not found_selection_start:
		selection_start = result_text.length()
	if not found_selection_end:
		selection_end = selection_start

	return {
		"new_text": result_text,
		"selection_start": clampi(selection_start, 0, result_text.length()),
		"selection_end": clampi(selection_end, 0, result_text.length())
	}


static func _raw_index_to_plain_index(raw_idx: int, plain_units: Array) -> int:
	var plain_idx: int = 0
	for unit in plain_units:
		if int(unit["raw_index"]) >= raw_idx:
			break
		plain_idx += 1
	return plain_idx


static func _strip_edge_tags(
	full_text: String,
	sel_start: int,
	selected_text: String,
	open_tag: String,
	close_tag: String
) -> Dictionary:
	var stripped: String = selected_text.substr(
		open_tag.length(),
		selected_text.length() - open_tag.length() - close_tag.length()
	)
	var new_text: String = full_text.erase(sel_start, selected_text.length()).insert(sel_start, stripped)

	return {
		"new_text": new_text,
		"selection_start": sel_start,
		"selection_end": sel_start + stripped.length()
	}


static func _strip_adjacent_tags(
	full_text: String,
	sel_start: int,
	sel_end: int,
	selected_length: int,
	open_tag: String,
	close_tag: String
) -> Dictionary:
	var new_text: String = full_text.erase(sel_end, close_tag.length()).erase(sel_start - open_tag.length(), open_tag.length())
	var new_start: int = sel_start - open_tag.length()

	return {
		"new_text": new_text,
		"selection_start": new_start,
		"selection_end": new_start + selected_length
	}


static func _strip_inner_and_wrap(
	full_text: String,
	sel_start: int,
	selected_text: String,
	_encase: String,
	open_tag: String,
	close_tag: String
) -> Dictionary:
	var inner_stripped: String = selected_text.replace(open_tag, "").replace(close_tag, "")
	var wrapped: String = open_tag + inner_stripped + close_tag
	var new_text: String = full_text.erase(sel_start, selected_text.length()).insert(sel_start, wrapped)
	var inner_start: int = sel_start + open_tag.length()

	return {
		"new_text": new_text,
		"selection_start": inner_start,
		"selection_end": inner_start + inner_stripped.length()
	}


static func _close_and_reopen_around(
	full_text: String,
	sel_start: int,
	selected_text: String,
	encase: String,
	open_tag: String,
	close_tag: String
) -> Dictionary:
	var is_inside: bool = within_tag(sel_start, full_text, encase)
	var modified_text: String = (
		close_tag + selected_text + open_tag
		if is_inside
		else open_tag + selected_text + close_tag
	)
	var new_text: String = full_text.erase(sel_start, selected_text.length()).insert(sel_start, modified_text)
	var lead_tag: String = close_tag if is_inside else open_tag
	var final_start: int = sel_start + lead_tag.length()

	return {
		"new_text": new_text,
		"selection_start": final_start,
		"selection_end": final_start + selected_text.length()
	}
