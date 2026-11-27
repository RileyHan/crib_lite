class_name RunLaunch
extends RefCounted

# Hands the started deck/relic configuration from the New Run screen to the run scene.

static var pending_setup: RunSetup


static func take() -> RunSetup:
	var setup := pending_setup
	pending_setup = null
	return setup
