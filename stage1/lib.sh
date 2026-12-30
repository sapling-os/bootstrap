# SPDX-License-Identifier: GPL-3.0-or-later
# set R, E, A first

# no screen blanking
printf '\033[9;0]'

# ~100MB per job
jobs=$(grep -c '^processor' /proc/cpuinfo)
mem=$(sed -n 's/^MemTotal: *\([0-9]*\).*/\1/p' /proc/meminfo)
[ $jobs -le $((mem / 100000)) ] || jobs=$((mem / 100000))
[ $jobs -ge 1 ] || jobs=1
[ -n "$PARALLEL" ] || export MAKEFLAGS=-j$jobs

say() {
    echo "$*"
    echo "[$(date +%H:%M:%S)] $*" >>/mnt/esp/state/stage1.log
}

progress() {
    s=0
    while sleep 5 && kill -0 $$; do
        s=$((s + 5))
        printf '\r    %d:%02d  %-64.64s' $((s / 60)) $((s % 60)) \
            "$(tail -n 1 "$log" | tr -cd '[:print:]')"
    done 2>/dev/null
}

step() { # msg, cmd...
    if [ -n "$PARALLEL" ]; then
        say "$pkg: $1"; echo "$pkg $1" >$R/running/$pkg; shift
        rc=0; "$@" >>"$log" 2>&1 </dev/null || rc=$?
        rm -f $R/running/$pkg
    else
        say "  $1"; shift
        progress & ticker=$!
        rc=0; "$@" >>"$log" 2>&1 </dev/null || rc=$?
        { kill $ticker; wait $ticker; } 2>/dev/null || :
        printf '\r\033[K'
    fi
    [ $rc = 0 ] || {
        say "toolchain: $pkg failed: $*"
        say "$(tail -n 25 "$log")"
        exit 1
    }
}

begin() {
    pkg=$1; log=$R/logs/$pkg.log
    say "Building $pkg"
    : >"$log"
    cd $R/src
    rm -rf "$pkg" "$pkg-build"
}

# fifo so we don't need a giant temp tar
extract() { # unpacker, archive, tar args
    rm -f $R/tmp/unpack.fifo
    mkfifo $R/tmp/unpack.fifo
    # poke the fifo on failure or tar hangs
    {
        "$1" --file "$2" --output $R/tmp/unpack.fifo && exit 0
        rc=$?; [ $rc = 141 ] || : >$R/tmp/unpack.fifo
        exit $rc
    } &
    decomp=$!; shift 2
    tar xf $R/tmp/unpack.fifo "$@" || return 1
    # 141 = sigpipe, tar quit early, fine
    wait $decomp || [ $? = 141 ] || return 1
    rm -f $R/tmp/unpack.fifo
}

edit() {
    sed "$1" "$2" >edit.tmp
    if cmp -s edit.tmp "$2"; then say "$pkg: edit of $2 had no effect"; exit 1; fi
    cat edit.tmp >"$2"; rm -f edit.tmp
}

unpack() {
    a=$1; shift
    case $a in
        *.tar.gz) step "unpack" extract_with gzip $A/$a "$@" ;;
        *.tar.bz2)
            if [ -x $R/bin/bzip2 ]; then step "unpack" extract_with bzip2 $A/$a "$@"
            else step "unpack" extract $E/unbz2-i386 $A/$a "$@"; fi ;;
        *.tar.xz)
            if [ -x $R/bin/xz ]; then step "unpack" extract_with xz $A/$a "$@"
            else step "unpack" extract $E/unxz-i386 $A/$a "$@"; fi ;;
        *) say "unpack: unknown archive type $a"; exit 1 ;;
    esac
}

extract_with() {
    z=$1; a=$2; shift 2
    rm -f $R/tmp/$pkg.bad
    # sigpipe is ok here too
    { $z -dc "$a" || [ $? = 141 ] || echo "$a" >$R/tmp/$pkg.bad; } |
        tar xf - "$@" && [ ! -f $R/tmp/$pkg.bad ]
}

mkdir -p $R/stamps
built() { [ -f $R/stamps/$1 ]; }
stamp() { : >$R/stamps/$1; }
