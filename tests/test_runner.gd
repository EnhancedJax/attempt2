# res://tests/test_runner.gd
# Run headless:
#   godot --headless --path . --script res://tests/test_runner.gd
extends SceneTree

const TEST_CONTEXT_SCRIPT: Script = preload("res://tests/test_context.gd")
const CONTENT_SUITE_PATH: String = "res://tests/test_content_integrity.gd"
const SYSTEMS_SUITE_PATH: String = "res://tests/test_systems_unit.gd"
const GAMEPLAY_SUITE_PATH: String = "res://tests/test_gameplay_integration.gd"


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	# Wait frames so root joins the tree and autoloads finish _ready() before loading suites.
	await process_frame
	await process_frame

	var ctx: TestContext = TEST_CONTEXT_SCRIPT.new() as TestContext
	ctx.setup(self)

	var content_script: Script = load(CONTENT_SUITE_PATH) as Script
	var content_suite: RefCounted = content_script.new()
	await ctx.run_suite("content_integrity", content_suite, content_suite.get_tests())

	var systems_script: Script = load(SYSTEMS_SUITE_PATH) as Script
	var systems_suite: RefCounted = systems_script.new()
	await ctx.run_suite("systems_unit", systems_suite, systems_suite.get_tests())

	var gameplay_script: Script = load(GAMEPLAY_SUITE_PATH) as Script
	var gameplay_suite: RefCounted = gameplay_script.new()
	await ctx.run_suite("gameplay_integration", gameplay_suite, gameplay_suite.get_tests())

	# Clear texture cache and flush queued frees before shutdown.
	if ctx.lookup_node != null and ctx.lookup_node.has_method("clear_texture_cache"):
		ctx.lookup_node.clear_texture_cache()
	await ctx.wait_frames(3)

	print(
		"Summary: %d suites, %d tests (%d failed tests)" % [
			ctx.suites_run,
			ctx.tests_run,
			ctx.tests_failed,
		]
	)
	print("Results: %d passed, %d failed" % [ctx.passed, ctx.failed])
	quit(1 if ctx.failed > 0 else 0)
