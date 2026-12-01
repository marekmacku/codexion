#!/bin/sh
# Codexion test suite.
#
#   sh tests/run_tests.sh          quick run (a few minutes)
#   sh tests/run_tests.sh full     more repetitions, random stress and load
#   SEED=1234 sh tests/run_tests.sh   replay the same random configurations
#
# Sections: build, norm, forbidden functions, input validation, edge cases,
# evaluation benchmarks, random stress, parallel load, ASan/UBSan,
# ThreadSanitizer, valgrind memcheck/helgrind/drd, macOS leaks.
# A tool that is not available (valgrind on macOS, TSan where it crashes)
# is reported as "skip", never as "ok". Exit status is 1 if anything failed.

MODE=${1:-quick}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
CHECK="$ROOT/tests/check_log.awk"
BIN="$ROOT/codexion"
OS=$(uname -s)
SEED=${SEED:-$(date +%s)}
WORK=$(mktemp -d "${TMPDIR:-/tmp}/codexion_tests.XXXXXX") || exit 1
trap 'rm -rf "$WORK"' EXIT
trap 'exit 130' INT TERM
PASS=0
FAIL=0
SKIP=0
RC=0

if [ "$MODE" = full ]; then
	REPEAT=10; RANDOM_RUNS=40
else
	REPEAT=2; RANDOM_RUNS=10
fi

section() { printf '\n== %s\n' "$1"; }
ok() { PASS=$((PASS + 1)); printf '  ok    %s\n' "$1"; }
skip() { SKIP=$((SKIP + 1)); printf '  skip  %s\n' "$1"; }
ko() {
	FAIL=$((FAIL + 1))
	printf '  FAIL  %s\n' "$1"
	[ -n "$2" ] && printf '%s\n' "$2"
}

