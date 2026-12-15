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
