extends RefCounted
var runner


func test_portuguese_display_names_preserve_internal_keys() -> void:
	runner.check(C.FIELD_NAMES == ["Fut Fight", "Gozinho"], "mode names unchanged")
	runner.check(C.STAT_NAMES["spd"] == "Velocidade" and C.STAT_SHORT["kep"] == "GOL", "translated attributes")
	runner.check(C.STAT_KEYS == ["spd", "sht", "pas", "tkl", "kep"], "persistent stat keys unchanged")
	runner.check(C.role_name("GK") == "GOL" and C.role_name("FWD") == "ATA", "translated role labels")
	runner.check(InputRouter.device_label("kb1") == "Teclado (WASD)", "keyboard translated")
	runner.check(Career.div_name(0) == "Divisão 1", "division translated")


func test_legacy_career_text_remains_readable_in_portuguese() -> void:
	runner.check(Career.localized_playoff("lost in the semi-final") == "eliminado na semifinal", "legacy playoff label")
	runner.check(Career.localized_news("Arden FC won the Pitchbox Cup!") == "Arden FC venceu a Copa Pitchbox!", "legacy cup news")
	runner.check(Career.localized_news("Promoted to Division 2!") == "Promovido à Divisão 2!", "legacy promotion")
	runner.check(Career.localized_news("Texto personalizado") == "Texto personalizado", "custom text preserved")
