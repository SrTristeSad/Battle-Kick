# Diagnóstico e validação local — etapa 91

## Estado conhecido

Etapa 87: validação, Windows e Android aprovados. Etapas 88–90: workflows concluídos com falha e logs/etapas indisponíveis. Os três workflows da etapa 90 terminaram em quatro segundos; os três da etapa 89 foram reexecutados e falharam novamente sem logs. Não é possível afirmar se há problema de cobrança, capacidade dos runners, permissões, dependências ou código. A última compilação confirmada continua sendo a etapa 87.

O workflow **Battle Kick CI runner diagnostic** é acionado ao publicar alterações em seu arquivo ou manualmente. Ele não baixa o editor, exporta binários ou executa o jogo. Os marcadores BK_CI_RUNNER_STARTED, BK_CI_CHECKOUT_OK e BK_CI_RELEASE_METADATA_OK isolam inicialização, checkout e acesso aos metadados da versão fixada. Se a execução terminar antes do primeiro marcador e não disponibilizar etapas/logs, inspecione a página Actions e as configurações de Actions/faturamento do proprietário; não altere limites ou planos sem confirmação. Se o diagnóstico passar, reexecute Validate Battle Kick e investigue os logs de importação e testes. Os workflows existentes continuam obrigatórios; nenhum critério foi removido.

## Executar os testes no Windows sem Actions

Pré-requisitos: cópia completa atualizada do repositório, Python 3 e o editor Godot da versão fixada em .github/workflows/validate.yml (4.7.2 nesta revisão). Use o executável de console do Godot no Windows. Na raiz do projeto, pelo Prompt de Comando:

```bat
tools\windows\Validar-projeto.bat --godot "C:\Godot\Godot_v4.7.2-stable_win64_console.exe"
```

Adapte o caminho à sua instalação. Se godot estiver no PATH ou GODOT_EXE estiver configurado, execute o BAT sem argumentos. Para verificar apenas importação e regressões, acrescente --quick. Em Linux ou outro sistema com Python 3, use python3 tools/validate_local.py --godot /caminho/godot.

O script verifica a versão, copia o projeto para uma pasta temporária sem .git, .godot, .local ou build, define um nome exclusivo para user:// e redireciona os diretórios de dados do processo. A pasta original de saves não é usada como destino de teste. Não instala dependências, altera arquivos de projeto originais ou exclui saves. A cópia temporária é removida ao terminar; os logs ficam em .local/validation/<identificador>. Em plataformas que ignorem as variáveis de ambiente, o Godot poderá deixar uma pasta de validação exclusiva no diretório de dados do sistema.

A suíte completa confere importação, testes Python, testes GDScript, 12 cenários de estabilidade, 8 de equilíbrio e 40 de táticas da carreira. Falha de processo, erro de script ou ausência do resumo esperado interrompe a validação com código diferente de zero. Consulte o arquivo .log correspondente. A opção --quick não executa os 60 cenários adicionais. O resultado local não comprova exportação Windows, assinatura APK nem testes visuais. As verificações de pacotes permanecem separadas.

Os quatro testes unitários novos verificam cópia isolada, preservação dos arquivos originais, versão fixada, resolução de executável e detecção de falhas. A execução completa do Godot ainda requer o editor instalado ou um runner funcional.


## Etapa 92 — matriz tática

O diagnóstico mínimo da etapa 91 também terminou com falha em sete segundos, sem etapas ou logs. A investigação permanece bloqueada; nenhum resultado novo de Godot foi confirmado. O modo completo de validação local e o workflow principal incluem agora 40 partidas táticas. Para executar apenas a matriz em um projeto já importado: `godot --headless --script res://tools/run_match_soak.gd -- res://match-tactics.json 45 tactics`. Prefira a validação local isolada para proteger os saves. Os relatórios incluem o perfil inicial, lado, tempo em cada estratégia, mudanças e seus instantes. A matriz testa invariantes, não certifica equilíbrio competitivo. A opção rápida continua pulando as matrizes estendidas.
