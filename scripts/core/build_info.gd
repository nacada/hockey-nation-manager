class_name BuildInfo
extends RefCounted
## Which copy of the game this is. Updated on every push so two zips of the same version can
## be told apart (shown next to the version number).

const BUILD := "Dec 22 15:16"


static func label() -> String:
	return "%s · %s" % [String(ProjectSettings.get_setting("application/config/version", "")), BUILD]
