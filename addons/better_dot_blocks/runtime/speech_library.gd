@tool
class_name BetterDotBlocksSpeechLibrary
extends RefCounted
## Text-to-speech stand-in for Scratch "say" and "think" speech bubbles used by the Looks presets.
##
## Godot has no speech bubbles. Text is always printed, and is also spoken when the project
## enables audio/general/text_to_speech and the platform provides a voice.

const TEXT_TO_SPEECH_SETTING_PATH: String = "audio/general/text_to_speech"
const VOICE_ID_KEY: String = "id"


static func speak_text(spoken_text: String) -> void:
	print(spoken_text)
	if not ProjectSettings.get_setting(TEXT_TO_SPEECH_SETTING_PATH, false):
		return
	var available_voices: Array[Dictionary] = DisplayServer.tts_get_voices()
	if available_voices.is_empty():
		return
	DisplayServer.tts_speak(spoken_text, String(available_voices[0][VOICE_ID_KEY]))


static func stop_speaking() -> void:
	if not ProjectSettings.get_setting(TEXT_TO_SPEECH_SETTING_PATH, false):
		return
	DisplayServer.tts_stop()
