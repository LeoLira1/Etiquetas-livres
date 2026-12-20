import 'package:etiquetas_livres/item_livre.dart';
import 'package:etiquetas_livres/zpl_previa.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('zplValido: so ^XA no comeco e ^XZ no fim', () {
    expect(zplValido('^XA^XZ'), isTrue);
    expect(zplValido(' \n^xa^FDx^FS^xz\r\n'), isTrue);
    expect(zplValido('^XA^FDx'), isFalse);
    expect(zplValido('^FDx^XZ'), isFalse);
    expect(zplValido(''), isFalse);
  });

  test('le os campos ^FD com posicao, na ordem', () {
    const zpl = '^XA^LS0^LH0,0^PW832^FO60,40^A0N,52,52^FDROUNDUP^FS^FO60,112^A0N,58,58^FD3456^FS'
        '^FO490,40^A0N,52,52^FDROUNDUP^FS^FO490,112^A0N,58,58^FD3456^FS^XZ';
    final p = lerZpl(zpl);
    expect(p.campos.map((c) => c.texto), ['ROUNDUP', '3456', 'ROUNDUP', '3456']);
    expect(p.campos.map((c) => c.posicao), ['60,40', '60,112', '490,40', '490,112']);
    expect(p.formatos, 1);
    expect(p.bytes, zpl.length);
    expect(p.copias, isNull);
    expect(resumoCampos(zpl), 'ROUNDUP · 3456 · ROUNDUP · 3456');
  });

  test('QR, codigo de barras, ^FH, ^PQ e imagem', () {
    const zpl = '^XA^PQ3^FO10,10^BQN,2,5^FDQA,123456^FS^FO200,10^BEN,50^FD789012345678^FS'
        '^FO10,200^FH^FDPRE_C3_87O^FS^FO0,0^GFA,8,8,1,FFFFFFFFFFFFFFFF^FS^FO1,1^FDdepois^FS^XZ';
    final p = lerZpl(zpl);
    expect(p.campos.map((c) => (c.tipo, c.texto)), [
      ('QR', '123456'),
      ('código de barras', '789012345678'),
      ('texto', 'PRE\u00c3\u0087O'), // ^FH decodifica byte a byte (nao junta UTF-8): so conferencia
      ('texto', 'depois'),
    ]);
    expect(p.copias, 3);
    expect(p.temImagem, isTrue);
  });

  test('acento conta em bytes UTF-8; comando sem campos', () {
    expect(lerZpl('^XA^FDÁ^FS^XZ').bytes, 14); // Á = 2 bytes
    expect(lerZpl('^XA^XZ').campos, isEmpty);
    expect(lerZpl('^XA^XZ^XA^XZ').formatos, 2);
  });
}
