import 'dart:async';

// O Flutter 3.47+ moveu o Material para o pacote material_ui; o import antigo segue funcionando.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'armazenamento.dart';
import 'config_page.dart';
import 'impressora.dart';
import 'item_livre.dart';
import 'painel_impressora.dart';
import 'porta_serial.dart';
import 'repositorio.dart';
import 'tela_colar.dart';
import 'tela_previa.dart';
import 'zpl_previa.dart';

const _verde = Color(0xFF2E9E5B);
const _ambar = Color(0xFFE6B800);

/// Tela principal: a fila agrupada por lote, o estado da Zebra e os botoes de imprimir/apagar.
class TelaFila extends StatefulWidget {
  const TelaFila({
    super.key,
    required this.repo,
    required this.impressora,
    required this.armazem,
    this.criarFonte = criarFontePadrao,
    this.intervaloSync = const Duration(seconds: 30),
  });

  final RepositorioFila repo;
  final Impressora impressora;
  final Armazenamento armazem;
  final CriarFonte criarFonte;

  /// Enquanto a tela esta aberta, busca novidades (o que o Claude lancou) a cada tanto.
  final Duration intervaloSync;

  @override
  State<TelaFila> createState() => _TelaFilaState();
}

class _TelaFilaState extends State<TelaFila> with WidgetsBindingObserver {
  final Set<String> _marcados = {};
  Timer? _timer;
  bool _imprimindo = false;
  String? _progresso;