# run LIMIT CMD...: stdout -> $WORK/out, stderr -> $WORK/err, status -> RC.
# perl's alarm survives exec, so a hang ends with status 142 (SIGALRM).
run() {
	lim=$1
	shift
	# perl opens $WORK/err itself: dash prints its "Alarm clock" notice on the
	# stderr in effect while it waits, so that must not be $WORK/err.
	(perl -e 'open(STDERR, ">", shift) or exit 127; alarm shift;
		exec @ARGV or exit 127' "$WORK/err" "$lim" "$@" \
		<"$WORK/null" >"$WORK/out"; exit $?) 2>/dev/null
	RC=$?
}

# why_probe: first lines of the last probe's compiler or runtime errors.
why_probe() {
	r=$(grep -v '^ *$' "$WORK/probe.err" 2>/dev/null | head -2 | tr '\n' ' ')
	printf '%s' "${r:-hung or crashed without a message}"
}

# check_log EXPECT STRICT N BURNOUT COMPILE DEBUG REFACTOR REQUIRED COOLDOWN
# Validates $WORK/out; failure details go to $WORK/why.
check_log() {
	awk -v expect="$1" -v strict="$2" -v n="$3" -v burnout="$4" \
		-v compile="$5" -v debug="$6" -v refactor="$7" -v required="$8" \
		-v cooldown="$9" -f "$CHECK" "$WORK/out" >"$WORK/why" 2>&1
}

# sim DESC EXPECT STRICT LIMIT ARGS(8): run ./codexion and validate everything.
sim() {
	desc=$1; expect=$2; strict=$3; lim=$4
	shift 4
	run "$lim" "$BIN" "$@"
	if [ "$RC" -eq 142 ]; then
		ko "$desc" "    still running after ${lim}s: hang or deadlock?"
	elif [ "$RC" -ne 0 ]; then
		ko "$desc" "    exit status $RC (crash or signal?) $(head -c 300 "$WORK/err")"
	elif [ -s "$WORK/err" ]; then
		ko "$desc" "    unexpected stderr: $(head -c 300 "$WORK/err")"
	elif check_log "$expect" "$strict" "$@"; then
		ok "$desc"
	else
		ko "$desc" "$(cat "$WORK/why")"
	fi
}

# still_running DESC LIMIT ARGS(8): valid but endless input; must not exit or
# crash before LIMIT seconds. The last line may be cut by the kill.
still_running() {
	desc=$1; lim=$2
	shift 2
	run "$lim" "$BIN" "$@"
	if [ "$RC" -ne 142 ]; then
		ko "$desc" "    exited early with status $RC: $(tail -2 "$WORK/out") $(head -c 200 "$WORK/err")"
		return
	fi
	sed '$d' "$WORK/out" >"$WORK/out2" && mv "$WORK/out2" "$WORK/out"
	if [ -s "$WORK/err" ]; then
		ko "$desc" "    unexpected stderr: $(head -c 300 "$WORK/err")"
	elif check_log running 0 "$@"; then
		ok "$desc"
	else
		ko "$desc" "$(cat "$WORK/why")"
	fi
}

# invalid DESC ARGS...: must print an error on stderr, nothing on stdout, exit 1.
invalid() {
	desc=$1
	shift
	run 5 "$BIN" "$@"
	if [ "$RC" -ne 1 ]; then
		ko "rejects $desc" "    exit status $RC, expected 1"
	elif [ -s "$WORK/out" ]; then
		ko "rejects $desc" "    printed on stdout: $(head -c 200 "$WORK/out")"
	elif ! grep -q 'Error' "$WORK/err"; then
		ko "rejects $desc" "    no error message on stderr"
	else
		ok "rejects $desc"
	fi
}

# bad_at POS VALUE DESC: base valid input with argument POS replaced.
bad_at() {
	pos=$1; val=$2; desc=$3
	set -- 5 800 200 200 200 3 0 fifo
	case $pos in
		1) set -- "$val" "$2" "$3" "$4" "$5" "$6" "$7" "$8" ;;
		2) set -- "$1" "$val" "$3" "$4" "$5" "$6" "$7" "$8" ;;
		3) set -- "$1" "$2" "$val" "$4" "$5" "$6" "$7" "$8" ;;
		4) set -- "$1" "$2" "$3" "$val" "$5" "$6" "$7" "$8" ;;
		5) set -- "$1" "$2" "$3" "$4" "$val" "$6" "$7" "$8" ;;
		6) set -- "$1" "$2" "$3" "$4" "$5" "$val" "$7" "$8" ;;
		7) set -- "$1" "$2" "$3" "$4" "$5" "$6" "$val" "$8" ;;
		8) set -- "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$val" ;;
	esac
	invalid "arg $pos = $desc" "$@"
}

