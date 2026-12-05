class_name UiSounds
extends RefCounted
# Menu sounds (2026-12-04): every button under a menu ticks softly when the mouse or the keys
# move onto it and clicks when it's pressed (sound_bank.gd: "ui_hover", "ui_click").
# UiSounds.wire(menu_root) once the menu's buttons exist.

static func wire(root: Node) -> void:
	for b in root.find_children("*", "BaseButton", true, false):
		if b.has_meta("ui_sounds"):
			continue
		b.set_meta("ui_sounds", true)
		b.mouse_entered.connect(func() -> void:
			if not b.disabled:
				Sfx.play(b, "ui_hover"))
		b.focus_entered.connect(func() -> void:
			if not b.is_hovered():
				Sfx.play(b, "ui_hover"))
		b.pressed.connect(func() -> void: Sfx.play(b, "ui_click"))
