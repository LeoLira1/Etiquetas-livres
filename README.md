# Etiquetas Livres

App Android que manda **comandos ZPL prontos** para a Zebra por **Bluetooth clássico (SPP)**.

Diferente do [Etiquetas CAMDA](https://github.com/LeoLira1/etiquetaszebra), este app **não monta ZPL**: ele lê a fila
`fila_etiquetas_livres` no Turso e envia o campo `zpl` do jeito que está, repetido pelo número de cliques. Serve para
qualquer etiqueta: placas, avisos, sementes, preço, QR, layouts diferentes do padrão, etc.

1. No chat, você pede as etiquetas ao Claude. Ele monta o ZPL e grava tudo de uma vez com `adicionar_etiqueta_livre`
   (no [camda-mcp](https://github.com/LeoLira1/camda-mcp)), num **lote** (ex.: "Gôndola 3").
2. O app mostra a fila em até 30 s, agrupada por lote. Você confere e manda imprimir.
3. Ou cola um ZPL na mão no próprio app.

## No app

- **Lotes**: cada lote mostra o nome, quantos itens, quantos pendentes e quantos cliques faltam. 🤖 quando veio do Claude.
- **Cada item**: descrição, 📍 instrução (onde colar), os textos do ZPL (campos `^FD`, para conferir de olho), **N cliques**.
- **Ações**
  - **Lote** (no cabeçalho do lote): imprime os pendentes do lote; se o lote já foi todo impresso, vira **Reimprimir**.
  - ⋮ do lote: **Selecionar o lote** / **Apagar o lote**.
  - ☑️ marque itens (de qualquer lote) → **Imprimir selecionados**.
  - 🖨️ no item: imprimir um / ↻ reimprimir.
  - 🗑️ no item: apagar.
  - ⋮ no topo: **Limpar impressos** / **Limpar tudo**.
- Impresso **não some**: fica verde com "✓ impresso 14:32", para reimprimir se sair errado.
- **Toque no item** → **pré-visualização**: lista os textos dos campos `^FD` com posição (`^FO`/`^FT`) e tipo
  (texto, código de barras, QR), tamanho em bytes, `^PQ`, aviso de imagem (`^GF`) e o ZPL cru. Dá para imprimir dali.
  É uma prévia **de texto**: não desenha a etiqueta.
- **Colar ZPL** (botão de baixo): descrição, onde colar (opcional), lote (opcional; sem ele vira "Manual DD/MM"),
  o ZPL (botão 📋 cola da área de transferência) e os cliques. Mostra na hora se o ZPL começa com `^XA` e termina
  com `^XZ`, e tem **Pré-visualizar** antes de **Adicionar à fila**.
- 🖨️ no topo: escolher a Zebra (entre as já pareadas), reconectar, etiqueta de teste e o diário da conexão.
- **Offline**: tudo grava primeiro no aparelho e sobe para o Turso quando a rede volta (a cada 30 s com o app aberto,
  ao voltar para o app e ao puxar a lista para baixo).

## Regras do ZPL

- A **única** validação (no app e no MCP): o comando começa com `^XA` e termina com `^XZ` (espaços e quebras de linha
  nas pontas não contam).
- **Nenhuma** regra de layout, tamanho ou conteúdo: o ZPL é gravado e enviado do jeito que chega (acento, `^CI28`,
  `^PQ`, imagem `^GF`, várias etiquetas no mesmo comando — o que vier).
- **Sem limite de tamanho**: o app manda o comando inteiro. Por dentro ele quebra o envio em pedaços de 2 KB, um atrás
  do outro, só para não entupir o Bluetooth; a Zebra recebe tudo em sequência.
- **Cliques** = quantas vezes o app manda o mesmo ZPL (pausa de 250 ms entre um e outro). Se o seu ZPL já tem `^PQ`,
  cada clique imprime as cópias do `^PQ`.

## Banco (Turso)

Mesmo banco do CAMDA Estoque, **uma tabela nova** `fila_etiquetas_livres` (criada sozinha, pelo app ou pelo MCP, com o
mesmo esquema). Nenhuma outra tabela é alterada — a `fila_etiquetas` do Etiquetas CAMDA fica intacta.

| Coluna | Conteúdo |
|---|---|
| `id` | 10 caracteres hex (sorteados no aparelho ou no MCP) |
| `lote` | nome do lote (ex.: "Gôndola 3"; do MCP sem nome: "Claude DD/MM HH:MM"; colado no app sem nome: "Manual DD/MM") |
| `descricao` | o que é a etiqueta |
| `instrucao` | onde colar / observação (pode ser vazio) |
| `zpl` | o comando, de `^XA` a `^XZ`, sem alteração |
| `cliques` | quantas vezes mandar (padrão 1) |
| `status` | `pendente` ou `impresso` |
| `criado_em`, `impresso_em` | horário de Brasília `AAAA-MM-DD HH:MM:SS` |
| `origem` | `app` ou `Claude (MCP)` |

O token fica **só no aparelho** (⚙️ → URL + token do Turso, os mesmos do Gondolas/Risca/Etiquetas CAMDA). Nunca vai
para o repositório nem para o APK.

### Ferramentas do MCP (camda-mcp)

| Ferramenta | O que faz |
|---|---|
| `adicionar_etiqueta_livre(itens[], lote?)` | Grava a lista toda numa chamada (tudo ou nada). Cada item: `descricao`, `instrucao?`, `zpl`, `cliques?`. |
| `ver_fila_etiquetas_livres(lote?, status?, incluir_zpl?)` | Lista por lote e status. |
| `limpar_fila_etiquetas_livres(lote?)` | Sem lote: apaga os impressos. Com lote: apaga o lote inteiro. |

## Instalar (sem PC)

1. Celular: `github.com/LeoLira1/Etiquetas-livres` → **Actions** → **Build & Release APK** → **Run workflow**.
2. Espere a bolinha ficar verde (roda `flutter analyze`, `flutter test` e a verificação do SQL).
3. Aba **Releases** → mais recente → baixe **app-release.apk** e instale.
4. Abra o app → ⚙️ → URL + token → **Testar** → **Salvar**.

Pacote `com.camda.etiquetas_livres` (convive com o Etiquetas CAMDA no mesmo celular). Para o APK novo atualizar o antigo
por cima, cadastre o secret `DEBUG_KEYSTORE_BASE64` (o mesmo do Risca/Etiquetas CAMDA); sem ele, desinstale e instale
de novo a cada versão.

## Primeiro teste na Zebra

1. Pareie a Zebra em Configurações do Android › Bluetooth (senha 0000 ou 1234, se pedir).
2. **Feche o Serial Bluetooth Terminal e o Etiquetas CAMDA** (só um app fala com a Zebra por vez).
3. App → 🖨️ → **Escolher a Zebra** → permita "Dispositivos por perto" → toque na Zebra → **Etiqueta de teste**
   (sai um par com "TESTE LIVRE / ZEBRA OK").

## Bluetooth

Plugin `flutter_bluetooth_classic_serial` (Android, RFCOMM/SPP, bytes brutos) + `permission_handler`
(BLUETOOTH_CONNECT/SCAN do Android 12+). Lembra a Zebra escolhida e reconecta sozinho (2 s, 4 s, 8 s, 15 s, 30 s…);
com o app em segundo plano as tentativas param e voltam ao abrir. Mensagens claras para: permissão negada, Bluetooth
desligado, nenhum aparelho pareado e falha de conexão. Mesma base do Etiquetas CAMDA.

## Desenvolvimento

```bash
flutter pub get && flutter analyze && flutter test
python3 tool/verify_sql.py            # roda os SQLs reais do app num SQLite (e compara com o camda-mcp ao lado)
./tool/preparar_android.sh && dart run flutter_launcher_icons && flutter build apk --release
python3 tool/gerar_icone.py           # refaz os PNGs do ícone (laranja, para não confundir com o Etiquetas CAMDA)
```

O projeto `android/` não fica no repositório: `tool/preparar_android.sh` o gera (como no Gondolas/Risca/Etiquetas CAMDA).

| Arquivo | O quê |
|---|---|
| `lib/item_livre.dart` | o item, a validação `^XA…^XZ` e o agrupamento por lote |
| `lib/zpl_previa.dart` | a leitura dos campos `^FD` para a pré-visualização |
| `lib/repositorio.dart` | fila offline + sincronização com o Turso |
| `lib/turso_remoto.dart` | os SQLs (esquema igual ao do camda-mcp) |
| `lib/impressora.dart`, `lib/porta_serial.dart` | Bluetooth, reconexão e envio em pedaços |
| `lib/tela_fila.dart`, `lib/tela_colar.dart`, `lib/tela_previa.dart` | as telas |
