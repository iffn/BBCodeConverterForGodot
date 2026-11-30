extends RefCounted

const FUTURE_TESTS: Array[String] = [
	"Color picker and toolbar integration",
	"Atomic selection of images"
]

const CaretOverlayScript = preload("res://BBCodeConverterForDotNetGodot/ColorIDTest/CaretAndSelectionOverlay.gd")
const ColorIDMapperScript = preload("res://BBCodeConverterForDotNetGodot/ColorIDTest/ColorIDMapper.gd")
const HitTestViewportScript = preload("res://BBCodeConverterForDotNetGodot/ColorIDTest/HitTestViewport.gd")
const RichTextEditorScript = preload("res://BBCodeConverterForDotNetGodot/ColorIDTest/RichTextEditor.gd")
const TextBufferScript = preload("res://BBCodeConverterForDotNetGodot/ColorIDTest/TextBuffer.gd")

var assertion_failures: Array[String] = []
var results: Array[Dictionary] = []


func run_tests() -> Array[Dictionary]:
	results.clear()
	var test_cases: Array[Dictionary] = [
		{"name": "undo and redo text replacement", "run": Callable(self, "_test_undo_redo_text_replacement")},
		{"name": "undo and redo formatting edits", "run": Callable(self, "_test_undo_redo_formatting")},
		{"name": "place caret after pasted BBCode", "run": Callable(self, "_test_paste_bbcode_caret")},
		{"name": "paste CRLF clipboard text as single line breaks", "run": Callable(self, "_test_paste_crlf_clipboard_text")},
		{"name": "navigate by word and extend selection", "run": Callable(self, "_test_word_navigation")},
		{"name": "navigate to line boundaries", "run": Callable(self, "_test_line_navigation")},
		{"name": "scan pixels to find adjacent text line", "run": Callable(self, "_test_vertical_line_pixel_scan")},
		{"name": "locate caret marker in selection overlay", "run": Callable(self, "_test_caret_marker_bounds")},
		{"name": "select all plain text", "run": Callable(self, "_test_select_all_text")},
		{"name": "find nearest character when clicking black", "run": Callable(self, "_test_click_black_pixel_search")}
	]
	for test_case in test_cases:
		assertion_failures.clear()
		var passed: bool = test_case["run"].call()
		results.append({
			"name": str(test_case["name"]),
			"passed": passed,
			"failures": assertion_failures.duplicate()
		})
	return results


func get_todo_tests() -> Array[String]:
	return FUTURE_TESTS.duplicate()


func _test_undo_redo_text_replacement() -> bool:
	var buffer: TextBuffer = TextBufferScript.new("abc")
	var caret_overlay: CaretAndSelectionOverlay = CaretOverlayScript.new()
	caret_overlay.setup(buffer)
	caret_overlay.selection_anchor = 1
	caret_overlay.set_caret_index(2)

	var editor: RichTextEditor = RichTextEditorScript.new()
	editor.text_buffer = buffer
	editor.overlay = caret_overlay
	editor._handle_text_input("X")

	var passed: bool = _expect_equal("edited text", buffer.plain_text, "aXc")
	editor.undo()
	passed = _expect_equal("undo restores text", buffer.plain_text, "abc") and passed
	passed = _expect_equal(
		"undo restores selection",
		caret_overlay.get_selection_range(),
		Vector2i(1, 2)
	) and passed
	editor.redo()
	passed = _expect_equal("redo restores edit", buffer.plain_text, "aXc") and passed

	editor.undo()
	editor._handle_text_input("Y")
	editor.redo()
	passed = _expect_equal("new edit clears redo history", buffer.plain_text, "aYc") and passed
	return passed


func _test_undo_redo_formatting() -> bool:
	var buffer: TextBuffer = TextBufferScript.new("plain")
	var caret_overlay: CaretAndSelectionOverlay = CaretOverlayScript.new()
	caret_overlay.setup(buffer)
	caret_overlay.selection_anchor = 0
	caret_overlay.set_caret_index(buffer.plain_text.length())

	var editor: RichTextEditor = RichTextEditorScript.new()
	editor.text_buffer = buffer
	editor.overlay = caret_overlay
	editor.apply_tag_to_selection("b")

	var passed: bool = _expect_equal("formatted text", buffer.raw_text, "[b]plain[/b]")
	editor.undo()
	passed = _expect_equal("undo removes formatting", buffer.raw_text, "plain") and passed
	passed = _expect_equal(
		"undo restores formatting selection",
		caret_overlay.get_selection_range(),
		Vector2i(0, 5)
	) and passed
	editor.redo()
	passed = _expect_equal("redo restores formatting", buffer.raw_text, "[b]plain[/b]") and passed
	return passed


