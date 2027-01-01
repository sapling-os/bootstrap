#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -eo pipefail
t=$(mktemp -d /work/smoke.XXXXXX); trap 'rm -rf $t' EXIT
cat >$t/smoke.c <<'E'
#include <stdio.h>
int main(void) { puts("grafted"); return 0; }
E
cat >$t/sapling-smoke.graft <<E
@metadata
name: sapling-smoke
version: 1.0

@source
source_url: $t/smoke.c

@build
[ ! -e /work ]
gcc -O2 smoke.c -o smoke

@install
install -Dm755 smoke \$GRAFT_DEST/usr/local/bin/sapling-smoke
E
graft -gd $t install sapling-smoke </dev/null
[ "$(/usr/local/bin/sapling-smoke)" = grafted ]
graft query </dev/null | grep sapling-smoke
graft -gd $t remove sapling-smoke </dev/null
[ ! -e /usr/local/bin/sapling-smoke ]
# inspect checks for updates too, ok to fail offline
find /var/cache/graft -name "*.graft" >$t/recipes
[ -s $t/recipes ]
while read -r f; do
    f=${f##*/}
    out=$(graft inspect ${f%.graft} 2>&1 </dev/null) ||
        echo "$out" | grep 'Could not resolve host' || { echo "$f: $out"; exit 1; }
done <$t/recipes
