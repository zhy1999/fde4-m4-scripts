#!/usr/bin/env python3
"""S04 结果汇总与达标判定
用法: python3 summarize_s04.py <输出目录> [--digits D]
扫描目录下所有 run 目录（含 params.txt/task_status/stdout.txt/e2e_sec.txt），
按 label(版本) 分组，计算 RMSE、有效次数、端到端中位数/范围，并按 S04 上限判定。
"""
import os, re, sys, math, statistics, argparse, glob

LIMITS = {4: 5e-5, 5: 5e-6, 6: 5e-7}   # S04 RMSE 上限

def find_runs(root):
    out = []
    for dirpath, dirnames, filenames in os.walk(root):
        if "params.txt" in filenames and "task_status" in filenames:
            out.append(dirpath)
    return sorted(out)

def parse_kv(path):
    d = {}
    for line in open(path, encoding="utf-8", errors="ignore"):
        if "=" in line:
            k, v = line.split("=", 1); d[k.strip()] = v.strip()
    return d

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("root")
    ap.add_argument("--digits", type=int, default=None)
    a = ap.parse_args()
    runs = find_runs(a.root)
    if not runs:
        print("no run dirs found"); sys.exit(1)
    groups = {}
    for r in runs:
        pm = parse_kv(os.path.join(r, "params.txt"))
        st = open(os.path.join(r, "task_status")).read().strip()
        try: e2e = float(open(os.path.join(r, "e2e_sec.txt")).read())
        except Exception: e2e = None
        out = open(os.path.join(r, "stdout.txt"), errors="ignore").read() if os.path.exists(os.path.join(r, "stdout.txt")) else ""
        m = re.search(r"^\s*pi\s*=\s*([0-9.]+)", out, re.M)
        pi = float(m.group(1)) if m else None
        d = a.digits or (int(pm["digits_arg"]) if pm.get("digits_arg", "").isdigit() else None)
        label = pm.get("label") or os.path.basename(os.path.dirname(r)) or os.path.basename(os.path.dirname(os.path.dirname(r))) or pm.get("binary", "unknown")
        seed = pm.get("seed", "?")
        key = (label, d)
        groups.setdefault(key, []).append(dict(dir=r, status=st, pi=pi, e2e=e2e, seed=seed))

    print(f"{'版本':<6} {'位数':<4} {'有效':<4} {'RMSE':<11} {'上限':<9} {'判定':<6} {'e2e中位数(s)':<13} {'范围(s)':<22}")
    ok_any = False
    for (label, d), items in sorted(groups.items(), key=lambda x: str(x[0])):
        good = [x for x in items if x["status"] == "OK" and x["pi"] is not None and x["seed"] != "0"]
        if d is None:
            print(f"{label:<6} {'?':<4} {len(good):<4} {'-':<11} {'-':<9} {'无位数':<6}")
            continue
        rmse = math.sqrt(sum((x["pi"] - math.pi) ** 2 for x in good) / len(good)) if good else None
        lim = LIMITS.get(d)
        if len(good) < 5:
            verdict = "未完成"
        elif lim is None:
            verdict = "无上限"
        elif rmse <= lim:
            verdict = "达标"; ok_any = True
        else:
            verdict = "未达标"
        es = [x["e2e"] for x in good if x["e2e"] is not None]
        if es:
            med = f"{statistics.median(es):.4f}"; rng = f"[{min(es):.4f}, {max(es):.4f}]"
        else:
            med = "-"; rng = "-"
        print(f"{label:<6} {d:<4} {len(good):<4} {('%0.2e' % rmse) if rmse is not None else '-':<11} "
              f"{('%0.1e' % lim) if lim else '-':<9} {verdict:<6} {med:<13} {rng:<22}")
        bad = [x for x in items if x["status"] != "OK"]
        if bad:
            print(f"   ↳ 失败/异常 {len(bad)} 次: " + ", ".join(f"{os.path.basename(x['dir'])}={x['status']}" for x in bad[:5]))
    print("\n说明: 同一精度档只比较达标版本；有效结果不足 5 个记“未完成”；RMSE 上限见 S04 表格。")

if __name__ == "__main__":
    main()