func _test_paste_bbcode_caret() -> bool:
	var buffer: TextBuffer = TextBufferScript.new("abc")
	var caret_overlay: CaretAndSelectionOverlay = CaretOverlayScript.new()
	caret_overlay.setup(buffer)
	caret_overlay.set_caret_index(1)

	var editor: RichTextEditor = RichTextEditorScript.new()
	editor.text_buffer = buffer
	editor.overlay = caret_overlay
	var pasted_bbcode: String = "[b]XY[/b]"
	var pasted_length: int = TextBufferScript.new(pasted_bbcode).plain_text.length()
	editor._handle_text_input(pasted_bbcode, pasted_length)

	var passed: bool = _expect_equal("pasted plain text", buffer.plain_text, "aXYbc")
	passed = _expect_equal("caret after pasted text", caret_overlay.caret_index, 3) and passed
	return passed


func _test_paste_crlf_clipboard_text() -> bool:
	var source_buffer: TextBuffer = TextBufferScript.new("[b]first\nsecond[/b]")
	var clipboard_text: String = source_buffer.get_bbcode_for_plain_range(
		0,
		source_buffer.plain_text.length()
	).replace("\n", "\r\n")

	var pasted_buffer: TextBuffer = TextBufferScript.new("X")
	var caret_overlay: CaretAndSelectionOverlay = CaretOverlayScript.new()
	caret_overlay.setup(pasted_buffer)
	caret_overlay.set_caret_index(1)

	var editor: RichTextEditor = RichTextEditorScript.new()
	editor.text_buffer = pasted_buffer
	editor.overlay = caret_overlay
	var normalized_text: String = editor._normalize_clipboard_newlines(clipboard_text)
	var inserted_length: int = TextBufferScript.new(normalized_text).plain_text.length()
	editor._handle_text_input(normalized_text, inserted_length)

	var passed: bool = _expect_equal("pasted multiline text", pasted_buffer.plain_text, "Xfirst\nsecond")
	passed = _expect_equal(
		"pasted BBCode line endings",
		pasted_buffer.raw_text,
		"X[b]first\nsecond[/b]"
	) and passed
	passed = _expect_equal("pasted line-break count", pasted_buffer.plain_text.count("\n"), 1) and passed
	return passed


func _test_word_navigation() -> bool:
	var buffer: TextBuffer = TextBufferScript.new("one two_three, four")
	var caret_overlay: CaretAndSelectionOverlay = CaretOverlayScript.new()
	caret_overlay.setup(buffer)
	caret_overlay.set_caret_index(0)

	caret_overlay._move_caret_horizontally(1, true, false)
	var passed: bool = _expect_equal("Ctrl+Right to next word", caret_overlay.caret_index, 4)
	caret_overlay._move_caret_horizontally(1, true, false)
	passed = _expect_equal("Ctrl+Right across punctuation", caret_overlay.caret_index, 15) and passed
	caret_overlay._move_caret_horizontally(-1, true, false)
	passed = _expect_equal("Ctrl+Left to previous word", caret_overlay.caret_index, 4) and passed
	caret_overlay._move_caret_horizontally(1, true, true)
	passed = _expect_equal(
		"Shift+Ctrl+Right selection",
		caret_overlay.get_selection_range(),
		Vector2i(4, 15)
	) and passed
	return passed


func _test_line_navigation() -> bool:
	var buffer: TextBuffer = TextBufferScript.new("first line\nsecond line\nthird")
	var caret_overlay: CaretAndSelectionOverlay = CaretOverlayScript.new()
	caret_overlay.setup(buffer)
	caret_overlay.set_caret_index(15)

	caret_overlay._move_caret_to_line_boundary(false, false)
	var passed: bool = _expect_equal("Home goes to line start", caret_overlay.caret_index, 11)
	caret_overlay.set_caret_index(13)
	caret_overlay._move_caret_to_line_boundary(true, true)
	passed = _expect_equal("End goes to line end", caret_overlay.caret_index, 22) and passed
	passed = _expect_equal(
		"Shift+End selection",
		caret_overlay.get_selection_range(),
		Vector2i(13, 22)
	) and passed
	return passed


