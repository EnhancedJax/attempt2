class_name AdService
extends RefCounted

## Stub provider for rewarded continue ads.
## Replace request_continue_ad() with platform SDK integration (e.g. AdMob) later.
var is_stub_mode: bool = true


func is_continue_ad_available() -> bool:
	return true


func request_continue_ad(on_completed: Callable) -> void:
	if not on_completed.is_valid():
		return
	if is_stub_mode:
		on_completed.call(true)
		return
	on_completed.call(false)
