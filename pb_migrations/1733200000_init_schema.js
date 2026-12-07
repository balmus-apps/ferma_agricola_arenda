/// <reference path="../pb_data/types.d.ts" />
// Schema inițială: titulari, persoane, tarlale, contracte, terenuri, tarife, plati
migrate((app) => {
  const AUTH = "@request.auth.id != ''";
  const rules = { listRule: AUTH, viewRule: AUTH, createRule: AUTH, updateRule: AUTH, deleteRule: AUTH };
  const stamps = [
    { name: "created", type: "autodate", onCreate: true, onUpdate: false },
    { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
  ];
  const mk = (name, fields, indexes) => {
    const c = new Collection(Object.assign({ type: "base", name, fields: fields.concat(stamps), indexes: indexes || [] }, rules));
    app.save(c);
    return c;
  };

  const titulari = mk("titulari", [
    { name: "nume", type: "text", required: true },
  ]);

  const persoane = mk("persoane", [
    { name: "nume", type: "text", required: true },
    { name: "cheie", type: "text" },
    { name: "telefon", type: "text" },
    { name: "localitate", type: "text" },
    { name: "observatii", type: "text" },
  ], ["CREATE INDEX idx_persoane_cheie ON persoane (cheie)"]);

  const tarlale = mk("tarlale", [
    { name: "numar", type: "text", required: true },
    { name: "nume_comun", type: "text" },
    { name: "localitate", type: "text" },
  ], ["CREATE UNIQUE INDEX idx_tarlale_numar ON tarlale (numar)"]);

  const contracte = mk("contracte", [
    { name: "numar", type: "text", required: true },
    { name: "data", type: "date" },
    { name: "data_expirare", type: "date" },
    { name: "titular", type: "relation", collectionId: titulari.id, maxSelect: 1 },
    { name: "arendator", type: "relation", collectionId: persoane.id, maxSelect: 1, required: true },
    { name: "observatii", type: "text" },
    { name: "verificare", type: "text" },
  ]);

  mk("terenuri", [
    { name: "contract", type: "relation", collectionId: contracte.id, maxSelect: 1, cascadeDelete: true, required: true },
    { name: "proprietar", type: "relation", collectionId: persoane.id, maxSelect: 1 },
    { name: "tarla", type: "relation", collectionId: tarlale.id, maxSelect: 1, required: true },
    { name: "parcela", type: "text", required: true },
    { name: "suprafata", type: "number", required: true, min: 0 },
    { name: "nr_tp", type: "text" },
    { name: "nume_comun", type: "text" },
    { name: "observatii", type: "text" },
    { name: "verificare", type: "text" },
  ]);

  mk("tarife", [
    { name: "an", type: "number", required: true, onlyInt: true },
    { name: "lei_ha", type: "number" },
    { name: "ulei_l_ha", type: "number" },
    { name: "cereale_kg_ha", type: "number" },
    { name: "floarea_kg_ha", type: "number" },
  ], ["CREATE UNIQUE INDEX idx_tarife_an ON tarife (an)"]);

  mk("plati", [
    { name: "contract", type: "relation", collectionId: contracte.id, maxSelect: 1, cascadeDelete: true, required: true },
    { name: "an", type: "number", required: true, onlyInt: true },
    { name: "varianta", type: "select", values: ["bani", "ulei", "cereale", "floarea"], maxSelect: 1 },
    { name: "cantitate", type: "number" },
    { name: "platit", type: "bool" },
    { name: "data_plata", type: "date" },
    { name: "ridicat_de", type: "text" },
    { name: "observatii", type: "text" },
  ], ["CREATE UNIQUE INDEX idx_plati_contract_an ON plati (contract, an)"]);
}, (app) => {
  for (const n of ["plati", "tarife", "terenuri", "contracte", "tarlale", "persoane", "titulari"]) {
    try { app.delete(app.findCollectionByNameOrId(n)); } catch (_) {}
  }
});
