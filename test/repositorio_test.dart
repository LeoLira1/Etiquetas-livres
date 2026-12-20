import 'package:etiquetas_livres/armazenamento.dart';
import 'package:etiquetas_livres/item_livre.dart';
import 'package:etiquetas_livres/repositorio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fonte_falsa.dart';

final _agora = DateTime.utc(2026, 11, 2, 15, 0, 0); // 12:00 em Brasilia

Future<(RepositorioFila, FonteFalsa, ArmazenamentoMemoria)> novo({bool comFonte = true}) async {
  final mem = ArmazenamentoMemoria();
  final repo = RepositorioFila(mem, relogio: () => _agora);
  await repo.carregar();
  final fonte = FonteFalsa();
  if (comFonte) await repo.usarFonte(fonte);
  return (repo, fonte, mem);
}

void main() {
  test('adicionar grava no aparelho, vai ao Turso e guarda o ZPL do jeito que veio', () async {
    final (repo, fonte, _) = await novo();
    const zpl = '  ^XA^CI28^FO10,10^FDÁção ^ teste^FS^XZ\n';
    expect(await repo.adicionar(' Preço ', zpl, cliques: 3, instrucao: ' Gôndola 2 ', lote: ' Promo '), isNull);
    await repo.sincronizar();
    final i = fonte.linhas.values.single;
    expect((i.descricao, i.instrucao, i.lote, i.zpl, i.cliques, i.status, i.origem),
        ('Preço', 'Gôndola 2', 'Promo', zpl, 3, 'pendente', 'app'));
    expect(i.criadoEm, '2026-11-02 12:00:00');
    expect(i.id, matches(RegExp(r'^[0-9a-f]{10}$')));
    expect(repo.semEnviar, 0);
  });

  test('sem lote vira "Manual DD/MM"', () async {
    final (repo, _, _) = await novo();
    await repo.adicionar('A', zplA);
    expect(repo.itens.single.lote, 'Manual 02/11');
  });

  test('validacao: so descricao, ^XA/^XZ e cliques', () async {
    final (repo, _, _) = await novo();
    expect(await repo.adicionar('', zplA), isNotNull);
    expect(await repo.adicionar('A', '^XA^FDsem fim'), contains('^XZ'));
    expect(await repo.adicionar('A', '^FDsem comeco^XZ'), contains('^XA'));
    expect(await repo.adicionar('A', zplA, cliques: 0), isNotNull);
    expect(repo.itens, isEmpty);
    // tamanho e conteudo nao importam
    expect(await repo.adicionar('grande', '^XA${'^FDX^FS' * 20000}^XZ', cliques: 999), isNull);
    expect(await repo.adicionar('minusculo', '^xa^xz'), isNull);
  });

  test('offline: tudo fica na fila e sobe quando a rede volta', () async {
    final (repo, fonte, _) = await novo();
    fonte.semRede = true;
    await repo.adicionar('A', zplA);
    await repo.adicionar('B', zplA);
    final id = repo.itens.first.id;
    await repo.marcarImpresso([id]);
    await repo.sincronizar();
    expect(repo.erro, isNotNull);
    expect(repo.semEnviar, 3);
    expect(repo.itens, hasLength(2));
    fonte.semRede = false;
    expect(await repo.sincronizar(), isTrue);
    expect(fonte.linhas, hasLength(2));
    expect(fonte.linhas[id]!.impresso, isTrue);
    expect(repo.semEnviar, 0);
  });

  test('o que o Claude lancou aparece no sync; item com operacao na fila nao e sobrescrito', () async {
    final (repo, fonte, _) = await novo();
    fonte.linhas['m1'] = daMcp('m1', 'ROUNDUP', cliques: 3);
    await repo.sincronizar();
    expect(repo.itens.single.doClaude, isTrue);
    expect(repo.itens.single.rotuloCliques, '3 cliques');

    fonte.semRede = true;
    await repo.marcarImpresso(['m1']);
    fonte.semRede = false;
    fonte.linhas['m1'] = daMcp('m1', 'ROUNDUP', cliques: 3); // banco ainda diz pendente
    fonte.semRede = true;
    await repo.sincronizar();
    expect(repo.porId('m1')!.impresso, isTrue); // continua impresso no aparelho
  });

  test('agrupa por lote, na ordem de lancamento; lotes com pendentes primeiro', () async {
    final (repo, fonte, _) = await novo();
    // o MCP grava o lote inteiro com o mesmo horario: vale a ordem do banco
    fonte.linhas['z'] = daMcp('z', 'primeiro', lote: 'L1', criado: '2026-11-02 09:00:00');
    fonte.linhas['a'] = daMcp('a', 'segundo', lote: 'L1', criado: '2026-11-02 09:00:00');
    fonte.linhas['m'] = daMcp('m', 'terceiro', lote: 'L1', criado: '2026-11-02 09:00:00');
    fonte.linhas['v'] = daMcp('v', 'velho', lote: 'L0', criado: '2026-11-02 07:00:00');
    fonte.linhas['f'] = daMcp('f', 'feito', lote: 'Feito', criado: '2026-11-01 07:00:00')
        .copyWith(status: statusImpresso, impressoEm: '2026-11-02 10:00:00');
    fonte.linhas['s'] = daMcp('s', 'sem lote', lote: '', criado: '2026-11-02 11:00:00');
    await repo.sincronizar();
    final lotes = repo.lotes;
    expect(lotes.map((l) => l.nome), ['L0', 'L1', 'Sem lote', 'Feito']);
    expect(lotes[1].itens.map((i) => i.descricao), ['primeiro', 'segundo', 'terceiro']);
    expect(lotes[3].pendentes, isEmpty);
    expect(lotes[3].impressos, 1);
  });

  test('marcado como impresso nao some e pode reimprimir', () async {
    final (repo, fonte, _) = await novo();
    await repo.adicionar('A', zplA);
    final id = repo.itens.single.id;
    await repo.marcarImpresso([id]);
    expect(repo.pendentes, isEmpty);
    expect(repo.totalImpressos, 1);
    expect(repo.itens.single.impresso, isTrue);
    await repo.sincronizar();
    expect(fonte.linhas[id]!.impressoEm, '2026-11-02 12:00:00');
    await repo.marcarImpresso([id]); // reimpressao
    expect(repo.totalImpressos, 1);
  });

  test('apagar um item, um lote, limpar impressos e limpar tudo (DELETE por id)', () async {
    final (repo, fonte, _) = await novo();
    for (final n in ['A', 'B', 'C']) {
      await repo.adicionar(n, zplA, lote: 'X');
    }
    await repo.adicionar('D', zplA, lote: 'Y');
    await repo.sincronizar();
    final ids = repo.itens.map((i) => i.id).toList();
    await repo.marcarImpresso([ids[0]]);
    await repo.apagar([ids[1]]);
    await repo.sincronizar();
    expect(fonte.linhas.keys, unorderedEquals([ids[0], ids[2], ids[3]]));

    await repo.apagarLote('Y');
    await repo.sincronizar();
    expect(fonte.linhas.keys, unorderedEquals([ids[0], ids[2]]));

    // o Claude lanca algo depois: "limpar impressos" nao pode levar junto
    fonte.linhas['m'] = daMcp('m', 'NOVO');
    await repo.limparImpressos();
    await repo.sincronizar();
    expect(fonte.linhas.keys, unorderedEquals([ids[2], 'm']));
    expect(repo.itens, hasLength(2));

    await repo.limparTudo();
    await repo.sincronizar();
    expect(fonte.linhas, isEmpty);
    expect(repo.itens, isEmpty);
  });

  test('criado e apagado offline nem chega ao banco', () async {
    final (repo, fonte, _) = await novo();
    fonte.semRede = true;
    await repo.adicionar('A', zplA);
    await repo.apagar([repo.itens.single.id]);
    expect(repo.semEnviar, 0);
    fonte.semRede = false;
    await repo.sincronizar();
    expect(fonte.linhas, isEmpty);
    expect(fonte.aplicadas, 0);
  });

  test('cache: reabrir o app mantem a fila e o que faltava enviar', () async {
    final (repo, fonte, mem) = await novo();
    fonte.semRede = true;
    await repo.adicionar('A', zplA, cliques: 4, instrucao: 'porta');
    final repo2 = RepositorioFila(mem, relogio: () => _agora);
    await repo2.carregar();
    expect(repo2.itens.single.cliques, 4);
    expect(repo2.itens.single.zpl, zplA);
    expect(repo2.itens.single.instrucao, 'porta');
    expect(repo2.semEnviar, 1);
    final f2 = FonteFalsa();
    await repo2.usarFonte(f2);
    await repo2.sincronizar();
    expect(f2.linhas, hasLength(1));
  });
}
