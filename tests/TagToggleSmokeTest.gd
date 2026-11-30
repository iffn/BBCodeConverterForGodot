extends Control

const BBCodeUtilityScript = preload("res://BBCodeConverterForDotNetGodot/BBCodeUtility.gd")

@onready var summary_field: LineEdit = %Summary
@onready var test_list: ItemList = %TestList
@onready var run_pass_button: Button = %RunPass
@onready var run_failure_button: Button = %RunFailure

var passed_count: int = 0
var test_count: int = 0


func _ready() -> void:
	run_pass_button.pressed.connect(_run_pass_test)
	run_failure_button.pressed.connect(_run_failure_demo)
	_run_pass_test()


func _run_pass_test() -> void:
	_reset_results()
	_run_partial_bold_test()


func _run_failure_demo() -> void:
	_reset_results()
	_run_partial_bold_test()
	print("The following test failure is intentional.")
	var passed: bool = _expect_equal(
		"intentional failure demo",
		"actual value",
		"deliberately different expected value"
	)
	_record_test("intentional failure demo", passed)


func _run_partial_bold_test() -> void:
	var result: Dictionary = BBCodeUtilityScript.toggle_tag(
		"[b]example[/b]",
		true,
		5,
		2,
		"b"
	)
	var passed: bool = true

	passed = _expect_equal(
		"partial bold toggle text",
		result.get("new_text"),
		"[b]ex[/b]am[b]ple[/b]"
	) and passed
	passed = _expect_equal("selection start", result.get("selection_start"), 9) and passed
	passed = _expect_equal("selection end", result.get("selection_end"), 11) and passed
	_record_test("partial bold toggle", passed)


func _reset_results() -> void:
	test_list.clear()
	passed_count = 0
	test_count = 0
	_update_summary()


func _record_test(test_name: String, passed: bool) -> void:
	test_count += 1
	if passed:
		passed_count += 1
		test_list.add_item("PASS - " + test_name)
		print("PASS: " + test_name)
	else:
		test_list.add_item("FAIL - " + test_name)
	_update_summary()


func _update_summary() -> void:
	summary_field.text = "%d/%d passed" % [passed_count, test_count]


func _expect_equal(label: String, actual: Variant, expected: Variant) -> bool:
	if actual == expected:
		return true

	push_error("%s: expected %s, got %s" % [label, expected, actual])
	return false
