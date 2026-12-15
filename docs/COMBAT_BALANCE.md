# Equilíbrio de combate e poderes

Os quatro níveis passam a usar perfis de decisão específicos em partidas competitivas com controle humano. A CPU deve manter o alvo de golpe ao alcance durante um intervalo de leitura antes de agir. Uma pausa na oportunidade ou mudança de alvo reinicia a leitura. Golpes e poderes de atletas da mesma equipe controlados pela CPU têm intervalos compartilhados, além das recargas individuais existentes.

| Dificuldade | Leitura do golpe | Intervalo de golpes da CPU | Intervalo de poderes da CPU |
|---|---:|---:|---:|
| Fácil | 0,50 s | 1,85 s | 5,0 s |
| Normal | 0,33 s | 1,35 s | 3,8 s |
| Difícil | 0,22 s | 0,95 s | 2,9 s |
| Pro | 0,14 s | 0,75 s | 2,2 s |

Os tempos são convertidos para ticks de 60 Hz. A reserva de resistência exigida pela IA também varia, e a guarda defensiva tem uma duração curta e intervalo de recuperação. A supervelocidade só é usada em perseguições disputadas, contra um adversário em fuga ou em avanço com corredor disponível; a decisão usa estimativas simples de chegada, não uma garantia de sucesso. O chute de fogo escolhe entre os alvos reais do gol, evitando corredores bloqueados. Os comandos humanos não passam pelos intervalos coletivos.

A energia por passe agora exige a recepção do passe efetivamente liberado para aquele companheiro, com o mesmo identificador de toque e último autor. Desvios, interrupções, interceptações e ganhos repetidos não concedem o bônus indevidamente. Os valores dos bônus e custos não mudaram; a correção vale também para treino e simulações CPU contra CPU. O HUD e o botão de poder consultam a mesma disponibilidade do motor.

Não mudamos dano, alcance, custo, velocidade, tempo de recarga individual, duração de poderes ou física da bola. As decisões antigas de combate da CPU em treino livre e CPU contra CPU foram preservadas. Os parâmetros táticos são iniciais e devem ser avaliados em partidas completas; não são uma garantia de equilíbrio final.