  RepositorioFila get repo => widget.repo;
  Impressora get imp => widget.impressora;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(widget.intervaloSync, (_) => repo.sincronizar());
    unawaited(repo.sincronizar());
    if (imp.escolhida != null) unawaited(imp.conectar());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(repo.sincronizar());
      imp.aoVoltarParaOApp();
    }
    if (state == AppLifecycleState.paused) imp.aoIrParaSegundoPlano();
  }

  void _aviso(String msg, {bool erro = false}) {
    if (!mounted) return;
    final cs = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: erro ? cs.error : null,
        duration: Duration(seconds: erro ? 8 : 3),
      ));
  }

  /// Imprime os itens na ordem. Cada item manda o seu ZPL [ItemLivre.cliques] vezes, do jeito que
  /// esta, e so quando o item inteiro foi enviado vira "impresso". Se cair no meio, o que ja saiu
  /// fica marcado.
  Future<void> _imprimir(List<ItemLivre> itens) async {
    if (itens.isEmpty || _imprimindo) return;
    if (imp.escolhida == null) {
      _aviso('Escolha a Zebra primeiro (toque no botão da impressora, no topo).', erro: true);
      return;
    }
    final total = itens.fold<int>(0, (s, i) => s + i.cliques);
    setState(() {
      _imprimindo = true;
      _progresso = '0 de $total';
    });
    var feitos = 0;
    try {
      for (final item in itens) {
        final base = feitos;
        await imp.imprimir(
          List.filled(item.cliques, item.zpl),
          aoEnviar: (n) {
            if (mounted) setState(() => _progresso = '${base + n} de $total');
          },
        );
        feitos += item.cliques;
        await repo.marcarImpresso([item.id]);
        _marcados.remove(item.id);
      }
      _aviso('Pronto: ${itens.length} item(ns), $total clique(s) enviados.');
    } on ErroBluetooth catch (e) {
      _aviso('${e.mensagem}\nO que não foi marcado como impresso continua na fila.', erro: true);
    } finally {
      if (mounted) {
        setState(() {
          _imprimindo = false;
          _progresso = null;
        });
      }
    }
  }

  Future<bool> _confirmar(String titulo, String texto, String botao) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(botao)),
        ],
      ),
    );
    return r ?? false;
  }

  /// O lote inteiro: os pendentes; se ja foi todo impresso, reimprime tudo.
  Future<void> _imprimirLote(Lote l) async {
    final reimprimir = l.pendentes.isEmpty;
    final itens = reimprimir ? l.itens : l.pendentes;
    final cliques = itens.fold<int>(0, (s, i) => s + i.cliques);
    final ok = await _confirmar(
      reimprimir ? 'Reimprimir o lote?' : 'Imprimir o lote?',
      '${l.nome}\n${itens.length} item(ns), $cliques clique(s).',
      reimprimir ? 'Reimprimir' : 'Imprimir',
    );
    if (ok) await _imprimir(itens);
  }

  Future<void> _imprimirSelecionados() async {
    final sel = [
      for (final l in repo.lotes)
        for (final i in l.itens)
          if (_marcados.contains(i.id)) i,
    ];
    await _imprimir(sel);
  }

  Future<void> _previa(ItemLivre i) async {
    final imprimir = await Navigator.of(context).push(MaterialPageRoute<bool>(
      builder: (_) => TelaPrevia(
        descricao: i.descricao,
        instrucao: i.instrucao,
        lote: i.loteVisivel,
        zpl: i.zpl,
        cliques: i.cliques,
        rotuloImprimir: '${i.impresso ? 'Reimprimir' : 'Imprimir'} (${i.rotuloCliques})',
      ),
    ));
    if (imprimir == true) await _imprimir([i]);
  }

  Future<void> _apagarItem(ItemLivre i) async {
    _marcados.remove(i.id);
    await repo.apagar([i.id]);
    _aviso('Apagado: ${i.descricao}');
  }

  Future<void> _apagarLote(Lote l) async {
    if (!await _confirmar('Apagar o lote?', '${l.nome}\nOs ${l.itens.length} item(ns) serão apagados, pendentes também.', 'Apagar')) return;
    _marcados.removeAll(l.itens.map((i) => i.id));
    await repo.apagarLote(l.nome);
  }

  void _marcarLote(Lote l, bool marcar) {
    setState(() {
      for (final i in l.itens) {
        marcar ? _marcados.add(i.id) : _marcados.remove(i.id);
      }
    });
  }

  Future<void> _limparImpressos() async {
    final n = repo.totalImpressos;
    if (n == 0) {
      _aviso('Não há itens impressos para limpar.');
      return;
    }
    if (!await _confirmar('Limpar impressos?', '$n item(ns) já impresso(s) serão apagados. Os pendentes ficam.', 'Limpar')) return;
    _marcados.clear();
    await repo.limparImpressos();
  }

  Future<void> _limparTudo() async {
    final n = repo.itens.length;
    if (n == 0) return;
    if (!await _confirmar('Limpar tudo?', 'Os $n item(ns) da fila serão apagados, os pendentes também.', 'Limpar tudo')) return;
    _marcados.clear();
    await repo.limparTudo();
  }

  void _abrirImpressora() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => PainelImpressora(impressora: imp),
    );
  }

  Future<void> _abrirConfig() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ConfigPage(repo: repo, armazem: widget.armazem, criar: widget.criarFonte),
    ));
  }

  Future<void> _colar() async {
    final ok = await Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => TelaColar(repo: repo)));
    if (ok == true) _aviso('Adicionado à fila.');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Etiquetas Livres'),
        centerTitle: false,
        actions: [
          ListenableBuilder(
            listenable: imp,
            builder: (context, _) {
              final (cor, texto) = rotuloEstado(imp.estado, cs);
              return TextButton.icon(
                key: const Key('botao-impressora'),
                onPressed: _abrirImpressora,
                icon: Icon(Icons.print, size: 18, color: cor),
                label: Text(imp.estado == EstadoImpressora.conectada ? (imp.escolhida?.nome ?? texto) : texto,
                    overflow: TextOverflow.ellipsis),
              );
            },
          ),
          IconButton(key: const Key('botao-config'), tooltip: 'Conexão com o Turso', icon: const Icon(Icons.settings_outlined), onPressed: _abrirConfig),
          PopupMenuButton<String>(
            key: const Key('menu-limpar'),
            tooltip: 'Limpar',
            onSelected: (v) => v == 'impressos' ? _limparImpressos() : _limparTudo(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'impressos', child: Text('Limpar impressos')),
              PopupMenuItem(value: 'tudo', child: Text('Limpar tudo')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('botao-colar-zpl'),
        onPressed: _colar,
        icon: const Icon(Icons.content_paste),
        label: const Text('Colar ZPL'),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: repo,
          builder: (context, _) {
            final lotes = repo.lotes;
            final pend = repo.pendentes;
            final cliquesPend = pend.fold<int>(0, (s, i) => s + i.cliques);
            final ids = {for (final i in repo.itens) i.id};
            _marcados.removeWhere((id) => !ids.contains(id));
            final nSel = _marcados.length;
            return Column(
              children: [
                _Resumo(repo: repo, pendentes: pend.length, cliques: cliquesPend, progresso: _progresso),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: repo.sincronizar,
                    child: lotes.isEmpty
                        ? ListView(children: [
                            const SizedBox(height: 80),
                            Icon(Icons.label_outline, size: 56, color: cs.outline),
                            const SizedBox(height: 12),
                            Center(child: Text('A fila está vazia', style: TextStyle(color: cs.outline, fontSize: 16))),
                            const SizedBox(height: 4),
                            Center(
                              child: Text(
                                repo.configurado ? 'Peça ao Claude ou toque em "Colar ZPL".' : 'Toque em ⚙️ e informe o Turso.',
                                style: TextStyle(color: cs.outline),
                              ),
                            ),
                          ])
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                            children: [
                              for (final l in lotes) ...[
                                _CabecalhoLote(
                                  lote: l,
                                  ocupado: _imprimindo,
                                  todosMarcados: l.itens.every((i) => _marcados.contains(i.id)),
                                  onImprimir: () => _imprimirLote(l),
                                  onMarcar: (v) => _marcarLote(l, v),
                                  onApagar: () => _apagarLote(l),
                                ),
                                for (final i in l.itens)
                                  _CartaoItem(
                                    item: i,
                                    marcado: _marcados.contains(i.id),
                                    ocupado: _imprimindo,
                                    onMarcar: (v) => setState(() => v ? _marcados.add(i.id) : _marcados.remove(i.id)),
                                    onImprimir: () => _imprimir([i]),
                                    onPrevia: () => _previa(i),
                                    onApagar: () => _apagarItem(i),
                                  ),
                                const SizedBox(height: 10),
                              ],
                            ],
                          ),
                  ),
                ),
                if (nSel > 0 || _imprimindo)
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    decoration: BoxDecoration(color: cs.surface, border: Border(top: BorderSide(color: cs.outlineVariant))),
                    child: Row(children: [
                      Expanded(
                        child: FilledButton.icon(
                          key: const Key('botao-imprimir-selecionados'),
                          onPressed: _imprimindo || nSel == 0 ? null : _imprimirSelecionados,
                          icon: _imprimindo
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.checklist),
                          label: Text(_imprimindo ? 'Imprimindo $_progresso' : 'Imprimir selecionados ($nSel)'),
                        ),
                      ),
                      if (!_imprimindo)
                        IconButton(
                          key: const Key('botao-desmarcar'),
                          tooltip: 'Desmarcar todos',
                          onPressed: () => setState(_marcados.clear),
                          icon: const Icon(Icons.close),
                        ),
                    ]),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Resumo extends StatelessWidget {
  const _Resumo({required this.repo, required this.pendentes, required this.cliques, this.progresso});

  final RepositorioFila repo;
  final int pendentes;
  final int cliques;
  final String? progresso;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final String sync;
    if (!repo.configurado) {
      sync = 'sem Turso';
    } else if (repo.sincronizando) {
      sync = 'sincronizando…';
    } else if (repo.erro != null) {
      sync = repo.semEnviar > 0 ? '${repo.semEnviar} sem enviar · ${repo.erro}' : '${repo.erro}';
    } else {
      sync = repo.semEnviar > 0 ? '${repo.semEnviar} sem enviar' : 'sincronizado';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(children: [
        Text('$pendentes pendente(s) · $cliques clique(s)', style: const TextStyle(fontWeight: FontWeight.w600)),
        const Spacer(),
        Flexible(
          child: Text(sync,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: repo.erro != null ? cs.error : cs.outline, fontSize: 12)),
        ),
      ]),
    );
  }
}