# probe FLAGS...: 0 if a tiny threaded program builds and runs with FLAGS.
probe() {
	printf '%s\n' '#include <pthread.h>' \
		'static void *f(void *a) { return (a); }' \
		'int main(void) { pthread_t t; pthread_create(&t, 0, f, 0);' \
		'pthread_join(t, 0); return (0); }' >"$WORK/probe.c"
	cc -pthread "$@" "$WORK/probe.c" -o "$WORK/probe" >"$WORK/probe.err" 2>&1 \
		&& (perl -e 'open(STDERR, ">", shift) or exit 127; alarm 15;
		exec @ARGV or exit 127' "$WORK/probe.err" $PREFIX "$WORK/probe" \
		>/dev/null; exit $?) 2>/dev/null
}

# tool_run DESC TOOLPATTERN LIMIT ARGS(8): run $TOOL (a sanitizer binary or a
# valgrind command line) and fail on any report matching TOOLPATTERN.
tool_run() {
	desc=$1; pattern=$2; lim=$3
	shift 3
	run "$lim" $TOOL "$@"
	if [ "$RC" -eq 142 ]; then
		ko "$desc" "    still running after ${lim}s: hang or deadlock?"
	elif grep -q -E "$pattern" "$WORK/err" || [ "$RC" -eq 42 ] || [ "$RC" -eq 66 ]; then
		ko "$desc" "$(head -40 "$WORK/err" | sed 's/^/    /')"
	elif [ "$RC" -ne 0 ]; then
		ko "$desc" "    exit status $RC: $(head -c 300 "$WORK/err")"
	elif check_log any 0 "$@"; then
		ok "$desc"
	else
		ko "$desc" "$(cat "$WORK/why")"
	fi
}

: >"$WORK/null"
printf 'codexion tests: mode=%s seed=%s os=%s\n' "$MODE" "$SEED" "$OS"

# ---------------------------------------------------------------- build
section "Build"
if make -C "$ROOT" re >"$WORK/make1" 2>&1; then
	if grep -q -i 'warning' "$WORK/make1"; then
		ko "make re without warnings" "$(grep -i warning "$WORK/make1" | head -5)"
	else
		ok "make re builds without warnings"
	fi
else
	ko "make re" "$(tail -10 "$WORK/make1")"
	printf '\nBuild failed, stopping.\n'
	exit 1
fi
if grep -q -- '-Wall -Wextra -Werror' "$WORK/make1" && grep -q -- '-pthread' "$WORK/make1"; then
	ok "compiled with -Wall -Wextra -Werror -pthread"
else
	ko "compiled with -Wall -Wextra -Werror -pthread" "$(head -3 "$WORK/make1")"
fi
make -C "$ROOT" >"$WORK/make2" 2>&1
if grep -q -- ' -o ' "$WORK/make2"; then
	ko "second make does not relink" "$(cat "$WORK/make2")"
else
	ok "second make does not relink"
fi
missing=""
for rule in 'all' 'clean' 'fclean' 're' '\$(NAME)'; do
	grep -q "^$rule:" "$ROOT/Makefile" || missing="$missing $rule"
done
if [ -n "$missing" ]; then
	ko "Makefile has \$(NAME), all, clean, fclean, re" "    missing:$missing"
else
	ok "Makefile has \$(NAME), all, clean, fclean, re"
fi
if grep -E '^[^#]*\*\.(c|o)' "$ROOT/Makefile" >/dev/null; then
	ko "Makefile lists sources explicitly (no wildcard)"
else
	ok "Makefile lists sources explicitly (no wildcard)"
fi
if [ ! -x "$BIN" ]; then
	ko "binary named codexion exists"
	exit 1
fi

# ---------------------------------------------------------------- norm
section "Norm"
if command -v norminette >/dev/null 2>&1; then
	norminette "$ROOT" >"$WORK/norm" 2>&1
	if grep -q -E 'Error|Warning' "$WORK/norm"; then
		ko "norminette" "$(grep -E -B1 'Error|Warning' "$WORK/norm" | head -20)"
	else
		ok "norminette: $(grep -c 'OK!' "$WORK/norm") files OK"
	fi
else
	skip "norminette not installed"
fi
# Any global or static variable shows up as a data/bss symbol in the objects.
nm "$ROOT"/src/*.o 2>/dev/null | awk '$2 ~ /^[DdBbCcSs]$/ && $3 !~ /^(l_|L_|ltmp|\.)/' >"$WORK/glob"
if [ -s "$WORK/glob" ]; then
	ko "no global variables" "$(sed 's/^/    /' "$WORK/glob")"
else
	ok "no global or static variables (no data/bss symbols in src/*.o)"
fi

# ---------------------------------------------------------------- functions
section "External functions"
ALLOWED='pthread_create pthread_join pthread_mutex_init pthread_mutex_lock
pthread_mutex_unlock pthread_mutex_destroy pthread_cond_init pthread_cond_wait
pthread_cond_timedwait pthread_cond_signal pthread_cond_broadcast
pthread_cond_destroy gettimeofday clock_gettime usleep write malloc free
printf fprintf strcmp strlen atoi memset'
# Symbols the compiler or libc add on their own (not called in the sources);
# abort comes from glibc's crt1.o on aarch64 Linux.
RUNTIME='abort __stack_chk_fail __stack_chk_guard __memset_chk bzero __stderrp stderr
__libc_start_main __cxa_finalize __gmon_start__ _ITM_deregisterTMCloneTable
_ITM_registerTMCloneTable dyld_stub_binder _GLOBAL_OFFSET_TABLE_'
if command -v nm >/dev/null 2>&1; then
	nm -u "$BIN" 2>/dev/null | awk '{print $NF}' | sed 's/@.*//' >"$WORK/syms"
	[ "$OS" = Darwin ] && sed 's/^_//' "$WORK/syms" >"$WORK/syms2" && mv "$WORK/syms2" "$WORK/syms"
	bad=""
	for s in $(sort -u "$WORK/syms"); do
		case " $(echo $ALLOWED $RUNTIME) " in
			*" $s "*) ;;
			*) bad="$bad $s" ;;
		esac
	done
	if [ -n "$bad" ]; then
		ko "only allowed external functions" "    not allowed:$bad"
	else
		ok "only allowed external functions ($(sort -u "$WORK/syms" | tr '\n' ' '))"
	fi
