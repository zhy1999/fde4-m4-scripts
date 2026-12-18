#!/usr/bin/env bash
# M4 任务运行脚本模板（B0 基线用）
# 用法:
#   ./run_task.sh -n <samples> [-s <seed>] [-o <outdir>] [-b <mc_pi路径>]
#   ./run_task.sh -d <digits>  [-s <seed>] [-o <outdir>] [-b <mc_pi路径>]
# 说明: -n 与 -d 二选一（都支持）；默认 seed=1；默认输出目录 ./runs；默认程序 ./mc_pi
set -u

usage() {
  cat <<'USAGE'
Usage: run_task.sh (-n SAMPLES | -d DIGITS) [-s SEED] [-o OUTDIR] [-b BIN] [-h]

  -n, --samples N   total Monte Carlo samples (positive integer)
  -d, --digits  D   target pi decimal digits (positive integer; sets samples)
  -s, --seed    S   RNG seed (default: 1, non-negative integer)
  -o, --outdir  DIR output root directory (default: ./runs)
  -b, --bin     BIN path to mc_pi binary (default: ./mc_pi)
  -l, --label   L   version label, e.g. B0/B1/D0/D1 (default: empty)
  -h, --help        show this help

退出码:
  0 任务成功  2 参数/用法错误  3 输出目录或程序不可用
  10 程序退出非零（运行报错） 11 程序输出不符合约定（缺字段）
USAGE
}

SAMPLE="" ; DIGITS="" ; SEED="1" ; OUTDIR="./runs" ; BIN="./mc_pi" ; LABEL=""

while [ $# -gt 0 ]; do
  case "$1" in
    -n|--samples) [ $# -ge 2 ] || { echo "ERROR: $1 requires a value" >&2; usage >&2; exit 2; }; SAMPLE="$2"; shift 2 ;;
    -d|--digits)  [ $# -ge 2 ] || { echo "ERROR: $1 requires a value" >&2; usage >&2; exit 2; }; DIGITS="$2"; shift 2 ;;
    -s|--seed)    [ $# -ge 2 ] || { echo "ERROR: $1 requires a value" >&2; usage >&2; exit 2; }; SEED="$2"; shift 2 ;;
    -o|--outdir)  [ $# -ge 2 ] || { echo "ERROR: $1 requires a value" >&2; usage >&2; exit 2; }; OUTDIR="$2"; shift 2 ;;
    -b|--bin)     [ $# -ge 2 ] || { echo "ERROR: $1 requires a value" >&2; usage >&2; exit 2; }; BIN="$2"; shift 2 ;;
    -l|--label)   [ $# -ge 2 ] || { echo "ERROR: $1 requires a value" >&2; usage >&2; exit 2; }; LABEL="$2"; shift 2 ;;
    -h|--help)    usage; exit 0 ;;
    *) echo "ERROR: unknown or unexpected argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

is_posint() { case "$1" in ''|*[!0-9]*) return 1 ;; *) [ "$1" -gt 0 ] 2>/dev/null ;; esac; }
is_nonneg() { case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }

# ---- input checks ----
if [ -n "$SAMPLE" ] && [ -n "$DIGITS" ]; then
  echo "ERROR: specify only one of -n / -d" >&2; exit 2
fi
if [ -z "$SAMPLE" ] && [ -z "$DIGITS" ]; then
  echo "ERROR: one of -n or -d is required" >&2; exit 2
fi
if [ -n "$SAMPLE" ] && ! is_posint "$SAMPLE"; then
  echo "ERROR: samples must be a positive integer, got: $SAMPLE" >&2; exit 2
fi
if [ -n "$DIGITS" ] && ! is_posint "$DIGITS"; then
  echo "ERROR: digits must be a positive integer, got: $DIGITS" >&2; exit 2
fi
if ! is_nonneg "$SEED"; then
  echo "ERROR: seed must be a non-negative integer, got: $SEED" >&2; exit 2
fi
if [ -z "$OUTDIR" ]; then echo "ERROR: outdir is empty" >&2; exit 3; fi

# ---- prepare binary & output dir ----
if [ ! -x "$BIN" ]; then
  echo "ERROR: binary not found or not executable: $BIN (run 'make' first)" >&2; exit 3
fi
mkdir -p "$OUTDIR" 2>/dev/null || { echo "ERROR: cannot create outdir: $OUTDIR" >&2; exit 3; }
if [ -n "$DIGITS" ]; then
  TAG="d${DIGITS}_s${SEED}"
  set -- -d "$DIGITS" -s "$SEED"
else
  TAG="n${SAMPLE}_s${SEED}"
  set -- -n "$SAMPLE" -s "$SEED"
fi

# unique per-run directory (never overwrite old records)
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
RUN_DIR="$OUTDIR/${STAMP}_${TAG}"
i=1
while [ -e "$RUN_DIR" ]; do RUN_DIR="$OUTDIR/${STAMP}_${TAG}_$i"; i=$((i+1)); done
mkdir -p "$RUN_DIR" || { echo "ERROR: cannot create run dir: $RUN_DIR" >&2; exit 3; }

# ---- run ----
CMD="$BIN $*"
printf '%s\n' "$CMD" > "$RUN_DIR/cmd.txt"
cat > "$RUN_DIR/params.txt" <<EOP
timestamp_utc=$STAMP
samples_arg=${SAMPLE:-}
digits_arg=${DIGITS:-}
seed=$SEED
binary=$BIN
label=$LABEL
host=$(hostname 2>/dev/null || echo unknown)
EOP
if [ -f "$BIN" ]; then md5sum "$BIN" > "$RUN_DIR/binary.md5" 2>/dev/null || true; fi

T0=$(date +%s.%N)
"$BIN" "$@" > "$RUN_DIR/stdout.txt" 2> "$RUN_DIR/stderr.txt"
RC=$?
T1=$(date +%s.%N)
printf '%s\n' "$RC" > "$RUN_DIR/exit_code"
awk -v a="$T0" -v b="$T1" 'BEGIN{printf "%.6f\n", b-a}' > "$RUN_DIR/e2e_sec.txt"

# ---- classify result ----
STATUS="OK"
if [ "$RC" -ne 0 ]; then
  STATUS="FAIL_PROGRAM"
else
  for k in "pi" "samples" "time_sec"; do
    grep -q "^[[:space:]]*${k}[[:space:]]*=" "$RUN_DIR/stdout.txt" || STATUS="FAIL_OUTPUT"
  done
fi
printf '%s\n' "$STATUS" > "$RUN_DIR/task_status"

# ---- summary ----
echo "run_dir: $RUN_DIR"
echo "cmd: $CMD"
echo "exit_code: $RC"
echo "task_status: $STATUS"
echo "e2e_sec: $(cat "$RUN_DIR/e2e_sec.txt")"
if [ "$STATUS" = "OK" ]; then
  grep -E '^[[:space:]]*(pi|samples|time_sec)[[:space:]]*=' "$RUN_DIR/stdout.txt"
else
  echo "--- stderr (tail) ---"; tail -n 5 "$RUN_DIR/stderr.txt"
fi
[ "$STATUS" = "OK" ] && exit 0 || { [ "$STATUS" = "FAIL_PROGRAM" ] && exit 10 || exit 11; }
