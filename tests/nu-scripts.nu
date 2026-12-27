use std/assert
use test-utils.nu [with-scratch assert-success]

def main [source: path, probe: path] {
    let source = ($source | path expand)
    let probe = ($probe | path expand)
    let checker = ($source | path join packages/nu-scripts/check.nu)
    let warnings = ($source | path join tests/nix-warnings.nu)
    let scripts = ([packages scripts tests] | each {|directory| glob $"($source)/($directory)/**/*.nu" } | flatten)
    assert-success (^$nu.current-exe --no-config-file $checker ...$scripts | complete)

    with-scratch {|scratch|
        $env.MOCK_LOG = ($scratch | path join calls.jsonl)
        $env.MOCK_FAILURE = ''
        '' | save $env.MOCK_LOG

        # Syntax failures must fail the checker, not just print a false Boolean.
        'let broken = ' | save invalid.nu
        assert ((^$nu.current-exe --no-config-file $checker ($scratch | path join invalid.nu) | complete).exit_code != 0)
        'print "valid"' | save valid.nu
        assert-success (^$nu.current-exe --no-config-file $checker ($scratch | path join valid.nu) | complete)

        # Packaged scripts pin tools, safely pass arguments, and ignore user config.
        $env.XDG_CONFIG_HOME = ($scratch | path join user-config)
        mkdir ($env.XDG_CONFIG_HOME | path join nushell)
        'error make {msg: "Personal configuration must not run"}' | save ($env.XDG_CONFIG_HOME | path join nushell/env.nu)
        let result = (^$probe 'a space' --literal | complete)
        assert-success $result
        assert equal ($result.stdout | from json) ['a space' --literal]
        print 'PASS: pinned helper, runtime environment, arguments and syntax checking'

        let result = (^$nu.current-exe --no-config-file $warnings | complete)
        assert-success $result
        assert ($result.stdout =~ 'PASS: zenbook')
        let result = (^$nu.current-exe --no-config-file $warnings warning failed info | complete)
        assert equal $result.exit_code 1
        assert ($result.stderr =~ 'warning emitted evaluation warnings')
        assert ($result.stderr =~ 'failed could not be evaluated')
        assert ($result.stdout =~ 'PASS: info')
        print 'PASS: warning detection, failed evaluations and continued host coverage'
    }
}
