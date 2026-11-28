#!/usr/bin/env bash

source common.sh

requireSandboxSupport
requiresUnprivilegedUserNamespaces
[[ "${busybox-}" =~ busybox ]] || skipTest "no busybox"
unset NIX_STORE_DIR

runBuild() {
    local name=$1 localSpeed=$2 remoteSpeed=$3 jobs=$4 features=$5 required=$6
    local client="$TEST_ROOT/$name-client" remote="$TEST_ROOT/$name-remote"
    local out
    out=$(nix build --impure --no-link --print-out-paths -L \
        --store "$client" --max-jobs "$jobs" \
        --option local-speed-factor "$localSpeed" \
        --option system-features "$features" \
        --builders "$remote - - 1 $remoteSpeed remote" \
        --expr "derivation {
            name = \"$name\";
            system = builtins.currentSystem;
            builder = $busybox;
            args = [ \"sh\" \"-c\" \"echo built > \$out\" ];
            requiredSystemFeatures = [ $required ];
        }")
    [[ $(<"$client$out") == built ]]
    if [[ $name == local-* ]]; then
        [[ ! -e "$remote$out" ]]
    else
        [[ $(<"$remote$out") == built ]]
    fi
}

runBuild local-faster 4 1 1 '' ''
runBuild local-tie 1 1 1 '' ''
runBuild remote-faster 1 4 1 '' ''
runBuild remote-default 0 1 1 '' ''
runBuild remote-no-local-slots 4 1 0 '' ''
runBuild remote-required-feature 4 1 1 '' '"remote"'

expectStderr 1 nix build --impure --no-link --store "$TEST_ROOT/custom-hook" \
    --option local-speed-factor 1 --option build-hook /does-not-exist \
    --expr "derivation { name = \"custom-hook\"; system = builtins.currentSystem;
        builder = $busybox; args = [ \"sh\" \"-c\" \"echo built > \$out\" ]; }" |
    grepQuiet "'local-speed-factor' requires the default 'build-hook'"

runParallelBuilds() {
    local name=$1 speed=$2 count=$3 expectedLocal=$4 expectedRemote=$5
    local client="$TEST_ROOT/$name-client" remote="$TEST_ROOT/$name-remote"
    local outputs localCount=0 remoteCount=0 buildPid readyFd
    local sync="$TEST_ROOT/$name-sync"
    mkdir -m 777 "$sync"
    mkfifo "$sync/ready"
    for ((i = 0; i < count; i++)); do mkfifo "$sync/release-$i"; done
    chmod a+rw "$sync/"*
    exec {readyFd}<>"$sync/ready"
    nix build --impure --no-link --print-out-paths -L \
        --store "$client" --max-jobs 2 --option local-speed-factor "$speed" \
        --builders "$remote - - 1 1" \
        --option extra-sandbox-paths "/build-sync=$sync" \
        --expr "builtins.genList (i: derivation {
            name = \"$name-\" + builtins.toString i;
            system = builtins.currentSystem;
            builder = $busybox;
            args = [ \"sh\" \"-e\" \"-c\" \"echo \${builtins.toString i} > /build-sync/ready; read release < /build-sync/release-\${builtins.toString i}; echo built > \$out\" ];
        }) $count" >"$sync/outputs" &
    buildPid=$!
    trap 'kill "$buildPid" 2>/dev/null || true; wait "$buildPid" 2>/dev/null || true' RETURN
    for ((i = 0; i < count; i++)); do
        read -r -t 30 -u "$readyFd" || {
            kill "$buildPid" 2>/dev/null || true
            wait "$buildPid" 2>/dev/null || true
            fail "timed out waiting for concurrent builds"
        }
    done
    for ((i = 0; i < count; i++)); do echo release >"$sync/release-$i"; done
    wait "$buildPid"
    trap - RETURN
    exec {readyFd}>&-
    outputs=$(<"$sync/outputs")
    for out in $outputs; do
        [[ $(<"$client$out") == built ]]
        if [[ -e "$remote$out" ]]; then
            remoteCount=$((remoteCount + 1))
        else
            localCount=$((localCount + 1))
        fi
    done
    [[ $localCount == "$expectedLocal" ]]
    [[ $remoteCount == "$expectedRemote" ]]
}

runParallelBuilds weighted 1 2 1 1
runParallelBuilds overflow 2 3 2 1
