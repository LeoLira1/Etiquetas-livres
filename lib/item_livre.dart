import 'dart:math';

const origemApp = 'app';
const origemMcp = 'Claude (MCP)';
const statusPendente = 'pendente';
const statusImpresso = 'impresso';

/// Teto so do botao de "+" na tela de colar (nao e regra do banco: o MCP aceita ate 999).
const cliquesMax = 999;

/// Horario de Brasilia ("AAAA-MM-DD HH:MM:SS"), o mesmo formato do MCP e do app de estoque.
/// Brasilia nao tem horario de verao desde 2019: UTC-3 fixo e exato.
String agoraBrt([DateTime? agora]) {
  final d = (agora ?? DateTime.now()).toUtc().subtract(const Duration(hours: 3));
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${dois(d.month)}-${dois(d.day)} '
      '${dois(d.hour)}:${dois(d.minute)}:${dois(d.second)}';
}

/// Identificador curto (10 hex, igual ao MCP) sorteado no aparelho: o item nasce offline.
String novoId([Random? r]) {
  final rnd = r ?? Random.secure();
  return List.generate(10, (_) => rnd.nextInt(16).toRadixString(16)).join();
}

/// A unica validacao do app (a mesma do MCP): comeca com ^XA e termina com ^XZ.
/// Espacos e quebras de linha nas pontas nao contam. Nada de layout, tamanho ou conteudo.
bool zplValido(String zpl) {
  final t = zpl.trim().toUpperCase();
  return t.startsWith('^XA') && t.endsWith('^XZ');
}

/// Um item da fila livre: o comando ZPL pronto e quantas vezes mandar (cliques).
class ItemLivre {
  const ItemLivre({
    required this.id,
    this.lote = '',
    required this.descricao,
    this.instrucao = '',
    required this.zpl,
    this.cliques = 1,
    this.status = statusPendente,
    required this.criadoEm,
    this.impressoEm,
    this.origem = origemApp,
  });

  final String id;
  final String lote;
  final String descricao;

  /// Onde colar / observacao para quem imprime.
  final String instrucao;

  /// O comando ZPL do jeito que chegou. O app manda exatamente isto, [cliques] vezes.
  final String zpl;
  final int cliques;
  final String status;
  final String criadoEm;
  final String? impressoEm;
  final String origem;

  bool get impresso => status == statusImpresso;
  bool get doClaude => origem == origemMcp;
  String get rotuloCliques => cliques == 1 ? '1 clique' : '$cliques cliques';

  /// Nome do lote para mostrar (item sem lote cai em "Sem lote").
  String get loteVisivel => lote.trim().isEmpty ? 'Sem lote' : lote.trim();

  ItemLivre copyWith({String? status, String? impressoEm}) => ItemLivre(
        id: id,
        lote: lote,
        descricao: descricao,
        instrucao: instrucao,
        zpl: zpl,
        cliques: cliques,
        status: status ?? this.status,
        criadoEm: criadoEm,
        impressoEm: impressoEm ?? this.impressoEm,
        origem: origem,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'lote': lote,
        'descricao': descricao,
        'instrucao': instrucao,
        'zpl': zpl,
        'cliques': cliques,
        'status': status,
        'criado_em': criadoEm,
        'impresso_em': impressoEm,
        'origem': origem,
      };

  /// Aceita a linha do Turso (valores soltos) ou o cache local. Uma linha estranha nao derruba a tela.
  factory ItemLivre.fromJson(Map<String, Object?> j) {
    String? vazio(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v';
    final c = j['cliques'] is num ? (j['cliques'] as num).toInt() : int.tryParse('${j['cliques']}') ?? 1;
    return ItemLivre(
      id: '${j['id']}',
      lote: '${j['lote'] ?? ''}',
      descricao: '${j['descricao'] ?? ''}',
      instrucao: '${j['instrucao'] ?? ''}',
      zpl: '${j['zpl'] ?? ''}',
      cliques: c < 1 ? 1 : c,
      status: '${j['status']}' == statusImpresso ? statusImpresso : statusPendente,
      criadoEm: '${j['criado_em'] ?? ''}',
      impressoEm: vazio(j['impresso_em']),
      origem: vazio(j['origem']) ?? origemApp,
    );
  }
}

/// Um lote e seus itens, na ordem em que foram lancados.
class Lote {
  Lote(this.nome, this.itens);

  final String nome;
  final List<ItemLivre> itens;

  List<ItemLivre> get pendentes => itens.where((i) => !i.impresso).toList();
  int get impressos => itens.where((i) => i.impresso).length;
  int get cliquesPendentes => pendentes.fold(0, (s, i) => s + i.cliques);
  String get criadoEm => itens.map((i) => i.criadoEm).reduce((a, b) => a.compareTo(b) <= 0 ? a : b);
}

/// Agrupa por lote. Dentro do lote: ordem de lancamento (criado_em e, no empate, a ordem em que
/// vieram do banco - o MCP grava o lote inteiro com o mesmo horario). Lotes com pendentes primeiro
/// (o mais antigo antes); depois os ja todo impressos (o impresso mais recente antes).
List<Lote> agruparPorLote(List<ItemLivre> itens) {
  final pos = {for (var k = 0; k < itens.length; k++) itens[k].id: k};
  final mapa = <String, List<ItemLivre>>{};
  for (final i in itens) {
    mapa.putIfAbsent(i.loteVisivel, () => []).add(i);
  }
  final lotes = [
    for (final e in mapa.entries)
      Lote(
        e.key,
        e.value
          ..sort((a, b) {
            final c = a.criadoEm.compareTo(b.criadoEm);
            return c != 0 ? c : pos[a.id]!.compareTo(pos[b.id]!);
          }),
      ),
  ];
  String ultimaImpressao(Lote l) => l.itens.map((i) => i.impressoEm ?? '').fold('', (a, b) => a.compareTo(b) >= 0 ? a : b);
  final comPend = lotes.where((l) => l.pendentes.isNotEmpty).toList()..sort((a, b) => a.criadoEm.compareTo(b.criadoEm));
  final feitos = lotes.where((l) => l.pendentes.isEmpty).toList()
    ..sort((a, b) => ultimaImpressao(b).compareTo(ultimaImpressao(a)));
  return [...comPend, ...feitos];
}
