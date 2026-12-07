"""Convertește Tabel_Centralizator (xlsx) în seed.json pentru PocketBase.
Utilizare: python excel_to_seed.py <fisier.xlsx> <seed.json>
"""
import sys, re, json, unicodedata, collections, datetime
import openpyxl


def norm(s):
    s = unicodedata.normalize("NFKD", str(s or "")).encode("ascii", "ignore").decode()
    return re.sub(r"\s+", " ", s).strip().lower()


def clean(s):
    return re.sub(r"\s+", " ", str(s or "")).strip()


def parse_contract(c):
    c = clean(c)
    m = re.match(r"^(\d+)\s*/\s*(\d{1,2})\.(\d{1,2})\.(\d{4})$", c)
    if not m:
        return c, None
    nr, d, mo, y = m.groups()
    try:
        return nr, datetime.date(int(y), int(mo), int(d)).isoformat()
    except ValueError:
        return nr, None


def main(src, dst):
    wb = openpyxl.load_workbook(src, data_only=True)
    rows, titular = [], None
    for ws in wb:
        for r in ws.iter_rows(values_only=True):
            if isinstance(r[0], str) and r[0].strip().lower().startswith("tabel"):
                titular = clean(re.sub(r"(?i)tabel\s+centralizator", "", r[0]))
                continue
            if isinstance(r[0], (int, float)) and r[1] and r[4]:
                rows.append(dict(titular=titular, proprietar=clean(r[1]), arendator=clean(r[2]),
                                 tp=clean(r[3]), tp_raw=r[3], tarla_parcela=clean(r[4]),
                                 suprafata=float(r[5] or 0), contract=clean(r[6])))

    persoane = {}
    def persoana(nume):
        k = norm(nume)
        if k not in persoane:
            persoane[k] = {"key": k, "nume": nume}
        return k

    titulari = sorted({r["titular"] for r in rows})
    contracte, terenuri, seen_parcel = {}, [], {}
    nr_date_arendator = collections.defaultdict(dict)

    for r in rows:
        flags = []
        m = re.match(r"^(\d+)\s*[-/]\s*(.+)$", r["tarla_parcela"])
        tarla, parcela = (m.group(1), m.group(2).strip()) if m else ("?", r["tarla_parcela"])
        if not m:
            flags.append("format tarla/parcelă necunoscut")
        nr, data = parse_contract(r["contract"])
        if data is None:
            flags.append("dată contract nerecunoscută")
        ar = persoana(r["arendator"])
        pr = persoana(r["proprietar"])
        ckey = f"{nr}|{data}|{ar}"
        nr_date_arendator[(nr, data)].setdefault(ar, r["arendator"])
        if ckey not in contracte:
            contracte[ckey] = {"key": ckey, "numar": nr, "data": data, "arendator": ar,
                               "titular": r["titular"], "verificare": []}
        elif contracte[ckey]["titular"] != r["titular"]:
            contracte[ckey]["verificare"].append(f"apare și în tabelul lui {r['titular']}")
        pkey = (tarla, norm(parcela), ckey)
        if pkey in seen_parcel:
            # același teren, același contract, deja importat -> nu dublăm suprafața
            seen_parcel[pkey]["verificare"].append(f"dublură: apare și în tabelul lui {r['titular']} (nu a fost adunată de 2 ori)")
            continue
        t = {"contract": ckey, "proprietar": pr, "tarla": tarla, "parcela": parcela,
             "suprafata": round(r["suprafata"], 4), "nr_tp": r["tp"], "verificare": flags}
        seen_parcel[pkey] = t
        terenuri.append(t)

    # prefix parcelă diferit de majoritatea din tarlă
    pref = collections.defaultdict(collections.Counter)
    for t in terenuri:
        pref[t["tarla"]][t["parcela"].split("/")[0]] += 1
    for t in terenuri:
        c = pref[t["tarla"]]
        p = t["parcela"].split("/")[0]
        top, n = c.most_common(1)[0]
        if p != top and n >= 3:
            t["verificare"].append(f"în tarla {t['tarla']} parcelele încep de obicei cu {top}/ (aici {p}/)")
    # prefix folosit în altă tarlă (ex. 4-330 vs 7-330)
    owner = {}
    for tl, c in pref.items():
        for p, n in c.items():
            owner.setdefault(p, []).append((n, tl))
    for t in terenuri:
        p = t["parcela"].split("/")[0]
        cands = sorted(owner[p], reverse=True)
        if len(cands) > 1 and cands[0][1] != t["tarla"] and cands[0][0] >= 3:
            t["verificare"].append(f"parcelele {p}/... sunt de obicei în tarla {cands[0][1]}")
    # aceeași parcelă în contracte diferite
    byparcel = collections.defaultdict(list)
    for t in terenuri:
        byparcel[(t["tarla"], norm(t["parcela"]))].append(t)
    for lst in byparcel.values():
        if len(lst) > 1:
            for t in lst:
                t["verificare"].append("aceeași tarla/parcelă apare în mai multe contracte (parcelă împărțită?)")
    # același nr+dată la arendatori diferiți / nr suspect
    for c in contracte.values():
        others = nr_date_arendator[(c["numar"], c["data"])]
        if len(others) > 1:
            c["verificare"].append("același număr și dată la mai mulți arendatori: " + ", ".join(sorted(others.values())))
        if c["numar"].isdigit() and int(c["numar"]) > 1000:
            c["verificare"].append("număr de contract neobișnuit de mare (greșeală de tastare?)")
    same_nr = collections.defaultdict(set)
    for c in contracte.values():
        same_nr[(c["numar"], c["arendator"])].add(c["data"])
    for c in contracte.values():
        if len(same_nr[(c["numar"], c["arendator"])]) > 1:
            c["verificare"].append("același număr la același arendator, cu date diferite: " +
                                   ", ".join(sorted(d or "?" for d in same_nr[(c["numar"], c["arendator"])])))

    out = {
        "titulari": titulari,
        "persoane": list(persoane.values()),
        "contracte": [dict(c, verificare="; ".join(dict.fromkeys(c["verificare"]))) for c in contracte.values()],
        "terenuri": [dict(t, verificare="; ".join(dict.fromkeys(t["verificare"]))) for t in terenuri],
        "tarife": [{"an": 2026, "lei_ha": 700, "ulei_l_ha": 80, "cereale_kg_ha": 800, "floarea_kg_ha": 400}],
    }
    with open(dst, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    print(f"{len(rows)} rânduri -> {len(out['persoane'])} persoane, {len(out['contracte'])} contracte, "
          f"{len(out['terenuri'])} terenuri, {sum(t['suprafata'] for t in terenuri):.2f} ha")
    print("terenuri cu verificare:", sum(1 for t in out["terenuri"] if t["verificare"]),
          "| contracte cu verificare:", sum(1 for c in out["contracte"] if c["verificare"]))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
