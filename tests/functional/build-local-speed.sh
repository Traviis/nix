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

runParallelBuilds() {
    local name=$1 speed=$2 count=$3 expectedLocal=$4 expectedRemote=$5
    local client="$TEST_ROOT/$name-client" remote="$TEST_ROOT/$name-remote"
    local outputs localCount=0 remoteCount=0
    outputs=$(nix build --impure --no-link --print-out-paths -L \
        --store "$client" --max-jobs 2 --option local-speed-factor "$speed" \
        --builders "$remote - - 1 1" \
        --expr "builtins.genList (i: derivation {
            name = \"$name-\" + builtins.toString i;
            system = builtins.currentSystem;
            builder = $busybox;
            args = [ \"sh\" \"-e\" \"-c\" \"i=0; while [ \$i -lt 1000000 ]; do i=\$((i + 1)); done; echo built > \$out\" ];
        }) $count")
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