class _CabecalhoLote extends StatelessWidget {
  const _CabecalhoLote({
    required this.lote,
    required this.ocupado,
    required this.todosMarcados,
    required this.onImprimir,
    required this.onMarcar,
    required this.onApagar,
  });

  final Lote lote;
  final bool ocupado;
  final bool todosMarcados;
  final VoidCallback onImprimir;
  final ValueChanged<bool> onMarcar;
  final VoidCallback onApagar;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final pend = lote.pendentes.length;
    final doClaude = lote.itens.any((i) => i.doClaude);
    final detalhe = [
      '${lote.itens.length} item(ns)',
      if (pend > 0) '$pend pendente(s) · ${lote.cliquesPendentes} clique(s)' else 'tudo impresso',
    ].join(' · ');
    return Padding(
      key: Key('lote-${lote.nome}'),
      padding: const EdgeInsets.fromLTRB(4, 8, 0, 2),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${doClaude ? '🤖 ' : ''}${lote.nome}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            Text(detalhe, style: TextStyle(fontSize: 12.5, color: cs.outline)),
          ]),
        ),
        FilledButton.tonalIcon(
          key: Key('imprimir-lote-${lote.nome}'),
          onPressed: ocupado ? null : onImprimir,
          icon: Icon(pend > 0 ? Icons.print : Icons.replay, size: 18),
          label: Text(pend > 0 ? 'Lote' : 'Reimprimir'),
        ),
        PopupMenuButton<String>(
          key: Key('menu-lote-${lote.nome}'),
          enabled: !ocupado,
          onSelected: (v) => switch (v) {
            'marcar' => onMarcar(!todosMarcados),
            _ => onApagar(),
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'marcar', child: Text(todosMarcados ? 'Desmarcar o lote' : 'Selecionar o lote')),
            const PopupMenuItem(value: 'apagar', child: Text('Apagar o lote')),
          ],
        ),
      ]),
    );
  }
}

