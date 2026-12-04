# Bump CachyOS's signed Easy Anti-Cheat boot chain (modules/nixos/eac) to the
# release on the mirror, which keeps only the current build of each package.
# The NVIDIA userspace version and the kernel config come from the packages
# themselves, read by the `metadata` build, so they always match the pins.

const mirror = 'https://mirror.cachyos.org/repo/x86_64/cachyos'
const nvidia_repos = {
    openSha256: open-gpu-kernel-modules
    settingsSha256: nvidia-settings
    persistencedSha256: nvidia-persistenced
}

def listing [] {
    let response = (^curl --fail --silent --show-error --max-time 60 $"($mirror)/" | complete)
    if $response.exit_code != 0 {
        error make {msg: $"Failed to list the CachyOS mirror: ($response.stderr)"}
    }
    $response.stdout
}

# The single version listed for a package. Versions start with a digit, which
# keeps linux-cachyos-eac from matching its -headers and -nvidia-* siblings.
def listed-version [listing: string, name: string, arch: string] {
    let pattern = ('href="' + $name + '-(?<version>[0-9][^"/]*)-' + $arch + '\.pkg\.tar\.zst"')
    let versions = ($listing | parse --regex $pattern | get version | uniq)
    if ($versions | length) != 1 {
        error make {msg: $"Expected one ($name) package on the CachyOS mirror, found ($versions | length)"}
    }
    $versions.0
}

def package-url [file: string] { $"($mirror)/($file).pkg.tar.zst" }

def prefetch-file [url: string] {
    (^nix store prefetch-file --json $url | from json).hash
}

def prefetch-github [repo: string, rev: string] {
    (^nix flake prefetch --json $"github:NVIDIA/($repo)/($rev)" | from json).hash
}

def bump [file: path, targets: path, current: record, release: record] {
    mut next = $current
    if $release.kernel != $current.kernel.release {
        let kernel = {
            release: $release.kernel
            hash: (prefetch-file (package-url $"linux-cachyos-eac-($release.kernel)-x86_64"))
            nvidiaOpenHash: (prefetch-file (package-url $"linux-cachyos-eac-nvidia-open-($release.kernel)-x86_64"))
        }
        $next = ($next | update kernel $kernel)
    }
    if $release.systemdBoot != $current.systemdBoot.version {
        let hash = (prefetch-file (package-url $"systemd-boot-cachyos-signed-($release.systemdBoot)-x86_64"))
        $next = ($next | update systemdBoot {version: $release.systemdBoot, hash: $hash})
    }
    if $release.signingKey != $current.signingKey.version {
        let hash = (prefetch-file (package-url $"cachyos-eac-signing-key-($release.signingKey)-any"))
        $next = ($next | update signingKey {version: $release.signingKey, hash: $hash})
    }
    $next | to json --indent 2 | save --force $file

    let metadata = (^nix build --no-link --print-out-paths --file $targets cachyos-eac.metadata | str trim)
    let config = (open --raw ($metadata | path join config) | lines
        | parse --regex '^CONFIG_(?<name>[^=]+)=(?<value>.*)$')
    if ($config | is-empty) { error make {msg: 'The CachyOS EAC kernel has no embedded config'} }
    let nvidia_version = (open --raw ($metadata | path join nvidia-version) | str trim)
    if $nvidia_version !~ '^[0-9]+\.[0-9]+(\.[0-9]+)?$' {
        error make {msg: $"Invalid NVIDIA version in linux-cachyos-eac-nvidia-open: ($nvidia_version)"}
    }

    if $nvidia_version != $current.nvidia.version {
        let runfile = $"https://download.nvidia.com/XFree86/Linux-x86_64/($nvidia_version)/NVIDIA-Linux-x86_64-($nvidia_version).run"
        mut nvidia = {version: $nvidia_version, sha256_64bit: (prefetch-file $runfile)}
        for field in ($nvidia_repos | columns) {
            $nvidia = ($nvidia | insert $field (prefetch-github ($nvidia_repos | get $field) $nvidia_version))
        }
        $next = ($next | update nvidia $nvidia)
    }
    $next = ($next | update kernelConfig ($config | transpose --header-row --as-record))
    $next | to json --indent 2 | save --force $file
    print $"Updated CachyOS EAC ($current.kernel.release) -> ($release.kernel), NVIDIA ($nvidia_version)"
}

def main [] {
    let file = ($env.FILE_PWD | path dirname | path join modules/nixos/eac/sources.json)
    let targets = ($env.FILE_PWD | path join nu-scripts/update-targets.nix)
    let current = (open $file)
    let html = (listing)
    let release = {
        kernel: (listed-version $html linux-cachyos-eac x86_64)
        systemdBoot: (listed-version $html systemd-boot-cachyos-signed x86_64)
        signingKey: (listed-version $html cachyos-eac-signing-key any)
    }
    let nvidia_open = (listed-version $html linux-cachyos-eac-nvidia-open x86_64)
    if $nvidia_open != $release.kernel {
        error make {msg: $"linux-cachyos-eac-nvidia-open ($nvidia_open) does not match linux-cachyos-eac ($release.kernel)"}
    }
    let pinned = {
        kernel: $current.kernel.release
        systemdBoot: $current.systemdBoot.version
        signingKey: $current.signingKey.version
    }
    if $release == $pinned {
        print $"CachyOS EAC is already ($release.kernel)"
        return
    }
    # Leave the pins consistent: either fully updated or untouched.
    let original = (open --raw $file)
    try {
        bump $file $targets $current $release
    } catch {|err|
        $original | save --force $file
        error make {msg: $err.msg}
    }
}
