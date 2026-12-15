# Ambientação sonora

A narração continua em um canal independente; este módulo não modifica a simulação.
Os efeitos são gerados em PCM mono a 22.050 Hz, com sementes próprias, durante a preparação do primeiro jogo de cada modo e reutilizados em memória. São efeitos procedurais provisórios, não gravações de ambientes reais.

- Fut Fight: passos de quadra, torcida mais presente, rede e reação esportiva.
- Gozinho: passos e quique de asfalto/terra, reação menor, ruído ambiente de rua e motores posicionados nas duas faixas do trânsito.
- Ambos: impacto de golpe, defesa, queda, recepção, finta e poderes diferentes.
- A voz de maior prioridade pode substituir um efeito menos importante quando os dez canais estiverem ocupados. Eventos coincidentes (por exemplo save/catch) são consolidados.
- O som dos passos segue a velocidade real, com cadência aproximada; não se trata de sincronização de captura de movimento.
- O controle Ambiente e trânsito é independente dos efeitos sonoros e da torcida. Pausar interrompe os motores e efeitos transitórios. Os motores são silenciados durante reprises.
- Nenhum áudio adicional é baixado durante a partida.

Os ganhos e timbres devem ser ajustados depois de escuta em dispositivo real.

## Reações dinâmicas e mixagem

A torcida aumenta gradualmente de intensidade em ataques próximos ao gol e chutes na direção da meta. Bloqueios, defesas, trave, cruzamentos e gols produzem reações de intensidade distinta, sem somar eventos duplicados. O Gozinho tem uma variação de volume menor e a torcida diminui durante o trânsito. Pausas congelam a evolução da reação; reprises não geram nova tensão baseada na partida ao vivo.

Os sons de comemoração e lamento respeitam o controle Torcida; impactos e vinhetas continuam no controle Efeitos. A redução de volume durante a voz também afeta efeitos já em reprodução, com ataque e retorno graduais. Apitos e efeitos críticos mantêm o nível de volume. Nenhuma amostra adicional foi criada nesta etapa; a qualidade da mixagem ainda requer escuta em PC e Android.

## Etapa 71 — superfícies, contatos e proximidade

O Fut Fight conserva a camada de torcida da arena. Gozinho usa um novo murmúrio procedural de bairro, separado da base de rua e dos motores, no mesmo canal de torcida. Não são vozes gravadas ou inteligíveis. O carregamento inicial seleciona apenas os passos, quiques, raspagens e ambientes do modo/superfície, reutilizando o cache compartilhado. Nove amostras curtas distinguem elevação da bola, cabeçada, domínio de peito, bloqueio de chute, espalmada, golpe fortalecido e raspagens de carrinho na quadra, asfalto e terra. O subtipo real do contato seleciona uma única batida; cabeçada não toca o chute genérico por cima e golpe fortalecido bloqueado mantém o som de guarda. Variações de pitch não usam o RNG da partida.

Os sons físicos rotineiros podem perder até 8 dB conforme a distância dos focos de atenção (bola e atletas controlados). É atenuação de proximidade, não pan estéreo ou nova espacialização 3D; apitos, torcida e vinhetas mantêm a mixagem. Motores continuam posicionados em 3D. Os passos medem deslocamento entre ticks, descartando teleporte, atleta parado e interrupções. O intervalo global de passos permanece em 0,11 s, priorizando atletas controlados e deslocamentos próximos. Replay, pausa e paralisação limpam os acumuladores. O total de dez canais de efeitos permanece, com prioridades e ducking anteriores. As amostras são procedurais provisórias; qualidade acústica e custo real ainda exigem teste de escuta e desempenho.