else
	skip "nm not available"
fi

# ---------------------------------------------------------------- input
section "Input validation (must exit 1 with an error, print nothing)"
invalid "no arguments"
invalid "7 arguments" 5 800 200 200 200 3 0
invalid "9 arguments" 5 800 200 200 200 3 0 fifo extra
invalid "only the scheduler" fifo
invalid "0 coders" 0 800 200 200 200 3 0 fifo
invalid "00 coders" 00 800 200 200 200 3 0 fifo
LONG=$(awk 'BEGIN { for (i = 0; i < 100000; i++) printf "9" }')
pos=1
while [ $pos -le 7 ]; do
	bad_at $pos "" "empty string"
	bad_at $pos "-1" "-1"
	bad_at $pos "-0" "-0"
	bad_at $pos "+1" "+1"
	bad_at $pos "1.5" "1.5"
	bad_at $pos "abc" "abc"
	bad_at $pos "12a" "12a"
	bad_at $pos " 12" "leading space"
	bad_at $pos "12 " "trailing space"
	bad_at $pos "	12" "tab"
	bad_at $pos "0x10" "0x10"
	bad_at $pos "1e3" "1e3"
	bad_at $pos "2147483648" "INT_MAX + 1"
	bad_at $pos "4294967296" "2^32"
	bad_at $pos "9223372036854775808" "LONG_MAX + 1"
	bad_at $pos "$LONG" "100000-digit number"
	bad_at $pos "٣" "arabic digit"
	bad_at $pos "-" "lone minus"
	pos=$((pos + 1))
done
for s in "" "FIFO" "Fifo" "EDF" "fifo " " edf" "fif" "fifoo" "ed" "edff" "lifo" "rr" "0" "fifo$(printf '\001')" "$(printf 'edf\nx')"; do
	bad_at 8 "$s" "scheduler '$(printf '%s' "$s" | tr '\n\001' '?#')'"
done

