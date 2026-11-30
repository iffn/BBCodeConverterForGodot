class_name RichTextEditor
extends Control

## ============================================================================
## * Acts as the main controller for the rich text editor component
## * Coordinates the TextBuffer, HitTestViewport, and CaretAndSelectionOverlay
## * Handles user input, keyboard shortcuts, formatting hotkeys, and text edits
## * Manages synchronization between text state changes and UI rendering
## ============================================================================

@export var visible_label: RichTextLabel
@export var hit_test_viewport: HitTestViewport
@export var overlay: CaretAndSelectionOverlay
@export var scroll_bar: VScrollBar
@export var font_size_input: LineEdit

var text_buffer: TextBuffer

const DEFAULT_FONT_SIZE: int = 16
const MIN_FONT_SIZE: int = 1
const MAX_FONT_SIZE: int = 512
const MAX_HISTORY_STEPS: int = 100

var _undo_history: Array[Dictionary] = []
var _redo_history: Array[Dictionary] = []


func _ready() -> void:
	text_buffer = TextBuffer.new()

	if font_size_input:
		font_size_input.text_submitted.connect(_on_font_size_submitted)
		font_size_input.focus_exited.connect(_on_font_size_focus_exited)

	if hit_test_viewport:
		hit_test_viewport.setup(text_buffer)

	if overlay:
		overlay.selection_changed.connect(_on_overlay_selection_changed)
		overlay.setup(text_buffer)

	if scroll_bar:
		scroll_bar.value_changed.connect(_on_scroll_changed)

	if visible_label:
		text_buffer.set_raw_text(visible_label.text)

	text_buffer.text_changed.connect(_on_buffer_text_changed)
	_refresh_font_size_input()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed) or not overlay:
		return

	var key_event := event as InputEventKey
	var ctrl: bool = key_event.ctrl_pressed or key_event.meta_pressed

	if ctrl and key_event.keycode == KEY_C:
		_copy_selection_to_clipboard()
		get_viewport().set_input_as_handled()
		return
	elif ctrl and key_event.keycode == KEY_V:
		_paste_from_clipboard(key_event.shift_pressed)
		get_viewport().set_input_as_handled()
		return

	if ctrl and key_event.keycode == KEY_Z:
		if key_event.shift_pressed:
			redo()
		else:
			undo()
		get_viewport().set_input_as_handled()
		return
	elif ctrl and key_event.keycode == KEY_Y:
		redo()
		get_viewport().set_input_as_handled()
		return

	# 1. Formatting Hotkeys
	if ctrl:
		match key_event.keycode:
			KEY_B:
				apply_tag_to_selection("b")
				get_viewport().set_input_as_handled()
				return
			KEY_I:
				apply_tag_to_selection("i")
				get_viewport().set_input_as_handled()
				return
			KEY_U:
				apply_tag_to_selection("u")
				get_viewport().set_input_as_handled()
				return
			KEY_S:
				apply_tag_to_selection("s")
				get_viewport().set_input_as_handled()
				return
			KEY_L:
				add_list_layer()
				get_viewport().set_input_as_handled()
				return

	# 2. Backspace & Delete
	if key_event.keycode == KEY_BACKSPACE:
		_handle_backspace()
		get_viewport().set_input_as_handled()
		return
	elif key_event.keycode == KEY_DELETE:
		_handle_delete()
		get_viewport().set_input_as_handled()
		return

	# 3. Enter / Return Key
	elif key_event.keycode == KEY_ENTER or key_event.keycode == KEY_KP_ENTER:
		_handle_text_input("\n")
		get_viewport().set_input_as_handled()
		return

	# 4. Printable Character Input
	if key_event.unicode > 31 and not ctrl:
		_handle_text_input(String.chr(key_event.unicode))
		get_viewport().set_input_as_handled()


func _handle_text_input(text_to_insert: String, inserted_plain_length: int = -1) -> void:
	var history_state: Dictionary = _capture_history_state()
	var sel: Vector2i = overlay.get_selection_range()
	var insert_idx: int = overlay.caret_index

	if sel.x != sel.y:
		text_buffer.delete_plain_range(sel.x, sel.y)
		insert_idx = sel.x
		overlay.clear_selection()

	text_buffer.insert_text_at_plain_index(insert_idx, text_to_insert)
	if inserted_plain_length < 0:
		inserted_plain_length = text_to_insert.length()
	overlay.set_caret_index(insert_idx + inserted_plain_length)
	_commit_history_action(history_state)


