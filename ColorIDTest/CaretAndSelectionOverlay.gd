class_name CaretAndSelectionOverlay
extends Control

signal selection_changed

const MASK_BLACK := "#000000"
const MASK_BLUE := "#0000FF"
const MASK_RED := "#FF0000"
const MASK_PURPLE := "#FF00FF"

## ============================================================================
## * Manages caret positioning and text selection states
## * Handles mouse clicks, dragging, and keyboard navigation (arrows/shifts)
## * Updates visual overlays for text selections and the active cursor
## * Relies on HitTestViewport to translate pixel coordinates to character indices
## ============================================================================

@export var visible_label: RichTextLabel
@export var mask_label: RichTextLabel
@export var hit_test_viewport: HitTestViewport

var text_buffer: TextBuffer

# Caret and Selection state
var caret_index: int = 0
var selection_anchor: int = -1
var preferred_x: float = -1.0

var _is_dragging: bool = false
var _word_character_regex: RegEx
var _caret_marker_after_caret: bool = false


func _ready() -> void:
	focus_mode = FOCUS_ALL
	if mask_label:
		mask_label.add_theme_color_override("default_color", Color.BLACK)


func setup(buffer: TextBuffer) -> void:
	text_buffer = buffer
	_update_mask_text()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			grab_focus()
			var idx: int = hit_test_viewport.get_plain_index_at_position(event.position, true)
			if idx != -1:
				preferred_x = event.position.x
				set_caret_index(idx)
				if event.shift_pressed and selection_anchor == -1:
					selection_anchor = caret_index
				elif not event.shift_pressed:
					selection_anchor = -1
				_update_mask_text()
				_is_dragging = true
		else:
			_is_dragging = false
			_update_mask_text()

	elif event is InputEventMouseMotion and _is_dragging:
		var idx: int = hit_test_viewport.get_plain_index_at_position(event.position)
		if idx != -1:
			if selection_anchor == -1:
				selection_anchor = caret_index
			set_caret_index(idx)

	elif event is InputEventKey and event.pressed:
		_handle_navigation_keys(event)


func _handle_navigation_keys(event: InputEventKey) -> void:
	var word_modifier: bool = event.ctrl_pressed or event.meta_pressed
	if word_modifier and event.keycode == KEY_A:
		_select_all_text()
		accept_event()
	elif event.keycode == KEY_LEFT:
		_move_caret_horizontally(-1, word_modifier, event.shift_pressed)
		accept_event()
	elif event.keycode == KEY_RIGHT:
		_move_caret_horizontally(1, word_modifier, event.shift_pressed)
		accept_event()
	elif event.keycode == KEY_HOME:
		_move_caret_to_line_boundary(false, event.shift_pressed)
		accept_event()
	elif event.keycode == KEY_END:
		_move_caret_to_line_boundary(true, event.shift_pressed)
		accept_event()
	elif event.keycode == KEY_UP:
		_handle_selection_anchor(event.shift_pressed)
		_move_caret_vertical(-1)
		accept_event()

	elif event.keycode == KEY_DOWN:
		_handle_selection_anchor(event.shift_pressed)
		_move_caret_vertical(1)
		accept_event()


func _select_all_text() -> void:
	if not text_buffer:
		return
	selection_anchor = 0
	set_caret_index(text_buffer.plain_text.length())
	_reset_preferred_x()


func _move_caret_horizontally(direction: int, by_word: bool, shift_pressed: bool) -> void:
	if not text_buffer:
		return

	var selection: Vector2i = get_selection_range()
	var target_index: int
	if not shift_pressed and selection.x != selection.y:
		target_index = selection.x if direction < 0 else selection.y
		selection_anchor = -1
	elif by_word:
		_handle_selection_anchor(shift_pressed)
		target_index = _get_word_boundary(caret_index, direction)
	else:
		_handle_selection_anchor(shift_pressed)
		target_index = clampi(caret_index + direction, 0, text_buffer.plain_text.length())

	set_caret_index(target_index)
	_reset_preferred_x()


func _get_word_boundary(from_index: int, direction: int) -> int:
	var text: String = text_buffer.plain_text
	var index: int = from_index
	if direction < 0:
		while index > 0 and not _is_word_character(text.substr(index - 1, 1)):
			index -= 1
		while index > 0 and _is_word_character(text.substr(index - 1, 1)):
			index -= 1
	else:
		while index < text.length() and _is_word_character(text.substr(index, 1)):
			index += 1
		while index < text.length() and not _is_word_character(text.substr(index, 1)):
			index += 1
	return index