# ---------------------------------------------------------------- edge cases
section "Edge cases (valid input)"
sim "1 coder never compiles, burns out at 800" burnout 1 10 1 800 200 200 200 10 0 fifo
sim "1 coder edf, burns out at 60" burnout 1 10 1 60 60 60 60 1 0 edf
sim "2 coders fifo" complete 1 30 2 800 200 200 200 5 0 fifo
sim "2 coders edf" complete 1 30 2 800 200 200 200 5 0 edf
sim "3 coders (all neighbours)" complete 1 30 3 800 200 200 200 5 0 fifo
sim "4 coders, cooldown 800" complete 1 60 4 3000 200 200 200 5 800 edf
sim "burnout 0 burns out at once" burnout 1 10 5 0 200 200 200 3 0 fifo
sim "compile+debug+refactor = burnout" burnout 1 10 5 600 200 200 200 3 0 fifo
sim "burnout while neighbours compile" burnout 1 10 3 100 200 60 60 5 0 fifo
sim "required 1" complete 1 30 5 800 200 200 200 1 0 edf
sim "required 0 prints nothing" none 1 10 5 800 200 200 200 0 0 fifo
sim "all phase times 0" complete 1 60 5 800 0 0 0 30 0 fifo
sim "all phase times 0, edf, 200 coders" complete 1 60 200 800 0 0 0 5 0 edf
sim "leading zeros" complete 1 30 05 0800 0200 0200 0200 02 00 fifo
sim "INT_MAX burnout" complete 1 30 2 2147483647 60 60 60 3 0 edf
sim "INT_MAX cooldown: dongles never come back" burnout 1 30 3 1000 60 60 60 2 2147483647 fifo
sim "200 coders fifo" complete 1 60 200 800 200 200 200 3 0 fifo
sim "200 coders edf" complete 1 60 200 800 200 200 200 3 0 edf
sim "200 coders, burnout 60" burnout 1 30 200 60 60 60 60 3 0 fifo
still_running "INT_MAX everywhere: no overflow, still running at 3 s" 3 5 2147483647 2147483647 2147483647 2147483647 2147483647 2147483647 edf
still_running "INT_MAX compiles required: still running at 3 s" 3 2 800 60 60 60 2147483647 0 fifo
perl -e 'alarm 10; exec @ARGV' "$BIN" 5 800 200 200 200 2 0 fifo >&- 2>"$WORK/err"
RC=$?
if [ "$RC" -eq 0 ]; then ok "stdout closed: no crash"; else ko "stdout closed: no crash" "    exit status $RC"; fi
if [ -w /dev/full ]; then
	perl -e 'alarm 10; exec @ARGV' "$BIN" 5 800 200 200 200 2 0 fifo >/dev/full 2>"$WORK/err"
	RC=$?
	if [ "$RC" -eq 0 ]; then ok "stdout is a full disk: no crash"; else ko "stdout is a full disk: no crash" "    exit status $RC"; fi
fi

# ---------------------------------------------------------------- benchmarks
section "Evaluation sheet benchmarks (x$REPEAT each, timing checked)"
i=1
while [ $i -le $REPEAT ]; do
	sim "#$i 1 800 200 200 200 10 0 fifo -> burnout ~800" burnout 1 10 1 800 200 200 200 10 0 fifo
	sim "#$i 5 2000 200 200 200 10 0 fifo -> 10 compiles each" complete 1 30 5 2000 200 200 200 10 0 fifo
	sim "#$i 5 2000 200 200 200 7 0 edf -> 7 compiles each" complete 1 30 5 2000 200 200 200 7 0 edf
	sim "#$i 5 500 200 200 200 10 0 fifo -> burnout ~500, last line" burnout 1 10 5 500 200 200 200 10 0 fifo
	sim "#$i 5 3000 200 200 200 10 400 fifo -> cooldown, no burnout" complete 1 60 5 3000 200 200 200 10 400 fifo
	sim "#$i 5 3000 200 200 200 10 400 edf -> cooldown, no burnout" complete 1 60 5 3000 200 200 200 10 400 edf
	sim "#$i 5 3000 200 200 200 10 800 fifo (burns out ~3000, see README)" any 1 60 5 3000 200 200 200 10 800 fifo
	sim "#$i 5 3000 200 200 200 10 800 edf (burns out ~3000, see README)" any 1 60 5 3000 200 200 200 10 800 edf
	i=$((i + 1))
done

# ---------------------------------------------------------------- random
section "Random configurations ($RANDOM_RUNS, seed $SEED, every invariant checked)"
awk -v count="$RANDOM_RUNS" -v seed="$SEED" 'BEGIN {
	srand(seed)
	for (i = 0; i < count; i++) {
		n = 1 + int(rand() * 12)
		if (rand() < 0.15)
			n = 13 + int(rand() * 60)
		k = int(rand() * 400)
		if (rand() < 0.4)
			k = 0
		s = "fifo"
		if (rand() < 0.5)
			s = "edf"
		print n, 60 + int(rand() * 1400), 60 + int(rand() * 190), \
			60 + int(rand() * 190), 60 + int(rand() * 190), \
			1 + int(rand() * 4), k, s
	}
}' >"$WORK/random"
while read -r a b c d e f g h; do
	sim "$a $b $c $d $e $f $g $h" any 1 60 "$a" "$b" "$c" "$d" "$e" "$f" "$g" "$h"
