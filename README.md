# Battle Kick

Futebol de rua 3D com combate e poderes sobrenaturais, para PC e Android, em Godot.

## Base técnica

[OpenPitchbox](https://github.com/iampopovich/OpenPitchbox), revisão `321499c305c443343083160751bdabf070f03b72`, código MIT. Personagens, animações e demais recursos mantêm suas licenças originais. A importação integral foi concluída. Veja [UPSTREAM.md](UPSTREAM.md) e [LICENSE](LICENSE) para créditos e licenças.

## Primeira etapa

1. Importação da base e preservação de créditos e recursos: concluída.
2. Validação automatizada da base: configurada; consulte Actions para o resultado.
3. Integrar combate, resistência, atordoamento e poderes com recarga.
4. Testar IA, controles PC/Android e equilíbrio de jogo.

As regras de combate são propostas de desenvolvimento; ainda não estão implementadas.

## Quadra urbana

O modo de rua utiliza concreto pintado, paredes de rebote, alambrados, bancos, iluminação e cenário urbano procedurais. A arena clássica permanece disponível pela configuração `street_combat: false`. A superfície e as decorações não alteram o motor de física. Arte e iluminação ainda precisam de revisão visual em partida.

## Campos selecionáveis

- **Sports court:** quadra esportiva com traves, redes e rebotes.
- **Street - sandals:** rua asfaltada com duas sandálias por gol.
- **Dirt field - stones:** terreno de terra batida com duas pedras por gol.

Os dois campos improvisados não têm redes nem paredes invisíveis: a bola fora retorna à equipe adversária após uma reposição rápida. A abertura inicial é de 3,6 m, com altura virtual de 1,25 m. As dimensões do campo e equipes de seis permanecem iguais enquanto se avalia o equilíbrio. Todos os campos de exibição e treino mantêm combate e poderes.

## Carros nos campos improvisados

Em partidas de rua e terreno, um carro atravessa o campo periodicamente. A pausa só inicia durante posse estável, não durante um chute ou gol. O cronômetro, bola, jogadores, resistência, recargas e placar ficam congelados; o deslocamento para dar passagem é visual. Depois da passagem, a partida retoma exatamente do estado anterior. Intervalos iniciais de 28 a 48 segundos de jogo, com interrupção de 8,25 segundos. Quadra esportiva e treino não recebem carros. Valores provisórios.