func _is_word_character(character: String) -> bool:
	if _word_character_regex == null:
		_word_character_regex = RegEx.new()
		var compile_error: Error = _word_character_regex.compile("^[\\p{L}\\p{N}_]$")
		if compile_error != OK:
			push_error("Failed to compile word-character expression: %s" % compile_error)
			return false
	return _word_character_regex.search(character) != null


func _move_caret_to_line_boundary(to_end: bool, shift_pressed: bool) -> void:
	if not text_buffer:
		return

	_handle_selection_anchor(shift_pressed)
	var text: String = text_buffer.plain_text
	var target_index: int
	if to_end:
		var line_end: int = text.find("\n", caret_index)
		target_index = text.length() if line_end == -1 else line_end
	elif caret_index == 0:
		target_index = 0
	else:
		var previous_line_end: int = text.rfind("\n", caret_index - 1)
		target_index = 0 if previous_line_end == -1 else previous_line_end + 1

	set_caret_index(target_index)
	_reset_preferred_x()


func _move_caret_vertical(direction: int) -> void:
	if not hit_test_viewport or not text_buffer or not mask_label:
		return

	await RenderingServer.frame_post_draw
	var marker_viewport: Viewport = mask_label.get_viewport()
	if not marker_viewport:
		return
	var marker_texture: ViewportTexture = marker_viewport.get_texture()
	if not marker_texture:
		return
	var marker_image: Image = marker_texture.get_image()
	if not marker_image:
		return

	var marker_bounds: Rect2i = _find_caret_marker_bounds(marker_image)
	if marker_bounds.size.x <= 0 or marker_bounds.size.y <= 0:
		return

	var caret_edge_x: float
	if _caret_marker_after_caret:
		caret_edge_x = float(marker_bounds.position.x)
	else:
		caret_edge_x = float(marker_bounds.end.x - 1)

	if preferred_x < 0.0:
		preferred_x = caret_edge_x

	var viewport_texture: ViewportTexture = hit_test_viewport.get_texture()
	if not viewport_texture:
		return
	var image: Image = viewport_texture.get_image()
	if not image:
		return

	var target_idx: int = hit_test_viewport.get_index_on_adjacent_line_from_image(
		Vector2(preferred_x, marker_bounds.position.y + marker_bounds.size.y * 0.5),
		direction,
		image
	)
	if target_idx != -1:
		caret_index = target_idx
		_update_mask_text()


func _find_caret_marker_bounds(image: Image) -> Rect2i:
	var min_x: int = image.get_width()
	var min_y: int = image.get_height()
	var max_x: int = -1
	var max_y: int = -1

	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var pixel: Color = image.get_pixel(x, y)
			if pixel.r > 0.7 and pixel.g < 0.25:
				min_x = min(min_x, x)
				min_y = min(min_y, y)
				max_x = max(max_x, x)
				max_y = max(max_y, y)

	if max_x < min_x or max_y < min_y:
		return Rect2i()
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


func _handle_selection_anchor(shift_pressed: bool) -> void:
	if shift_pressed and selection_anchor == -1:
		selection_anchor = caret_index
	elif not shift_pressed:
		selection_anchor = -1


func _reset_preferred_x() -> void:
	preferred_x = -1.0


func set_caret_index(idx: int) -> void:
	caret_index = clampi(idx, 0, text_buffer.plain_text.length() if text_buffer else 0)
	_update_mask_text()


func get_selection_range() -> Vector2i:
	if selection_anchor == -1 or selection_anchor == caret_index:
		return Vector2i(caret_index, caret_index)
	return Vector2i(min(selection_anchor, caret_index), max(selection_anchor, caret_index))


func has_selection() -> bool:
	var sel := get_selection_range()
	return sel.x != sel.y


func clear_selection() -> void:
	selection_anchor = -1
	_update_mask_text()


