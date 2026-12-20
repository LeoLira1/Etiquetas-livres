import 'package:etiquetas_livres/armazenamento.dart';
import 'package:etiquetas_livres/impressora.dart';
import 'package:etiquetas_livres/main.dart';
import 'package:etiquetas_livres/porta_serial.dart';
import 'package:etiquetas_livres/repositorio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'fonte_falsa.dart';
import 'impressora_test.dart' show MemoriaFalsa, PortaFalsa;

const zplB = '^XA^FO60,40^A0N,52,52^FDROUNDUP^FS^FO60,112^A0N,58,58^FD3456^FS^XZ';

/// Espera a SnackBar sumir (ela cobre os botoes de baixo).
Future<void> semAviso(WidgetTester t) async {
  await t.pump(const Duration(seconds: 5));
  await t.pumpAndSettle();
}

Future<void> tocar(WidgetTester t, Key k) async {
  await semAviso(t);
  await t.ensureVisible(find.byKey(k));
  await t.pumpAndSettle();
  await t.tap(find.byKey(k));
  await t.pumpAndSettle();
}

class Cena {
  Cena(this.repo, this.imp, this.porta, this.fonte);
  final RepositorioFila repo;
  final Impressora imp;
  final PortaFalsa porta;
  final FonteFalsa fonte;
}

Future<Cena> montar(WidgetTester t, {bool zebra = true}) async {
  final porta = PortaFalsa();
  final mem = MemoriaFalsa();
  if (zebra) mem.guardada = const Pareado('ZEBRA ZT410', 'AA:BB');
  final imp = Impressora(porta, mem, pausaEntreEtiquetas: Duration.zero);
  await imp.carregar();
  final armazem = ArmazenamentoMemoria();
  final repo = RepositorioFila(armazem, relogio: () => DateTime.utc(2026, 11, 2, 15));
  final fonte = FonteFalsa();
  fonte.linhas['a1'] = daMcp('a1', 'Preço Roundup', lote: 'Gondola 3', zpl: zplB, cliques: 3, instrucao: 'Prateleira de cima');
  fonte.linhas['b2'] = daMcp('b2', 'Placa A', lote: 'Gondola 3', zpl: zplA);
  fonte.linhas['c3'] = daMcp('c3', 'Sementes', lote: 'Galpao', zpl: zplA, cliques: 2, criado: '2026-11-02 09:00:00');
  await repo.usarFonte(fonte);
  await t.pumpWidget(EtiquetasLivresApp(repo: repo, impressora: imp, armazem: armazem, intervaloSync: const Duration(hours: 1)));
  await t.pumpAndSettle();
  return Cena(repo, imp, porta, fonte);
}