func _handle_backspace() -> void:
	var history_state: Dictionary = _capture_history_state()
	var sel: Vector2i = overlay.get_selection_range()

	if sel.x != sel.y:
		text_buffer.delete_plain_range(sel.x, sel.y)
		overlay.set_caret_index(sel.x)
		overlay.clear_selection()
	elif overlay.caret_index > 0:
		var target_idx: int = overlay.caret_index - 1
		text_buffer.delete_plain_range(target_idx, overlay.caret_index)
		overlay.set_caret_index(target_idx)
	_commit_history_action(history_state)


func _handle_delete() -> void:
	var history_state: Dictionary = _capture_history_state()
	var sel: Vector2i = overlay.get_selection_range()

	if sel.x != sel.y:
		text_buffer.delete_plain_range(sel.x, sel.y)
		overlay.set_caret_index(sel.x)
		overlay.clear_selection()
	elif overlay.caret_index < text_buffer.plain_text.length():
		text_buffer.delete_plain_range(overlay.caret_index, overlay.caret_index + 1)
	_commit_history_action(history_state)


func apply_tag_to_selection(tag_name: String) -> void:
	if not overlay or not text_buffer:
		return

	var history_state: Dictionary = _capture_history_state()
	var sel: Vector2i = overlay.get_selection_range()
	var new_sel: Vector2i = text_buffer.toggle_tag_on_range(sel.x, sel.y, tag_name)

	_apply_new_selection(new_sel)
	_commit_history_action(history_state)


func apply_font_size(font_size: int) -> void:
	if not overlay or not text_buffer:
		return
	if font_size < MIN_FONT_SIZE or font_size > MAX_FONT_SIZE:
		push_warning("Font size must be between %d and %d." % [MIN_FONT_SIZE, MAX_FONT_SIZE])
		_refresh_font_size_input(true)
		return
	if _get_current_font_size() == font_size:
		_refresh_font_size_input(true)
		return

	var history_state: Dictionary = _capture_history_state()
	var selection: Vector2i = overlay.get_selection_range()
	var new_selection: Vector2i = text_buffer.toggle_tag_on_range(
		selection.x,
		selection.y,
		"font_size=%d" % font_size
	)
	_apply_new_selection(new_selection)
	_commit_history_action(history_state)
	_refresh_font_size_input(true)


func add_list_layer() -> void:
	if not overlay or not text_buffer:
		return

	var history_state: Dictionary = _capture_history_state()
	var sel: Vector2i = overlay.get_selection_range()
	var new_sel: Vector2i = text_buffer.add_list_layer(sel.x, sel.y)

	_apply_new_selection(new_sel)
	_commit_history_action(history_state)


func toggle_bold() -> void:
	apply_tag_to_selection("b")


func toggle_italic() -> void:
	apply_tag_to_selection("i")


func toggle_underlined() -> void:
	apply_tag_to_selection("u")


func toggle_strikethrough() -> void:
	apply_tag_to_selection("s")


func toggle_center() -> void:
	apply_tag_to_selection("center")


func toggle_left() -> void:
	apply_tag_to_selection("left")


func toggle_right() -> void:
	apply_tag_to_selection("right")


func toggle_fill() -> void:
	apply_tag_to_selection("fill")


func get_active_formatting() -> Array[String]:
	if not overlay or not text_buffer:
		return []
	return text_buffer.get_active_tags_at_index(overlay.caret_index)


func _copy_selection_to_clipboard() -> void:
	if not text_buffer or not overlay:
		return
	var selection: Vector2i = overlay.get_selection_range()
	if selection.x == selection.y:
		return
	DisplayServer.clipboard_set(
		text_buffer.get_bbcode_for_plain_range(selection.x, selection.y)
	)


func _paste_from_clipboard(plain_text_only: bool) -> void:
	if not text_buffer or not overlay:
		return

	var pasted_text: String = DisplayServer.clipboard_get()
	if pasted_text.is_empty():
		return
	pasted_text = _normalize_clipboard_newlines(pasted_text)
	if plain_text_only:
		pasted_text = TextBuffer.new(pasted_text).plain_text
		pasted_text = pasted_text.replace("[", "\\[").replace("]", "\\]")
	if pasted_text.is_empty():
		return

	var inserted_plain_length: int = TextBuffer.new(pasted_text).plain_text.length()
	_handle_text_input(pasted_text, inserted_plain_length)


