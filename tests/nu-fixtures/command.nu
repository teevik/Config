# Offline command double: never contacts a network or calls a real Nix daemon.
use std/assert

# Fixture hashes are derived from content, like real fixed-output hashes.
def fixture-hash [text: string] {
    'sha256-' + ($text | hash sha256 --binary | encode base64)
}

# MOCK_FAILURE names one failure, or several separated by commas.
def failing [name: string] {
    $name in ($env.MOCK_FAILURE? | default '' | split row ',')
}

# Fail like a real command: report on stderr, then exit non-zero.
def fail [name: string] {
    print --stderr $"error: mock ($name) failure"
    exit 17
}

# The CachyOS mirror listing: a fixture kernel release, with the boot loader and
# signing key at whatever the checkout pins, so only the kernel moves.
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
                # Validation sees every requested package already updated.
                if roc-nightly in $args {
                    assert (open --raw packages/roc-nightly.nix | str contains '2026-10-01-abcdef0')
                }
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
            assert equal $url 'https://api.github.com/repos/roc-lang/nightlies/releases/latest'
            if $release_mode == 'require-auth' {
                let input = if '@-' in $args { ^cat } else { '' }
                if '--header' not-in $args or '@-' not-in $args or ($input | default '' | str trim) != 'Authorization: Bearer fixture-read-only-token' {
                    print --stderr 'curl: (22) The requested URL returned error: 403'
                    exit 22
                }
            }
            if $release_mode == 'roc-invalid-json' { print 'not JSON'; return }
            mut release = {
                tag_name: nightly-2026-10-01-abcdef0
                assets: [
                    {name: roc_nightly-linux_x86_64-2026-10-01-abcdef0.tar.gz, digest: ('sha256:' + ('x64' | hash sha256))}
                    {name: roc_nightly-linux_arm64-2026-10-01-abcdef0.tar.gz, digest: ('sha256:' + ('arm64' | hash sha256))}
                ]
            }
            if $release_mode == 'roc-invalid-tag' { $release = ($release | update tag_name 'alpha4-rolling') }
            if $release_mode == 'roc-missing-arm64' { $release = ($release | update assets ($release.assets | first 1)) }
            if $release_mode == 'roc-invalid-digest' { $release = ($release | update assets.1.digest 'sha256:bad') }
            if $release_mode == 'roc-missing-digest' { $release = ($release | reject assets.1.digest) }
            if $release_mode == 'roc-duplicate-asset' { $release = ($release | update assets ($release.assets | append $release.assets.0)) }
            $release | to json | print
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
