class_name CommentaryCatalog
extends RefCounted
## Stable recording IDs. The CSV in docs/commentary_pt_br.csv mirrors this bank.
## Audio is optional; every line can be presented as a subtitle without a network.

const ROOT := "res://assets/commentary/pt_br"
const BANK := {
	"start": {
		"priority": 85,
		"cooldown": 0,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Começa o confronto! A bola está em jogo!",
				"Tudo pronto! Vamos para mais uma partida!",
				"Valeu o apito! É hora do Fut Fight!"
			],
			"gozinho": [
				"Bora jogar, rapaziada!",
				"Tá valendo! Quem perder busca a bola!",
				"A rua é nossa! Bola rolando!"
			]
		}
	},
	"goal": {
		"priority": 100,
		"cooldown": 0,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Gooooool! Uma grande finalização!",
				"É gol! Que momento da partida!",
				"Bola na rede! Explode a torcida!"
			],
			"gozinho": [
				"Gooooool! Essa foi bonita demais!",
				"É gol, meu parceiro! Pode comemorar!",
				"Guardou! Que golaço de rua!"
			]
		}
	},
	"equalizer": {
		"priority": 101,
		"cooldown": 0,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Gooooool! Tudo igual no placar!",
				"Empata a partida! Agora vale tudo!",
				"É gol! O confronto está empatado!"
			],
			"gozinho": [
				"Gooooool! Tá tudo igual de novo!",
				"Empatou! Ninguém vai embora cedo hoje!",
				"Olha o empate! O jogo pegou fogo!"
			]
		}
	},
	"own_goal": {
		"priority": 102,
		"cooldown": 0,
		"role": "comentarista",
		"variants": {
			"fut_fight": [
				"Não acredito! Gol contra!",
				"A bola entrou no próprio gol!",
				"Que infelicidade! Marcou contra a própria equipe!"
			],
			"gozinho": [
				"Ih, rapaz! Fez gol do lado errado!",
				"Gol contra! Aí complicou a pelada!",
				"Ô, parceiro! O outro gol é lá do outro lado!"
			]
		}
	},
	"shot": {
		"priority": 45,
		"cooldown": 4.5,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Bateu para o gol!",
				"Arriscou a finalização!",
				"Preparou, mandou o chute!"
			],
			"gozinho": [
				"Meteu o pé nessa bola!",
				"Olha a pancada!",
				"Mandou ver no chute!"
			]
		}
	},
	"fire": {
		"priority": 82,
		"cooldown": 5,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Chute de fogo! Que potência!",
				"Liberou o poder! Vem uma bomba!",
				"A bola está em chamas!"
			],
			"gozinho": [
				"Ih, botou fogo na bola!",
				"Que foguete foi esse?",
				"Sai da frente! Lá vem bola pegando fogo!"
			]
		}
	},
	"pass": {
		"priority": 18,
		"cooldown": 9,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Trabalha a posse com um passe.",
				"Boa circulação de bola.",
				"Procura espaço com o companheiro."
			],
			"gozinho": [
				"Toca a bola, toca!",
				"Mandou para o parceiro!",
				"Vai de pé em pé a bola."
			]
		}
	},
	"lob": {
		"priority": 35,
		"cooldown": 7,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Levantou a bola!",
				"Passe pelo alto!",
				"Tentou encontrar o companheiro por cima."
			],
			"gozinho": [
				"Mandou por cima!",
				"Olha a bola viajando!",
				"Subiu a bola na medida!"
			]
		}
	},
	"save": {
		"priority": 75,
		"cooldown": 3.5,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Que defesa do goleiro!",
				"Salvou a equipe!",
				"O goleiro apareceu na hora certa!"
			]
		}
	},
	"post": {
		"priority": 70,
		"cooldown": 4,
		"role": "comentarista",
		"variants": {
			"fut_fight": [
				"Na trave! Faltou muito pouco!",
				"Por centímetros! A bola acertou a trave!",
				"Que perigo! A trave salvou!"
			],
			"gozinho": [
				"Na trave! Essa passou pertinho!",
				"Quase que entra, rapaz! Bateu na trave!",
				"A trave salvou essa aí!"
			]
		}
	},
	"dribble": {
		"priority": 42,
		"cooldown": 6,
		"role": "comentarista",
		"variants": {
			"fut_fight": [
				"Que finta! Abriu espaço!",
				"Excelente mudança de direção!",
				"Passou pela marcação com habilidade!"
			],
			"gozinho": [
				"Deixou o maluco procurando a bola!",
				"Que gingado, meu parceiro!",
				"O marcador foi para um lado, a bola foi para o outro!"
			]
		}
	},
	"tackle": {
		"priority": 30,
		"cooldown": 7,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Boa recuperação de bola!",
				"Desarmou e retomou a posse!",
				"Interceptou a jogada!"
			],
			"gozinho": [
				"Tomou a bola!",
				"Roubou limpinho!",
				"Recuperou a bola, vamos embora!"
			]
		}
	},
	"down": {
		"priority": 55,
		"cooldown": 7,
		"role": "comentarista",
		"variants": {
			"fut_fight": [
				"Foi direto para o chão!",
				"O confronto ficou pesado!",
				"Derrubou o adversário!"
			],
			"gozinho": [
				"Foi parar no chão!",
				"Rapaz, isso é futebol ou luta livre?",
				"Eita! O sujeito desmontou!"
			]
		}
	},
	"block": {
		"priority": 32,
		"cooldown": 8,
		"role": "comentarista",
		"variants": {
			"fut_fight": [
				"Bloqueou o golpe!",
				"Boa defesa contra o ataque!",
				"Leu bem a investida do adversário!"
			],
			"gozinho": [
				"Segurou essa pancada!",
				"Boa! Fechou a guarda!",
				"Não deixou passar o golpe!"
			]
		}
	},
	"foul": {
		"priority": 85,
		"cooldown": 3,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"O árbitro marcou falta!",
				"Jogada interrompida. É falta!",
				"A infração está marcada!"
			],
			"gozinho": [
				"Opa, parou! Foi falta!",
				"Calma aí! Marcou falta!",
				"Essa jogada não valeu."
			]
		}
	},
	"penalty": {
		"priority": 90,
		"cooldown": 0,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Pênalti! Momento decisivo!",
				"É pênalti! Toda atenção agora!",
				"Grande chance na marca do pênalti!"
			]
		}
	},
	"traffic_begin": {
		"priority": 92,
		"cooldown": 0,
		"role": "comentarista",
		"variants": {
			"gozinho": [
				"Segura a bola! Lá vem carro!",
				"Sai da rua, rapaziada! Carro passando!",
				"Parou a pelada! Deixa o carro passar!"
			]
		}
	},
	"traffic_end": {
		"priority": 84,
		"cooldown": 0,
		"role": "narrador",
		"variants": {
			"gozinho": [
				"Passou! Continua o jogo!",
				"Rua liberada! Bora voltar!",
				"Pode jogar! A bola é nossa de novo!"
			]
		}
	},
	"restart": {
		"priority": 34,
		"cooldown": 8,
		"role": "narrador",
		"variants": {
			"gozinho": [
				"Bola fora! Vamos repor.",
				"Saiu! É reposição de bola.",
				"Volta o jogo com a cobrança."
			]
		}
	},
	"overtime": {
		"priority": 91,
		"cooldown": 0,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Gol de ouro! Quem marcar vence!",
				"É decisão no gol de ouro!",
				"A próxima bola na rede decide tudo!"
			],
			"gozinho": [
				"Gol de ouro, rapaziada! Agora é quem fizer!",
				"Quem marcar leva! Haja coração!",
				"Um gol decide a pelada!"
			]
		}
	},
	"fulltime": {
		"priority": 110,
		"cooldown": 0,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Fim de jogo! Está encerrado o confronto!",
				"Apita o árbitro! A partida terminou!",
				"Acabou! Resultado definido!"
			],
			"gozinho": [
				"Acabou a pelada! Valeu, rapaziada!",
				"Fim de jogo! Agora é hora de descansar!",
				"Terminou! Essa pelada deu o que falar!"
			]
		}
	},
	"replay": {
		"priority": 45,
		"cooldown": 0,
		"role": "comentarista",
		"variants": {
			"fut_fight": [
				"Vamos rever essa jogada.",
				"Confira novamente o lance.",
				"Olha só a repetição."
			],
			"gozinho": [
				"Olha esse lance de novo!",
				"Vamos ver a jogada mais uma vez!",
				"Confere aí como foi!"
			]
		}
	},
	"pass_chain": {
		"priority": 64,
		"cooldown": 12,
		"role": "comentarista",
		"variants": {
			"fut_fight": [
				"Três passes certos em sequência!",
				"A equipe está trabalhando bem a posse.",
				"Boa troca de passes. O coletivo está funcionando!"
			],
			"gozinho": [
				"Olha a tabelinha! Três passes certos!",
				"A bola tá passando de pé em pé!",
				"Isso sim é jogar junto, rapaziada!"
			]
		}
	},
	"chest_control": {
		"priority": 38,
		"cooldown": 8,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Dominou no peito!",
				"Amorteceu a bola pelo alto.",
				"Recebeu com o peito e ficou com a posse!"
			],
			"gozinho": [
				"Matou no peito!",
				"Dominou a bola no peito, bonito!",
				"A bola desceu no peito e ficou com ele!"
			]
		}
	},
	"late_lead": {
		"priority": 103,
		"cooldown": 0,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Gol! Desempata nos instantes finais!",
				"Abre vantagem perto do fim! Que momento!",
				"É gol! Passa à frente na reta final!"
			],
			"gozinho": [
				"Gooooool! Desempatou no finzinho!",
				"Agora tá na frente! Que hora para fazer gol!",
				"Guardou na reta final, meu parceiro!"
			]
		}
	},
	"golden_goal": {
		"priority": 109,
		"cooldown": 0,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Gol de ouro! Está decidida a partida!",
				"Gooooool! O confronto está decidido!",
				"A bola entrou! Valeu a vitória no gol de ouro!"
			],
			"gozinho": [
				"Gol de ouro! Acabou a disputa!",
				"É gol! Agora pode comemorar a vitória!",
				"Guardou a última! Decidiu a pelada!"
			]
		}
	},
	"yellow_card": {
		"priority": 86,
		"cooldown": 5,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Cartão amarelo! Está advertido.",
				"O árbitro mostrou o amarelo.",
				"Recebe a advertência pela falta."
			],
			"gozinho": [
				"Amarelou! Tem que tomar cuidado agora.",
				"Cartão amarelo, meu parceiro!",
				"Opa! Levou uma advertência."
			]
		}
	},
	"red_card": {
		"priority": 94,
		"cooldown": 0,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Expulsão! A equipe fica com um jogador a menos!",
				"Cartão vermelho! Vai deixar a quadra!",
				"O jogador está expulso!"
			],
			"gozinho": [
				"Foi expulso! A equipe perdeu um jogador!",
				"Pode sair! A pelada acabou para ele!",
				"Vermelho! Vai jogar com um a menos!"
			]
		}
	},
	"interrupted": {
		"priority": 63,
		"cooldown": 6,
		"role": "comentarista",
		"variants": {
			"fut_fight": [
				"Interrompeu a preparação da jogada!",
				"Não deixou concluir o movimento!",
				"O ataque foi interrompido antes da execução!"
			],
			"gozinho": [
				"Cortou a jogada antes de sair!",
				"Não deixou nem terminar o movimento!",
				"Ih! Acabou com a preparação da jogada!"
			]
		}
	},
	"shot_block": {
		"priority": 80,
		"cooldown": 4,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Bloqueou a finalização! A bola segue em jogo!",
				"O defensor cortou o chute!",
				"Travou a batida, segue a disputa!"
			],
			"gozinho": [
				"Travou o chute! Sobrou bola!",
				"O marcador entrou na frente da pancada!",
				"Bloqueou! A bola ainda tá viva!"
			]
		}
	},
	"parry": {
		"priority": 81,
		"cooldown": 4,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Espalmou o goleiro! A bola continua viva!",
				"O goleiro rebateu a finalização!",
				"Defendeu sem agarrar! Atenção à sobra!"
			]
		}
	},
	"rebound": {
		"priority": 83,
		"cooldown": 4,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Pegou a sobra! Nova finalização!",
				"No rebote, bateu de novo!",
				"A equipe insiste! Mais um chute!"
			],
			"gozinho": [
				"Sobrou! Mandou outra pancada!",
				"Pegou o rebote e bateu de novo!",
				"A bola voltou e ele mandou pro gol!"
			]
		}
	},
	"combination": {
		"priority": 66,
		"cooldown": 8,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Boa tabelinha! Devolveu no movimento!",
				"Passou, correu e recebeu de volta!",
				"Linda troca de passes em movimento!"
			],
			"gozinho": [
				"Olha a tabelinha, meu parceiro!",
				"Tocou e recebeu de volta!",
				"Que jogada de dupla!"
			]
		}
	},
	"counterattack": {
		"priority": 67,
		"cooldown": 7,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Recuperou e acelera o contra-ataque!",
				"A equipe avança rapidamente após recuperar a bola!",
				"Contra-ataque em andamento!"
			],
			"gozinho": [
				"Tomou a bola e saiu pro ataque!",
				"Bora! Pegou a bola e disparou!",
				"Virou a jogada rapidinho!"
			]
		}
	},
	"cross": {
		"priority": 60,
		"cooldown": 6,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Cruzou para a região do gol!",
				"Levantamento vindo da lateral!",
				"Bola cruzada na direção do companheiro!"
			],
			"gozinho": [
				"Cruzou lá do canto!",
				"Mandou a bola pro meio!",
				"Olha o cruzamento na pelada!"
			]
		}
	},
	"aerial_shot": {
		"priority": 72,
		"cooldown": 5,
		"role": "narrador",
		"variants": {
			"fut_fight": [
				"Finalizou pelo alto!",
				"Que tentativa de finalização aérea!",
				"Pegou a bola no ar e bateu!"
			],
			"gozinho": [
				"Bateu com a bola no ar!",
				"Olha a finalização aérea!",
				"Mandou de primeira pelo alto!"
			]
		}
	}
}


