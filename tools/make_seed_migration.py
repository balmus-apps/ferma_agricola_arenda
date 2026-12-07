"""Generează pb_migrations/1733200001_seed_date.js din seed.json (date inițiale din Excel)."""
import json, sys

src, dst = sys.argv[1], sys.argv[2]
data = json.load(open(src, encoding="utf-8"))
js = """/// <reference path="../pb_data/types.d.ts" />
// Date inițiale importate din Tabel_Centralizator (generat automat de tools/make_seed_migration.py)
const SEED = %s;

migrate((app) => {
  if (app.countRecords("terenuri") > 0) return; // deja există date
  const col = (n) => app.findCollectionByNameOrId(n);
  const put = (c, data) => { const r = new Record(c); for (const k in data) r.set(k, data[k]); app.save(r); return r.id; };

  const tit = {}, pers = {}, tarla = {}, contr = {};
  for (const n of SEED.titulari) tit[n] = put(col("titulari"), { nume: n });
  for (const p of SEED.persoane) pers[p.key] = put(col("persoane"), { nume: p.nume, cheie: p.key });
  for (const t of SEED.terenuri) if (!tarla[t.tarla]) tarla[t.tarla] = put(col("tarlale"), { numar: t.tarla });
  for (const c of SEED.contracte) contr[c.key] = put(col("contracte"), {
    numar: c.numar, data: c.data ? c.data + " 12:00:00.000Z" : "", titular: tit[c.titular],
    arendator: pers[c.arendator], verificare: c.verificare,
  });
  for (const t of SEED.terenuri) put(col("terenuri"), {
    contract: contr[t.contract], proprietar: pers[t.proprietar], tarla: tarla[t.tarla], parcela: t.parcela,
    suprafata: t.suprafata, nr_tp: t.nr_tp, verificare: t.verificare,
  });
  for (const t of SEED.tarife) put(col("tarife"), t);
}, (app) => {});
""" % json.dumps(data, ensure_ascii=False)
open(dst, "w", encoding="utf-8").write(js)
print("ok", dst)