func _test_vertical_line_pixel_scan() -> bool:
	var buffer: TextBuffer = TextBufferScript.new("abcdef")
	var viewport: HitTestViewport = HitTestViewportScript.new()
	viewport.text_buffer = buffer
	var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))

	var first_character_color: Color = ColorIDMapperScript.get_color_from_index(buffer, 0)
	var same_line_character_color: Color = ColorIDMapperScript.get_color_from_index(buffer, 1)
	var current_line_color: Color = ColorIDMapperScript.get_color_from_index(buffer, 2)
	var next_line_character_color: Color = ColorIDMapperScript.get_color_from_index(buffer, 3)
	var next_direct_line_color: Color = ColorIDMapperScript.get_color_from_index(buffer, 4)
	for y in range(2, 6):
		image.set_pixel(4, y, first_character_color)
		image.set_pixel(5, y, same_line_character_color)
	for y in range(9, 13):
		image.set_pixel(4, y, next_line_character_color)
		image.set_pixel(8, y, next_direct_line_color)
	for y in range(2, 6):
		image.set_pixel(8, y, current_line_color)

	var down_index: int = viewport.get_index_on_adjacent_line_from_image(
		Vector2(11, 3),
		1,
		image
	)
	var up_index: int = viewport.get_index_on_adjacent_line_from_image(
		Vector2(11, 10),
		-1,
		image
	)
	var direct_down_index: int = viewport.get_index_on_adjacent_line_from_image(
		Vector2(8, 3),
		1,
		image
	)
	var direct_up_index: int = viewport.get_index_on_adjacent_line_from_image(
		Vector2(8, 10),
		-1,
		image
	)
	var passed: bool = _expect_equal("down skips other characters on same line", down_index, 3)
	passed = _expect_equal("up skips other characters on same line", up_index, 1) and passed
	passed = _expect_equal("down follows color change at caret x", direct_down_index, 4) and passed
	passed = _expect_equal("up follows color change at caret x", direct_up_index, 2) and passed
	return passed


func _test_caret_marker_bounds() -> bool:
	var caret_overlay: CaretAndSelectionOverlay = CaretOverlayScript.new()
	var image: Image = Image.create(16, 12, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 1))
	for y in range(3, 7):
		for x in range(5, 8):
			image.set_pixel(x, y, Color(1, 0, 1, 1))
	for y in range(2, 8):
		image.set_pixel(12, y, Color(0, 0, 1, 1))

	return _expect_equal(
		"caret marker bounds",
		caret_overlay._find_caret_marker_bounds(image),
		Rect2i(5, 3, 3, 4)
	)


func _test_select_all_text() -> bool:
	var buffer: TextBuffer = TextBufferScript.new("[b]some[/b] [i]text[/i]")
	var caret_overlay: CaretAndSelectionOverlay = CaretOverlayScript.new()
	caret_overlay.setup(buffer)
	caret_overlay.set_caret_index(2)
	caret_overlay._select_all_text()

	return _expect_equal(
		"select all range",
		caret_overlay.get_selection_range(),
		Vector2i(0, buffer.plain_text.length())
	)


func _test_click_black_pixel_search() -> bool:
	var buffer: TextBuffer = TextBufferScript.new("abcdef")
	var viewport: HitTestViewport = HitTestViewportScript.new()
	viewport.text_buffer = buffer
	var image: Image = Image.create(10, 1, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)
	image.set_pixel(2, 0, ColorIDMapperScript.get_color_from_index(buffer, 2))
	image.set_pixel(8, 0, ColorIDMapperScript.get_color_from_index(buffer, 4))

	var left_click_index: int = viewport.get_plain_index_at_position_from_image(
		Vector2(4, 0),
		image,
		true
	)
	var right_click_index: int = viewport.get_plain_index_at_position_from_image(
		Vector2(6, 0),
		image,
		true
	)
	var no_search_index: int = viewport.get_plain_index_at_position_from_image(
		Vector2(4, 0),
		image
	)

	var passed: bool = _expect_equal("left half searches right", left_click_index, 4)
	passed = _expect_equal("right half selects after leftward match", right_click_index, 3) and passed

	image.set_pixel(8, 0, ColorIDMapperScript.get_color_from_index(buffer, 5))
	var end_click_index: int = viewport.get_plain_index_at_position_from_image(
		Vector2(9, 0),
		image,
		true
	)
	passed = _expect_equal("leftward match clamps to text end", end_click_index, 6) and passed
	passed = _expect_equal("default lookup does not search", no_search_index, -1) and passed
	return passed


func _expect_equal(label: String, actual: Variant, expected: Variant) -> bool:
	if actual == expected:
		return true
	assertion_failures.append("%s: expected %s, got %s" % [label, expected, actual])
	return false
