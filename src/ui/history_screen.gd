class_name HistoryScreen
extends Screen
## Past seasons: champions and how the user's club did.


func _ready() -> void:
	var c: Career = Game.career
	base("Histórico", c.user().name, 900.0)
	if c.history.is_empty():
		content.add_child(UiTheme.label("Nenhuma temporada concluída.", 22, UiTheme.MUTED))
	for h in c.history:
		var line := "Temporada %d   ·   Campeão da %s: %s   ·   Seu clube: %s, %s lugar, %s" % [
			int(h["season"]), Career.CUP_NAME, str(h["champion_name"]), Career.div_name(int(h["user_div"])),
			_ord(int(h["user_pos"])), Career.localized_playoff(str(h["user_playoff"]))]
		if h.has("next_div") and int(h["next_div"]) != int(h["user_div"]):
			line += " · " + ("Promovido" if int(h["next_div"]) < int(h["user_div"]) else "Rebaixado") + " à " + Career.div_name(int(h["next_div"]))
		if h.has("objectives"):
			line += " · %d medalhas" % int(h.get("medals", 0))
		var l := UiTheme.label(line, 20, UiTheme.ACCENT2 if int(h["champion"]) == c.user_team else UiTheme.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(l)
		if h.has("individual_prizes"):
			content.add_child(Screen.section("Premiações · " + Career.div_name(int(h["user_div"]))))
			if h["individual_prizes"].is_empty():
				content.add_child(UiTheme.label("Sem premiações registradas.", 17, UiTheme.MUTED))
			for prize in h["individual_prizes"]:
				var award := UiTheme.label(CareerAwards.prize_text(prize), 18, UiTheme.ACCENT2 if CareerAwards.club_prize_count([prize], c.user_team) > 0 else UiTheme.TEXT)
				award.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				content.add_child(award)
		else:
			content.add_child(UiTheme.label("Premiações individuais não registradas nesta temporada.", 17, UiTheme.MUTED))
		if h.has("tactics"):
			content.add_child(Screen.section("Desempenho tático da temporada"))
			for text_line in CareerTacticArchive.lines(h["tactics"]):
				var tactic_label := UiTheme.label(text_line, 17, UiTheme.MUTED)
				tactic_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				content.add_child(tactic_label)
	footer.add_child(UiTheme.button("Voltar", back, 200))
	focus_first()


static func _ord(n: int) -> String:
	return "%dº" % n