func _update_mask_text() -> void:
	if not mask_label or not text_buffer:
		return

	var full_text: String = text_buffer.plain_text
	var sel_range: Vector2i = get_selection_range()
	var start_idx: int = sel_range.x
	var end_idx: int = sel_range.y
	var mask_colors: Array[String] = []
	mask_colors.resize(full_text.length())
	mask_colors.fill(MASK_BLACK)
	var marker_before_index: int = -1
	var marker_after_index: int = -1
	var caret_at_start: bool = (selection_anchor != -1 and caret_index < selection_anchor)
	var draw_caret: bool = has_focus()

	if not has_selection():
		if full_text.is_empty():
			_set_caret_marker_after(true)
			if draw_caret:
				mask_label.text = (
					BBCodeUtility.strip_color_tags(text_buffer.raw_text)
					+ _mask_segment(" ", MASK_RED)
				)
				selection_changed.emit()
				return
		elif caret_index == 0:
			_set_caret_marker_after(true)
			if draw_caret:
				if full_text.substr(0, 1) == "\n":
					marker_before_index = 0
				else:
					mask_colors[0] = MASK_RED
		elif full_text.substr(caret_index - 1, 1) == "\n":
			_set_caret_marker_after(true)
			if draw_caret:
				marker_after_index = caret_index - 1
		else:
			_set_caret_marker_after(false)
			if draw_caret:
				mask_colors[caret_index - 1] = MASK_RED

	elif caret_at_start:
		_set_caret_marker_after(true)
		for plain_idx in range(start_idx, end_idx):
			mask_colors[plain_idx] = MASK_BLUE
		if draw_caret:
			if full_text.substr(start_idx, 1) == "\n":
				marker_before_index = start_idx
			else:
				mask_colors[start_idx] = MASK_PURPLE

	else:
		for plain_idx in range(start_idx, end_idx):
			mask_colors[plain_idx] = MASK_BLUE
		if draw_caret and full_text.substr(end_idx - 1, 1) == "\n":
			_set_caret_marker_after(true)
			marker_after_index = end_idx - 1
		else:
			_set_caret_marker_after(false)
			if draw_caret:
				mask_colors[end_idx - 1] = MASK_PURPLE

	mask_label.text = _colorize_mask_markup(
		BBCodeUtility.strip_color_tags(text_buffer.raw_text),
		mask_colors,
		marker_before_index,
		marker_after_index
	)
	selection_changed.emit()


func _colorize_mask_markup(
	raw_markup: String,
	mask_colors: Array[String],
	marker_before_index: int,
	marker_after_index: int
) -> String:
	var result: String = ""
	var plain_idx: int = 0
	var index: int = 0
	var in_tag: bool = false
	while index < raw_markup.length():
		var ch: String = raw_markup[index]
		if ch == "\\" and index + 1 < raw_markup.length() and raw_markup[index + 1] in ["[", "]"]:
			var escaped_bracket: String = raw_markup.substr(index, 2)
			if in_tag:
				result += escaped_bracket
			else:
				if plain_idx == marker_before_index:
					result += _mask_segment(" ", MASK_RED)
				if mask_colors[plain_idx] == MASK_BLACK:
					result += escaped_bracket
				else:
					result += _mask_segment(escaped_bracket, mask_colors[plain_idx])
				if plain_idx == marker_after_index:
					result += _mask_segment(" ", MASK_RED)
				plain_idx += 1
			index += 2
			continue

		if ch == "[":
			in_tag = true
			result += ch
		elif ch == "]":
			in_tag = false
			result += ch
		elif in_tag:
			result += ch
		else:
			if plain_idx == marker_before_index:
				result += _mask_segment(" ", MASK_RED)
			if mask_colors[plain_idx] == MASK_BLACK:
				result += ch
			else:
				result += _mask_segment(ch, mask_colors[plain_idx])
			if plain_idx == marker_after_index:
				result += _mask_segment(" ", MASK_RED)
			plain_idx += 1
		index += 1
	return result


func _mask_segment(value: String, color: String) -> String:
	if value.is_empty():
		return ""
	return "[color=%s][bgcolor=%s]%s[/bgcolor][/color]" % [color, color, value]


func _set_caret_marker_after(marker_after_caret: bool) -> void:
	_caret_marker_after_caret = marker_after_caret
	var overlay_material: ShaderMaterial = material as ShaderMaterial
	if overlay_material:
		overlay_material.set_shader_parameter("caret_marker_after_caret", marker_after_caret)
