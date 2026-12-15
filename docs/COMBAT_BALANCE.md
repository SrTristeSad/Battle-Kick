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

## Domínio sob pressão e disputas de posse

Em jogo ativo, o toque normal do atleta controlado recebe uma pequena correção somente quando há um adversário próximo do pé exposto e o comando direcional aponta para longe dele. A correção interpola até 0,14 m, não aumenta o alcance normal e é removida quando a ameaça desaparece, a posse muda ou uma ação especial começa. Guarda, finta, peito, preparação de chute e bola parada conservam as respectivas regras. Sem comando direcional não há esquiva automática. Em contatos rasteiros simultâneos de partidas interativas, a ordenação considera orientação e velocidade relativa com penalidade equivalente a no máximo 0,08 m; o raio real de domínio e a prioridade do contato sobre a assistência permanecem. A ordenação de desarmes em pé usa os mesmos fatores físicos da taxa existente, incluindo proteção geométrica na rua; não altera a taxa individual, alcance ou custos. A animação distingue o peito confirmado pelo motor do contato de pé e reduz o deslocamento da pose sobre as pernas durante a corrida, sem bloquear comandos. Os valores de ajuste são iniciais e precisam de avaliação prática.

## Coordenação defensiva em partidas interativas

A pressão é reservada ao atleta manual somente quando ele já está no alcance normal de desarme ou o comando aponta para a bola/interceptação. Caso contrário, um companheiro disponível assume. A margem manual de 0,60 s é comparada ao melhor tempo elegível sem acumular a margem entre controles; a histerese de 0,35 s preserva as trocas da CPU. Mudanças de controle ou indisponibilidade dos responsáveis durante os comandos humanos recalculam a organização antes das decisões da IA. A pressão distante procura o ombro interno do portador sem aumentar alcance ou velocidade; próxima da bola, volta a mirá-la. Cobertura e marcação tentam manter separação de 2,5 m na rua e 2,8 m na quadra, escolhendo o ponto legal mais próximo. A cobertura antecipa passes adversários confirmados, mas não destinos expirados ou invalidados por outro toque. A organização clássica da CPU contra CPU e do treino permanece. Parâmetros táticos iniciais, sujeitos a avaliação prática.

## Continuidade das jogadas ofensivas

Uma tabelinha confirmada pode corrigir sua rota uma única vez se o destino ficar marcado, a linha de retorno fechar ou a corrida deixar de oferecer avanço. A reavaliação ocorre a cada 0,18 s, usa apenas o tempo restante da janela original de 1,8 s e não altera velocidade, alcance ou posse. Se não existir alternativa segura, ou o novo destino fechar, o atleta volta ao plano normal. Em ataques pelos flancos, o apoio avançado avalia destinos centrais e do lado oposto, preservando o apoio recuado. O bônus de cruzamento exige um destino alcançável e espaço livre atual e previsto. A assistência de mira de cruzamento respeita a parada planejada de um recebedor controlado pela IA; o recebedor humano mantém sua liberdade. A previsão de chegada é limitada a 0,85 s e 2,2 m de movimento dos defensores, incluindo goleiros ativos na quadra. Os buffers aéreos da IA em partidas interativas ficam vinculados ao contato real; jogadores de apoio não disputam indiscriminadamente a mesma bola. A organização clássica de CPU contra CPU e treino é preservada para as novas decisões de apoio. Os parâmetros são iniciais, sem garantias de passe ou finalização.
