// O Flutter 3.47+ moveu o Material para o pacote material_ui; o import antigo segue funcionando.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'zpl_previa.dart';

/// Pre-visualizacao simples: os textos dos campos ^FD (com posicao e tipo) e o ZPL cru.
/// Nao desenha a etiqueta. Com [rotuloImprimir], mostra o botao e devolve true ao tocar nele.
class TelaPrevia extends StatelessWidget {
  const TelaPrevia({
    super.key,
    required this.descricao,
    required this.zpl,
    this.instrucao = '',
    this.lote = '',
    this.cliques = 1,
    this.rotuloImprimir,
  });

  final String descricao;
  final String zpl;
  final String instrucao;
  final String lote;
  final int cliques;
  final String? rotuloImprimir;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = lerZpl(zpl);
    final info = [
      cliques == 1 ? '1 clique' : '$cliques cliques',
      '${p.bytes} bytes',
      if (p.formatos != 1) '${p.formatos} blocos ^XA…^XZ',
      if (p.copias != null) '^PQ${p.copias} (${p.copias} cópia(s) por clique)',
      if (p.temImagem) 'tem imagem (^GF)',
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Pré-visualização')),
      bottomNavigationBar: rotuloImprimir == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  key: const Key('previa-imprimir'),
                  onPressed: () => Navigator.pop(context, true),
                  icon: const Icon(Icons.print),
                  label: Text(rotuloImprimir!),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(descricao, style: Theme.of(context).textTheme.titleLarge),
          if (instrucao.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(children: [
              Icon(Icons.place_outlined, size: 18, color: cs.primary),
              const SizedBox(width: 4),
              Expanded(child: Text(instrucao)),
            ]),
          ],
          if (lote.trim().isNotEmpty) Text('Lote: $lote', style: TextStyle(color: cs.outline)),
          const SizedBox(height: 8),
          Text(info.join(' · '), style: TextStyle(color: cs.outline, fontSize: 12.5)),
          const SizedBox(height: 16),
          Text('Textos da etiqueta (campos ^FD)', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          if (p.campos.isEmpty)
            Text('Nenhum campo ^FD encontrado.', style: TextStyle(color: cs.outline))
          else
            Card(
              elevation: 0,
              color: cs.surfaceContainerHighest,
              child: Column(children: [
                for (final (k, c) in p.campos.indexed)
                  ListTile(
                    key: Key('campo-$k'),
                    dense: true,
                    title: Text(c.texto.isEmpty ? '(vazio)' : c.texto,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    subtitle: Text([c.tipo, if (c.posicao.isNotEmpty) 'posição ${c.posicao}'].join(' · ')),
                  ),
              ]),
            ),
          const SizedBox(height: 16),
          Text('ZPL (vai do jeito que está)', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
            child: SelectableText(zpl, key: const Key('previa-zpl'), style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}
