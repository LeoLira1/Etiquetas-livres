#!/usr/bin/env python3
"""Roda os SQLs REAIS de lib/turso_remoto.dart num SQLite, na ordem em que o app e o MCP os usam.
O libsql_dart e nativo e nao roda em `flutter test`; esta e a prova de que as instrucoes sao
validas e fazem o que o README diz. Tambem confere que o esquema e o do camda-mcp."""
import re
import sqlite3
import sys
from pathlib import Path

texto = (Path(__file__).resolve().parent.parent / "lib" / "turso_remoto.dart").read_text(encoding="utf-8")


def const(nome):
    m = re.search(r"const %s =\s*(?:'''(.*?)'''|\"(.*?)\"|'(.*?)');" % nome, texto, re.S)
    assert m, f"constante {nome} nao encontrada"
    return next(g for g in m.groups() if g is not None)


criar, indice, inserir, imprimir, apagar, baixar = (
    const(n) for n in ("sqlCriarTabela", "sqlCriarIndice", "sqlInserir", "sqlImprimir", "sqlApagar", "sqlBaixar")
)

db = sqlite3.connect(":memory:")
db.execute(
    "CREATE TABLE fila_etiquetas (id TEXT PRIMARY KEY, codigo TEXT, nome TEXT)"
)  # a fila do app Etiquetas CAMDA: nao pode ser tocada
db.execute("INSERT INTO fila_etiquetas VALUES ('x', '100', 'ROUNDUP')")
antes = (
    db.execute("SELECT sql FROM sqlite_master WHERE name='fila_etiquetas'").fetchone(),
    db.execute("SELECT * FROM fila_etiquetas").fetchall(),
)

for _ in range(2):  # IF NOT EXISTS: rodar duas vezes nao pode falhar
    db.execute(criar)
    db.execute(indice)

cols = [r[1] for r in db.execute("PRAGMA table_info(fila_etiquetas_livres)")]
assert cols == [
    "id", "lote", "descricao", "instrucao", "zpl", "cliques", "status", "criado_em", "impresso_em", "origem",
], cols

GRANDE = "^XA" + "^FO10,10^A0N,30,30^FDLINHA^FS" * 5000 + "^XZ\n"
ins = lambda i, desc, zpl, cliques, criado="2026-11-02 08:00:00": db.execute(
    inserir, [i, "L1", desc, "", zpl, cliques, "pendente", criado, None, "app"]
)
ins("z", "primeiro", "^XA^XZ", 3)
ins("z", "OUTRO", "^XA^XZ", 9)  # OR IGNORE: reenvio nao duplica nem sobrescreve
ins("a", "segundo", GRANDE, 1)  # mesmo horario: a ordem e a de insercao (rowid)
ins("c", "X", "^XA^XZ", 1)
assert db.execute("SELECT COUNT(*) FROM fila_etiquetas_livres").fetchone()[0] == 3
assert db.execute("SELECT descricao, cliques FROM fila_etiquetas_livres WHERE id='z'").fetchone() == ("primeiro", 3)
assert db.execute("SELECT zpl FROM fila_etiquetas_livres WHERE id='a'").fetchone()[0] == GRANDE  # sem corte

db.execute(imprimir, ["2026-11-02 09:00:00", "a"])
assert db.execute("SELECT status, impresso_em FROM fila_etiquetas_livres WHERE id='a'").fetchone() == ("impresso", "2026-11-02 09:00:00")
db.execute(imprimir, ["2026-11-02 10:00:00", "a"])  # reimpressao atualiza a hora, continua impresso
assert db.execute("SELECT status, impresso_em FROM fila_etiquetas_livres WHERE id='a'").fetchone() == ("impresso", "2026-11-02 10:00:00")

db.execute(apagar, ["c"])
db.execute(apagar, ["c"])  # apagar duas vezes nao falha
assert [r[0] for r in db.execute(baixar)] == ["z", "a"]  # ORDER BY criado_em, rowid

depois = (
    db.execute("SELECT sql FROM sqlite_master WHERE name='fila_etiquetas'").fetchone(),
    db.execute("SELECT * FROM fila_etiquetas").fetchall(),
)
assert antes == depois, "a fila_etiquetas (outro app) foi alterada"

# o esquema tem de ser identico ao do camda-mcp, se o repositorio estiver ao lado
mcp = Path(__file__).resolve().parent.parent.parent / "camda-mcp" / "src" / "fila_etiquetas_livres.ts"
if mcp.exists():
    t = mcp.read_text(encoding="utf-8")
    norm = lambda s: re.sub(r"\s+", " ", s).strip()
    m = re.search(r"SQL_CRIAR_FILA_LIVRE = `(.*?)`", t, re.S)
    assert norm(m.group(1)) == norm(criar), "esquema do app difere do camda-mcp"
    m = re.search(r'SQL_CRIAR_INDICE_FILA_LIVRE =\s*"(.*?)"', t, re.S)
    assert norm(m.group(1)) == norm(indice), "indice do app difere do camda-mcp"
    print("esquema igual ao do camda-mcp")
print("SQL do app OK")
sys.exit(0)