done <"$WORK/random"

# ---------------------------------------------------------------- load
if [ "$MODE" = full ]; then
	section "Parallel load (8 runs at once, structure checked, timing not)"
	p=1
	while [ $p -le 8 ]; do
		perl -e 'alarm 120; exec @ARGV' "$BIN" 7 2000 100 100 100 8 50 edf \
			<"$WORK/null" >"$WORK/par$p.out" 2>"$WORK/par$p.err" &
		p=$((p + 1))
	done
	wait
	p=1
	while [ $p -le 8 ]; do
		cp "$WORK/par$p.out" "$WORK/out"
		if [ -s "$WORK/par$p.err" ]; then
			ko "parallel run $p" "    stderr: $(head -c 200 "$WORK/par$p.err")"
		elif check_log any 0 7 2000 100 100 100 8 50; then
			ok "parallel run $p (7 2000 100 100 100 8 50 edf)"
		else
			ko "parallel run $p" "$(cat "$WORK/why")"
		fi
		p=$((p + 1))
	done
fi

# Scenarios for the slow tools: every path (burnout, completion, queueing,
# cooldown, zero-time hammering, many threads) with generous timings.
cat >"$WORK/tool_cases" <<'EOF'
1 800 200 200 200 3 0 fifo
5 2000 200 200 200 3 0 fifo
5 2000 200 200 200 3 0 edf
5 500 200 200 200 3 0 edf
5 3000 200 200 200 3 400 fifo
4 3000 200 200 200 3 800 edf
5 3000 200 200 200 10 800 fifo
2 800 0 0 0 30 0 fifo
20 3000 100 100 100 3 50 edf
EOF
if [ "$MODE" != full ]; then
	sed -n '1,6p' "$WORK/tool_cases" >"$WORK/tc"
	mv "$WORK/tc" "$WORK/tool_cases"
fi

# ---------------------------------------------------------------- ASan/UBSan
section "AddressSanitizer + UndefinedBehaviorSanitizer"
PREFIX=""
SAN="-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer"
NAME="asan+ubsan"
# Newer kernels randomize memory too much for older sanitizer runtimes;
# setarch -R turns address randomization off for that one process.
if ! probe $SAN && command -v setarch >/dev/null 2>&1; then
	PREFIX="setarch $(uname -m) -R"
fi
if ! probe $SAN; then
	PREFIX=""
	skip "AddressSanitizer does not work here: $(why_probe)"
	SAN="-fsanitize=undefined -fno-sanitize-recover=all"
	NAME="ubsan"
	probe $SAN || SAN=""
fi
if [ -z "$SAN" ]; then
	skip "UndefinedBehaviorSanitizer does not work on this machine"
