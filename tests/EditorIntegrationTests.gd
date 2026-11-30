extends RefCounted

const FUTURE_TESTS: Array[String] = [
	"Color picker and toolbar integration",
	"Atomic selection of images"
]

const CaretOverlayScript = preload("res://BBCodeConverterForDotNetGodot/ColorIDTest/CaretAndSelectionOverlay.gd")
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
		{"name": "navigate by word and extend selection", "run": Callable(self, "_test_word_navigation")},
		{"name": "navigate to line boundaries", "run": Callable(self, "_test_line_navigation")}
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


func _expect_equal(label: String, actual: Variant, expected: Variant) -> bool:
	if actual == expected:
		return true
	assertion_failures.append("%s: expected %s, got %s" % [label, expected, actual])
	return false
