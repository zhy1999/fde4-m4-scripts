#!/usr/bin/env python3
"""M4 任务运行脚本模板（Python 版，与 run_task.sh 等价）
用法:
  ./run_task.py (-n SAMPLES | -d DIGITS) [-s SEED] [-o OUTDIR] [-b BIN] [-l LABEL]
退出码: 0 成功 / 2 参数错 / 3 环境错 / 10 程序报错 / 11 输出不符约定
"""
import argparse, os, sys, subprocess, time, hashlib, datetime, re

def die(msg, code):
    print(f"ERROR: {msg}", file=sys.stderr); sys.exit(code)

p = argparse.ArgumentParser(add_help=True)
p.add_argument("-n", "--samples", type=str)
p.add_argument("-d", "--digits", type=str)
p.add_argument("-s", "--seed", type=str, default="1")
p.add_argument("-o", "--outdir", default="./runs")
p.add_argument("-b", "--bin", default="./mc_pi")
p.add_argument("-l", "--label", default="")
a = p.parse_args()

if (a.samples is None) == (a.digits is None):
    die("specify exactly one of -n / -d", 2)
if a.samples is not None and (not a.samples.isdigit() or int(a.samples) <= 0):
    die(f"samples must be a positive integer, got: {a.samples}", 2)
if a.digits is not None and (not a.digits.isdigit() or int(a.digits) <= 0):
    die(f"digits must be a positive integer, got: {a.digits}", 2)
if not a.seed.isdigit():
    die(f"seed must be a non-negative integer, got: {a.seed}", 2)
if not os.path.isfile(a.bin) or not os.access(a.bin, os.X_OK):
    die(f"binary not found or not executable: {a.bin} (run 'make' first)", 3)

os.makedirs(a.outdir, exist_ok=True)
tag = f"d{a.digits}_s{a.seed}" if a.digits else f"n{a.samples}_s{a.seed}"
stamp = datetime.datetime.utcnow().strftime("%Y%m%dT%H%M%SZ")
run_dir = os.path.join(a.outdir, f"{stamp}_{tag}")
i = 1
while os.path.exists(run_dir):
    run_dir = os.path.join(a.outdir, f"{stamp}_{tag}_{i}"); i += 1
os.makedirs(run_dir)

cmd = [a.bin] + (["-d", a.digits] if a.digits else ["-n", a.samples]) + ["-s", a.seed]
open(os.path.join(run_dir, "cmd.txt"), "w").write(" ".join(cmd) + "\n")
open(os.path.join(run_dir, "params.txt"), "w").write(
    f"timestamp_utc={stamp}\nsamples_arg={a.samples or ''}\ndigits_arg={a.digits or ''}\n"
    f"seed={a.seed}\nbinary={a.bin}\nlabel={a.label}\nhost={os.uname().nodename}\n")
open(os.path.join(run_dir, "binary.md5"), "w").write(
    hashlib.md5(open(a.bin, "rb").read()).hexdigest() + "  " + a.bin + "\n")

t0 = time.monotonic()
r = subprocess.run(cmd, capture_output=True, text=True)
t1 = time.monotonic()
open(os.path.join(run_dir, "stdout.txt"), "w").write(r.stdout)
open(os.path.join(run_dir, "stderr.txt"), "w").write(r.stderr)
open(os.path.join(run_dir, "exit_code"), "w").write(f"{r.returncode}\n")
open(os.path.join(run_dir, "e2e_sec.txt"), "w").write(f"{t1-t0:.6f}\n")

status = "OK"
if r.returncode != 0:
    status = "FAIL_PROGRAM"
else:
    for k in ("pi", "samples", "time_sec"):
        if not re.search(rf"^\s*{k}\s*=", r.stdout, re.M):
            status = "FAIL_OUTPUT"
open(os.path.join(run_dir, "task_status"), "w").write(status + "\n")

print(f"run_dir: {run_dir}")
print("cmd:", " ".join(cmd))
print(f"exit_code: {r.returncode}")
print(f"task_status: {status}")
print(f"e2e_sec: {t1-t0:.6f}")
if status == "OK":
    for line in r.stdout.splitlines():
        if re.match(r"^\s*(pi|samples|time_sec)\s*=", line):
            print(line)
    sys.exit(0)
print("--- stderr (tail) ---")
print("\n".join(r.stderr.splitlines()[-5:]))
sys.exit(10 if status == "FAIL_PROGRAM" else 11)
