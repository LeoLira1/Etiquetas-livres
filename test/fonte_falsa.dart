import 'package:etiquetas_livres/fonte_remota.dart';
import 'package:etiquetas_livres/item_livre.dart';

/// Turso de mentira: guarda as linhas em memoria (na ordem de insercao, como o ORDER BY rowid)
/// e aplica as operacoes com a mesma semantica dos SQLs reais (OR IGNORE no criar, UPDATE/DELETE por id).
class FonteFalsa implements FonteRemota {
  final Map<String, ItemLivre> linhas = {};
  bool semRede = false;
  int aplicadas = 0;
  int esquemas = 0;

  void _rede() {
    if (semRede) throw Exception('sem rede');
  }

  @override
  Future<void> garantirEsquema() async {
    _rede();
    esquemas++;
  }

  @override
  Future<void> aplicar(Operacao op) async {
    _rede();
    aplicadas++;
    switch (op.tipo) {
      case TipoOperacao.criar:
        linhas.putIfAbsent(op.item!.id, () => op.item!);
      case TipoOperacao.imprimir:
        final i = linhas[op.id];
        if (i != null) linhas[op.id!] = i.copyWith(status: statusImpresso, impressoEm: op.em);
      case TipoOperacao.apagar:
        linhas.remove(op.id);
    }
  }

  @override
  Future<List<ItemLivre>> baixar() async {
    _rede();
    return linhas.values.toList();
  }

  @override
  Future<void> fechar() async {}
}

const zplA = '^XA^FO50,50^A0N,50,50^FDPRATELEIRA A^FS^XZ';

/// Item lancado pelo Claude (MCP) direto no banco.
ItemLivre daMcp(
  String id,
  String descricao, {
  String lote = 'Gondola 3',
  String zpl = zplA,
  String instrucao = '',
  int cliques = 1,
  String criado = '2026-11-02 08:00:00',
}) =>
    ItemLivre(
      id: id,
      lote: lote,
      descricao: descricao,
      instrucao: instrucao,
      zpl: zpl,
      cliques: cliques,
      criadoEm: criado,
      origem: origemMcp,
    );
