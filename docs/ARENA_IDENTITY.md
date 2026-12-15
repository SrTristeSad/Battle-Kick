# Identidade visual dos cenários

## Gozinho
Os cinco modelos de casas importados continuam sendo usados com suas licenças originais. Os materiais de paredes, tijolos, telhas e acabamento recebem paletas distintas por instância. Foram adicionadas placas de comércio fictício em português, identificação de rua e pequenos espaços plantados entre casas. As duas faixas de trânsito, a largura jogável de dez metros, os gols improvisados e a calçada continuam intactos. Objetos novos ficam do lado distante, atrás da calçada.

## Fut Fight
Duas arquibancadas pequenas, três níveis de assentos, faixas das equipes, corrimãos e moldura arquitetônica junto ao mural existente. A torcida usa o sistema MultiMesh anterior e reage à partida. Não há novos holofotes nem arquitetura elevada no lado da câmera. A quadra mantém as dimensões, paleta, limites físicos, muros frontais baixos e redes originais.

As peças repetidas são agrupadas em MultiMesh com cores por instância. A configuração gráfica baixa reduz a vegetação e os espectadores. Nenhuma nova peça decorativa recebe colisão ou altera a simulação. A reformulação é procedural sobre os recursos existentes, não uma nova biblioteca de modelos. A inspeção visual em PC e Android continua necessária.

## Agrupamento de decoração estática

A quadra agrupa 34 peças de telhados, bancos, suportes e luminárias em cinco MultiMeshes, preservando os materiais originais, inclusive a emissão. A rua de asfalto mantém oito tampas de drenagem em dois grupos independentes, um por calçada. Na rua de terra, 44 peças de árvores e cerca distante são agrupadas em três MultiMeshes. Nenhum objeto foi removido desses conjuntos. Os limites de visibilidade são calculados a partir das transformações reais, e as sombras originais são mantidas no perfil completo. Os modelos importados, redes, placas, muros frontais e a visibilidade independente das construções próximas permanecem separados. Os números descrevem grupos de instâncias, não medições de FPS nem chamadas de GPU observadas.

## Reutilização entre partidas

A textura das marcações do campo é compartilhada por dimensões e tipo de campo (até quatro entradas); caixas de mesma dimensão também compartilham malha. Os materiais de decoração e de personagens e as malhas de acessórios usam caches limitados por quantidade de recursos, com descarte das referências menos recentes. Objetos ativos conservam seus recursos mesmo após a expulsão do cache. Os materiais animados por jogador continuam individuais. O encerramento da partida libera o histórico de replay e os clipes locais de narração após registrar o resultado, interrompendo o processamento da partida encerrada. Esses limites não representam medições de memória em MB; a economia de tempo de carregamento e RAM precisa de medição em dispositivos reais.


## Etapa 108 — bairro ampliado e sem pedestres genéricos

A rua principal tem 90 m de extensão visual, com cruzamentos em X ±22,5 m e duas vias paralelas adicionais em cada lado, conectadas às transversais. A fachada importada próxima é mantida e ganha duas fileiras ao fundo de cada lado (32 novas construções com alturas, telhados, cores, janelas e portas variados). As calçadas abrem nos cruzamentos e nenhuma casa invade a passagem. As novas casas são MultiMeshes sem sombras próprias nem colisões; permanecem fora do campo. Durante a interrupção de trânsito, a câmera usa uma visão elevada que inclui o corredor inteiro do carro, os cruzamentos e a primeira fileira de fundo, voltando à preferência original ao reiniciar. Os espectadores da rua não são mais instanciados, sem afetar os seis atletas ativos. Mantidos os modelos e animações dos atletas, com material de pele/roupa mais fosco e leve; não foi feita substituição por novos personagens. Sem alteração das dimensões de jogo, regras, duração de trânsito, física ou público do Fut Fight. A atualização corrige também a expectativa obsoleta do teste de guarda da etapa 107, mantendo verificações de preparação de chute e guarda da IA.
