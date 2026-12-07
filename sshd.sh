#!/bin/bash
set -xeuo pipefail

# On existing hosts, prove both hybrid logins on a separate listener before installing.
conf=/etc/ssh/sshd_config.d/00-sshd.conf
sudo mkdir -p /etc/ssh/sshd_config.d /run/sshd
tmp=$(sudo mktemp -d /etc/ssh/sshd_config.d/.bootstrap.XXXXXXXX)
cleanup() { sudo rm -rf "$tmp"; }
trap cleanup EXIT
# Subtract retired families from OpenSSH defaults so new defaults are picked up.
retired='-ssh-rsa*,rsa-sha2-*,ssh-dss*,ecdsa-*,sk-ecdsa-*,webauthn-sk-ecdsa-*,ssh-ed25519*,sk-ssh-ed25519*'
sudo tee "$tmp/new" >/dev/null <<EOF
UseDNS no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
AuthenticationMethods publickey
Compression no
PermitRootLogin prohibit-password
KexAlgorithms -curve25519*,ecdh-*,diffie-hellman-*,sntrup*
Ciphers -aes*-ctr,aes128-gcm*
MACs -*sha1*,umac-64*,umac-128@openssh.com,hmac-sha2-256,hmac-sha2-512
HostKeyAlgorithms $retired
PubkeyAcceptedAlgorithms $retired
CASignatureAlgorithms $retired
EOF

key=/etc/ssh/ssh_host_mldsa44_ed25519_key
if ! sudo test -e "$key"; then
    sudo test ! -e "$key.pub"  # A surviving public pin needs its original private key.
    sudo ssh-keygen -q -t mldsa44-ed25519 -N '' -f "$key"
fi
sudo ssh-keygen -y -P '' -f "$key" | grep '^ssh-mldsa44-ed25519 ' >/dev/null
# Compare the policy and the host key that must remain usable after cleanup.
keys=$(sudo awk '{print tolower($1)}' "$tmp/new" | paste -sd'|')
settings() { sudo sshd -T "$@" | grep -iE "^($keys) |^hostkey $key$" | sort; }
want=$(settings -f "$tmp/new" -h "$key")
matches() { local have; have=$(settings "$@") && [[ $have == "$want" ]]; }
if sudo test -e "$conf"; then sudo cp -a "$conf" "$tmp/old"; fi
rollback() {
    if sudo test -e "$tmp/old"; then sudo mv "$tmp/old" "$conf"; else sudo rm -f "$conf"; fi
    cleanup
}
trap rollback EXIT
sudo mv "$tmp/new" "$conf"
if ! matches || ! matches -C "user=$(id -un),host=localhost,addr=127.0.0.1"; then
    echo "error: settings from $conf are overridden; rolling back" >&2; exit 1
fi
trap cleanup EXIT
sudo rm -f /etc/ssh/ssh_host_{rsa,dsa,ecdsa,ed25519}_key{,.pub}
