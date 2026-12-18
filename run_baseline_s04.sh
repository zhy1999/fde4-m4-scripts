#!/usr/bin/env bash
# S04 基线测试编排：预热 1 次（不计）+ 种子 1..5 各 1 次，输出 RMSE 与端到端中位数/范围
# 用法: ./run_baseline_s04.sh -d 4 [-o runs] [-b ./mc_pi]
# 依赖: 同目录 run_task.sh、mc_pi 可执行文件
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
SAMPLE=""; DIGITS=""; OUTROOT="./runs"; BIN="./mc_pi"; LABEL="B0"
while [ $# -gt 0 ]; do
  case "$1" in
    -n|--samples) SAMPLE="$2"; shift 2;;
    -d|--digits) DIGITS="$2"; shift 2;;
    -o|--outdir) OUTROOT="$2"; shift 2;;
    -b|--bin) BIN="$2"; shift 2;;
    -l|--label) LABEL="$2"; shift 2;;
    -h|--help) echo "Usage: $0 (-n N | -d D) [-s SEED] [-o OUTDIR] [-b BIN]"; exit 0;;
    *) echo "ERROR: unknown arg $1" >&2; exit 2;;
  esac
done
if [ -n "$SAMPLE" ] && [ -n "$DIGITS" ]; then echo "ERROR: only one of -n/-d" >&2; exit 2; fi
if [ -z "$SAMPLE" ] && [ -z "$DIGITS" ]; then echo "ERROR: -n or -d required" >&2; exit 2; fi
TAG="d${DIGITS}"; [ -n "$SAMPLE" ] && TAG="n${SAMPLE}"
RUNSET="$OUTROOT/baseline_${TAG}_$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$RUNSET"
COMMON=(-o "$RUNSET/runs" -b "$BIN" -l "$LABEL")
[ -n "$SAMPLE" ] && COMMON+=(-n "$SAMPLE") || COMMON+=(-d "$DIGITS")

echo "[1/2] warmup (not counted)"
"$DIR/run_task.sh" "${COMMON[@]}" -s 0 | tail -n 5

echo "[2/2] seeds 1..5"
for s in 1 2 3 4 5; do
  "$DIR/run_task.sh" "${COMMON[@]}" -s "$s" | grep -E '^(run_dir|task_status|e2e_sec|pi|samples|time_sec)' || true
done

python3 - "$RUNSET" <<'PY'
import sys,glob,os,math,statistics,re
root=sys.argv[1]
dirs=[d for d in glob.glob(os.path.join(root,'runs','*')) if os.path.isdir(d)]
ok=[];bad=[]
pis=[];times=[]
for d in sorted(dirs):
    p=os.path.join(d,'params.txt')
    if os.path.exists(p) and 'seed=0' in open(p).read():
        print('skip warmup:',os.path.basename(d)); continue
    st=open(os.path.join(d,'task_status')).read().strip() if os.path.exists(os.path.join(d,'task_status')) else 'MISSING'
    if st!='OK': bad.append((os.path.basename(d),st)); continue
    out=open(os.path.join(d,'stdout.txt')).read()
    m=re.search(r'pi\s*=\s*([0-9.]+)',out)
    if not m: bad.append((os.path.basename(d),'NO_PI')); continue
    pis.append(float(m.group(1)))
    times.append(float(open(os.path.join(d,'e2e_sec.txt')).read().strip()))
    ok.append(os.path.basename(d))
print('\n=== baseline summary ===')
print('runs ok:',len(ok),'failed:',len(bad))
for b in bad: print('  BAD',b)
if len(pis)>=1:
    pi0=math.pi
    rmse=math.sqrt(sum((p-pi0)**2 for p in pis)/len(pis))
    print('n_valid =',len(pis),'(need 5; <5 => 未完成)')
    print('pi estimates =',[f'{p:.9f}' for p in pis])
    print(f'RMSE = {rmse:.3e}')
    if len(times)>=1:
        print(f'e2e median = {statistics.median(times):.6f}s  range = [{min(times):.6f}, {max(times):.6f}]')
PY
echo "artifacts: $RUNSET"
