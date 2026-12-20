// O Flutter 3.47+ moveu o Material para o pacote material_ui; o import antigo segue funcionando.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'item_livre.dart';
import 'repositorio.dart';
import 'tela_previa.dart';
import 'zpl_previa.dart';

/// Colar um ZPL na mao: descricao, ZPL e cliques (instrucao e lote sao opcionais).
class TelaColar extends StatefulWidget {
  const TelaColar({super.key, required this.repo});

  final RepositorioFila repo;

  @override
  State<TelaColar> createState() => _TelaColarState();
}

class _TelaColarState extends State<TelaColar> {
  final _descricao = TextEditingController();
  final _instrucao = TextEditingController();
  final _lote = TextEditingController();
  final _zpl = TextEditingController();
  int _cliques = 1;
  String? _erro;

  @override
  void dispose() {
    _descricao.dispose();
    _instrucao.dispose();
    _lote.dispose();
    _zpl.dispose();
    super.dispose();
  }

  Future<void> _colar() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    final t = d?.text ?? '';
    if (t.isEmpty) return;
    setState(() {
      _zpl.text = t;
      _erro = null;
    });
  }

  Future<void> _previa() async {
    await Navigator.of(context).push(MaterialPageRoute<bool>(
      builder: (_) => TelaPrevia(
        descricao: _descricao.text.trim().isEmpty ? '(sem descrição)' : _descricao.text.trim(),
        instrucao: _instrucao.text,
        lote: _lote.text,
        zpl: _zpl.text,
        cliques: _cliques,
      ),
    ));
  }

  Future<void> _adicionar() async {
    final erro = await widget.repo.adicionar(
      _descricao.text,
      _zpl.text,
      cliques: _cliques,
      lote: _lote.text,
      instrucao: _instrucao.text,
    );
    if (!mounted) return;
    if (erro != null) {
      setState(() => _erro = erro);
    } else {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final zpl = _zpl.text;
    final ok = zplValido(zpl);
    final campos = zpl.trim().isEmpty ? '' : resumoCampos(zpl);
    return Scaffold(
      appBar: AppBar(title: const Text('Colar ZPL')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            key: const Key('campo-descricao'),
            controller: _descricao,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() => _erro = null),
            decoration: const InputDecoration(labelText: 'Descrição', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('campo-instrucao'),
            controller: _instrucao,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Onde colar (opcional)',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.place_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('campo-lote'),
            controller: _lote,
            decoration: InputDecoration(
              labelText: 'Lote (opcional)',
              hintText: widget.repo.loteManual(),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('campo-zpl'),
            controller: _zpl,
            minLines: 6,
            maxLines: 14,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.multiline,
            onChanged: (_) => setState(() => _erro = null),
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: InputDecoration(
              labelText: 'ZPL (^XA … ^XZ)',
              alignLabelWithHint: true,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                key: const Key('botao-colar'),
                tooltip: 'Colar da área de transferência',
                icon: const Icon(Icons.content_paste),
                onPressed: _colar,
              ),
            ),
          ),
          if (zpl.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              ok ? '✓ começa com ^XA e termina com ^XZ' : '⚠️ tem que começar com ^XA e terminar com ^XZ',
              key: const Key('validacao-zpl'),
              style: TextStyle(fontSize: 12.5, color: ok ? const Color(0xFF2E9E5B) : cs.error),
            ),
            if (campos.isNotEmpty) Text('Textos: $campos', style: TextStyle(fontSize: 12.5, color: cs.outline)),
          ],
          const SizedBox(height: 12),
          Row(children: [
            const Text('Cliques:'),
            IconButton(
              onPressed: _cliques > 1 ? () => setState(() => _cliques--) : null,
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text('$_cliques', key: const Key('valor-cliques'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            IconButton(
              key: const Key('mais-clique'),
              onPressed: _cliques < cliquesMax ? () => setState(() => _cliques++) : null,
              icon: const Icon(Icons.add_circle_outline),
            ),
            const Expanded(child: Text('(o app manda o ZPL esse número de vezes)', style: TextStyle(fontSize: 12))),
          ]),
          if (_erro != null) Text(_erro!, key: const Key('erro-colar'), style: TextStyle(color: cs.error)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('botao-previa'),
                onPressed: zpl.trim().isEmpty ? null : _previa,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Pré-visualizar'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                key: const Key('botao-adicionar'),
                onPressed: _adicionar,
                icon: const Icon(Icons.playlist_add),
                label: const Text('Adicionar à fila'),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
