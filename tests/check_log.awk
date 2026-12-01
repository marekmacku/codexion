# Validates one codexion log (stdout of a single run).
#
# Variables (-v): n burnout compile debug refactor required cooldown
#   expect = complete | burnout | any | running | none
#   strict = 1 to also check upper timing bounds (0 under valgrind/sanitizers)
#   btol   = burnout tolerance in ms (default 10, from the subject)
#   ptol   = phase duration tolerance in ms (default 20)
#
# Printed timestamps are truncated to ms, so a lower bound X on a real gap
# holds exactly on printed values, and an upper bound gets +1 ms of slack.
# Prints the first failures and exits 1 if anything is wrong.

function fail(msg)
{
	errors++
	if (errors <= 8)
		printf("    line %d: %s  [%s]\n", NR, msg, $0)
}

function fail_end(msg)
{
	errors++
	if (errors <= 8)
		printf("    end: %s\n", msg)
}

function take(id)
{
	if (st[id] == 0 || st[id] == 5)
	{
		if (st[id] == 5 && t - rstart[id] < refactor)
			fail("refactoring lasted " (t - rstart[id]) " ms < " refactor)
		st[id] = 1
	}
	else if (st[id] == 1)
		st[id] = 2
	else
		fail("unexpected 'has taken a dongle' (state " st[id] ")")
}

function check_dongle(d)
{
	if (held[d] != "")
		fail("dongle " d " already held by coder " held[d])
	if ((d in rel) && t - rel[d] < cooldown)
		fail("dongle " d " taken " (t - rel[d]) " ms after release (cooldown " cooldown ")")
	held[d] = id
}

function compile_start(id)
{
	if (st[id] != 2 || l1 != "T" id || l2 != "T" id || l3 == "T" id)
		fail("'is compiling' not right after exactly two own 'has taken a dongle'")
	if (n == 1)
		fail("single coder compiled although only one dongle exists")
	else
	{
		check_dongle(left)
		check_dongle(right)
	}
	if (t - last[id] > burnout)
		fail("compile started " (t - last[id]) " ms after the previous start (burnout " burnout ")")
	last[id] = t
	cstart[id] = t
	st[id] = 3
}

function compile_end(id)
{
	if (st[id] != 3)
	{
		fail("'is debugging' without compiling first")
		return
	}
	if (t - cstart[id] < compile)
		fail("compiling lasted " (t - cstart[id]) " ms < " compile)
	if (strict && t - cstart[id] > compile + ptol)
		fail("compiling lasted " (t - cstart[id]) " ms > " compile " + " ptol)
	if (n > 1)
	{
		held[left] = ""
		held[right] = ""
		rel[left] = t
		rel[right] = t
	}
	count[id]++
	if (count[id] == required)
	{
		done++
		if (done == n)
			complete_t = t
	}
	dstart[id] = t
	st[id] = 4
}

function refactor_start(id)
{
	if (st[id] != 4)
	{
		fail("'is refactoring' without debugging first")
		return
	}
	if (t - dstart[id] < debug)
		fail("debugging lasted " (t - dstart[id]) " ms < " debug)
	if (strict && t - dstart[id] > debug + ptol)
		fail("debugging lasted " (t - dstart[id]) " ms > " debug " + " ptol)
	rstart[id] = t
	st[id] = 5
}

function burnout_line(id)
{
	burned++
	if (t - last[id] < burnout)
		fail("burned out only " (t - last[id]) " ms after its last compile start")
	if (strict && t - last[id] > burnout + btol + 1)
		fail("burnout printed " (t - last[id] - burnout) " ms late (limit " btol ")")
}

BEGIN {
	if (btol == "")
		btol = 10
	if (ptol == "")
		ptol = 20
	# Force numbers, so every awk (BSD, gawk, mawk) compares numerically.
	n += 0; burnout += 0; compile += 0; debug += 0; refactor += 0
	required += 0; cooldown += 0; strict += 0; btol += 0; ptol += 0
	errors = 0
	burned = 0
	done = 0
	prev = 0
	last_t = 0
	complete_t = -1
	l1 = ""
	l2 = ""
	l3 = ""
	for (j = 1; j <= n; j++)
	{
		st[j] = 0
		last[j] = 0
		count[j] = 0
	}
}

{
	if ($0 !~ /^[0-9]+ [0-9]+ (has taken a dongle|is compiling|is debugging|is refactoring|burned out)$/)
	{
		fail("malformed or interleaved line")
		l3 = l2; l2 = l1; l1 = "X"
		next
	}
	t = $1 + 0
	id = $2 + 0
	last_t = t
	if (id < 1 || id > n + 0)
	{
		fail("coder number out of range 1.." n)
		next
	}
	if (t < prev)
		fail("timestamp goes backwards (" prev " -> " t ")")
	prev = t
	if (burned)
		fail("line printed after 'burned out'")
	left = id - 1
	right = id % n
	if ($3 == "has")
		take(id)
	else if ($4 == "compiling")
		compile_start(id)
	else if ($4 == "debugging")
		compile_end(id)
	else if ($4 == "refactoring")
		refactor_start(id)
	else
		burnout_line(id)
	l3 = l2
	l2 = l1
	l1 = ($3 == "has") ? "T" id : "X"
}

END {
	if (NR == 0)
	{
		if (expect != "none" && expect != "running")
			fail_end("no output at all")
		exit (errors > 0)
	}
	if (expect == "none")
		fail_end("expected no output, got " NR " lines")
	if (strict)
	{
		for (j = 1; j <= n; j++)
			if (last_t - last[j] > burnout + btol + 1)
				fail_end("coder " j " went " (last_t - last[j]) " ms without compiling and was never reported")
	}
	if (expect == "burnout" && !burned)
		fail_end("expected a burnout, none printed")
	if ((expect == "complete" || expect == "running") && burned)
		fail_end("unexpected burnout")
	if ((expect == "complete" || expect == "any") && !burned && done < n)
		fail_end("stopped without a burnout, but only " done "/" n " coders reached " required " compiles")
	if (strict && !burned && complete_t >= 0 && expect != "running" && last_t - complete_t > btol + 1)
		fail_end("kept running " (last_t - complete_t) " ms after every coder finished")
	exit (errors > 0)
}
