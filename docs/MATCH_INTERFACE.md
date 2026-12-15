# Interface das partidas

A distribuição compacta é o padrão novo, com chute e passe maiores e controles secundários agrupados. A clássica continua disponível em Opções > Toque e movimento. As ações e os eventos de toque continuam os mesmos, inclusive carregar o chute ao segurar e finalizar ao soltar. O desenho e a detecção usam as mesmas regiões e respeitam os recortes do dispositivo. Os indicadores de carga do chute e energia de poder apenas refletem o estado da simulação. Não disparam comandos.

O placar é mais contrastante, adapta fontes e espaçamentos a telas estreitas, e destaca os últimos 15 segundos. A resistência passa a ter nome e porcentagem. O radar pode ser desativado. Quando há controle por toque, seu tamanho e posição usam o espaço entre a base do direcional e os botões; se esse espaço for insuficiente, fica oculto. As legendas migram para abaixo dos avisos de eventos quando a faixa inferior for estreita. A troca para teclado/joystick libera a área reservada ao toque.

A validação de cenário anterior foi corrigida para usar os limites CPU dos mesmos transforms enviados ao MultiMesh e aos limites de culling. O backend dummy do Godot headless não oferece leitura de cor/transform por instância. Os testes continuam verificando a posição das decorações e incluem uma peça propositalmente cruzando o limite; verificações do renderer são usadas quando disponível.

Falta inspeção visual e ergonomia em dispositivos físicos. Os botões mantêm um direcional flutuante/fixo e inclinação, sem alterar a lógica do futebol.
