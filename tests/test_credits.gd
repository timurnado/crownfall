extends TestBase
## The credits screen names no AI tools; the licences of what ships stay.

const TOOL_NAMES := ["claude", "anthropic", "openai", "chatgpt", "gpt", "gemini", "copilot", "midjourney",
	"openart", "elevenlabs", "tripo", "stable diffusion", "nano banana", "dall", "yapay zek", "artificial intelligence"]


func test_credits_name_no_ai_tools_and_keep_licences() -> void:
	for code in ["en", "tr"]:
		var loc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/locale/%s.json" % code))
		var shown := ""
		for key in loc:
			if String(key).begins_with("credits."):
				shown += String(loc[key]).to_lower() + "\n"
		check(shown.contains("godot"), "%s credits keep the engine" % code)
		for licence in ["(mit)", "(cc0)", "(sil ofl)"]:
			check(shown.contains(licence), "%s credits keep the %s licence" % [code, licence])
		for name in TOOL_NAMES:
			var re := RegEx.create_from_string("\b" + name)
			check(re.search(shown) == null, "%s credits do not name %s" % [code, name])
