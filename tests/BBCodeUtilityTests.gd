extends RefCounted

const BBCodeUtilityScript = preload("res://BBCodeConverterForDotNetGodot/BBCodeUtility.gd")
const TextBufferScript = preload("res://BBCodeConverterForDotNetGodot/ColorIDTest/TextBuffer.gd")

const FUTURE_TESTS: Array[String] = [
	"Literal tag syntax inside [noparse]",
	"Attribute values containing escaped closing brackets",
	"Editing table structure"
]

var assertion_failures: Array[String] = []
var results: Array[Dictionary] = []


func run_tests() -> Array[Dictionary]:
	results.clear()
	var test_cases: Array[Dictionary] = [
		{"name": "apply bold to plain selection", "run": Callable(self, "_test_apply_bold")},
		{"name": "remove bold from partial selection", "run": Callable(self, "_test_remove_partial_bold")},
		{"name": "reapply bold to partial selection", "run": Callable(self, "_test_reapply_partial_bold")},
		{"name": "preserve italic while removing bold", "run": Callable(self, "_test_preserve_italic")},
		{"name": "repair crossed bold and italic tags", "run": Callable(self, "_test_repair_crossed_tags")},
		{"name": "apply italic inside bold", "run": Callable(self, "_test_italic_inside_bold")},
		{"name": "apply and remove parameterized color", "run": Callable(self, "_test_parameterized_color")},
		{"name": "apply parameterized font size", "run": Callable(self, "_test_parameterized_font_size")},
		{"name": "strip color tags and preserve other formatting", "run": Callable(self, "_test_strip_color_tags")},
		{"name": "preserve literal color tags inside noparse", "run": Callable(self, "_test_strip_color_tags_noparse")},
		{"name": "preserve escaped literal brackets", "run": Callable(self, "_test_escaped_brackets")},
		{"name": "wrap and unwrap a list", "run": Callable(self, "_test_list_round_trip")},
		{"name": "toggle a tag at an unformatted caret", "run": Callable(self, "_test_caret_toggle")},
		{"name": "toggle a tag inside nested formatting", "run": Callable(self, "_test_nested_caret_toggle")},
		{"name": "remove italic from a nested range", "run": Callable(self, "_test_remove_italic_inside_bold")},
		{"name": "apply bold across mixed bold state", "run": Callable(self, "_test_apply_to_mixed_bold")},
		{"name": "remove nested duplicate bold tags", "run": Callable(self, "_test_remove_duplicate_bold")},
		{"name": "normalize multiple crossed tag layers", "run": Callable(self, "_test_multiple_crossings")},
		{"name": "format a multiline selection", "run": Callable(self, "_test_multiline_selection")},
		{"name": "preserve URL attributes and nesting", "run": Callable(self, "_test_url_nesting")},
		{"name": "edit content inside a table cell", "run": Callable(self, "_test_table_cell")},
		{"name": "preserve an image before edited text", "run": Callable(self, "_test_image_before_text")},
		{"name": "preserve a self-closing line break", "run": Callable(self, "_test_line_break")},
		{"name": "select a Unicode character by index", "run": Callable(self, "_test_unicode_selection")},
		{"name": "preserve an escaped closing bracket", "run": Callable(self, "_test_escaped_closing_bracket")},
		{"name": "toggle when selecting the whole tagged range", "run": Callable(self, "_test_whole_tag_range")},
		{"name": "toggle a tag at an empty caret", "run": Callable(self, "_test_empty_caret")},
		{"name": "close an unclosed outer tag during editing", "run": Callable(self, "_test_unclosed_tag")},
		{"name": "remove an outer parameterized tag only", "run": Callable(self, "_test_nested_parameterized_color")}
	]

	var simple_tags: Array[String] = ["b", "i", "u", "s", "center", "left", "right", "fill"]
	for tag_name in simple_tags:
		test_cases.append({
			"name": "apply [" + tag_name + "]",
			"run": Callable(self, "_test_apply_simple_tag").bind(tag_name)
		})
		test_cases.append({
			"name": "remove [" + tag_name + "]",
			"run": Callable(self, "_test_remove_simple_tag").bind(tag_name)
		})

	var parameterized_tags: Array[Dictionary] = [
		{"tag": "bgcolor=#102030", "text": "cell"},
		{"tag": "font=res://fonts/Example Font.tres", "text": "glyph"},
		{"tag": "url=https://example.test/path?a=1&b=2", "text": "site"}
	]
	for test_case in parameterized_tags:
		var tag_name: String = str(test_case["tag"])
		test_cases.append({
			"name": "apply and remove [" + tag_name + "]",
			"run": Callable(self, "_test_parameterized_tag").bind(tag_name, str(test_case["text"]))
		})

	for test_case in test_cases:
		assertion_failures.clear()
		var test_callable: Callable = test_case["run"]
		var passed: bool = test_callable.call()
		results.append({
			"name": str(test_case["name"]),
			"passed": passed,
			"failures": assertion_failures.duplicate()
		})
	return results