elif cc -Wall -Wextra -Werror -pthread -g $SAN "$ROOT"/src/*.c -o "$WORK/codexion_san" 2>"$WORK/cc"; then
	TOOL="$PREFIX $WORK/codexion_san"
	while read -r a b c d e f g h; do
		tool_run "$NAME $a $b $c $d $e $f $g $h" 'AddressSanitizer|LeakSanitizer|runtime error' 120 "$a" "$b" "$c" "$d" "$e" "$f" "$g" "$h"
	done <"$WORK/tool_cases"
	run 10 $TOOL 5 800 200 200 200 3 0 lifo
	if [ "$RC" -eq 1 ] && ! grep -q -E 'Sanitizer|runtime error' "$WORK/err"; then
		ok "$NAME invalid input path"
	else
		ko "$NAME invalid input path" "$(head -20 "$WORK/err")"
	fi
else
	ko "$NAME build" "$(head -10 "$WORK/cc")"
fi

# ---------------------------------------------------------------- TSan
section "ThreadSanitizer (data races, lock-order inversions)"
PREFIX=""
why_plain=""
if ! probe -fsanitize=thread && command -v setarch >/dev/null 2>&1; then
	why_plain="$(why_probe) | with setarch -R: "
	PREFIX="setarch $(uname -m) -R"
fi
if probe -fsanitize=thread; then
	if cc -Wall -Wextra -Werror -pthread -g -fsanitize=thread "$ROOT"/src/*.c -o "$WORK/codexion_tsan" 2>"$WORK/cc"; then
		TOOL="$PREFIX $WORK/codexion_tsan"
		TSAN_OPTIONS="halt_on_error=1 second_deadlock_stack=1"
		export TSAN_OPTIONS
		while read -r a b c d e f g h; do
			tool_run "tsan $a $b $c $d $e $f $g $h" 'ThreadSanitizer' 180 "$a" "$b" "$c" "$d" "$e" "$f" "$g" "$h"
		done <"$WORK/tool_cases"
	else
		ko "tsan build" "$(head -10 "$WORK/cc")"
	fi
else
	skip "ThreadSanitizer does not work here: $why_plain$(why_probe)"
fi
PREFIX=""

# ---------------------------------------------------------------- valgrind
section "Valgrind: memcheck (leaks), helgrind and drd (races, lock order)"
if command -v valgrind >/dev/null 2>&1; then
	TOOL="valgrind -q --leak-check=full --show-leak-kinds=all --errors-for-leak-kinds=all --error-exitcode=42 $BIN"
	while read -r a b c d e f g h; do
		tool_run "memcheck $a $b $c $d $e $f $g $h" 'definitely|indirectly|possibly|still reachable|Invalid|uninitialised' 300 "$a" "$b" "$c" "$d" "$e" "$f" "$g" "$h"
	done <"$WORK/tool_cases"
	for args in "5 800 200 200 200 3 0 lifo" "5 -800 200 200 200 3 0 fifo" "5 800 200"; do
		run 60 valgrind -q --leak-check=full --show-leak-kinds=all --errors-for-leak-kinds=all --error-exitcode=42 "$BIN" $args
		if [ "$RC" -eq 1 ]; then ok "memcheck invalid input: $args"; else ko "memcheck invalid input: $args" "$(head -20 "$WORK/err")"; fi
	done
	TOOL="valgrind -q --tool=helgrind --error-exitcode=42 $BIN"
	while read -r a b c d e f g h; do
		tool_run "helgrind $a $b $c $d $e $f $g $h" 'Possible data race|lock order|Thread #' 600 "$a" "$b" "$c" "$d" "$e" "$f" "$g" "$h"
	done <"$WORK/tool_cases"
	TOOL="valgrind -q --tool=drd --error-exitcode=42 $BIN"
	while read -r a b c d e f g h; do
		tool_run "drd $a $b $c $d $e $f $g $h" 'Conflicting|lock order|Probably a race|Thread [0-9]' 600 "$a" "$b" "$c" "$d" "$e" "$f" "$g" "$h"
	done <"$WORK/tool_cases"
else
	skip "valgrind not installed (helgrind, drd, memcheck): run on Linux"
fi

# ---------------------------------------------------------------- leaks
if [ "$OS" = Darwin ] && command -v leaks >/dev/null 2>&1; then
	section "macOS leaks --atExit"
	for args in "1 800 200 200 200 3 0 fifo" "5 800 200 200 200 2 0 edf" "5 500 200 200 200 3 0 fifo" "3 100 200 60 60 5 0 fifo" "200 800 200 200 200 2 0 fifo" "5 800 200 200 200 0 0 fifo" "5 800 200 200 200 3 0 lifo" "5"; do
		leaks --atExit -- "$BIN" $args >"$WORK/leaks" 2>&1
		if grep -q ' 0 leaks for 0 total leaked bytes' "$WORK/leaks"; then
			ok "no leaks: $args"
		else
			ko "no leaks: $args" "$(grep -E 'leaks for|Leak' "$WORK/leaks" | head -5)"
		fi
	done
fi

printf '\n%d passed, %d failed, %d skipped (mode %s, seed %s)\n' "$PASS" "$FAIL" "$SKIP" "$MODE" "$SEED"
[ "$FAIL" -eq 0 ]