class _CartaoItem extends StatelessWidget {
  const _CartaoItem({
    required this.item,
    required this.marcado,
    required this.ocupado,
    required this.onMarcar,
    required this.onImprimir,
    required this.onPrevia,
    required this.onApagar,
  });

  final ItemLivre item;
  final bool marcado;
  final bool ocupado;
  final ValueChanged<bool> onMarcar;
  final VoidCallback onImprimir;
  final VoidCallback onPrevia;
  final VoidCallback onApagar;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final escuro = Theme.of(context).brightness == Brightness.dark;
    final cor = item.impresso ? _verde : _ambar;
    final fundo = Color.alphaBlend(cor.withValues(alpha: escuro ? 0.12 : 0.13), cs.surface);
    final textos = resumoCampos(item.zpl, max: 90);
    return Card(
      key: Key('item-${item.id}'),
      elevation: 0,
      color: fundo,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: cor.withValues(alpha: 0.7), width: 1.2)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onPrevia,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Checkbox(key: Key('marcar-${item.id}'), value: marcado, onChanged: ocupado ? null : (v) => onMarcar(v ?? false)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 4),
                Text(item.descricao, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                if (item.instrucao.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.place_outlined, size: 16, color: cs.primary),
                      const SizedBox(width: 3),
                      Expanded(child: Text(item.instrucao, key: Key('instrucao-${item.id}'), style: const TextStyle(fontSize: 14))),
                    ]),
                  ),
                if (textos.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(textos, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, fontFamily: 'monospace')),
                  ),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  _Selo(texto: item.rotuloCliques, cor: cs.primary, chave: Key('cliques-${item.id}')),
                  if (item.impresso) _Selo(texto: '✓ impresso ${_hora(item.impressoEm)}', cor: _verde, chave: Key('impresso-${item.id}')),
                  if (item.doClaude) const Text('🤖', style: TextStyle(fontSize: 14)),
                ]),
              ]),
            ),
            Column(children: [
              IconButton(
                key: Key('imprimir-${item.id}'),
                tooltip: item.impresso ? 'Reimprimir' : 'Imprimir',
                icon: Icon(item.impresso ? Icons.replay : Icons.print),
                onPressed: ocupado ? null : onImprimir,
              ),
              IconButton(
                key: Key('apagar-${item.id}'),
                tooltip: 'Apagar',
                icon: const Icon(Icons.delete_outline),
                onPressed: ocupado ? null : onApagar,
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  static String _hora(String? em) => em != null && em.length >= 16 ? em.substring(11, 16) : '';
}

class _Selo extends StatelessWidget {
  const _Selo({required this.texto, required this.cor, this.chave});

  final String texto;
  final Color cor;
  final Key? chave;

  @override
  Widget build(BuildContext context) => Container(
        key: chave,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: cor.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(20)),
        child: Text(texto, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cor)),
      );
}