func get_todo_tests() -> Array[String]:
	return FUTURE_TESTS.duplicate()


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


func _test_strip_color_tags() -> bool:
	var raw_text: String = "[b][font_size=18][color=red]text[/color][/font_size][/b]"
	return _expect_equal(
		"colorless formatting",
		BBCodeUtilityScript.strip_color_tags(raw_text),
		"[b][font_size=18]text[/font_size][/b]"
	)


func _test_strip_color_tags_noparse() -> bool:
	var raw_text: String = "[noparse][color=red]literal[/color][/noparse]"
	return _expect_equal(
		"literal color tags",
		BBCodeUtilityScript.strip_color_tags(raw_text),
		raw_text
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


func _test_apply_simple_tag(tag_name: String) -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag("one two", true, 4, 3, tag_name)
	var open_tag: String = "[" + tag_name + "]"
	var close_tag: String = "[/" + tag_name + "]"
	var expected: String = "one " + open_tag + "two" + close_tag
	var passed: bool = _expect_equal("tag output", result.get("new_text"), expected)
	passed = _expect_equal(
		"selection start",
		result.get("selection_start"),
		4 + open_tag.length()
	) and passed
	passed = _expect_equal(
		"selection end",
		result.get("selection_end"),
		4 + open_tag.length() + 3
	) and passed
	return passed


func _test_remove_simple_tag(tag_name: String) -> bool:
	var open_tag: String = "[" + tag_name + "]"
	var close_tag: String = "[/" + tag_name + "]"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		open_tag + "word" + close_tag,
		true,
		open_tag.length(),
		4,
		tag_name
	)
	var passed: bool = _expect_equal("tag removal", result.get("new_text"), "word")
	passed = _expect_equal("selection start", result.get("selection_start"), 0) and passed
	passed = _expect_equal("selection end", result.get("selection_end"), 4) and passed
	return passed


func _test_parameterized_tag(tag: String, content: String) -> bool:
	var open_tag: String = "[" + tag + "]"
	var separator: int = tag.find("=")
	var tag_name: String = tag.substr(0, separator)
	var close_tag: String = "[/" + tag_name + "]"
	var applied: Dictionary = BBCodeUtilityScript.toggle_tag(
		content,
		true,
		0,
		content.length(),
		tag
	)
	var expected: String = open_tag + content + close_tag
	var passed: bool = _expect_equal("parameterized tag output", applied.get("new_text"), expected)
	var removed: Dictionary = BBCodeUtilityScript.toggle_tag(
		str(applied.get("new_text")),
		true,
		open_tag.length(),
		content.length(),
		tag
	)
	passed = _expect_equal("parameterized tag removal", removed.get("new_text"), content) and passed
	return passed


func _test_remove_italic_inside_bold() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		"[b]a[i]bc[/i]d[/b]",
		true,
		7,
		2,
		"i"
	)
	return _expect_equal("BBCode output", result.get("new_text"), "[b]abcd[/b]")


func _test_apply_to_mixed_bold() -> bool:
	var raw_text: String = "[b]a[/b]bc"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		raw_text,
		true,
		0,
		raw_text.length(),
		"b"
	)
	return _expect_equal("mixed range output", result.get("new_text"), "[b]a[/b][b]bc[/b]")


func _test_remove_duplicate_bold() -> bool:
	var raw_text: String = "[b]a[b]bc[/b]d[/b]"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		raw_text,
		true,
		0,
		raw_text.length(),
		"b"
	)
	return _expect_equal("nested duplicate tag removal", result.get("new_text"), "abcd")


func _test_multiple_crossings() -> bool:
	var raw_text: String = "[b][i][u]x[/b]y[/i]z[/u]"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		raw_text,
		true,
		0,
		raw_text.length(),
		"s"
	)
	var result_text: String = str(result.get("new_text"))
	var passed: bool = _expect_equal(
		"plain text preservation",
		TextBufferScript.new(result_text).plain_text,
		"xyz"
	)
	passed = _expect_equal("nested output balance", _has_balanced_tag_nesting(result_text), true) and passed
	return passed


func _test_multiline_selection() -> bool:
	var raw_text: String = "first\nsecond"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		raw_text,
		true,
		0,
		raw_text.length(),
		"u"
	)
	return _expect_equal("multiline output", result.get("new_text"), "[u]first\nsecond[/u]")


func _test_url_nesting() -> bool:
	var prefix: String = "[url=https://example.test]"
	var raw_text: String = prefix + "click here[/url]"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		raw_text,
		true,
		prefix.length() + 6,
		4,
		"b"
	)
	return _expect_equal(
		"URL and nested formatting",
		result.get("new_text"),
		prefix + "click [b]here[/b][/url]"
	)


