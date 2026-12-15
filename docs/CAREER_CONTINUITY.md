# Carreira — calendário e continuidade

Mantidas as quatro divisões, 16 clubes por divisão, 15 rodadas, oito classificados, quartas/semifinal/final, gol de ouro, acesso dos dois finalistas e rebaixamento dos dois últimos quando aplicável. A carreira continua em Fut Fight (6 x 6); nenhum novo formato de torneio foi introduzido.

- Calendário: a agenda apresenta adversário, mando, placar, vitória/empate/derrota e próxima partida. Jogos conhecidos da fase final são acrescentados conforme a progressão.
- Novas temporadas têm sete ou oito mandos de campo por clube, sem alterar a lista de adversários. Agendas já salvas não são reescritas.
- Ao encerrar uma temporada, classificação, destaques e calendário usam os clubes que realmente a disputaram. A nova divisão aparece separadamente; o histórico inclui promoção/rebaixamento.
- O resultado e a evolução pendente são persistidos juntos. Ao reabrir uma carreira, o jogador retorna à escolha de atributos se houver uma evolução ainda não confirmada. Confirmar consome a recompensa uma única vez. Os saves v1 continuam legíveis, mas não recuperam recompensas que nunca foram gravadas.
- Um identificador da partida protege contra callbacks atrasados ou duplicados. Não se pula uma partida do usuário. Empates na fase final precisam de gol de ouro. Desistência mantém derrota por 0–3 e não dá evolução.
- Os testes não substituem uma avaliação de várias temporadas jogadas. A progressão por desempenho e os valores dos atributos continuam os anteriores. A gravação em disco ainda depende do sistema de arquivos; não foi introduzida recuperação automática de arquivos corrompidos.