static func mode_for(field: int) -> String:
	return "gozinho" if field == C.FIELD_STREET else "fut_fight"


static func lines(field: int, category: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not BANK.has(category):
		return result
	var entry: Dictionary = BANK[category]
	var mode := mode_for(field)
	var phrases: Array = entry["variants"].get(mode, [])
	for i in phrases.size():
		var id := "%s_%02d" % [category, i + 1]
		var role: String = entry["role"]
		var phrase: String = phrases[i]
		result.append({"id": mode + "/" + id, "category": category,
			"role": role, "text": phrase, "priority": int(entry["priority"]),
			"cooldown": float(entry["cooldown"]),
			"audio": "%s/%s/%s/%s.ogg" % [ROOT, mode, role, id],
			"duration": clampf(0.7 + float(phrase.length()) / 15.0, 1.4, 4.5)})
	return result


static func category_for(event: Dictionary, field: int, score: Array) -> String:
	match str(event.get("type", "")):
		"goal":
			if bool(event.get("own", false)):
				return "own_goal"
			if bool(event.get("overtime", false)):
				return "golden_goal"
			if bool(event.get("late_lead", false)):
				return "late_lead"
			if score.size() == 2 and score[0] == score[1]:
				return "equalizer"
			return "goal"
		"kick":
			match str(event.get("kind", "")):
				"fire_shot": return "fire"
				"shot": return "shot"
				"pass": return "pass"
				"lob": return "lob"
		"fire_shot": return "fire"
		"save":
			if field == C.FIELD_STREET:
				return ""
			return "parry" if event.has("catch") and not bool(event["catch"]) else "save"
		"shot_block": return "shot_block"
		"combination": return "combination"
		"cross": return "cross"
		"aerial": return "aerial_shot" if bool(event.get("shot", false)) else ""
		"post": return "post"
		"skill": return "dribble" if bool(event.get("dribble", false)) else ""
		"tackle": return "tackle" if bool(event.get("won_ball", true)) else ""
		"combat_down": return "down"
		"combat_hit": return "block" if bool(event.get("blocked", false)) else ""
		"foul":
			if bool(event.get("penalty", false)):
				return "penalty"
			match str(event.get("card", "")):
				"red", "second_yellow": return "red_card"
				"yellow": return "yellow_card"
			return "foul"
		"receive": return "chest_control" if float(event.get("height", 0.0)) > 0.85 else ""
		"combat_stagger": return "interrupted" if bool(event.get("interrupted", false)) else ""
		"traffic_begin": return "traffic_begin" if field == C.FIELD_STREET else ""
		"traffic_end": return "traffic_end" if field == C.FIELD_STREET else ""
		"street_restart": return "restart" if field == C.FIELD_STREET else ""
		"overtime": return "overtime"
		"fulltime": return "fulltime"
	return ""
