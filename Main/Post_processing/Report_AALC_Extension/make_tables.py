"""Comparison tables (LaTeX) of the fixed/scheduled PI-IPC, the P-IPC and the scheduled AALC.

Reads Summary.csv of the four evaluation folders in Post_processing and writes
tab_cmp_<range>.tex next to this script. Best value per dataset and column in bold
(lowest; for C_dP and C_Act also lowest).
"""
import csv
import os

here = os.path.dirname(os.path.abspath(__file__))
pp = os.path.dirname(here)
ctrl = [("PI-IPC fixed", "IPCeval_KP1.020_KI0.469_TS"),
        ("PI-IPC sched.", "IPCeval_IPC_GS"),
        ("P-IPC fixed", "IPCeval_KP0.706_KI0.0014_TS"),
        ("AALC sched.", "IPCeval_AALC_GS")]
cols = [("C_DEL_b", r"$C_{\text{DEL},b}$", 2), ("C_DEL_t", r"$C_{\text{DEL},t,\text{Base}}$", 3),
        ("C_DEL_tt", r"$C_{\text{DEL},t,\text{Top}}$", 2), ("C_dP", r"$C_{\delta P}$", 2),
        ("C_Act", r"$C_{\text{Act}}$", 2)]
ranges = [("12_25", "Above rated", "12--25\\,m/s (mean over 12, 13, 14, 16, 18, 20, 22, 24, 25\\,m/s)"),
          ("16_25", "16--25", "16--25\\,m/s (mean over 16, 18, 20, 22, 24, 25\\,m/s)"),
          ("18", "18\\,m/s", "18\\,m/s"),
          ("25", "25\\,m/s", "25\\,m/s")]
sets = [("Optim.", "Optimization set (A)"), ("Verif. 1", "Verification set 1 (A)"),
        ("Verif. 2", "Verification set 2 (B)")]

data = {}
for name, folder in ctrl:
    with open(os.path.join(pp, folder, "Summary.csv"), newline="") as f:
        for r in csv.DictReader(f):
            data[(name, r["Range"], r["Dataset"])] = r

for tag, key, label in ranges:
    rng = next(k[1] for k in data if k[1].startswith(key))
    lines = [r"\begin{table}[H]", r"  \centering",
             r"  \caption{Comparison of IPC and AALC, %s. Ratios to the CPC only; best value of each "
             r"dataset in bold.}" % label,
             r"  \label{tab:cmp%s}" % tag.replace("_", ""),
             r"  \begin{tabular}{@{}ll" + "c" * len(cols) + "@{}}",
             r"    \toprule",
             "    Dataset & Controller & " + " & ".join(c[1] for c in cols) + r" \\",
             r"    \midrule"]
    for si, (ds, dsLabel) in enumerate(sets):
        vals = {n: [float(data[(n, rng, ds)][c[0]]) for c in cols] for n, _ in ctrl}
        best = [min(round(vals[n][j], cols[j][2]) for n, _ in ctrl) for j in range(len(cols))]
        for ci, (n, _) in enumerate(ctrl):
            cells = []
            for j, c in enumerate(cols):
                s = f"{vals[n][j]:.{c[2]}f}"
                cells.append(r"\textbf{%s}" % s if round(vals[n][j], c[2]) == best[j] else s)
            first = r"\multirow{%d}{*}{%s}" % (len(ctrl), dsLabel) if ci == 0 else ""
            lines.append(f"    {first} & {n} & " + " & ".join(cells) + r" \\")
        if si < len(sets) - 1:
            lines.append(r"    \midrule")
    lines += [r"    \bottomrule", r"  \end{tabular}", r"\end{table}", ""]
    with open(os.path.join(here, f"tab_cmp_{tag}.tex"), "w", newline="\n") as f:
        f.write("\n".join(lines))
    print("written", f"tab_cmp_{tag}.tex")
