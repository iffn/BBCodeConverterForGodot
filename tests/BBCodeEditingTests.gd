extends Control

const BBCodeUtilityScript = preload("res://BBCodeConverterForDotNetGodot/BBCodeUtility.gd")
const TextBufferScript = preload("res://BBCodeConverterForDotNetGodot/ColorIDTest/TextBuffer.gd")

const FUTURE_TESTS: Array[String] = [
	"Color picker and toolbar integration",
	"Font-size toolbar integration",
	"Undo and redo for formatting edits",
	"Deletion across formatting boundaries",
	"Editing around images and tables"
]

@onready var report_field: TextEdit = %Report
@onready var run_tests_button: Button = %RunTests
@onready var run_failure_button: Button = %RunFailure

var passed_count: int = 0
var test_count: int = 0
var result_lines: Array[String] = []


func _ready() -> void:
	run_tests_button.pressed.connect(_run_all_tests)
	run_failure_button.pressed.connect(_run_failure_demo)
	_run_all_tests()


func _run_all_tests() -> void:
	_reset_results()

	var test_cases: Array[Dictionary] = [
		{"name": "apply bold to plain selection", "run": Callable(self, "_test_apply_bold")},
		{"name": "remove bold from partial selection", "run": Callable(self, "_test_remove_partial_bold")},
		{"name": "reapply bold to partial selection", "run": Callable(self, "_test_reapply_partial_bold")},
		{"name": "preserve italic while removing bold", "run": Callable(self, "_test_preserve_italic")},
		{"name": "repair crossed bold and italic tags", "run": Callable(self, "_test_repair_crossed_tags")},
		{"name": "apply italic inside bold", "run": Callable(self, "_test_italic_inside_bold")},
		{"name": "apply and remove parameterized color", "run": Callable(self, "_test_parameterized_color")},
		{"name": "apply parameterized font size", "run": Callable(self, "_test_parameterized_font_size")},
		{"name": "preserve escaped literal brackets", "run": Callable(self, "_test_escaped_brackets")},
		{"name": "wrap and unwrap a list", "run": Callable(self, "_test_list_round_trip")},
		{"name": "map plain selection through TextBuffer", "run": Callable(self, "_test_text_buffer_range")},
		{"name": "insert and delete inside formatting", "run": Callable(self, "_test_text_buffer_insert_delete")},
		{"name": "toggle a tag at an unformatted caret", "run": Callable(self, "_test_caret_toggle")},
		{"name": "toggle a tag inside nested formatting", "run": Callable(self, "_test_nested_caret_toggle")}
	]

	for test_case in test_cases:
		var test_callable: Callable = test_case["run"]
		var passed: bool = test_callable.call()
		_record_test(str(test_case["name"]), passed)

	for future_test in FUTURE_TESTS:
		result_lines.append("TODO - " + future_test)

	_update_summary()


func _run_failure_demo() -> void:
	_run_all_tests()
	print("The following test failure is intentional.")
	var passed: bool = _expect_equal(
		"intentional failure demo",
		"actual value",
		"deliberately different expected value"
	)
	_record_test("intentional failure demo", passed)


func _test_apply_bold() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag("plain text", true, 6, 4, "b")
	var passed: bool = true
	passed = _expect_equal("bold output", result.get("new_text"), "plain [b]text[/b]") and passed
	passed = _expect_equal("selection start", result.get("selection_start"), 9) and passed
	passed = _expect_equal("selection end", result.get("selection_end"), 13) and passed
	return passed


func _test_remove_partial_bold() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag("[b]example[/b]", true, 5, 2, "b")
	var passed: bool = true
	passed = _expect_equal("BBCode output", result.get("new_text"), "[b]ex[/b]am[b]ple[/b]") and passed
	passed = _expect_equal("selection start", result.get("selection_start"), 9) and passed
	passed = _expect_equal("selection end", result.get("selection_end"), 11) and passed
	return passed


func _test_reapply_partial_bold() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		"[b]ex[/b]am[b]ple[/b]",
		true,
		9,
		2,
		"b"
	)
	var passed: bool = true
	passed = _expect_equal(
		"BBCode output",
		result.get("new_text"),
		"[b]ex[/b][b]am[/b][b]ple[/b]"
	) and passed
	passed = _expect_equal("selection start", result.get("selection_start"), 12) and passed
	passed = _expect_equal("selection end", result.get("selection_end"), 14) and passed
	return passed


func _test_preserve_italic() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		"[b]ex[i]am[/i]ple[/b]",
		true,
		8,
		2,
		"b"
	)
	return _expect_equal(
		"BBCode output",
		result.get("new_text"),
		"[b]ex[/b][i]am[/i][b]ple[/b]"
	)


