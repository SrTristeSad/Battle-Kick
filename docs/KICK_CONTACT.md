# Contato, rotação e potência

A liberação conserva o wind-up de 0,1 s, com tolerância numérica para evitar um tick extra aos 60 Hz. A recuperação começa exatamente no contato. O render não mostra a preparação do chute quando a bola já foi liberada. Perder a posse antes do contato não gera chute.

Os eventos guardam a posição, velocidade limitada e identificador do toque antes da integração. Os impactos usam esses dados e a intensidade é proporcional à velocidade em cada modo. Chutes fortes do jogador humano recebem uma pequena resposta da câmera. Passes comuns não ganham impacto de chute. Velocidade, mira, dano e custos permanecem iguais; a alteração de simulação é a correção da duração do wind-up.

A bola visível gira pelo deslocamento apresentado, com eixo e sentido coerentes com o rolamento. Em voo usa rotação visual reduzida, não spin físico. Pausa, posse nas mãos e teleportes grandes não geram rotação falsa. O goleiro usa a pose das mãos do quadro atual. As transições de replay reiniciam o histórico de movimento. Não há IK novo de contato nem alteração da curva da bola.

A validação anterior exigia três acentos antigos em vez dos quatro do perfil alto, e a mesma esfera para brasas e rastro, agora malhas distintas. As verificações foram atualizadas para manter a cobertura de quantidade, cache e independência dos transforms. Cinco novos testes cobrem contato, interrupção, posição dos efeitos, rotação e intensidade. A coincidência visual pé/bola e a sensação de jogo ainda exigem avaliação humana.