void main() {
  testWidgets('mostra os lotes com descricao, instrucao, textos do ZPL e cliques', (t) async {
    await montar(t);
    expect(find.text('🤖 Gondola 3'), findsOneWidget);
    expect(find.text('🤖 Galpao'), findsOneWidget);
    expect(find.text('2 item(ns) · 2 pendente(s) · 4 clique(s)'), findsOneWidget);
    expect(find.text('Preço Roundup'), findsOneWidget);
    expect(find.text('Prateleira de cima'), findsOneWidget);
    expect(find.text('ROUNDUP · 3456'), findsOneWidget);
    expect(find.text('3 cliques'), findsOneWidget);
    expect(find.text('3 pendente(s) · 6 clique(s)'), findsOneWidget);
    expect(find.text('ZEBRA ZT410'), findsOneWidget);
  });

  testWidgets('imprimir o lote: manda o ZPL exato, uma vez por clique, e marca com a hora', (t) async {
    final c = await montar(t);
    await t.tap(find.byKey(const Key('imprimir-lote-Gondola 3')));
    await t.pumpAndSettle();
    expect(find.text('Imprimir o lote?'), findsOneWidget);
    await t.tap(find.text('Imprimir'));
    await t.pumpAndSettle();
    expect(c.porta.enviados, [zplB, zplB, zplB, zplA]);
    expect(c.repo.porId('a1')!.impresso, isTrue);
    expect(c.repo.porId('b2')!.impresso, isTrue);
    expect(c.repo.porId('c3')!.impresso, isFalse); // outro lote
    expect(find.text('✓ impresso 12:00'), findsNWidgets(2));
    expect(find.text('Preço Roundup'), findsOneWidget); // continua na lista

    // lote todo impresso: o botao vira reimprimir
    await tocar(t, const Key('imprimir-lote-Gondola 3'));
    expect(find.text('Reimprimir o lote?'), findsOneWidget);
    await t.tap(find.text('Reimprimir').last); // o do dialogo
    await t.pumpAndSettle();
    expect(c.porta.enviados, hasLength(8));
  });

  testWidgets('imprimir um e reimprimir', (t) async {
    final c = await montar(t);
    await t.tap(find.byKey(const Key('imprimir-c3')));
    await t.pumpAndSettle();
    expect(c.porta.enviados, [zplA, zplA]);
    expect(find.byKey(const Key('impresso-c3')), findsOneWidget);
    await tocar(t, const Key('imprimir-c3'));
    expect(c.porta.enviados, hasLength(4));
  });

  testWidgets('imprimir selecionados (de lotes diferentes)', (t) async {
    final c = await montar(t);
    expect(find.byKey(const Key('botao-imprimir-selecionados')), findsNothing);
    await t.tap(find.byKey(const Key('marcar-b2')));
    await t.tap(find.byKey(const Key('marcar-c3')));
    await t.pumpAndSettle();
    expect(find.text('Imprimir selecionados (2)'), findsOneWidget);
    await t.tap(find.byKey(const Key('botao-imprimir-selecionados')));
    await t.pumpAndSettle();
    expect(c.porta.enviados, [zplA, zplA, zplA]);
    expect(c.repo.porId('a1')!.impresso, isFalse);
    expect(find.byKey(const Key('botao-imprimir-selecionados')), findsNothing);
  });

  testWidgets('pre-visualizar mostra os campos ^FD e imprime dali', (t) async {
    final c = await montar(t);
    await t.tap(find.text('Preço Roundup'));
    await t.pumpAndSettle();
    expect(find.text('Pré-visualização'), findsOneWidget);
    expect(find.text('ROUNDUP'), findsOneWidget);
    expect(find.text('3456'), findsOneWidget);
    expect(find.text('texto · posição 60,40'), findsOneWidget);
    await t.tap(find.byKey(const Key('previa-imprimir')));
    await t.pumpAndSettle();
    expect(c.porta.enviados, [zplB, zplB, zplB]);
  });

  testWidgets('apagar item, apagar lote, limpar impressos e limpar tudo', (t) async {
    final c = await montar(t);
    await t.tap(find.byKey(const Key('apagar-b2')));
    await t.pumpAndSettle();
    expect(c.repo.porId('b2'), isNull);

    await t.tap(find.byKey(const Key('menu-lote-Galpao')));
    await t.pumpAndSettle();
    await t.tap(find.text('Apagar o lote'));
    await t.pumpAndSettle();
    await t.tap(find.text('Apagar'));
    await t.pumpAndSettle();
    expect(c.repo.itens.map((i) => i.id), ['a1']);

    await c.repo.marcarImpresso(['a1']);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('menu-limpar')));
    await t.pumpAndSettle();
    await t.tap(find.text('Limpar impressos'));
    await t.pumpAndSettle();
    await t.tap(find.text('Limpar'));
    await t.pumpAndSettle();
    expect(c.repo.itens, isEmpty);
    expect(find.text('A fila está vazia'), findsOneWidget);

    await c.repo.adicionar('X', zplA);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('menu-limpar')));
    await t.pumpAndSettle();
    await t.tap(find.text('Limpar tudo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Limpar tudo').last);
    await t.pumpAndSettle();
    expect(c.repo.itens, isEmpty);
    await t.pumpAndSettle();
    expect(c.fonte.linhas, isEmpty);
  });

  testWidgets('sem Zebra escolhida avisa em vez de imprimir', (t) async {
    final c = await montar(t, zebra: false);
    await t.tap(find.byKey(const Key('imprimir-a1')));
    await t.pumpAndSettle();
    expect(find.textContaining('Escolha a Zebra primeiro'), findsOneWidget);
    expect(c.porta.enviados, isEmpty);
    expect(c.repo.totalImpressos, 0);
  });

  testWidgets('falha na conexao: nada e marcado como impresso e a mensagem aparece', (t) async {
    final c = await montar(t);
    c.porta.erroAoConectar = const ErroBluetooth('read failed, socket might closed');
    c.imp.aoIrParaSegundoPlano();
    c.porta.eventosCtl.add(const EventoConexao('AA:BB', false, 'DISCONNECTED'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('imprimir-a1')));
    await t.pumpAndSettle();
    expect(c.porta.enviados, isEmpty);
    expect(c.repo.totalImpressos, 0);
    expect(find.textContaining('Não consegui conectar'), findsWidgets);
  });

  testWidgets('colar ZPL a mao: valida ^XA/^XZ, pre-visualiza e adiciona', (t) async {
    final c = await montar(t);
    await t.tap(find.byKey(const Key('botao-colar-zpl')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('campo-descricao')), 'Placa porta');
    await t.enterText(find.byKey(const Key('campo-zpl')), '^XA^FO10,10^FDPORTA 2^FS');
    await t.pumpAndSettle();
    expect(find.textContaining('tem que começar com ^XA e terminar com ^XZ'), findsOneWidget);
    await t.tap(find.byKey(const Key('botao-adicionar')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('erro-colar')), findsOneWidget);

    // colar da area de transferencia
    const colado = '^XA^FO10,10^A0N,40,40^FDPORTA 2^FS^XZ';
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': colado};
      return null;
    });
    await t.tap(find.byKey(const Key('botao-colar')));
    await t.pumpAndSettle();
    expect(find.textContaining('✓ começa com ^XA'), findsOneWidget);
    expect(find.text('Textos: PORTA 2'), findsOneWidget);

    await t.tap(find.byKey(const Key('botao-previa')));
    await t.pumpAndSettle();
    expect(find.text('PORTA 2'), findsOneWidget);
    expect(find.byKey(const Key('previa-imprimir')), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();

    await t.enterText(find.byKey(const Key('campo-instrucao')), 'Na porta do galpão');
    await t.tap(find.byKey(const Key('mais-clique')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('botao-adicionar')));
    await t.tap(find.byKey(const Key('botao-adicionar')));
    await t.pumpAndSettle();
    final novo = c.repo.itens.firstWhere((i) => i.descricao == 'Placa porta');
    expect((novo.zpl, novo.cliques, novo.lote, novo.instrucao, novo.origem), (colado, 2, 'Manual 02/11', 'Na porta do galpão', 'app'));
    expect(c.fonte.linhas.containsKey(novo.id), isTrue);
    expect(find.text('Manual 02/11'), findsOneWidget);
  });
}