func _test_repair_crossed_tags() -> bool:
	var raw_text: String = "[b]x[i]y[/b]z[/i]"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		raw_text,
		true,
		0,
		raw_text.length(),
		"b"
	)
	return _expect_equal(
		"balanced BBCode output",
		result.get("new_text"),
		"[b]x[i]y[/i][/b][i][b]z[/b][/i]"
	)


func _test_italic_inside_bold() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		"[b]some text[/b]",
		true,
		8,
		4,
		"i"
	)
	return _expect_equal("BBCode output", result.get("new_text"), "[b]some [i]text[/i][/b]")


func _test_parameterized_color() -> bool:
	var applied: Dictionary = BBCodeUtilityScript.toggle_tag("red", true, 0, 3, "color=#ff0000")
	var passed: bool = _expect_equal(
		"color output",
		applied.get("new_text"),
		"[color=#ff0000]red[/color]"
	)
	var colored_text: String = "[color=#ff0000]red[/color]"
	var removed: Dictionary = BBCodeUtilityScript.toggle_tag(
		colored_text,
		true,
		"[color=#ff0000]".length(),
		3,
		"color=#ff0000"
	)
	passed = _expect_equal("color removal", removed.get("new_text"), "red") and passed
	return passed


func _test_parameterized_font_size() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		"large",
		true,
		0,
		5,
		"font_size=18"
	)
	return _expect_equal(
		"font size output",
		result.get("new_text"),
		"[font_size=18]large[/font_size]"
	)


func _test_escaped_brackets() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		"left \\[x] right",
		true,
		6,
		3,
		"b"
	)
	return _expect_equal("escaped bracket output", result.get("new_text"), "left [b]\\[x][/b] right")


func _test_list_round_trip() -> bool:
	var wrapped: Dictionary = BBCodeUtilityScript.add_list_layer("one\ntwo", true, 0, 7)
	var passed: bool = _expect_equal(
		"list wrapping",
		wrapped.get("new_text"),
		"[ul]\none\ntwo\n[/ul]"
	)
	var unwrapped: Dictionary = BBCodeUtilityScript.add_list_layer(
		wrapped.get("new_text"),
		true,
		wrapped.get("selection_start"),
		wrapped.get("selection_end")
	)
	passed = _expect_equal("list unwrapping", unwrapped.get("new_text"), "one\ntwo") and passed
	return passed


func _test_text_buffer_range() -> bool:
	var buffer: TextBuffer = TextBufferScript.new("[b]example[/b]")
	var selection: Vector2i = buffer.toggle_tag_on_range(2, 4, "b")
	var passed: bool = true
	passed = _expect_equal("raw text", buffer.raw_text, "[b]ex[/b]am[b]ple[/b]") and passed
	passed = _expect_equal("plain text", buffer.plain_text, "example") and passed
	passed = _expect_equal("selection range", selection, Vector2i(2, 4)) and passed
	return passed


func _test_text_buffer_insert_delete() -> bool:
	var buffer: TextBuffer = TextBufferScript.new("[b]abc[/b]")
	buffer.insert_text_at_plain_index(1, "X")
	var passed: bool = _expect_equal("inserted text", buffer.raw_text, "[b]aXbc[/b]")
	buffer.delete_plain_range(1, 2)
	passed = _expect_equal("deleted text", buffer.raw_text, "[b]abc[/b]") and passed
	passed = _expect_equal("plain text after delete", buffer.plain_text, "abc") and passed
	return passed


func _test_caret_toggle() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag("hello", false, 2, 0, "b")
	var passed: bool = true
	passed = _expect_equal("caret markup", result.get("new_text"), "he[b][/b]llo") and passed
	passed = _expect_equal("caret position", result.get("selection_start"), 5) and passed
	return passed


func _test_nested_caret_toggle() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		"[b][i]hello[/i][/b]",
		false,
		6,
		0,
		"b"
	)
	var passed: bool = true
	passed = _expect_equal(
		"balanced caret markup",
		result.get("new_text"),
		"[b][i][/i][/b][i][/i][b][i]hello[/i][/b]"
	) and passed
	passed = _expect_equal("caret position", result.get("selection_start"), 17) and passed
	return passed


func _reset_results() -> void:
	passed_count = 0
	test_count = 0
	result_lines.clear()
	_update_summary()


func _record_test(test_name: String, passed: bool) -> void:
	test_count += 1
	if passed:
		passed_count += 1
		result_lines.append("PASS - " + test_name)
		print("PASS: " + test_name)
	else:
		result_lines.append("FAIL - " + test_name)
	_update_summary()


func _update_summary() -> void:
	var summary: String = "%d/%d passed (%d TODO)" % [
		passed_count,
		test_count,
		FUTURE_TESTS.size()
	]
	report_field.text = summary + "\n\n" + "\n".join(result_lines)


func _expect_equal(label: String, actual: Variant, expected: Variant) -> bool:
	if actual == expected:
		return true

	push_error("%s: expected %s, got %s" % [label, expected, actual])
	return false
