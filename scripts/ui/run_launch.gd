class_name RunLaunch
extends RefCounted

# Hands the started deck/relic configuration from the New Run screen to the run scene.

static var pending_setup: RunSetup
static var resume := false


static func take() -> RunSetup:
	var setup := pending_setup
	pending_setup = null
	return setup


static func take_resume() -> bool:
	var value := resume
	resume = false
	return value
