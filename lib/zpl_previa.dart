// Pre-visualizacao SIMPLES do ZPL: so le o texto, nao desenha a etiqueta.
// Serve para conferir o que vai sair antes de imprimir: os textos dos campos ^FD, a posicao
// (^FO/^FT) e o tipo (texto, codigo de barras, QR). O ZPL em si nunca e alterado.

/// Um campo ^FD...^FS encontrado no comando.
class CampoZpl {
  const CampoZpl({required this.texto, this.x, this.y, this.tipo = 'texto'});

  final String texto;
  final int? x;
  final int? y;

  /// 'texto', 'código de barras' ou 'QR'.
  final String tipo;

  String get posicao => x == null ? '' : '$x,$y';
}

/// Resumo do comando: campos e alguns numeros uteis.
class PreviaZpl {
  const PreviaZpl({
    required this.campos,
    required this.bytes,
    required this.formatos,
    this.copias,
    this.temImagem = false,
  });

  final List<CampoZpl> campos;

  /// Tamanho em bytes (UTF-8) - so informacao, nao ha limite.
  final int bytes;

  /// Quantos ^XA...^XZ o comando tem (normalmente 1).
  final int formatos;

  /// Valor de ^PQ, se houver (copias por envio).
  final int? copias;

  /// true quando tem imagem (^GF): o texto dela nao aparece aqui.
  final bool temImagem;
}

const _barras = {'BC', 'BE', 'B3', 'B2', 'BA', 'B8', 'B9', 'BU', 'BK', 'B7', 'BX', 'B0', 'BD', 'BI', 'BJ', 'BM', 'BS', 'BZ'};

/// Le o comando e devolve os campos ^FD, na ordem em que aparecem.
PreviaZpl lerZpl(String zpl) {
  final campos = <CampoZpl>[];
  int? x, y;
  var tipo = 'texto';
  var hex = false;
  var hexChar = '_';
  int? copias;
  var temImagem = false;
  var formatos = 0;

  // Cada pedaco comeca logo depois de um ^. O texto de um ^FD vai ate o proximo ^ (normalmente ^FS).
  for (final pedaco in zpl.split('^').skip(1)) {
    if (pedaco.length < 2) continue;
    final cmd = pedaco.substring(0, 2).toUpperCase();
    final resto = pedaco.substring(2);
    if (cmd == 'XA') {
      formatos++;
    } else if (cmd == 'FO' || cmd == 'FT') {
      final m = RegExp(r'^\s*(\d+)\s*,\s*(\d+)').firstMatch(resto);
      x = m == null ? null : int.parse(m.group(1)!);
      y = m == null ? null : int.parse(m.group(2)!);
    } else if (cmd == 'FH') {
      hex = true;
      final c = resto.trim();
      hexChar = c.isEmpty ? '_' : c[0];
    } else if (cmd == 'BQ') {
      tipo = 'QR';
    } else if (_barras.contains(cmd)) {
      tipo = 'código de barras';
    } else if (cmd == 'GF' || cmd == 'XG' || cmd == 'IM') {
      temImagem = true;
    } else if (cmd == 'PQ') {
      copias = int.tryParse(resto.split(',').first.trim());
    } else if (cmd == 'FD' || cmd == 'FV') {
      var texto = resto.replaceAll(RegExp(r'[\r\n]+$'), '');
      if (hex) texto = _decodificarHex(texto, hexChar);
      if (tipo == 'QR') texto = texto.replaceFirst(RegExp(r'^[HQML][AM],'), '');
      campos.add(CampoZpl(texto: texto, x: x, y: y, tipo: tipo));
    } else if (cmd == 'FS') {
      tipo = 'texto';
      hex = false;
    }
  }
  return PreviaZpl(
    campos: campos,
    bytes: _tamanhoUtf8(zpl),
    formatos: formatos,
    copias: copias,
    temImagem: temImagem,
  );
}

/// Os textos dos campos, numa linha so (para o cartao da fila).
String resumoCampos(String zpl, {int max = 120}) {
  final t = lerZpl(zpl).campos.map((c) => c.texto.trim()).where((t) => t.isNotEmpty).join(' · ');
  return t.length > max ? '${t.substring(0, max)}…' : t;
}

String _decodificarHex(String s, String marca) {
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (s[i] == marca && i + 3 <= s.length) {
      final v = int.tryParse(s.substring(i + 1, i + 3), radix: 16);
      if (v != null) {
        b.writeCharCode(v);
        i += 2;
        continue;
      }
    }
    b.write(s[i]);
  }
  return b.toString();
}

int _tamanhoUtf8(String s) {
  var n = 0;
  for (final r in s.runes) {
    n += r < 0x80
        ? 1
        : r < 0x800
            ? 2
            : r < 0x10000
                ? 3
                : 4;
  }
  return n;
}
