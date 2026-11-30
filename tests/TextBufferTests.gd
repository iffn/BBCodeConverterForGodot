extends RefCounted

const FUTURE_TESTS: Array[String] = [
	"Delete ranges spanning formatting boundaries"
]

var assertion_failures: Array[String] = []
var results: Array[Dictionary] = []


func run_tests() -> Array[Dictionary]:
	results.clear()
	var test_cases: Array[Dictionary] = [
		{"name": "map plain selection through BBCode", "run": Callable(self, "_test_plain_selection_mapping")},
		{"name": "insert and delete inside formatting", "run": Callable(self, "_test_insert_delete_inside_formatting")},
		{"name": "read nested font sizes", "run": Callable(self, "_test_nested_font_sizes")},
		{"name": "detect mixed font sizes in a selection", "run": Callable(self, "_test_mixed_font_sizes")},
		{"name": "use the default font size for plain text", "run": Callable(self, "_test_default_font_size")},
		{"name": "apply one size to a mixed selection", "run": Callable(self, "_test_apply_font_size_to_range")},
		{"name": "replace mixed font sizes without redundant tags", "run": Callable(self, "_test_replace_mixed_font_sizes")},
		{"name": "extract balanced BBCode for a selection", "run": Callable(self, "_test_extract_bbcode_selection")}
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


func _test_plain_selection_mapping() -> bool:
	var buffer: TextBuffer = TextBuffer.new("[b]example[/b]")
	var selection: Vector2i = buffer.toggle_tag_on_range(2, 4, "b")
	var passed: bool = _expect_equal("raw text", buffer.raw_text, "[b]ex[/b]am[b]ple[/b]")
	passed = _expect_equal("plain text", buffer.plain_text, "example") and passed
	passed = _expect_equal("selection range", selection, Vector2i(2, 4)) and passed
	return passed


func _test_insert_delete_inside_formatting() -> bool:
	var buffer: TextBuffer = TextBuffer.new("[b]abc[/b]")
	buffer.insert_text_at_plain_index(1, "X")
	var passed: bool = _expect_equal("inserted text", buffer.raw_text, "[b]aXbc[/b]")
	buffer.delete_plain_range(1, 2)
	passed = _expect_equal("deleted text", buffer.raw_text, "[b]abc[/b]") and passed
	passed = _expect_equal("plain text after delete", buffer.plain_text, "abc") and passed
	return passed


func _test_nested_font_sizes() -> bool:
	var buffer: TextBuffer = TextBuffer.new(
		"[font_size=14]small [font_size=20]large[/font_size]small[/font_size]"
	)
	var passed: bool = true
	passed = _expect_equal("outer font size", buffer.get_font_size_at_plain_index(0, 16), 14) and passed
	passed = _expect_equal("inner font size", buffer.get_font_size_at_plain_index(6, 16), 20) and passed
	passed = _expect_equal("restored outer font size", buffer.get_font_size_at_plain_index(11, 16), 14) and passed
	passed = _expect_equal("uniform range size", buffer.get_font_size_for_range(0, 6, 16), 14) and passed
	return passed


func _test_mixed_font_sizes() -> bool:
	var buffer: TextBuffer = TextBuffer.new("[font_size=14]small[/font_size] [font_size=20]large[/font_size]")
	return _expect_equal(
		"mixed range marker",
		buffer.get_font_size_for_range(0, buffer.plain_text.length(), 16),
		-1
	)


func _test_default_font_size() -> bool:
	var buffer: TextBuffer = TextBuffer.new("plain")
	var passed: bool = _expect_equal("plain text size", buffer.get_font_size_at_plain_index(2, 16), 16)
	passed = _expect_equal("uniform default range", buffer.get_font_size_for_range(0, 5, 16), 16) and passed
	return passed


func _test_apply_font_size_to_range() -> bool:
	var buffer: TextBuffer = TextBuffer.new(
		"[font_size=14]small[/font_size] [font_size=20]large[/font_size]"
	)
	var end_index: int = buffer.plain_text.length()
	var selection: Vector2i = buffer.toggle_tag_on_range(0, end_index, "font_size=18")
	var passed: bool = _expect_equal("selection preserved", selection, Vector2i(0, end_index))
	passed = _expect_equal(
		"uniform applied size",
		buffer.get_font_size_for_range(0, end_index, 16),
		18
	) and passed
	return passed


func _test_replace_mixed_font_sizes() -> bool:
	var buffer: TextBuffer = TextBuffer.new(
		"This is an [font_size=32]example te[/font_size]xt that you can select and edit"
	)
	var selected_text: String = "an example text that you can sel"
	var selection_start: int = buffer.plain_text.find(selected_text)
	var selection_end: int = selection_start + selected_text.length()
	buffer.toggle_tag_on_range(selection_start, selection_end, "font_size=16")

	var passed: bool = _expect_equal(
		"normalized raw text",
		buffer.raw_text,
		"This is [font_size=16]an example text that you can sel[/font_size]ect and edit"
	)
	passed = _expect_equal(
		"plain text preserved",
		buffer.plain_text,
		"This is an example text that you can select and edit"
	) and passed
	passed = _expect_equal(
		"selected range has one font size",
		buffer.get_font_size_for_range(selection_start, selection_end, 16),
		16
	) and passed
	return passed


func _test_extract_bbcode_selection() -> bool:
	var buffer: TextBuffer = TextBuffer.new("[b]ab[i]cd[/i]ef[/b]g")
	var fragment: String = buffer.get_bbcode_for_plain_range(1, 5)
	var passed: bool = _expect_equal("formatted fragment", fragment, "[b]b[i]cd[/i]e[/b]")
	passed = _expect_equal(
		"fragment plain text",
		TextBuffer.new(fragment).plain_text,
		"bcde"
	) and passed
	return passed


func _expect_equal(label: String, actual: Variant, expected: Variant) -> bool:
	if actual == expected:
		return true
	assertion_failures.append("%s: expected %s, got %s" % [label, expected, actual])
	return false