func _normalize_clipboard_newlines(text: String) -> String:
	return text.replace("\r\n", "\n").replace("\r", "\n")


func undo() -> void:
	if _undo_history.is_empty() or not text_buffer or not overlay:
		return

	var current_state: Dictionary = _capture_history_state()
	var previous_state: Dictionary = _undo_history.pop_back()
	_redo_history.append(current_state)
	_restore_history_state(previous_state)


func redo() -> void:
	if _redo_history.is_empty() or not text_buffer or not overlay:
		return

	var current_state: Dictionary = _capture_history_state()
	var next_state: Dictionary = _redo_history.pop_back()
	_undo_history.append(current_state)
	_restore_history_state(next_state)


func _capture_history_state() -> Dictionary:
	if not text_buffer or not overlay:
		return {}
	return {
		"raw_text": text_buffer.raw_text,
		"caret_index": overlay.caret_index,
		"selection_anchor": overlay.selection_anchor
	}


func _commit_history_action(previous_state: Dictionary) -> void:
	if previous_state.is_empty() or not text_buffer:
		return
	if text_buffer.raw_text == str(previous_state["raw_text"]):
		return

	_undo_history.append(previous_state)
	if _undo_history.size() > MAX_HISTORY_STEPS:
		_undo_history.pop_front()
	_redo_history.clear()


func _restore_history_state(state: Dictionary) -> void:
	text_buffer.set_raw_text(str(state["raw_text"]))
	overlay.selection_anchor = int(state["selection_anchor"])
	overlay.set_caret_index(int(state["caret_index"]))


func _apply_new_selection(new_sel: Vector2i) -> void:
	if new_sel.x == new_sel.y:
		overlay.clear_selection()
		overlay.set_caret_index(new_sel.x)
	else:
		overlay.selection_anchor = new_sel.x
		overlay.set_caret_index(new_sel.y)


func _on_buffer_text_changed() -> void:
	if visible_label:
		visible_label.text = text_buffer.raw_text

	if overlay:
		overlay.queue_redraw()
	_refresh_font_size_input()


func _get_current_font_size() -> int:
	if not overlay or not text_buffer:
		return DEFAULT_FONT_SIZE

	var default_font_size: int = DEFAULT_FONT_SIZE
	if visible_label:
		var theme_font_size: int = visible_label.get_theme_font_size("normal_font_size")
		if theme_font_size > 0:
			default_font_size = theme_font_size

	var selection: Vector2i = overlay.get_selection_range()
	if selection.x != selection.y:
		return text_buffer.get_font_size_for_range(
			selection.x,
			selection.y,
			default_font_size
		)

	if text_buffer.plain_text.is_empty():
		return default_font_size
	var index: int = overlay.caret_index
	if index >= text_buffer.plain_text.length():
		index = text_buffer.plain_text.length() - 1
	return text_buffer.get_font_size_at_plain_index(index, default_font_size)


func _refresh_font_size_input(allow_when_focused: bool = false) -> void:
	if not font_size_input or not text_buffer:
		return
	if font_size_input.has_focus() and not allow_when_focused:
		return

	var current_size: int = _get_current_font_size()
	if current_size == -1:
		font_size_input.text = ""
		font_size_input.placeholder_text = "Mixed"
	else:
		font_size_input.text = str(current_size)
		font_size_input.placeholder_text = ""


func _on_overlay_selection_changed() -> void:
	_refresh_font_size_input()


func _on_font_size_submitted(value: String) -> void:
	var size_text: String = value.strip_edges()
	if not size_text.is_valid_int():
		push_warning("Enter a font size between %d and %d." % [MIN_FONT_SIZE, MAX_FONT_SIZE])
		_refresh_font_size_input(true)
		return
	apply_font_size(int(size_text))


func _on_font_size_focus_exited() -> void:
	if not font_size_input or font_size_input.text.strip_edges().is_empty():
		_refresh_font_size_input(true)
		return
	_on_font_size_submitted(font_size_input.text)


func _on_scroll_changed(value: float) -> void:
	var int_val: int = int(value)
	if visible_label:
		visible_label.scroll_to_line(int_val)
	if hit_test_viewport:
		hit_test_viewport.sync_scroll(int_val)
