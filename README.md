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
