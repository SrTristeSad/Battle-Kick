# Battle Kick

Futebol de rua 3D com combate e poderes sobrenaturais, para PC e Android, em Godot.

## Base técnica

[OpenPitchbox](https://github.com/iampopovich/OpenPitchbox), revisão `321499c305c443343083160751bdabf070f03b72`, código MIT. Personagens, animações e demais recursos mantêm suas licenças originais. A importação integral foi concluída. Veja [UPSTREAM.md](UPSTREAM.md) e [LICENSE](LICENSE) para créditos e licenças.

## Primeira etapa

1. Importação da base e preservação de créditos e recursos: concluída.
2. Validação automatizada da base: configurada; consulte Actions para o resultado.
3. Integrar combate, resistência, atordoamento e poderes com recarga.
4. Testar IA, controles PC/Android e equilíbrio de jogo.

Combate, energia e três poderes iniciais estão implementados, com testes automatizados.

## Modos selecionáveis

- **Sports court:** quadra esportiva com traves, redes, rebotes e goleiros (6 contra 6).
- **Street - improvised goals:** futebol de rua sem goleiros (5 contra 5 inicialmente). A cada partida, os gols são marcados por sandálias, pedras ou uma de cada por gol. A combinação é visual e não altera as regras. Asfalto e terra são variações de cenário e atrito, independentes dos marcadores.

No futebol de rua, a bola fora retorna à equipe adversária após uma reposição rápida. A abertura inicial é de 3,6 m, com altura virtual de 1,25 m. Não há redes nem paredes invisíveis. Os dois modos mantêm combate e poderes. A configuração antiga de campo de pedras é migrada para o mesmo modo de rua.

## Carros no futebol de rua

Durante partidas de rua, carros passam periodicamente. A pausa só inicia durante posse estável, não durante um chute ou gol. O cronômetro, bola, jogadores, resistência, recargas e placar ficam congelados; o deslocamento para dar passagem é visual. Depois da passagem, a partida retoma exatamente do estado anterior. Intervalos iniciais de 28 a 48 segundos de jogo, com interrupção de 8,25 segundos. Quadra esportiva e treino não recebem carros. Valores provisórios.
