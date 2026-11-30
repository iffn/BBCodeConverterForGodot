extends RefCounted

const FUTURE_TESTS: Array[String] = [
	"Color picker and toolbar integration",
	"Font-size toolbar integration",
	"Undo and redo for formatting edits",
	"Atomic selection of images"
]


func run_tests() -> Array[Dictionary]:
	return []


func get_todo_tests() -> Array[String]:
	return FUTURE_TESTS.duplicate()
