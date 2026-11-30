extends Control

const BBCodeUtilityTestsScript = preload("res://BBCodeConverterForDotNetGodot/tests/BBCodeUtilityTests.gd")
const TextBufferTestsScript = preload("res://BBCodeConverterForDotNetGodot/tests/TextBufferTests.gd")
const EditorIntegrationTestsScript = preload("res://BBCodeConverterForDotNetGodot/tests/EditorIntegrationTests.gd")

@onready var report_field: TextEdit = %Report
@onready var run_tests_button: Button = %RunTests
@onready var run_failure_button: Button = %RunFailure


func _ready() -> void:
	run_tests_button.pressed.connect(_run_all_tests)
	run_failure_button.pressed.connect(_run_failure_demo)
	_run_suites(false)


func _run_all_tests() -> void:
	_run_suites(false)


func _run_suites(include_failure_demo: bool) -> void:
	var suites: Array[Dictionary] = [
		{"name": "BBCode utility", "runner": BBCodeUtilityTestsScript.new()},
		{"name": "TextBuffer", "runner": TextBufferTestsScript.new()},
		{"name": "Editor integration", "runner": EditorIntegrationTestsScript.new()}
	]
	var passed_count: int = 0
	var test_count: int = 0
	var todo_count: int = 0
	var suite_sections: Array[String] = []

	for suite in suites:
		var suite_runner: RefCounted = suite["runner"]
		var suite_name: String = str(suite["name"])
		var test_results: Array = suite_runner.call("run_tests")
		var todo_tests: Array = suite_runner.call("get_todo_tests")
		var suite_passed: int = 0
		var section_lines: Array[String] = []
		for result in test_results:
			test_count += 1
			if bool(result["passed"]):
				passed_count += 1
				suite_passed += 1
			section_lines.append(
				("PASS" if bool(result["passed"]) else "FAIL")
				+ " - [" + suite_name + "] " + str(result["name"])
			)
			for failure in result["failures"]:
				section_lines.append("    " + str(failure))

		todo_count += todo_tests.size()
		section_lines.push_front(
			"%s: %d/%d passed (%d TODO)" % [
				suite_name,
				suite_passed,
				test_results.size(),
				todo_tests.size()
			]
		)
		for todo_test in todo_tests:
			section_lines.append("TODO - [" + suite_name + "] " + todo_test)
		suite_sections.append("\n".join(section_lines))

	if include_failure_demo:
		print("The following test failure is intentional.")
		test_count += 1
		suite_sections.append(
			"Test runner: 0/1 passed (0 TODO)\n"
			+ "FAIL - [Test runner] intentional failure demo\n"
			+ "    expected deliberately different value, got actual value"
		)

	var summary: String = "%d/%d passed (%d TODO)" % [
		passed_count,
		test_count,
		todo_count
	]
	report_field.text = summary + "\n\n" + "\n\n".join(suite_sections)


func _run_failure_demo() -> void:
	_run_suites(true)
