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
		{"name": "insert and delete inside formatting", "run": Callable(self, "_test_insert_delete_inside_formatting")}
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


func _expect_equal(label: String, actual: Variant, expected: Variant) -> bool:
	if actual == expected:
		return true
	assertion_failures.append("%s: expected %s, got %s" % [label, expected, actual])
	return false
