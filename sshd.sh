#!/bin/bash
set -xeuo pipefail

# refuse before changing anything if sshd lacks ml-kem, since the kex blacklist below would leave it no key exchange
sudo sshd -t -o KexAlgorithms=mlkem768x25519-sha256

# sshd keeps the first value it reads for each keyword, and distro configs include sshd_config.d/*.conf
# at the top of sshd_config in name order, so this file overrides the distro file and later drop-ins.
# algorithm lists are blacklists so new openssh defaults are picked up automatically.
conf=/etc/ssh/sshd_config.d/00-sshd.conf
sudo mkdir -p /etc/ssh/sshd_config.d
sudo tee $conf >/dev/null <<'EOF'
UseDNS no
PasswordAuthentication no
KbdInteractiveAuthentication no
AuthenticationMethods publickey
Compression no
PermitRootLogin prohibit-password
KexAlgorithms -curve25519*,ecdh-*,diffie-hellman-*,sntrup*
Ciphers -aes*-ctr,aes128-gcm*
MACs -*sha1*,umac-64*,umac-128@openssh.com,hmac-sha2-256,hmac-sha2-512
HostKeyAlgorithms -ssh-rsa*,rsa-sha2-*,ecdsa-*,sk-ecdsa-*,webauthn-*
PubkeyAcceptedAlgorithms -ssh-rsa*,rsa-sha2-*,ecdsa-*,sk-ecdsa-*,webauthn-*
EOF

sudo sshd -t

# every setting in $conf must be in effect: fails if sshd_config does not include sshd_config.d or an
# earlier file sets the same keyword
keys=$(awk '{print tolower($1)}' $conf | paste -sd'|')
want=$(sudo sshd -T -f $conf | grep -iE "^($keys) " | tr '[:upper:]' '[:lower:]' | sort)
have=$(sudo sshd -T | grep -iE "^($keys) " | tr '[:upper:]' '[:lower:]' | sort)
if [ "$want" != "$have" ]; then
    echo "error: settings from $conf are overridden (< wanted, > effective):" >&2
    diff <(echo "$want") <(echo "$have") >&2 || true
    exit 1
fi