func _test_table_cell() -> bool:
	var prefix: String = "[table=2][cell]"
	var raw_text: String = prefix + "A[/cell][cell]B[/cell][/table]"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		raw_text,
		true,
		prefix.length(),
		1,
		"i"
	)
	return _expect_equal(
		"table cell formatting",
		result.get("new_text"),
		prefix + "[i]A[/i][/cell][cell]B[/cell][/table]"
	)


func _test_image_before_text() -> bool:
	var prefix: String = "[img]res://icon.svg[/img] "
	var raw_text: String = prefix + "caption"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		raw_text,
		true,
		prefix.length(),
		7,
		"b"
	)
	return _expect_equal(
		"image preservation",
		result.get("new_text"),
		prefix + "[b]caption[/b]"
	)


func _test_line_break() -> bool:
	var raw_text: String = "before[br]after"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		raw_text,
		true,
		"before[br]".length(),
		5,
		"b"
	)
	var result_text: String = str(result.get("new_text"))
	var expected_plain: String = TextBufferScript.new(raw_text).plain_text
	var passed: bool = _expect_equal("line break retained", result_text.contains("[br]"), true)
	passed = _expect_equal(
		"plain text around line break",
		TextBufferScript.new(result_text).plain_text,
		expected_plain
	) and passed
	return passed


func _test_unicode_selection() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag("A猫🙂B", true, 2, 1, "b")
	var passed: bool = _expect_equal("Unicode output", result.get("new_text"), "A猫[b]🙂[/b]B")
	passed = _expect_equal("selection start", result.get("selection_start"), 5) and passed
	passed = _expect_equal("selection end", result.get("selection_end"), 6) and passed
	return passed


func _test_escaped_closing_bracket() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		"left x\\] right",
		true,
		7,
		1,
		"b"
	)
	return _expect_equal(
		"escaped closing bracket output",
		result.get("new_text"),
		"left x[b]\\][/b] right"
	)


func _test_whole_tag_range() -> bool:
	var raw_text: String = "[i]word[/i]"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		raw_text,
		true,
		0,
		raw_text.length(),
		"i"
	)
	return _expect_equal("whole tagged range toggle", result.get("new_text"), "word")


func _test_empty_caret() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag("", false, 0, 0, "b")
	var passed: bool = _expect_equal("empty caret markup", result.get("new_text"), "[b][/b]")
	passed = _expect_equal("empty caret position", result.get("selection_start"), 3) and passed
	return passed


func _test_unclosed_tag() -> bool:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		"[b]unfinished",
		true,
		3,
		10,
		"i"
	)
	var result_text: String = str(result.get("new_text"))
	var passed: bool = _expect_equal(
		"unclosed tag normalization",
		result_text,
		"[b][i]unfinished[/i][/b]"
	)
	passed = _expect_equal("normalized output balance", _has_balanced_tag_nesting(result_text), true) and passed
	return passed


func _test_nested_parameterized_color() -> bool:
	var raw_text: String = "[color=red]r[color=blue]e[/color]d[/color]"
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		raw_text,
		true,
		0,
		raw_text.length(),
		"color=red"
	)
	return _expect_equal(
		"nested color preservation",
		result.get("new_text"),
		"r[color=blue]e[/color]d"
	)


func _has_balanced_tag_nesting(raw_text: String) -> bool:
	var tag_stack: Array[String] = []
	var index: int = 0
	while index < raw_text.length():
		if (
			raw_text[index] == "\\"
			and index + 1 < raw_text.length()
			and raw_text[index + 1] in ["[", "]"]
		):
			index += 2
			continue

		if raw_text[index] != "[":
			index += 1
			continue

		var tag_end: int = raw_text.find("]", index + 1)
		if tag_end == -1:
			return false
		var body: String = raw_text.substr(index + 1, tag_end - index - 1)
		var is_closing: bool = body.begins_with("/")
		if is_closing:
			body = body.substr(1)
		var name_end: int = body.length()
		for delimiter in ["=", " ", "\t", "\n"]:
			var delimiter_index: int = body.find(delimiter)
			if delimiter_index != -1:
				name_end = min(name_end, delimiter_index)
		var tag_name: String = body.substr(0, name_end).to_lower()
		if tag_name.is_empty():
			return false
		if is_closing:
			if tag_stack.is_empty() or tag_stack.back() != tag_name:
				return false
			tag_stack.pop_back()
		elif tag_name not in ["br", "hr", "lb", "rb"]:
			tag_stack.append(tag_name)
		index = tag_end + 1

	return tag_stack.is_empty()


func _expect_equal(label: String, actual: Variant, expected: Variant) -> bool:
	if actual == expected:
		return true

	var failure: String = "%s: expected %s, got %s" % [label, expected, actual]
	assertion_failures.append(failure)
	push_error(failure)
	return false
