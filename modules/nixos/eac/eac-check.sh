# Check the running boot against EAC Linux v2's requirements. Passing doesn't
# prove EAC accepts it; only launching a protected game does. Needs: MOD_DIR_VERSION.

bad=0
check() {
  local msg=$1
  shift
  if "$@" >/dev/null 2>&1; then
    echo "[ OK ] $msg"
  else
    echo "[FAIL] $msg"
    bad=$((bad + 1))
  fi
}

sb_on() {
  [ "$(od -An -t u1 /sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d0-aa0d-00e098032b8c | awk '{print $NF}')" = 1 ]
}

check "Secure Boot is on" sb_on
check "TPM 2.0 present" test "$(cat /sys/class/tpm/tpm0/tpm_version_major)" = 2
check "running $MOD_DIR_VERSION" test "$(uname -r)" = "$MOD_DIR_VERSION"
check "lockdown is integrity" grep -q '\[integrity\]' /sys/kernel/security/lockdown
check "BPF LSM active" grep -qw bpf /sys/kernel/security/lsm
check "module signatures enforced" test "$(cat /sys/module/module/parameters/sig_enforce)" = Y
check "kexec disabled" test "$(cat /proc/sys/kernel/kexec_load_disabled)" = 1
check "IOMMU active" test -n "$(ls /sys/kernel/iommu_groups)"
check "iommu.passthrough=0 on cmdline" grep -q 'iommu.passthrough=0' /proc/cmdline
check "nvidia module loaded" test -d /sys/module/nvidia

if [ "$bad" = 0 ]; then
  echo "All checks passed."
else
  echo "$bad check(s) failed."
  exit 1
fi
