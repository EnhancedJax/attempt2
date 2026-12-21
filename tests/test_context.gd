class_name TestContext extends RefCounted

var tree: SceneTree = null
var passed: int = 0
var failed: int = 0
var suites_run: int = 0
var tests_run: int = 0
var tests_failed: int = 0
var current_test: String = ""

var main_node: Node = null
var lookup_node: Node = null
var router_node: Node = null
var pickup_manager_node: Node = null
var dungen_node: Node = null
var ggs_node: Node = null


func setup(scene_tree: SceneTree) -> void:
	tree = scene_tree
	main_node = tree.root.get_node_or_null("Main")
	lookup_node = tree.root.get_node_or_null("Lookup")
	router_node = tree.root.get_node_or_null("Router")
	pickup_manager_node = tree.root.get_node_or_null("PickupManager")
	dungen_node = tree.root.get_node_or_null("Dungen")
	ggs_node = tree.root.get_node_or_null("GGS")


func run_suite(suite_name: String, suite: Object, test_names: Array[String]) -> void:
	suites_run += 1
	print("[SUITE] %s (%d tests)" % [suite_name, test_names.size()])
	for test_name: String in test_names:
		current_test = "%s.%s" % [suite_name, test_name]
		tests_run += 1
		var failed_before: int = failed
		var result: Variant = await suite.call(test_name, self)
		if result != true:
			failed += 1
			push_error("FAIL %s: did not return true (runtime error or aborted)" % current_test)
		if failed > failed_before:
			tests_failed += 1
			print("  [FAIL] %s" % test_name)
		else:
			print("  [PASS] %s" % test_name)
		await wait_frames(2)


func wait_frames(count: int) -> void:
	for _i: int in range(count):
		await tree.process_frame


func wait_physics_frames(count: int) -> void:
	for _i: int in range(count):
		await tree.physics_frame


func wait_until(predicate: Callable, max_frames: int = 180) -> bool:
	for _i: int in range(max_frames):
		if predicate.call() == true:
			return true
		await tree.process_frame
	return predicate.call() == true


func fail(label: String, detail: String = "") -> void:
	failed += 1
	if detail.is_empty():
		push_error("FAIL [%s] %s" % [current_test, label])
	else:
		push_error("FAIL [%s] %s: %s" % [current_test, label, detail])


func assert_true(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		fail(label, "expected true, got false")


func assert_false(condition: bool, label: String) -> void:
	if not condition:
		passed += 1
	else:
		fail(label, "expected false, got true")


func assert_eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		fail(label, "expected %s, got %s" % [str(expected), str(actual)])


func assert_ne(actual: Variant, unexpected: Variant, label: String) -> void:
	if actual != unexpected:
		passed += 1
	else:
		fail(label, "expected value different from %s" % str(unexpected))


func assert_not_null(value: Variant, label: String) -> void:
	if value != null:
		passed += 1
	else:
		fail(label, "expected non-null value")


func assert_null(value: Variant, label: String) -> void:
	if value == null:
		passed += 1
	else:
		fail(label, "expected null, got %s" % str(value))


func assert_gt(actual: float, threshold: float, label: String) -> void:
	if actual > threshold:
		passed += 1
	else:
		fail(label, "expected > %s, got %s" % [str(threshold), str(actual)])


func assert_ge(actual: float, threshold: float, label: String) -> void:
	if actual >= threshold:
		passed += 1
	else:
		fail(label, "expected >= %s, got %s" % [str(threshold), str(actual)])


func assert_approx(actual: float, expected: float, epsilon: float, label: String) -> void:
	if absf(actual - expected) <= epsilon:
		passed += 1
	else:
		fail(label, "expected %s (+/- %s), got %s" % [str(expected), str(epsilon), str(actual)])
