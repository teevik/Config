# Offline command double: never contacts a network or calls a real Nix daemon.
use std/assert

# Fixture hashes are derived from content, like real fixed-output hashes, so
# unchanged inputs keep both their hash and their fake store path.
def fixture-hash [text: string] {
    'sha256-' + ($text | hash sha256 --binary | encode base64)
}

def failing [name: string] {
    $name in ($env.MOCK_FAILURE? | default '' | split row ',')
}

# Fail like a real command: report on stderr, then exit non-zero.
def fail [name: string] {
    print --stderr $"error: mock ($name) failure"
    exit 17
}

def cachyos-listing [mode: string] {
    let pins = (open modules/nixos/eac/sources.json)
    mut files = [
        linux-cachyos-eac-99.0.0-1-x86_64.pkg.tar.zst
        linux-cachyos-eac-headers-99.0.0-1-x86_64.pkg.tar.zst
        linux-cachyos-eac-nvidia-open-99.0.0-1-x86_64.pkg.tar.zst
        linux-cachyos-eac-nvidia-580xx-99.0.0-1-x86_64.pkg.tar.zst
        $"systemd-boot-cachyos-signed-($pins.systemdBoot.version)-x86_64.pkg.tar.zst"
        $"cachyos-eac-signing-key-($pins.signingKey.version)-any.pkg.tar.zst"
    ]
    if $mode == 'cachyos-two-kernels' {
        $files = ($files | append linux-cachyos-eac-99.0.1-1-x86_64.pkg.tar.zst)
    }
    if $mode == 'cachyos-nvidia-mismatch' {
        $files = ($files | where {|file| $file !~ 'nvidia-open' } | append linux-cachyos-eac-nvidia-open-98.0.0-1-x86_64.pkg.tar.zst)
    }
    $files | each {|file| $'<a href="($file)">($file)</a> <a href="($file).sig">($file).sig</a>' } | str join "\n"
}

# Model Nix for the CachyOS EAC updater's prefetches and metadata build;
# returns false for other commands, including validation builds.
def cachyos-nix [args: list<string>] {
    if ($args | first 2) in [[store prefetch-file] [flake prefetch]] {
        if (failing prefetch) { fail prefetch }
        {hash: (fixture-hash ($args | last))} | to json | print
    } else if $args.0 == 'build' and 'cachyos-eac.metadata' in $args {
        if (failing metadata) { fail metadata }
        let release = (open modules/nixos/eac/sources.json).kernel.release
        let out = ($env.MOCK_CACHYOS | path join $"metadata-($release)")
        mkdir $out
        $"CONFIG_FIXTURE_RELEASE=($release)\nCONFIG_LOCALVERSION=\"-cachyos-eac\"\n" | save --force ($out | path join config)
        "999.0.1\n" | save --force ($out | path join nvidia-version)
        print $out
    } else {
        return false
    }
    true
}

# Model command effects in a writable checkout; production update scripts still
# perform their real fetching, parsing, replacement, sequencing, and export.
def update-command [tool: string, args: list<string>] {
    let release_mode = ($env.MOCK_RELEASE? | default 'valid')
    if (failing $tool) { fail $tool }
    match $tool {
        'nix' => {
            if (cachyos-nix $args) { return }
            if $args.0 == 'eval' {
                # Exercise the native fallback here; the parallel path is
                # checked against real Nix in tests/update-inputs.py.
                print '[]'
            } else if $args == [flake update] {
                if (failing flake) { fail flake }
                {fixture: updated} | to json | save --force flake.lock
            } else if ($args | first 2) == [flake update] {
                # A targeted update keeps the other locked inputs.
                if (failing flake) { fail flake }
                open --raw flake.lock | from json | upsert fixture updated | to json | save --force flake.lock
            } else if $args.0 == 'build' {
                # Validation sees every requested package already updated;
                # T3 Code also needs the refreshed lock it was built against.
                if cachyos-eac in $args {
                    assert equal (open modules/nixos/eac/sources.json).kernel.release 99.0.0-1
                }
                if (failing build) { fail build }
            } else { error make {msg: $"Unexpected Nix command: ($args)"} }
        }
        'curl' => {
            let url = ($args | last)
            if $url == 'https://mirror.cachyos.org/repo/x86_64/cachyos/' {
                print (cachyos-listing $release_mode)
                return
            }
            error make {msg: $"Unexpected curl URL: ($url)"}
        }
        _ => { error make {msg: $"Unexpected update tool: ($tool)"} }
    }
}

def --wrapped main [...raw_args] {
    # Nu parses bare CLI false/true/numbers as values in wrapped rest arguments.
    let args = ($raw_args | each { into string })
    {tool: $env.MOCK_TOOL, args: $args} | to json --raw | $in + "\n" | save --append $env.MOCK_LOG
    if ($env.MOCK_UPDATE_WORKFLOW? | default '') == '1' {
        update-command $env.MOCK_TOOL $args
        return
    }
    if (failing $env.MOCK_TOOL) { exit 17 }

    if $env.MOCK_TOOL == 'nix' and $args.0 == 'eval' {
        let prefix = [eval --option eval-cache 'false' --option warn-dirty 'false' --option eval-speculation-threshold '0' --abort-on-warn --show-trace --raw]
        assert equal ($args | drop 1) $prefix
        let target = ($args | last)
        if $target =~ '\.warning\.' { print --stderr 'evaluation warning: fixture' }
        if $target =~ '\.failed\.' { print --stderr 'evaluation failed: fixture'; exit 23 }
        if $target =~ '\.info\.' { print --stderr 'informational trace: fixture' }
        print '/nix/store/fixture-system.drv'
    }
}
